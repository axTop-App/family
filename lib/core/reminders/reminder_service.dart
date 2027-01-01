import 'dart:convert';

import 'package:drift/drift.dart';

import '../../l10n/app_localizations.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../db/database.dart';
import '../sync/outbox.dart';
import '../look/clock.dart' show HouseholdFormats, timeFormatKey;
import '../sync/sync_engine.dart' show householdTimezoneKey;
import '../sync/sync_lock.dart';
import 'daily_summary.dart';
import 'reminder_notifier.dart';
import 'reminder_planner.dart';
import 'reminder_texts.dart';
import 'reward_notices.dart';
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
    this.me,
    this.name = '',
    this.decides = false,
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

  /// The id of the signed-in person, whose daily summary is planned.
  final int? me;

  /// Their name, by which the server says who decided.
  final String name;

  /// Whether requests for rewards wait for them.
  final bool decides;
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
      await _forgetMeta(_accessKey);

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
      await _planSummaries(api, l, exact: rights.exactTiming);
      await _tellRewards(l);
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
    await _forgetMeta(dailySummaryPlannedKey);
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
    await _handOver(const {}, exact: false);
    // Once they are on again, what came meanwhile is no news.
    await _forgetMeta(rewardNoticesKey);
  }

  // ------------------------------------------------- the daily summary

  /// Reads the choice of the account where the server has one, and plans
  /// the messages of the days ahead. Without an answer the choice last read
  /// counts.
  Future<void> _planSummaries(
    ApiClient api,
    AppLocalizations l, {
    required bool exact,
  }) async {
    final me = this.me;
    DailySummary? summary;
    try {
      summary = DailySummary.of(await api.get('/push/daily-summary'));
      if (summary != null) {
        await db.writeMeta(dailySummaryKey, summary.encode());
      }
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) rethrow;
      // An older server has none.
      if (e.kind == ApiErrorKind.notFound) {
        await _forgetMeta(dailySummaryKey);
      } else {
        summary = DailySummary.decode(await db.readMeta(dailySummaryKey));
      }
    }
    final messages = summary == null || me == null || !summary.enabled
        ? const <DaySummary>[]
        : daySummaries(
            summary: summary,
            events: await db.select(db.calendarEvents).get(),
            tasks: await db.select(db.tasks).get(),
            me: me,
            now: _clock(),
            l: l,
            formats: HouseholdFormats(
              time: await db.readMeta(timeFormatKey) ?? '24h',
            ),
            zone: await db.readMeta(householdTimezoneKey),
          );
    await _handOver({
      for (final message in messages)
        message.id: (at: message.at, notification: message.notification(l)),
    }, exact: exact);
  }

  /// Puts [wanted] in the place of the summaries the system holds. One that
  /// has appeared stays where it is.
  Future<void> _handOver(
    Map<int, ({DateTime at, ReminderNotification notification})> wanted, {
    required bool exact,
  }) async {
    final held = switch (await db.readMeta(dailySummaryPlannedKey)) {
      final String kept => jsonDecode(kept) as Map<String, dynamic>,
      null => const <String, dynamic>{},
    };
    final now = _clock();
    for (final MapEntry(:key, :value) in held.entries) {
      final id = int.parse(key);
      final at = DateTime.fromMillisecondsSinceEpoch(
        (value as List<dynamic>).first as int,
      );
      if (!wanted.containsKey(id) && at.isAfter(now)) await notifier.cancel(id);
    }
    final planned = <String, List<Object>>{};
    for (final MapEntry(key: id, value: message) in wanted.entries) {
      final mark = <Object>[
        message.at.millisecondsSinceEpoch,
        message.notification.title,
        message.notification.body,
        exact,
      ];
      if (jsonEncode(held['$id']) != jsonEncode(mark)) {
        await notifier.schedule(message.notification, message.at, exact: exact);
      }
      planned['$id'] = mark;
    }
    if (planned.isEmpty) {
      if (held.isNotEmpty) await _forgetMeta(dailySummaryPlannedKey);
    } else {
      await db.writeMeta(dailySummaryPlannedKey, jsonEncode(planned));
    }
  }

  /// Says which requests were decided and that others wait, as far as the
  /// last sync brought something new.
  Future<void> _tellRewards(AppLocalizations l) async {
    final held = await readOwnRequests(db);
    if (held == null) return _forgetMeta(rewardNoticesKey);
    final news = rewardNews(
      seen: RewardsSeen.decode(await db.readMeta(rewardNoticesKey)),
      waiting: decides ? held.waiting : 0,
      own: held.own,
      myName: name,
    );
    await db.writeMeta(rewardNoticesKey, news.seen.encode());
    final now = _clock();
    for (final request in news.decided) {
      await notifier.show(rewardDecisionNotice(l, request, now));
    }
    if (news.waiting case final count?) {
      await notifier.show(rewardRequestNotice(l, count, now));
    } else if (news.seen.waiting == 0) {
      await notifier.cancel(rewardRequestNoticeId);
    }
  }

  Future<void> _forgetMeta(String key) =>
      (db.delete(db.meta)..where((m) => m.key.equals(key))).go();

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
    // The server knows no reminder behind what the device says itself.
    if (madeOnDevice(reminder.entityType)) {
      return notifier.cancel(reminder.id);
    }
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
