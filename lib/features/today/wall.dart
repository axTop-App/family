import '../../core/tasks/routine.dart';
import '../../core/account/own_defaults.dart' show TaskVisibility;
import '../../core/calendar/calendar_window.dart' show shiftDay;
import '../../core/calendar/event_people.dart';
import '../../core/calendar/event_time.dart';
import '../../core/db/database.dart';
import '../../core/today/day_notes.dart';
import '../tasks/task_order.dart';
import '../tasks/tasks_repository.dart';
import 'today_sheet.dart';

// What the wall of "Today" shows, worked out apart from any widget, as
// `renderWallSurface` of the web app puts it together: the program of the
// day under a lid, and who has what today. Only what the whole household
// sees counts, as there with `audience=household`.

/// How many rows "Heute wichtig" shows (`WALL_ROW_CAP`).
const wallRowCap = 4;

/// How many people "Wer heute dran ist" shows.
const wallWhoCap = 6;

/// How many open and done titles a person's lines name.
const wallWhoOpenLines = 3;
const wallWhoDoneLines = 2;

/// One row of "Heute wichtig".
sealed class WallRow {
  const WallRow();
}

final class WallEvent extends WallRow {
  const WallEvent(this.placed, {required this.time, required this.running});

  final PlacedEvent placed;
  final TimeOnDay time;

  /// Begun and not yet over.
  final bool running;
}

final class WallTask extends WallRow {
  const WallTask(this.task, {required this.overdue});

  final TaskRow task;
  final bool overdue;
}

final class WallPickup extends WallRow {
  const WallPickup(this.pickup);

  final WastePickup pickup;
}

/// What runs out of the pantry today, one row for all of it (web app:
/// source `pantry` of the today sheet). It is something to do.
final class WallPantry extends WallRow {
  const WallPantry(this.names, {this.more = 0});

  final List<String> names;

  /// How many more run out than [names] says.
  final int more;
}

/// The household help is in the house.
final class WallHelp extends WallRow {
  const WallHelp({this.name, this.since});

  final String? name;

  /// When they came, on the household's clock.
  final DateTime? since;
}

/// What one person has today.
class WallPerson {
  const WallPerson({
    required this.member,
    required this.entries,
    required this.open,
    required this.done,
    required this.doneCount,
  });

  final MemberRow member;

  /// Their appointments still ahead today and their open tasks.
  final int entries;

  /// Titles of their open tasks, the first few.
  final List<String> open;

  /// Titles of what they did today, the first few.
  final List<String> done;

  /// All they did today.
  final int doneCount;
}

class WallModel {
  const WallModel({
    this.rows = const [],
    this.more = 0,
    this.shopping,
    this.allDone = false,
    this.coda = false,
    this.tomorrowTask,
    this.people = const [],
    this.morePeople = 0,
    this.showPeople = false,
  });

  /// What "Heute wichtig" shows, at most [wallRowCap].
  final List<WallRow> rows;

  /// What the lid left out.
  final int more;
  final OpenShopping? shopping;

  /// Nothing open, and something was done today.
  final bool allDone;

  /// "Danach steht heute nichts mehr an": the program is complete and
  /// nothing on it is still to do.
  final bool coda;

  /// A task due tomorrow, for the end of [coda].
  final String? tomorrowTask;
  final List<WallPerson> people;
  final int morePeople;

  /// Not in a household of one, and only with tasks to read.
  final bool showPeople;
}

bool _forHousehold(TaskRow task) =>
    TaskVisibility.of(task.visibility) == TaskVisibility.all;

/// Puts the wall together from what the device holds; [today] is the day
/// of the device, [now] its clock.
WallModel composeWall({
  required String today,
  required DateTime now,
  required Iterable<PlacedEvent> events,
  required Iterable<TaskRow> tasks,
  required Iterable<int> openPerList,
  required DayNotes notes,
  required List<MemberRow> members,
  required bool canReadCalendar,
  required bool canReadTasks,
  required bool canReadShopping,
  List<String> expiring = const [],
  int expiringMore = 0,
  List<({String? name, DateTime? since})> helpers = const [],
  int cap = wallRowCap,
}) {
  final household = [
    for (final task in tasks)
      if (_forHousehold(task)) task,
  ];
  final sheet = composeToday(
    today: today,
    events: events,
    tasks: household,
    openPerList: openPerList,
    notes: notes,
    onlyMine: false,
    me: null,
    canReadCalendar: canReadCalendar,
    canReadTasks: canReadTasks,
    canReadShopping: canReadShopping,
  );

  // Appointments still ahead or running, whole days first, then by start.
  final ahead = [
    for (final placed in sheet.events)
      if (!isOver(placed.span, now)) placed,
  ];
  int minutes(TimeOnDay time) => switch (time) {
    AtTime(:final start) ||
    FromTo(:final start) ||
    FromTime(:final start) => start.hour * 60 + start.minute,
    UntilTime() || WholeDay() => -1,
  };
  final timed = [
    for (final placed in ahead)
      (placed: placed, time: timeOnDay(placed.span, today)),
  ];
  timed.sort((a, b) {
    final aWhole = a.time is WholeDay;
    final bWhole = b.time is WholeDay;
    if (aWhole != bWhole) return aWhole ? -1 : 1;
    return minutes(a.time).compareTo(minutes(b.time));
  });
  final all = <WallRow>[
    for (final e in timed)
      WallEvent(
        e.placed,
        time: e.time,
        running:
            e.time is! WholeDay &&
            !e.placed.span.allDay &&
            !(e.placed.span.start?.isAfter(now) ?? true),
      ),
    for (final task in sheet.tasks)
      WallTask(task, overdue: isOverdueTask(task, today: today)),
    for (final pickup in sheet.pickupsToday) WallPickup(pickup),
    if (expiring.isNotEmpty) WallPantry(expiring, more: expiringMore),
    for (final help in helpers) WallHelp(name: help.name, since: help.since),
  ];
  final rows = all.take(cap).toList();
  final more = all.length - rows.length;

  final top = [
    for (final task in household)
      if (task.parentId == null && !task.pendingDelete) task,
  ];
  final doneToday = canReadTasks
      ? [
          for (final task in top)
            if (task.status == TaskStatus.done && task.dueDate == today) task,
        ]
      : const <TaskRow>[];
  final stillToDo = rows.any(
    (r) => r is WallTask || r is WallPickup || r is WallPantry,
  );
  final tomorrow = shiftDay(today, 1);
  final dueTomorrow = canReadTasks
      ? ([
          for (final task in top)
            if (task.status != TaskStatus.done && task.dueDate == tomorrow)
              task,
        ]..sort(compareTasksByDue))
      : const <TaskRow>[];

  // Who has what today: their open tasks up to today, what they did today,
  // and their appointments still ahead.
  final people = <WallPerson>[];
  if (canReadTasks && members.length >= 2) {
    for (final member in members) {
      bool theirs(TaskRow task) =>
          decodeIds(task.assigneeIds).contains(member.id);
      final open = [
        for (final task in sheet.tasks)
          if (theirs(task)) task,
      ];
      final done = [
        for (final task in doneToday)
          if (theirs(task)) task,
      ];
      final appointments = [
        for (final placed in ahead)
          if (assigneesOf(placed.event).any((p) => p.id == member.id)) placed,
      ];
      if (open.isEmpty && done.isEmpty && appointments.isEmpty) continue;
      people.add(
        WallPerson(
          member: member,
          entries: open.length + appointments.length,
          open: [for (final t in open.take(wallWhoOpenLines)) t.title],
          done: [for (final t in done.take(wallWhoDoneLines)) t.title],
          doneCount: done.length,
        ),
      );
    }
  }
  // The most open first; ties keep the household's order (a stable sort).
  final order = {for (final (i, m) in members.indexed) m.id: i};
  people.sort((a, b) {
    final byOpen = b.entries.compareTo(a.entries);
    if (byOpen != 0) return byOpen;
    return order[a.member.id]!.compareTo(order[b.member.id]!);
  });

  return WallModel(
    rows: rows,
    more: more,
    shopping: sheet.shopping,
    allDone: all.isEmpty && doneToday.isNotEmpty,
    coda: rows.isNotEmpty && more == 0 && !stillToDo,
    tomorrowTask: dueTomorrow.firstOrNull?.title,
    people: people.take(wallWhoCap).toList(),
    morePeople: people.length > wallWhoCap ? people.length - wallWhoCap : 0,
    showPeople: canReadTasks && members.length >= 2,
  );
}
