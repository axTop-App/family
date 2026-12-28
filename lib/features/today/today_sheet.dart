import '../../core/calendar/calendar_window.dart';
import '../../core/calendar/event_time.dart';
import '../../core/db/database.dart';
import '../../core/today/day_notes.dart';
import '../calendar/calendar_views.dart';
import '../calendar/event_look.dart';
import '../tasks/task_order.dart';
import '../tasks/tasks_repository.dart';

// What "Today" shows, worked out apart from any widget. Appointments, tasks
// and shopping come from the device, so the page follows what a person just
// did there, with or without a connection; only collections and shifts are
// what the server said last.

/// How many items are still to buy, and on how many lists.
typedef OpenShopping = ({int items, int lists});

class TodaySheet {
  const TodaySheet({
    required this.today,
    required this.tomorrow,
    this.events = const [],
    this.tasks = const [],
    this.pickupsToday = const [],
    this.pickupsTomorrow = const [],
    this.shifts = const [],
    this.shopping,
    this.tomorrowEvents = const [],
  });

  final String today;
  final String tomorrow;

  /// The appointments that take place today, in the order of the day.
  final List<PlacedEvent> events;

  /// Open tasks that are overdue or due today, the overdue ones first.
  final List<TaskRow> tasks;

  /// What is collected today, and what tomorrow and so has to go out today.
  final List<WastePickup> pickupsToday;
  final List<WastePickup> pickupsTomorrow;

  /// The signed-in person's shifts of today.
  final List<Shift> shifts;

  /// `null` when nothing is left to buy.
  final OpenShopping? shopping;

  /// Tomorrow's appointments that are not already running today.
  final List<PlacedEvent> tomorrowEvents;

  bool get hasNotes =>
      pickupsToday.isNotEmpty ||
      pickupsTomorrow.isNotEmpty ||
      shifts.isNotEmpty ||
      shopping != null;

  bool get isEmpty =>
      events.isEmpty && tasks.isEmpty && !hasNotes && tomorrowEvents.isEmpty;
}

/// Puts the day together.
///
/// [today] is the day of the device. [onlyMine] narrows appointments and
/// tasks down to what is assigned to [me]; collections, shifts and shopping
/// are not anybody's and stay. What comes from an area the account may not
/// read is left out. [openPerList] is the number of unticked items of each
/// shopping list on the device.
TodaySheet composeToday({
  required String today,
  required Iterable<PlacedEvent> events,
  required Iterable<TaskRow> tasks,
  required Iterable<int> openPerList,
  required DayNotes notes,
  required bool onlyMine,
  required int? me,
  required bool canReadCalendar,
  required bool canReadTasks,
  required bool canReadShopping,
}) {
  final tomorrow = shiftDay(today, 1);

  // An appointment its source called off has no place in a day's plan.
  final standing = canReadCalendar
      ? filterEvents(
          events.where((e) => !isCancelled(e.event)),
          onlyMine: onlyMine,
          me: me,
        )
      : const <PlacedEvent>[];
  final todays = eventsOn(today, standing);

  final due = canReadTasks
      ? [
          for (final task in tasks)
            if (task.parentId == null &&
                !task.pendingDelete &&
                task.status != TaskStatus.done &&
                task.dueDate != null &&
                task.dueDate!.compareTo(today) <= 0 &&
                (!onlyMine || decodeIds(task.assigneeIds).contains(me)))
              task,
        ]
      : <TaskRow>[];
  // Earlier dates sort first, so what is overdue leads.
  due.sort(compareTasksByDue);

  final open = canReadShopping
      ? [
          for (final count in openPerList)
            if (count > 0) count,
        ]
      : const <int>[];

  return TodaySheet(
    today: today,
    tomorrow: tomorrow,
    events: todays,
    tasks: due,
    pickupsToday: [
      for (final p in notes.pickups)
        if (p.day == today) p,
    ],
    pickupsTomorrow: [
      for (final p in notes.pickups)
        if (p.day == tomorrow) p,
    ],
    shifts: [
      for (final s in notes.shifts)
        if (s.day == today) s,
    ],
    shopping: open.isEmpty
        ? null
        : (
            items: open.fold(0, (sum, count) => sum + count),
            lists: open.length,
          ),
    tomorrowEvents: [
      for (final e in eventsOn(tomorrow, standing))
        if (!e.span.touches(today)) e,
    ],
  );
}
