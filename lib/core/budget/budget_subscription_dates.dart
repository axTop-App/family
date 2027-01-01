/// The due dates of a subscription, reckoned as the server and the web app
/// do: months and years are clamped to the end of the month.
library;

final _dayKey = RegExp(r'^\d{4}-\d{2}-\d{2}$');

String _key(DateTime date) =>
    '${'${date.year}'.padLeft(4, '0')}-${'${date.month}'.padLeft(2, '0')}-'
    '${'${date.day}'.padLeft(2, '0')}';

DateTime _day(String key) => DateTime.parse('${key}T00:00:00Z');

DateTime _addMonths(DateTime date, int count) {
  final last = DateTime.utc(date.year, date.month + count + 1, 0);
  return date.day < last.day
      ? DateTime.utc(last.year, last.month, date.day)
      : last;
}

/// Days in one step of the rhythms that count in days.
const _cycleDays = {'daily': 1, 'weekly': 7};

/// One payment after [day] (`YYYY-MM-DD`): [interval] days, weeks, months or
/// years later; earlier with a negative one.
String subscriptionAddCycle(String day, String cycle, int interval) {
  final date = _day(day);
  if (_cycleDays[cycle] case final days?) {
    return _key(date.add(Duration(days: days * interval)));
  }
  return _key(_addMonths(date, cycle == 'yearly' ? 12 * interval : interval));
}

/// The first payment from [day] on that is not before [today], and how many
/// lie before it, those after [lastDay] not counted. One due [today] is not
/// missed.
({String date, int skipped}) subscriptionNextNotBefore(
  String day,
  String cycle,
  int interval,
  String today, {
  String? lastDay,
}) {
  var date = day;
  var skipped = 0;
  if (!_dayKey.hasMatch(day) || interval < 1) return (date: day, skipped: 0);
  while (date.compareTo(today) < 0) {
    if (lastDay == null || date.compareTo(lastDay) <= 0) skipped++;
    date = subscriptionAddCycle(date, cycle, interval);
  }
  return (date: date, skipped: skipped);
}

/// How many payments before [today] the server books when asked to book the
/// missed ones: up to [lastDay], without the days in [paid], no more than the
/// [left] payments of a limited one. A day in [counted] is booked too but
/// takes none of [left].
int subscriptionMissedToBook(
  String day,
  String cycle,
  int interval,
  String today, {
  String? lastDay,
  int? left,
  List<String> paid = const [],
  List<String> counted = const [],
}) {
  if (!_dayKey.hasMatch(day) || interval < 1) return 0;
  var booked = 0;
  var rest = left;
  for (
    var date = day;
    (rest == null || rest > 0) &&
        date.compareTo(today) < 0 &&
        (lastDay == null || date.compareTo(lastDay) <= 0);
    date = subscriptionAddCycle(date, cycle, interval)
  ) {
    if (paid.contains(date)) continue;
    booked++;
    if (rest != null && !counted.contains(date)) rest--;
  }
  return booked;
}
