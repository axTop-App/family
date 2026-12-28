import 'package:drift/drift.dart';

import '../../l10n/app_localizations.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../db/database.dart';
import '../sync/outbox.dart';
import '../sync/sync_lock.dart';
import 'reminder_notifier.dart';
import 'reminder_planner.dart';
import 'reminder_texts.dart';
import 'server_reminder.dart';

/// What bringing the plan in line with the server came to.
enum RefreshOutcome {
  /// The plan matches what the server lists.
  refreshed,

  /// Reminders are turned off on this device or the system blocks its
  /// notifications. Nothing is planned.
  inactive,

  /// The server refuses the account the reminders. Nothing is planned.
  noAccess,

  /// A sync holds the database right now; the next one tries again.
  busy,
}

/// Whether reminders are wanted on this device at all. The answer lives next
/// to the device id, outside the database, so it survives a sign-out.
abstract class ReminderSwitch {
  Future<bool> remindersEnabled();
}

const _accessKey = 'reminders_access';
const _accessDenied = 'denied';

/// Whether what is planned was planned for an exact minute.
const _exactKey = 'reminders_exact';

/// Keeps the notifications of this device in line with the reminders the
/// server holds for the signed-in person, and takes the person's answers.
///
/// It has no screen and no state of its own besides the database, so the
/// open app, a background run and the answer to a notification action can
/// each use one.
class ReminderService {
  ReminderService({
    required this.db,
    required this.queue,
    required this.notifier,
    required this.settings,
    this.api,
    SyncLock? lock,
    DateTime Function()? clock,
    AppLocalizations Function()? texts,
  }) : lock = lock ?? SyncLock(db),
       _clock = clock ?? DateTime.now,
       _texts = texts ?? reminderLocalizations;

  final AppDatabase db;
  final OutboxQueue queue;
  final ReminderNotifier notifier;
  final ReminderSwitch settings;

  /// `null` while nobody is signed in; nothing can be read then.
  final ApiClient? api;
  final SyncLock lock;
  final DateTime Function() _clock;
  final AppLocalizations Function() _texts;

  /// Language the notification categories were last named in.
  String? _preparedLocale;

  // ------------------------------------------------------------ the plan

  /// Reads what is ahead and what is due, and plans, moves, removes and
  /// catches up accordingly.
  ///
  /// Throws an [ApiException] when the server could not be reached or the
  /// credential is no longer accepted; the plan stays as it was then.
  Future<RefreshOutcome> refresh() async {
    final api = this.api;
    if (api == null) return RefreshOutcome.inactive;
    // Turning reminders off must not wait for a sync that is running. A
    // wall display reminds nobody: it has no person of its own.
    final rights = await notifier.permissions();
    if (api.display ||
        !await settings.remindersEnabled() ||
        !rights.notifications) {
      await _removePlanned();
      return RefreshOutcome.inactive;
    }
    if (!await lock.acquire()) return RefreshOutcome.busy;
    try {
      final List<ServerReminder> upcoming;
      final List<ServerReminder> pending;
      final asked = _clock().toUtc();
      try {
        upcoming = parseReminders(
          await api.get(
            '/reminders/upcoming',
            query: {
              'from': _stamp(asked),
              'to': _stamp(asked.add(planningWindow)),
            },
          ),
        );
        pending = parseReminders(await api.get('/reminders/pending'));
      } on ApiException catch (e) {
        if (e.kind != ApiErrorKind.forbidden) rethrow;
        await _removePlanned();
        await db.writeMeta(_accessKey, _accessDenied);
        return RefreshOutcome.noAccess;
      }
      await (db.delete(db.meta)..where((m) => m.key.equals(_accessKey))).go();

      final l = _texts();
      if (_preparedLocale != l.localeName) {
        await notifier.prepare();
        _preparedLocale = l.localeName;
      }
      final steps = planReminders(
        upcoming: upcoming,
        pending: pending,
        plan: await db.select(db.reminderPlan).get(),
        closedTaskIds: await _tasksToLeaveOut(),
        now: _clock(),
        l: l,
      );
      for (final step in steps) {
        await _apply(step, exact: rights.exactTiming);
      }
      await _followTiming(rights.exactTiming, steps);
      return RefreshOutcome.refreshed;
    } finally {
      await lock.release();
    }
  }

  /// The system may start or stop allowing exact timing while reminders are
  /// planned. What is planned is then handed over again, so that it fires
  /// on the minute as soon as it may, and still fires when it may no longer.
  Future<void> _followTiming(bool exact, List<PlanStep> justApplied) async {
    final before = await db.readMeta(_exactKey);
    final now = exact ? '1' : '0';
    if (before == now) return;
    if (before != null) {
      final fresh = {
        for (final step in justApplied)
          if (step is Plan) step.row.id,
      };
      final rows =
          await (db.select(db.reminderPlan)..where(
                (r) => r.state.isIn([
                  ReminderState.planned,
                  ReminderState.snoozed,
                ]),
              ))
              .get();
      for (final row in rows) {
        if (fresh.contains(row.id)) continue;
        await notifier.schedule(
          ReminderNotification.of(row),
          row.snoozedUntil ?? row.firesAt,
          exact: exact,
        );
      }
    }
    await db.writeMeta(_exactKey, now);
  }

  /// Whether the server refused the account the reminders at the last read.
  Future<bool> accessDenied() async =>
      await db.readMeta(_accessKey) == _accessDenied;

  /// Takes back every notification, planned or visible, for when the person
  /// signs out or the server ended the sign-in. What the device remembers as
  /// already shown stays, so the same person is not reminded twice after
  /// signing in again.
  Future<void> removeAll() async {
    await notifier.cancelAll();
    await (db.delete(db.reminderPlan)..where(
          (r) => r.state.isIn([ReminderState.planned, ReminderState.snoozed]),
        ))
        .go();
  }

  /// Takes back what is planned and leaves alone what already appeared.
  Future<void> _removePlanned() async {
    final steps = planReminders(
      upcoming: const [],
      pending: const [],
      plan: await db.select(db.reminderPlan).get(),
      closedTaskIds: const {},
      now: _clock(),
      l: _texts(),
      enabled: false,
    );
    for (final step in steps) {
      await _apply(step, exact: false);
    }
  }

  Future<void> _apply(PlanStep step, {required bool exact}) async {
    // The system first, the note about it second: a step that fails is
    // found again by the next run instead of being believed done.
    switch (step) {
      case Plan(:final row):
        await notifier.schedule(
          ReminderNotification.of(row),
          row.snoozedUntil ?? row.firesAt,
          exact: exact,
        );
        await db.into(db.reminderPlan).insertOnConflictUpdate(row);
      case ShowNow(:final row):
        await notifier.show(ReminderNotification.of(row));
        await db.into(db.reminderPlan).insertOnConflictUpdate(row);
      case Remove(:final id):
        await notifier.cancel(id);
        await _forget(id);
      case MarkShown(:final id):
        await (db.update(db.reminderPlan)..where((r) => r.id.equals(id))).write(
          const ReminderPlanCompanion(
            state: Value(ReminderState.shown),
            snoozedUntil: Value(null),
          ),
        );
      case Forget(:final id):
        await _forget(id);
    }
  }

  Future<void> _forget(int id) =>
      (db.delete(db.reminderPlan)..where((r) => r.id.equals(id))).go();

  /// Server ids of the tasks whose reminders the server lists but the
  /// device knows better about: tasks that count as done or deleted here,
  /// and tasks whose reminder the person changed here, each for as long as
  /// the server has not heard of it.
  Future<Set<int>> _tasksToLeaveOut() async {
    final changed = await queue.dirtyIds(OutboxEntity.taskReminder);
    final rows =
        await (db.selectOnly(db.tasks)
              ..addColumns([db.tasks.serverId])
              ..where(
                db.tasks.serverId.isNotNull() &
                    (db.tasks.status.equals('done') |
                        db.tasks.pendingDelete.equals(true) |
                        db.tasks.id.isIn(changed)),
              ))
            .get();
    return {for (final row in rows) row.read(db.tasks.serverId)!};
  }

  // ------------------------------------------------------- tasks closed

  /// Call inside the transaction that finishes or deletes tasks, with their
  /// server ids. Reminders of these tasks that are still ahead are dropped
  /// from the plan; those that already appeared are queued to be dismissed
  /// on the server.
  ///
  /// Returns the notifications to take back with [cancel] once the
  /// transaction is through.
  Future<List<int>> closeTasks(Iterable<int> taskServerIds) async {
    final ids = taskServerIds.toList();
    if (ids.isEmpty) return const [];
    final rows = await (db.select(
      db.reminderPlan,
    )..where((r) => r.entityType.equals('task') & r.entityId.isIn(ids))).get();
    final now = _clock();
    final cancelled = <int>[];
    for (final row in rows) {
      final ahead =
          row.state == ReminderState.planned && row.firesAt.isAfter(now);
      if (ahead) {
        // The server stops listing it with the task. Should the task be
        // reopened, the next refresh plans it again.
        await _forget(row.id);
      } else if (row.state != ReminderState.dismissed) {
        await _markDismissed(ReminderPayload.of(row));
      }
      cancelled.add(row.id);
    }
    return cancelled;
  }

  /// Call inside the transaction that changes or removes the reminder of
  /// tasks in the app, with their server ids. What the device planned or
  /// showed for them belonged to the reminder that is being replaced, so it
  /// goes. Nothing is dismissed on the server: the change itself replaces
  /// the reminder there. What the person already answered stays noted.
  ///
  /// Returns the notifications to take back with [cancel] once the
  /// transaction is through.
  Future<List<int>> replaceTaskReminders(Iterable<int> taskServerIds) async {
    final ids = taskServerIds.toList();
    if (ids.isEmpty) return const [];
    final rows =
        await (db.select(db.reminderPlan)..where(
              (r) =>
                  r.entityType.equals('task') &
                  r.entityId.isIn(ids) &
                  r.state.equals(ReminderState.dismissed).not(),
            ))
            .get();
    for (final row in rows) {
      await _forget(row.id);
    }
    return [for (final row in rows) row.id];
  }

  /// Call once an appointment was moved, got other reminders or was deleted
  /// in the app, with the ids the server may keep its reminders under: its
  /// own and that of its series. What the device planned for them is out of
  /// date, so it goes, also what waits on "Later"; the refresh that follows
  /// plans what the server keeps now, and should that fail, nothing fires
  /// at a moment that no longer applies.
  ///
  /// A reminder that already appeared stays noted unless the appointment
  /// was [deleted]: where its moment did not change, the server keeps it
  /// under the same id, and forgetting it would show it a second time.
  ///
  /// Returns the notifications to take back with [cancel].
  Future<List<int>> replaceEventReminders(
    Iterable<int> eventIds, {
    required bool deleted,
  }) async {
    final ids = eventIds.toList();
    if (ids.isEmpty) return const [];
    return db.transaction(() async {
      final rows =
          await (db.select(db.reminderPlan)..where(
                (r) =>
                    r.entityType.equals('event') &
                    r.entityId.isIn(ids) &
                    r.state.isIn([
                      ReminderState.planned,
                      ReminderState.snoozed,
                      if (deleted) ReminderState.shown,
                    ]),
              ))
              .get();
      for (final row in rows) {
        await _forget(row.id);
      }
      return [for (final row in rows) row.id];
    });
  }

  Future<void> cancel(Iterable<int> notificationIds) async {
    for (final id in notificationIds) {
      await notifier.cancel(id);
    }
  }

  // ------------------------------------------------------------ answers

  /// The person tapped the notification: the reminder is settled here and,
  /// through the outbox, on the server.
  Future<void> answered(ReminderPayload reminder) async {
    await db.transaction(() => _markDismissed(reminder));
    await notifier.cancel(reminder.id);
  }

  /// "Later": the same notification comes again in an hour. The server is
  /// not told, so the web app keeps listing the reminder as due.
  Future<void> snooze(ReminderPayload reminder) async {
    final until = _clock().add(snoozeDuration);
    final row = reminder.toRow(
      state: ReminderState.snoozed,
      snoozedUntil: until,
    );
    final rights = await notifier.permissions();
    await notifier.schedule(
      ReminderNotification.of(row),
      until,
      exact: rights.exactTiming,
    );
    await db.into(db.reminderPlan).insertOnConflictUpdate(row);
  }

  /// Notes that [reminder] was answered and queues its dismissal. Asking
  /// twice sends once.
  Future<void> _markDismissed(ReminderPayload reminder) async {
    await db
        .into(db.reminderPlan)
        .insertOnConflictUpdate(reminder.toRow(state: ReminderState.dismissed));
    await queue.addMerged(
      OutboxEntity.reminder,
      reminder.id,
      OutboxOp.dismiss,
      // Kept for the list of refused changes; by then the row may be gone.
      {'subject': reminder.body},
    );
  }
}

/// A moment the way the server reads a window edge: UTC to the second.
String _stamp(DateTime moment) =>
    '${moment.toUtc().toIso8601String().substring(0, 19)}Z';
