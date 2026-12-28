import '../../core/reminders/reminder_choice.dart';
import '../../core/time/household_time.dart';

export '../../core/reminders/reminder_choice.dart';

// When to remind of a task. The server keeps one moment per person and
// task. What a person can choose and the sums between due moment, lead time
// and that moment are shared with the appointments (`reminder_choice.dart`);
// this file knows when a task is due and what a save has to send.

/// The moment a task is due, in UTC; `null` without a readable date.
///
/// [dueDate] (`YYYY-MM-DD`) and [dueTime] (`HH:MM`) are wall-clock time in
/// the household's time zone [zone], not in the device's. A task without a
/// time counts as due at 23:59:59, as in the web app. Where [zone] is not
/// known, the device's own zone stands in, which is right for every device
/// that is at home.
///
/// A time the clocks skip is moved on by the gap; of a time they show twice
/// the one counts that the same two steps of the web app arrive at.
DateTime? dueInstant({
  required String? dueDate,
  String? dueTime,
  String? zone,
}) {
  final day = wholeNumbers(dueDate, '-', 3);
  if (day == null) return null;
  final time = wholeNumbers(dueTime, ':', 2);
  final clock = time == null
      ? const [23, 59, 59]
      : [time[0], time[1], time.length > 2 ? time[2] : 0];
  return wallTimeInstant(
    day[0],
    day[1],
    day[2],
    hour: clock[0],
    minute: clock[1],
    second: clock[2],
    zone: zone,
  );
}

/// What the device knows about the signed-in person's own reminder of a
/// task.
class TaskReminderState {
  const TaskReminderState({
    this.known = false,
    this.remindAt,
    this.waiting = false,
  });

  /// Whether the device knows the reminder at all. A task that was never
  /// opened with a connection may have one the device has not heard of.
  final bool known;

  /// The moment to remind at, in UTC; `null` for none, and while not
  /// [known].
  final DateTime? remindAt;

  /// A change the person made here has not reached the server yet. Until it
  /// has, this device does not remind.
  final bool waiting;

  @override
  bool operator ==(Object other) =>
      other is TaskReminderState &&
      other.known == known &&
      other.waiting == waiting &&
      (other.remindAt == null
          ? remindAt == null
          : remindAt != null && other.remindAt!.isAtSameMomentAs(remindAt!));

  @override
  int get hashCode => Object.hash(known, waiting, remindAt?.toUtc());

  @override
  String toString() =>
      'TaskReminderState(known: $known, remindAt: $remindAt, '
      'waiting: $waiting)';
}

/// How the form of a task shows the line "Reminder".
enum ReminderRowMode { hidden, readOnly, editable }

/// Whether the form shows the reminder and lets the person change it.
///
/// The server files reminders under the calendar: [calendarAccess] is the
/// account's right there (`write`, `read` or `none`), and without it there
/// is nothing to show. Changing a reminder takes the right to write there
/// and a task the person may edit ([taskEditable]). Setting one takes a due
/// date; a reminder that is there shows either way. Where nothing can be
/// changed, an empty line would only be a door that never opens.
ReminderRowMode reminderRowMode({
  required String calendarAccess,
  required bool taskEditable,
  required bool hasDueDate,
  required bool hasReminder,
}) {
  if (calendarAccess == 'none') return ReminderRowMode.hidden;
  if (calendarAccess == 'write' && taskEditable) {
    return hasDueDate || hasReminder
        ? ReminderRowMode.editable
        : ReminderRowMode.hidden;
  }
  return hasReminder ? ReminderRowMode.readOnly : ReminderRowMode.hidden;
}

/// What the form says below the reminder.
enum ReminderHint {
  /// The change has not reached the server; until then this device does not
  /// remind.
  waiting,

  /// Reminders are turned off or blocked on this device.
  deviceSilent,
}

/// The one thing worth saying below a reminder, the most pressing first.
/// Without a reminder there is nothing to say.
ReminderHint? reminderHint({
  required bool hasReminder,
  required bool waiting,
  required bool deviceSilent,
}) {
  if (!hasReminder) return null;
  if (waiting) return ReminderHint.waiting;
  if (deviceSilent) return ReminderHint.deviceSilent;
  return null;
}

/// What saving a task has to tell the server about its reminder.
sealed class ReminderChange {
  const ReminderChange();
}

/// Nothing: the reminder is as it was, or not this account's to change.
class KeepReminder extends ReminderChange {
  const KeepReminder();
}

class SetReminder extends ReminderChange {
  SetReminder(DateTime at) : at = at.toUtc();

  final DateTime at;
}

class ClearReminder extends ReminderChange {
  const ClearReminder();
}

/// Decides what a save sends about the reminder.
///
/// [known] says whether the device knows the reminder the server keeps, and
/// [stored] is that reminder (`null` for none). [choice] is what the form
/// shows, `null` while the reminder is not known and nobody chose; [touched]
/// says whether the person chose it rather than the form taking it from
/// [stored]. [dueBefore] and [dueAfter] are the due moments the form opened
/// and closes with.
///
/// Only a change is sent: a lead time follows a due moment that moved, a
/// moment of its own stays, and a task that loses its due date loses its
/// reminder. Without [mayWrite] nothing is sent at all.
ReminderChange reminderChangeOnSave({
  required bool known,
  required DateTime? stored,
  required ReminderChoice? choice,
  required bool touched,
  required DateTime? dueBefore,
  required DateTime? dueAfter,
  required bool mayWrite,
}) {
  if (!mayWrite) return const KeepReminder();

  if (dueAfter == null) {
    // A reminder that was already there without a due date is somebody
    // else's doing and stays, unless the person asked for something here.
    if (dueBefore == null && !touched) return const KeepReminder();
    if (known && stored == null) return const KeepReminder();
    return const ClearReminder();
  }

  if (choice == null) return const KeepReminder();
  if (!touched) {
    final moved = dueBefore == null || !dueBefore.isAtSameMomentAs(dueAfter);
    if (choice is! LeadReminder || !moved) return const KeepReminder();
  }

  final target = momentOf(choice, dueAfter);
  if (known) {
    final same = target == null
        ? stored == null
        : stored != null && stored.isAtSameMomentAs(target);
    if (same) return const KeepReminder();
  }
  return target == null ? const ClearReminder() : SetReminder(target);
}
