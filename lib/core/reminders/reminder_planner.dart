import '../../l10n/app_localizations.dart';
import '../db/database.dart';
import 'reminder_origins.dart';
import 'reminder_texts.dart';
import 'server_reminder.dart';

/// How far a reminder got on this device.
abstract final class ReminderState {
  /// Handed to the system, due in the future.
  static const planned = 'planned';

  /// It appeared. It must not appear a second time on its own.
  static const shown = 'shown';

  /// The person chose "Later"; it is planned again for `snoozedUntil`.
  static const snoozed = 'snoozed';

  /// The person answered it. The server is told through the outbox; until
  /// it knows, this row keeps the reminder from being caught up again.
  static const dismissed = 'dismissed';
}

/// The system limits how many notifications an app may have planned (64 on
/// iOS, far more on Android). Later reminders move up as earlier ones fire.
const maxPlannedReminders = 50;

/// How far back a reminder the device missed is still worth showing.
const catchUpWindow = Duration(hours: 24);

/// How far ahead the server lets a device look.
const planningWindow = Duration(days: 14);

const snoozeDuration = Duration(hours: 1);

/// One thing to do so that the device matches the server.
sealed class PlanStep {
  const PlanStep();
}

/// Hand the notification to the system for its time and remember it. With
/// [replaces] it takes the place of one planned before: another time,
/// another wording or another language.
final class Plan extends PlanStep {
  const Plan(this.row, {this.replaces = false});
  final PlannedReminderRow row;
  final bool replaces;
}

/// Show the notification right away: it became due while the device did not
/// know about it.
final class ShowNow extends PlanStep {
  const ShowNow(this.row);
  final PlannedReminderRow row;
}

/// Take the notification back, planned or visible, and forget the reminder.
final class Remove extends PlanStep {
  const Remove(this.id);
  final int id;
}

/// Its time has come, so the system has shown it. Nothing to do but note it.
final class MarkShown extends PlanStep {
  const MarkShown(this.id);
  final int id;
}

/// Drop what the device remembers about a reminder that is settled. A
/// notification that is still visible stays.
final class Forget extends PlanStep {
  const Forget(this.id);
  final int id;
}

/// The row the device keeps for [reminder], worded in the language of [l].
PlannedReminderRow plannedRow(
  ServerReminder reminder,
  AppLocalizations l, {
  String state = ReminderState.planned,
  DateTime? snoozedUntil,
}) {
  final origin = reminderOriginOf(reminder.entityType);
  final wording = describeReminder(l, reminder);
  return PlannedReminderRow(
    id: reminder.id,
    entityType: reminder.entityType,
    entityId: reminder.entityId,
    entityTitle: reminder.title,
    firesAt: reminder.firesAt,
    title: wording.title,
    body: wording.body,
    locale: l.localeName,
    channel: origin.channel.name,
    target: origin.route,
    state: state,
    snoozedUntil: snoozedUntil,
  );
}

/// Compares what the server lists with what the device has planned and says
/// what has to change. It touches neither the system nor the database.
///
/// [upcoming] and [pending] are the answers of the two routes, [plan] the
/// rows the device holds. [closedTaskIds] are the server ids of tasks that
/// count as done or deleted on the device, also when the server does not
/// know yet. With [enabled] `false` nothing stays planned.
List<PlanStep> planReminders({
  required List<ServerReminder> upcoming,
  required List<ServerReminder> pending,
  required List<PlannedReminderRow> plan,
  required Set<int> closedTaskIds,
  required DateTime now,
  required AppLocalizations l,
  bool enabled = true,
}) {
  if (!enabled) {
    return [
      for (final row in plan)
        if (row.state == ReminderState.planned ||
            row.state == ReminderState.snoozed)
          Remove(row.id),
    ];
  }

  bool closed(String entityType, int entityId) =>
      entityType == 'task' && closedTaskIds.contains(entityId);

  // What became due between the server's answer and now counts as due.
  final ahead = <int, ServerReminder>{};
  final due = <int, ServerReminder>{};
  for (final r in pending) {
    due[r.id] = r;
  }
  for (final r in upcoming) {
    if (due.containsKey(r.id)) continue;
    (r.firesAt.isAfter(now) ? ahead : due)[r.id] = r;
  }
  final rows = {for (final row in plan) row.id: row};
  final steps = <PlanStep>[];
  final settled = <int>{};

  // ---- rows that are not waiting for their time any more ----
  var snoozedSlots = 0;
  for (final row in plan) {
    final listed = ahead[row.id] ?? due[row.id];
    final taskClosed = closed(row.entityType, row.entityId);
    final age = now.difference(row.firesAt);

    switch (row.state) {
      case ReminderState.planned:
        if (ahead.containsKey(row.id)) continue;
        settled.add(row.id);
        if (listed == null || taskClosed) {
          // Dismissed, deleted or moved on the server, or its task is done.
          steps.add(Remove(row.id));
        } else if (age > catchUpWindow) {
          steps.add(Forget(row.id));
        } else {
          steps.add(MarkShown(row.id));
        }
      case ReminderState.snoozed:
        settled.add(row.id);
        final until = row.snoozedUntil;
        if (listed == null || taskClosed) {
          steps.add(Remove(row.id));
        } else if (until == null || !until.isAfter(now)) {
          steps.add(MarkShown(row.id));
        } else {
          snoozedSlots++;
          final wanted = plannedRow(
            listed,
            l,
            state: ReminderState.snoozed,
            snoozedUntil: until,
          );
          if (_differs(row, wanted)) steps.add(Plan(wanted, replaces: true));
        }
      default:
        settled.add(row.id);
        if (listed == null || taskClosed) {
          // Settled elsewhere: a notification still in the tray goes too.
          steps.add(
            row.state == ReminderState.shown ? Remove(row.id) : Forget(row.id),
          );
        } else if (age > catchUpWindow) {
          steps.add(Forget(row.id));
        }
    }
  }

  // ---- what lies ahead: the earliest ones get planned ----
  final candidates = [
    for (final r in ahead.values)
      if (!settled.contains(r.id)) r,
  ]..sort(_byTime);
  var slots = maxPlannedReminders - snoozedSlots;
  for (final r in candidates) {
    final existing = rows[r.id];
    if (closed(r.entityType, r.entityId) || slots <= 0) {
      if (existing != null) steps.add(Remove(r.id));
      continue;
    }
    slots--;
    final wanted = plannedRow(r, l);
    if (existing == null) {
      steps.add(Plan(wanted));
    } else if (_differs(existing, wanted)) {
      steps.add(Plan(wanted, replaces: true));
    }
  }

  // ---- what is due and never appeared here: catch up ----
  final missed = [
    for (final r in due.values)
      if (!rows.containsKey(r.id) &&
          !closed(r.entityType, r.entityId) &&
          now.difference(r.firesAt) <= catchUpWindow)
        r,
  ]..sort(_byTime);
  for (final r in missed) {
    steps.add(ShowNow(plannedRow(r, l, state: ReminderState.shown)));
  }

  return steps;
}

int _byTime(ServerReminder a, ServerReminder b) {
  final byTime = a.firesAt.compareTo(b.firesAt);
  return byTime != 0 ? byTime : a.id.compareTo(b.id);
}

bool _differs(PlannedReminderRow a, PlannedReminderRow b) =>
    !a.firesAt.isAtSameMomentAs(b.firesAt) ||
    a.title != b.title ||
    a.body != b.body ||
    a.locale != b.locale ||
    a.channel != b.channel ||
    a.target != b.target ||
    a.entityType != b.entityType ||
    a.entityId != b.entityId;
