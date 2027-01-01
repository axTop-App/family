// Where appointments stand in the time grid of the week and the day, as
// the web app's calendar places them: by start and end within the day, an
// hour without an end, never under half an hour, and side by side while
// they run at the same time.

import 'event_time.dart';

/// Minutes of a day, from 0 to 1440.
typedef GridSlot = ({int start, int end});

/// The column of an appointment among those it runs with, and how many
/// columns they need.
typedef GridLane = ({int lane, int lanes});

const _dayMinutes = 24 * 60;

int _minutes(DateTime clock) => clock.hour * 60 + clock.minute;

/// Whether the appointment belongs to the row of whole days: it is one, or
/// it lasts 24 hours or more.
bool wholeDayLike(EventSpan span) {
  if (span.allDay) return true;
  final end = span.end;
  return end != null && end.difference(span.start!).inMinutes >= _dayMinutes;
}

/// Where a timed appointment stands on [day]: from its start, or from
/// midnight where it began before; to its end, to midnight where it goes
/// on, or an hour on where it has none; at least half an hour.
GridSlot gridSlot(EventSpan span, String day) {
  final start = day.compareTo(span.firstDay) > 0
      ? 0
      : _minutes(span.startClock!);
  final endClock = span.endClock;
  final int end;
  if (endClock == null) {
    end = start + 60;
  } else if (day.compareTo(span.lastDay) < 0 || dayOfClock(endClock) != day) {
    end = _dayMinutes;
  } else {
    end = _minutes(endClock);
  }
  final shown = end < start + 30 ? start + 30 : end;
  return (start: start, end: shown > _dayMinutes ? _dayMinutes : shown);
}

int? _clockMinutes(String? time) {
  if (time == null) return null;
  final parts = time.split(':');
  if (parts.length < 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return null;
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
  return hour * 60 + minute;
}

/// Where a shift from [start] to [end] (`HH:MM`) stands in the hours, as
/// the web app's `scheduleBlockTimeRange`: to midnight where it does not
/// end after it began, and at least half an hour. `null` for a shift
/// without both times and for one that begins and ends at the same time:
/// those are shifts of the whole day.
GridSlot? shiftBand(String? start, String? end) {
  final from = _clockMinutes(start);
  final to = _clockMinutes(end);
  if (from == null || to == null || from == to) return null;
  final until = to > from ? to : _dayMinutes;
  final shown = until < from + 30 ? from + 30 : until;
  return (start: from, end: shown > _dayMinutes ? _dayMinutes : shown);
}

/// Where the rest of a shift from [start] to [end] (`HH:MM`) stands on the
/// day after it began, as the web app's `scheduleBlockTimeRange` with a
/// day: from midnight to its end, at least half an hour. `null` for a
/// shift that does not end before it began, and for one that ends at
/// midnight sharp: nothing of it is left for the day after.
GridSlot? shiftTailBand(String? start, String? end) {
  final from = _clockMinutes(start);
  final to = _clockMinutes(end);
  if (from == null || to == null || to <= 0 || to >= from) return null;
  return (start: 0, end: to < 30 ? 30 : to);
}

/// The columns of [slots]: those that overlap form a group as wide as the
/// most that run at once; each takes the first column free at its start.
List<GridLane> gridLanes(List<GridSlot> slots) {
  final order = List.generate(slots.length, (i) => i)
    ..sort((a, b) {
      final byStart = slots[a].start.compareTo(slots[b].start);
      if (byStart != 0) return byStart;
      final byEnd = slots[b].end.compareTo(slots[a].end);
      return byEnd != 0 ? byEnd : a.compareTo(b);
    });
  final lanes = List<int>.filled(slots.length, 0);
  final wide = List<int>.filled(slots.length, 1);
  var group = <int>[];
  var groupEnd = -1;
  var laneEnds = <int>[];

  void close() {
    final count = laneEnds.length;
    for (final i in group) {
      wide[i] = count;
    }
    group = [];
    laneEnds = [];
  }

  for (final i in order) {
    final slot = slots[i];
    if (group.isNotEmpty && slot.start >= groupEnd) close();
    var lane = laneEnds.indexWhere((end) => end <= slot.start);
    if (lane < 0) {
      lane = laneEnds.length;
      laneEnds.add(slot.end);
    } else {
      laneEnds[lane] = slot.end;
    }
    lanes[i] = lane;
    group.add(i);
    groupEnd = group.length == 1 || slot.end > groupEnd ? slot.end : groupEnd;
  }
  if (group.isNotEmpty) close();
  return [
    for (var i = 0; i < slots.length; i++) (lane: lanes[i], lanes: wide[i]),
  ];
}

/// The hour the grid opens at: the one before [nowHour] where today is
/// shown, 7 otherwise, or earlier where an appointment starts earlier
/// ([starts] in minutes of the day).
int gridStartHour(Iterable<int> starts, {int? nowHour}) {
  var hour = nowHour == null ? 7 : nowHour - 1;
  for (final start in starts) {
    if (start ~/ 60 < hour) hour = start ~/ 60;
  }
  return hour.clamp(0, 23);
}

/// The day [days] after [day] (before it where negative).
String shiftDay(String day, int days) => dayOfClock(
  DateTime.utc(
    int.parse(day.substring(0, 4)),
    int.parse(day.substring(5, 7)),
    int.parse(day.substring(8, 10)),
  ).add(Duration(days: days)),
);

/// [count] days from [first] on, as `YYYY-MM-DD`.
List<String> gridDays(String first, int count) {
  final start = DateTime.utc(
    int.parse(first.substring(0, 4)),
    int.parse(first.substring(5, 7)),
    int.parse(first.substring(8, 10)),
  );
  return [
    for (var i = 0; i < count; i++) dayOfClock(start.add(Duration(days: i))),
  ];
}

/// The week of the year of the whole week [day] lies in, where weeks start
/// on [firstWeekday]. One that starts on a Sunday reaches into two weeks
/// of ISO 8601; its Thursday decides, and with it most of its days, as in
/// the web app.
int weekNumberOf(String day, int firstWeekday) => isoWeek(
  shiftDay(
    weekStartOf(day, firstWeekday),
    (DateTime.thursday - firstWeekday + 7) % 7,
  ),
);

/// The first day of the week of [day], where weeks start on
/// [firstWeekday] (1 Monday … 7 Sunday).
String weekStartOf(String day, int firstWeekday) {
  final date = DateTime.utc(
    int.parse(day.substring(0, 4)),
    int.parse(day.substring(5, 7)),
    int.parse(day.substring(8, 10)),
  );
  final back = (date.weekday - firstWeekday + 7) % 7;
  return dayOfClock(date.subtract(Duration(days: back)));
}
