// What the section "Familie" of "Today" says, worked out apart from any
// widget: for each member what is still ahead today, as the tile "Familie"
// of the web app's overview does (`renderFamilyWidget`, `familyAgenda`).
// Everything comes from the device.

import '../../core/availability/availability.dart';
import '../../core/calendar/event_time.dart';
import '../../core/db/database.dart';
import '../../core/today/day_notes.dart';
import '../calendar/event_look.dart';
import '../tasks/tasks_repository.dart';

/// How many members the section shows; the rest are "+N weitere".
const familyShownMembers = 6;

/// An appointment as the section sees it: the day it counts for and the
/// members it is for.
class FamilyEvent {
  const FamilyEvent({
    required this.placed,
    required this.day,
    required this.time,
    required this.people,
    required this.over,
  });

  final PlacedEvent placed;

  /// Today for one that runs today, else its first day.
  final String day;

  /// What it says about its time on [day].
  final TimeOnDay time;

  /// The ids of the members shown that it is for.
  final Set<int> people;

  /// Over by now: not of whole days, and its end has passed.
  final bool over;

  bool get shared => people.length >= 2;
  bool get wholeDay => time is WholeDay;
}

/// What a member has ahead today.
class FamilyMemberDay {
  const FamilyMemberDay({
    required this.member,
    this.nextToday,
    this.nextLater,
    this.shift,
    this.openTasks = 0,
    this.sharedToday = false,
    this.hadToday = false,
    this.availability,
  });

  final MemberRow member;

  /// The status they set for themselves, while it holds. It stands first
  /// in their line, in place of appointment and shift.
  final Availability? availability;

  /// The next appointment of their own today, and later.
  final FamilyEvent? nextToday;
  final FamilyEvent? nextLater;

  /// The shift of today; the device knows only the signed-in person's.
  final Shift? shift;

  /// Open tasks assigned to them that are due today or overdue.
  final int openTasks;

  /// An appointment with others is still ahead today.
  final bool sharedToday;

  /// They had appointments today, over or not.
  final bool hadToday;
}

/// The section as a whole.
class FamilyDay {
  const FamilyDay({
    this.shared,
    this.rows = const [],
    this.more = 0,
    this.openToday = 0,
    this.doneToday = 0,
  });

  /// The next appointment of two or more of the members shown.
  final FamilyEvent? shared;
  final List<FamilyMemberDay> rows;

  /// Members beyond [familyShownMembers].
  final int more;

  /// The open tasks of the rows added up, and the tasks due today that are
  /// done.
  final int openToday;
  final int doneToday;
}

/// Puts the section together from what the device holds.
///
/// [events] are the appointments on the device, [members] in their order,
/// [myShifts] the signed-in person's ([me]) shifts. Tasks count as the
/// server counts them for the tile: tasks of their own, not marked for
/// deletion, begun by [today].
FamilyDay familyDay({
  required List<MemberRow> members,
  required Iterable<PlacedEvent> events,
  required Iterable<TaskRow> tasks,
  required String today,
  required DateTime now,
  int? me,
  Iterable<Shift> myShifts = const [],
  Map<int, Availability> availability = const {},
  bool withEvents = true,
  bool withTasks = true,
}) {
  final shown = members.take(familyShownMembers).toList();
  final ids = {for (final m in shown) m.id};

  final items = <FamilyEvent>[];
  if (withEvents) {
    for (final placed in events) {
      if (isCancelled(placed.event)) continue;
      final span = placed.span;
      final String day;
      if (span.touches(today)) {
        day = today;
      } else if (span.firstDay.compareTo(today) > 0) {
        day = span.firstDay;
      } else {
        continue;
      }
      final people = {
        for (final person in assigneesOf(placed.event))
          if (ids.contains(person.id)) person.id,
      };
      if (people.isEmpty) continue;
      final time = timeOnDay(span, day);
      items.add(
        FamilyEvent(
          placed: placed,
          day: day,
          time: time,
          people: people,
          over: time is! WholeDay && isOver(span, now),
        ),
      );
    }
  }
  int minutes(FamilyEvent e) => switch (e.time) {
    AtTime(:final start) ||
    FromTo(:final start) ||
    FromTime(:final start) => start.hour * 60 + start.minute,
    // Began on an earlier day: from the start of this one.
    UntilTime() => 0,
    WholeDay() => 0,
  };
  // By day, then those with a time before whole days, then by start.
  items.sort((a, b) {
    final byDay = a.day.compareTo(b.day);
    if (byDay != 0) return byDay;
    if (a.wholeDay != b.wholeDay) return a.wholeDay ? 1 : -1;
    return minutes(a).compareTo(minutes(b));
  });
  final ahead = [
    for (final e in items)
      if (!e.over) e,
  ];

  final open = <int, int>{};
  var done = 0;
  if (withTasks) {
    for (final task in tasks) {
      if (task.parentId != null || task.pendingDelete) continue;
      final due = task.dueDate;
      if (due == null) continue;
      final start = task.startDate;
      if (start != null && start.compareTo(today) > 0) continue;
      if (task.status == TaskStatus.done) {
        if (due == today) done++;
      } else if (due.compareTo(today) <= 0) {
        for (final id in decodeIds(task.assigneeIds)) {
          open[id] = (open[id] ?? 0) + 1;
        }
      }
    }
  }

  final rows = [
    for (final member in shown)
      FamilyMemberDay(
        member: member,
        nextToday: ahead
            .where(
              (e) =>
                  !e.shared && e.day == today && e.people.contains(member.id),
            )
            .firstOrNull,
        nextLater: ahead
            .where(
              (e) =>
                  !e.shared &&
                  e.day.compareTo(today) > 0 &&
                  e.people.contains(member.id),
            )
            .firstOrNull,
        shift: member.id == me
            ? myShifts.where((s) => s.day == today).firstOrNull
            : null,
        openTasks: open[member.id] ?? 0,
        sharedToday: ahead.any(
          (e) => e.shared && e.day == today && e.people.contains(member.id),
        ),
        hadToday: items.any(
          (e) => e.day == today && e.people.contains(member.id),
        ),
        availability: availability[member.id],
      ),
  ];
  return FamilyDay(
    shared: ahead.where((e) => e.shared).firstOrNull,
    rows: rows,
    more: members.length - shown.length,
    openToday: rows.fold(0, (sum, row) => sum + row.openTasks),
    doneToday: done,
  );
}
