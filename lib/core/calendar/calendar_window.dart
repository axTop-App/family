import 'event_time.dart';

/// A stretch of days, both ends included, as `YYYY-MM-DD`.
class CalendarWindow {
  const CalendarWindow(this.from, this.to);

  final String from;
  final String to;

  bool contains(String day) =>
      from.compareTo(day) <= 0 && to.compareTo(day) >= 0;

  /// Whether the month of [day] lies in the window as a whole.
  bool holdsMonthOf(String day) {
    final month = monthWindow(
      int.parse(day.substring(0, 4)),
      int.parse(day.substring(5, 7)),
    );
    return contains(month.from) && contains(month.to);
  }

  /// What [toString] wrote; `null` for anything else.
  static CalendarWindow? parse(String? text) {
    final parts = text?.split('..');
    if (parts == null || parts.length != 2) return null;
    final day = RegExp(r'^\d{4}-\d{2}-\d{2}$');
    if (!parts.every(day.hasMatch)) return null;
    return CalendarWindow(parts[0], parts[1]);
  }

  @override
  String toString() => '$from..$to';

  @override
  bool operator ==(Object other) =>
      other is CalendarWindow && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);
}

/// The days the device keeps appointments for: from the first day of the
/// month before [today]'s to the last day of the twelfth month after it.
/// It moves on with every new month.
CalendarWindow calendarWindowAt(DateTime today) => CalendarWindow(
  dayOfClock(DateTime(today.year, today.month - 1, 1)),
  // Day 0 of a month is the last day of the month before it.
  dayOfClock(DateTime(today.year, today.month + 13, 0)),
);

/// One month, from its first to its last day.
CalendarWindow monthWindow(int year, int month) => CalendarWindow(
  dayOfClock(DateTime(year, month, 1)),
  dayOfClock(DateTime(year, month + 1, 0)),
);

/// The day [days] after [day]; before it for a negative number.
String shiftDay(String day, int days) {
  final parts = [for (final p in day.split('-')) int.parse(p)];
  return dayOfClock(DateTime(parts[0], parts[1], parts[2] + days));
}
