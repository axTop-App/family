import '../../core/calendar/calendar_window.dart';
import '../../core/calendar/event_time.dart';
import '../../core/calendar/holidays.dart';
import '../../core/db/database.dart';
import 'event_look.dart';

// What the two views of the calendar show, worked out apart from any
// widget: the grid of a month with its marks, and the list from today on.

/// Whether [event] is assigned to the person with the id [me]. An
/// appointment nobody is assigned to is nobody's, as in the web app; that
/// includes birthdays.
bool isMine(CalendarEventRow event, int? me) =>
    me != null && assigneesOf(event).any((person) => person.id == me);

/// The appointments a person sees with the filter "Mine" on or off.
List<PlacedEvent> filterEvents(
  Iterable<PlacedEvent> events, {
  required bool onlyMine,
  required int? me,
}) => [
  for (final e in events)
    if (!onlyMine || isMine(e.event, me)) e,
];

/// One field of the grid of a month.
class MonthCell {
  const MonthCell({
    required this.day,
    required this.inMonth,
    this.marks = const [],
    this.more = 0,
    this.shown = const [],
  });

  /// `YYYY-MM-DD`.
  final String day;

  /// Whether the day belongs to the month shown; the weeks at its edges
  /// are filled up with days of its neighbours.
  final bool inMonth;

  /// One colour (`#RRGGBB`, `null` for the app's own) per appointment of
  /// the day, in the order of the day, as far as the field holds marks.
  final List<String?> marks;

  /// How many appointments of the day have no mark.
  final int more;

  /// The appointments the marks stand for, for a field that names them.
  final List<PlacedEvent> shown;

  int get count => marks.length + more;
}

class MonthGrid {
  const MonthGrid({
    required this.year,
    required this.month,
    required this.weekdays,
    required this.weeks,
  });

  final int year;
  final int month;

  /// The weekdays of the columns as [DateTime.weekday] counts them.
  final List<int> weekdays;

  /// Always six weeks of seven days, so that every month is as tall as the
  /// next one.
  final List<List<MonthCell>> weeks;
}

/// The grid of [month] in [year]. [firstWeekday] is the day a week starts
/// with where the person lives, as [DateTime.weekday] counts: 1 for Monday,
/// 7 for Sunday. Only days of the month itself carry marks.
MonthGrid buildMonthGrid({
  required int year,
  required int month,
  required int firstWeekday,
  required Iterable<PlacedEvent> events,
  int maxMarks = 3,
}) {
  final first = DateTime(year, month, 1);
  final lead = (first.weekday - firstWeekday + 7) % 7;
  final inMonth = monthWindow(year, month);
  final touching = [
    for (final e in events)
      if (e.span.firstDay.compareTo(inMonth.to) <= 0 &&
          e.span.lastDay.compareTo(inMonth.from) >= 0)
        e,
  ];

  MonthCell cell(int index) {
    final day = dayOfClock(DateTime(year, month, 1 - lead + index));
    if (!inMonth.contains(day)) return MonthCell(day: day, inMonth: false);
    final onDay = eventsOn(day, touching);
    return MonthCell(
      day: day,
      inMonth: true,
      marks: [for (final e in onDay.take(maxMarks)) eventColor(e.event)],
      shown: onDay.take(maxMarks).toList(),
      more: onDay.length > maxMarks ? onDay.length - maxMarks : 0,
    );
  }

  return MonthGrid(
    year: year,
    month: month,
    weekdays: [for (var i = 0; i < 7; i++) (firstWeekday - 1 + i) % 7 + 1],
    weeks: [
      for (var week = 0; week < 6; week++)
        [for (var i = 0; i < 7; i++) cell(week * 7 + i)],
    ],
  );
}

/// One day of the list with what begins on it and the holidays that fall
/// on it.
class AgendaDay {
  const AgendaDay(this.day, this.events, [this.holidays = const []]);

  final String day;
  final List<PlacedEvent> events;
  final List<Holiday> holidays;
}

/// The list from [today] to [until], both included: the days with their
/// appointments, a day without any left out. An appointment of several days
/// stands once, on its first day, or under [today] when it has begun. A
/// public holiday is a day of its own, school holidays on their first day
/// or [today] when they have begun; every day shows the [holidays] that
/// fall on it.
List<AgendaDay> buildAgenda({
  required String today,
  required String until,
  required Iterable<PlacedEvent> events,
  Iterable<Holiday> holidays = const [],
  Iterable<String> extraDays = const [],
}) {
  final byDay = <String, List<PlacedEvent>>{};
  // Days with a shift or a collection of the layers stand as well.
  for (final day in extraDays) {
    if (day.compareTo(today) >= 0 && day.compareTo(until) <= 0) {
      byDay.putIfAbsent(day, () => []);
    }
  }
  for (final e in events) {
    if (e.span.lastDay.compareTo(today) < 0) continue;
    final day = e.span.firstDay.compareTo(today) < 0 ? today : e.span.firstDay;
    if (day.compareTo(until) > 0) continue;
    byDay.putIfAbsent(day, () => []).add(e);
  }
  for (final holiday in holidays) {
    var day = dayOfClock(holiday.first);
    final last = dayOfClock(holiday.last);
    if (last.compareTo(today) < 0) continue;
    if (day.compareTo(today) < 0) day = today;
    for (; day.compareTo(last) <= 0 && day.compareTo(until) <= 0;) {
      byDay.putIfAbsent(day, () => []);
      if (holiday.school) break;
      day = shiftDay(day, 1);
    }
  }
  final all = holidays.toList();
  final days = byDay.keys.toList()..sort();
  return [
    for (final day in days)
      AgendaDay(
        day,
        eventsOn(day, byDay[day]!),
        holidaysOn(all, DateTime.parse(day)),
      ),
  ];
}
