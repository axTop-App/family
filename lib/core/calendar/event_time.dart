import 'package:collection/collection.dart';

import '../db/database.dart';
import '../time/household_time.dart';

// When an appointment takes place on this device. The server writes start
// and end in three ways: a day, wall-clock time of the household without a
// zone, or an instant with `Z` or an offset. Calendar, "Today" and a tapped
// reminder all ask here on which days an appointment stands and what time
// it shows, so that they agree.

/// What a clock of the device shows at [instant]. The app uses the device's
/// own zone; a test puts the device somewhere else.
typedef DeviceClock = DateTime Function(DateTime instant);

DateTime onThisDevice(DateTime instant) => instant.toLocal();

/// `YYYY-MM-DD` of what a clock shows.
String dayOfClock(DateTime clock) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${clock.year.toString().padLeft(4, '0')}-${two(clock.month)}-'
      '${two(clock.day)}';
}

/// The week of the year [day] (`YYYY-MM-DD`) lies in, by ISO 8601 as the
/// web app counts: weeks begin on Monday, and the first is the one with
/// the year's first Thursday.
int isoWeek(String day) {
  final date = DateTime.parse(day);
  final thursday = DateTime.utc(
    date.year,
    date.month,
    date.day + 4 - date.weekday,
  );
  final first = DateTime.utc(thursday.year);
  return 1 + thursday.difference(first).inDays ~/ 7;
}

/// Where an appointment lies in time on this device.
class EventSpan {
  const EventSpan({
    required this.allDay,
    required this.firstDay,
    required this.lastDay,
    this.start,
    this.end,
    this.startClock,
    this.endClock,
    this.endDay,
  });

  /// An appointment of whole days. It has no moments, only days, and stands
  /// on them wherever the device is.
  final bool allDay;

  /// The first and the last day the appointment touches, as `YYYY-MM-DD` on
  /// this device.
  final String firstDay;
  final String lastDay;

  /// Start and end as moments in UTC; `null` for whole days, [end] also for
  /// an appointment without an end.
  final DateTime? start;
  final DateTime? end;

  /// What the clock of the device shows at [start] and at [end].
  final DateTime? startClock;
  final DateTime? endClock;

  /// The day an appointment with a time ends on where its end names no time:
  /// it goes on to the close of that day. `null` for every other one.
  final String? endDay;

  bool get severalDays => firstDay != lastDay;

  bool touches(String day) =>
      firstDay.compareTo(day) <= 0 && lastDay.compareTo(day) >= 0;
}

final _day = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final _stamp = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?'
  r'(Z|[+-]\d{2}:?\d{2})?$',
);

/// [text] if it starts with a day there is, cut down to that day.
String? _dayIn(String? text) {
  if (text == null || text.length < 10) return null;
  final day = text.substring(0, 10);
  if (!_day.hasMatch(day)) return null;
  final parsed = DateTime.tryParse('${day}T00:00:00Z');
  return parsed != null && dayOfClock(parsed) == day ? day : null;
}

/// The moment a stamp with a time names: an instant where it carries a
/// zone, wall-clock time of the household where it does not.
DateTime? _momentOf(String? stamp, String? zone) {
  final match = stamp == null ? null : _stamp.firstMatch(stamp);
  if (match == null || _dayIn(stamp) == null) return null;
  if (match.group(7) != null) return DateTime.tryParse(stamp!)?.toUtc();
  int part(int group) => int.parse(match.group(group) ?? '0');
  if (part(4) > 23 || part(5) > 59 || part(6) > 59) return null;
  return wallTimeInstant(
    part(1),
    part(2),
    part(3),
    hour: part(4),
    minute: part(5),
    second: part(6),
    zone: zone,
  );
}

/// Where the appointment with this [start] and [end] lies; `null` when the
/// start cannot be read.
///
/// - Whole days stand on their dates as written; the end is the last day,
///   itself included.
/// - A time without a zone is wall-clock time in the household's [zone], a
///   time with one is that moment. Both are shown by the device's [clock].
/// - Without an end the appointment touches the day it starts on. One that
///   ends at midnight does not touch the day that begins there.
EventSpan? eventSpan({
  required String start,
  String? end,
  required bool allDay,
  String? zone,
  DeviceClock clock = onThisDevice,
}) {
  if (allDay || _day.hasMatch(start)) {
    final first = _dayIn(start);
    if (first == null) return null;
    final last = _dayIn(end);
    return EventSpan(
      allDay: true,
      firstDay: first,
      lastDay: last != null && last.compareTo(first) > 0 ? last : first,
    );
  }

  final from = _momentOf(start, zone);
  if (from == null) return null;
  // An end that is a day without a time lasts to the close of that day; on
  // the day it starts there is then no time to show.
  final endDay = end != null && _day.hasMatch(end) ? _dayIn(end) : null;
  var to = endDay == null ? _momentOf(end, zone) : _closeOf(endDay, from, zone);
  if (to != null && to.isBefore(from)) to = null;
  final startClock = clock(from);
  final firstDay = dayOfClock(startClock);
  return EventSpan(
    allDay: false,
    firstDay: firstDay,
    lastDay: to == null || !to.isAfter(from)
        ? firstDay
        : dayOfClock(clock(to.subtract(const Duration(milliseconds: 1)))),
    start: from,
    end: to,
    startClock: startClock,
    endClock: to == null ? null : clock(to),
    endDay: endDay,
  );
}

/// The moment [day] closes in the household's [zone]; `null` where [from]
/// lies on that day or after it.
DateTime? _closeOf(String day, DateTime from, String? zone) {
  if (day.compareTo(dayOfClock(wallClockAt(from, zone: zone))) <= 0) {
    return null;
  }
  final date = DateTime.parse('${day}T00:00:00Z');
  return wallTimeInstant(date.year, date.month, date.day + 1, zone: zone);
}

/// An appointment together with where it lies in time on this device.
class PlacedEvent {
  const PlacedEvent(this.event, this.span);

  final CalendarEventRow event;
  final EventSpan span;
}

/// Works out where each of [rows] lies. A row whose start cannot be read
/// stands on no day and is left out.
List<PlacedEvent> placeEvents(
  Iterable<CalendarEventRow> rows, {
  String? zone,
  DeviceClock clock = onThisDevice,
}) {
  return [
    for (final row in rows)
      if (eventSpan(
            start: row.startsAt,
            end: row.endsAt,
            allDay: row.allDay,
            zone: zone,
            clock: clock,
          )
          case final span?)
        PlacedEvent(row, span),
  ];
}

/// What the line of an appointment says about its time on one of its days.
sealed class TimeOnDay {
  const TimeOnDay();
}

/// Whole days, and a day in the middle of an appointment that runs longer.
final class WholeDay extends TimeOnDay {
  const WholeDay();
}

/// Starts on this day and has no end.
final class AtTime extends TimeOnDay {
  const AtTime(this.start);
  final DateTime start;
}

/// Starts and ends on this day.
final class FromTo extends TimeOnDay {
  const FromTo(this.start, this.end);
  final DateTime start;
  final DateTime end;
}

/// Starts on this day and goes on beyond it.
final class FromTime extends TimeOnDay {
  const FromTime(this.start);
  final DateTime start;
}

/// Began on an earlier day and ends on this one.
final class UntilTime extends TimeOnDay {
  const UntilTime(this.end);
  final DateTime end;
}

/// The times are what the clock of the device shows.
TimeOnDay timeOnDay(EventSpan span, String day) {
  if (span.allDay) return const WholeDay();
  final startsHere = span.firstDay == day;
  final endsHere = span.lastDay == day;
  final end = span.endClock;
  if (startsHere && (end == null || span.end == span.start)) {
    return AtTime(span.startClock!);
  }
  if (startsHere && endsHere) return FromTo(span.startClock!, end!);
  if (startsHere) return FromTime(span.startClock!);
  if (endsHere) return UntilTime(end!);
  return const WholeDay();
}

/// Minutes into [day] at which the appointment takes its place in the
/// day's order; whole days and everything that began earlier come first.
int placeInDay(EventSpan span, String day) {
  if (span.allDay) return -2;
  if (span.firstDay != day) return span.lastDay == day ? -1 : -2;
  final clock = span.startClock!;
  return clock.hour * 60 + clock.minute;
}

/// The appointments that stand on [day], in the order of the day: whole
/// days first, then by start, and by title where two start together.
List<PlacedEvent> eventsOn(String day, Iterable<PlacedEvent> events) {
  final here = [
    for (final e in events)
      if (e.span.touches(day)) e,
  ];
  return here.sortedByCompare<(int, String, int, String)>(
    (e) => (
      placeInDay(e.span, day),
      e.event.title.toLowerCase(),
      e.event.eventId,
      e.event.occurrence,
    ),
    (a, b) {
      if (a.$1 != b.$1) return a.$1.compareTo(b.$1);
      if (a.$2 != b.$2) return a.$2.compareTo(b.$2);
      if (a.$3 != b.$3) return a.$3.compareTo(b.$3);
      return a.$4.compareTo(b.$4);
    },
  );
}

/// Whether the appointment lies behind [now]: its end has passed, or its
/// start where it has no end. Whole days are never over on their day.
bool isOver(EventSpan span, DateTime now) {
  if (span.allDay) return false;
  return (span.end ?? span.start!).isBefore(now);
}

/// Where the page of an appointment lives in the app. The two parts name
/// its row for good, so the page survives every sync.
String eventRoute(CalendarEventRow event) => Uri(
  path: '/calendar/event/${event.eventId}',
  queryParameters: event.occurrence.isEmpty ? null : {'occ': event.occurrence},
).toString();

/// The appointment a reminder was about. The server names the event, for a
/// series the series, but not the occurrence: it is the first of them that
/// was not over when the reminder was due at [firedAt]. `null` when the
/// device has no such appointment.
PlacedEvent? occurrenceReminded(
  Iterable<PlacedEvent> events, {
  required int entityId,
  required DateTime firedAt,
  DeviceClock clock = onThisDevice,
}) {
  final day = dayOfClock(clock(firedAt));
  bool stillAhead(EventSpan span) => span.allDay
      ? span.lastDay.compareTo(day) >= 0
      : !(span.end ?? span.start!).isBefore(firedAt);
  final ahead = [
    for (final e in events)
      if ((e.event.eventId == entityId || e.event.seriesId == entityId) &&
          stillAhead(e.span))
        e,
  ];
  if (ahead.isEmpty) return null;
  int startOf(EventSpan span) => span.start?.millisecondsSinceEpoch ?? 0;
  ahead.sort((a, b) {
    final byDay = a.span.firstDay.compareTo(b.span.firstDay);
    return byDay != 0 ? byDay : startOf(a.span).compareTo(startOf(b.span));
  });
  return ahead.first;
}
