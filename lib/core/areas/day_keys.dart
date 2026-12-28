// Days as the server writes them (`2026-12-01`), for the areas the app
// only reads.

final _dayKey = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// The day [text] names, as UTC midnight; `null` where it names none.
DateTime? parseDayKey(Object? text) {
  if (text is! String) return null;
  final match = _dayKey.firstMatch(text);
  if (match == null) return null;
  final day = DateTime.utc(
    int.parse(match[1]!),
    int.parse(match[2]!),
    int.parse(match[3]!),
  );
  // A date like the 31st of February is none.
  return day.month == int.parse(match[2]!) ? day : null;
}

/// [day] as the server wants it written.
String dayKey(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

/// Whole days from [today] to [day].
int daysBetween(DateTime today, DateTime day) =>
    day.difference(DateTime.utc(today.year, today.month, today.day)).inDays;

/// The first and last day to ask the server for when an area reads [days]
/// ahead. It starts a day early: the household's calendar may be behind the
/// device's.
({String from, String to}) readWindow(DateTime now, int days) {
  final utc = now.toUtc();
  final start = DateTime.utc(utc.year, utc.month, utc.day - 1);
  final end = start.add(Duration(days: days + 1));
  return (from: dayKey(start), to: dayKey(end));
}
