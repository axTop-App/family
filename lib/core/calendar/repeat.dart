// How an appointment repeats. The server keeps a rule in the form of
// RFC 5545 and works the occurrences out itself; the app writes the rules of
// the web app's form (`buildRRule` in `public/rrule-ui.js`) and recognises
// them again. Every other rule came from elsewhere: it is shown as such and
// never touched.

/// How often an appointment comes back.
enum RepeatFreq {
  daily('DAILY'),
  weekly('WEEKLY'),
  monthly('MONTHLY'),
  yearly('YEARLY');

  const RepeatFreq(this.code);

  /// As the rule names it.
  final String code;
}

/// The weekdays as the rule names them, Monday first.
const repeatDays = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

/// The largest interval the server takes.
const maxRepeatInterval = 99;

/// The largest number of occurrences the server takes: four digits.
const maxRepeatCount = 9999;

/// Which weekday of a month: the first to the fourth or, with an [ordinal]
/// of -1, the last.
class MonthWeekday {
  const MonthWeekday(this.ordinal, this.day);

  /// 1 to 4, or -1 for the last one.
  final int ordinal;

  /// As the rule names it, one of [repeatDays].
  final String day;

  /// The word of the choice, as the texts name it (`SU3`, `MOlast`).
  String get key => '$day${ordinal == -1 ? 'last' : ordinal}';

  @override
  bool operator ==(Object other) =>
      other is MonthWeekday && other.ordinal == ordinal && other.day == day;

  @override
  int get hashCode => Object.hash(ordinal, day);

  @override
  String toString() => '$ordinal$day';
}

/// The ordinals the server takes, in the order they are offered.
const monthOrdinals = [1, 2, 3, 4, -1];

/// What [day] (`YYYY-MM-DD`) proposes: its weekday and which one of the
/// month it is. A fifth one does not exist in every month and is the last;
/// [preferLast] decides for a fourth that is the last as well.
MonthWeekday? monthWeekdayOf(String day, {bool preferLast = false}) {
  final date = _dayOf(day);
  if (date == null) return null;
  final week = (date.day + 6) ~/ 7;
  final last = date.day + 7 > DateTime.utc(date.year, date.month + 1, 0).day;
  return MonthWeekday(
    week > 4 || (preferLast && last) ? -1 : week,
    repeatDays[date.weekday - 1],
  );
}

/// The day of [nth] in a month; [month] may run past the end of the year.
String monthWeekdayIn(int year, int month, MonthWeekday nth) {
  final target = repeatDays.indexOf(nth.day) + 1;
  final DateTime date;
  if (nth.ordinal == -1) {
    final last = DateTime.utc(year, month + 1, 0);
    date = DateTime.utc(
      last.year,
      last.month,
      last.day - (last.weekday - target + 7) % 7,
    );
  } else {
    final first = DateTime.utc(year, month);
    date = DateTime.utc(
      first.year,
      first.month,
      1 + (target - first.weekday + 7) % 7 + (nth.ordinal - 1) * 7,
    );
  }
  return _dayText(date);
}

/// The first occurrence of [nth] from [day] on, as the server finds it: in
/// the month of [day], else [interval] months later.
String? firstMonthWeekday(String day, MonthWeekday nth, [int interval = 1]) {
  final date = _dayOf(day);
  if (date == null) return null;
  final same = monthWeekdayIn(date.year, date.month, nth);
  return same.compareTo(day) >= 0
      ? same
      : monthWeekdayIn(date.year, date.month + interval, nth);
}

/// [nth] after the start moved from [was] to [now]: a choice the old start
/// met moves along, any other one was meant that way and stays.
MonthWeekday followedMonthWeekday(MonthWeekday nth, String was, String now) {
  bool meets(String day) => switch (_dayOf(day)) {
    final date? => monthWeekdayIn(date.year, date.month, nth) == day,
    null => false,
  };
  if (meets(now) || !meets(was)) return nth;
  return monthWeekdayOf(now, preferLast: nth.ordinal == -1) ?? nth;
}

DateTime? _dayOf(String day) {
  final date = DateTime.tryParse('${day}T00:00:00Z');
  return date == null || _dayText(date) != day ? null : date;
}

String _dayText(DateTime date) => date.toIso8601String().substring(0, 10);

sealed class Repeat {
  const Repeat();
}

/// The appointment takes place once.
final class NoRepeat extends Repeat {
  const NoRepeat();

  @override
  bool operator ==(Object other) => other is NoRepeat;

  @override
  int get hashCode => 0;

  @override
  String toString() => 'NoRepeat()';
}

/// A rule of the web app's form.
final class RuleRepeat extends Repeat {
  const RuleRepeat(
    this.freq, {
    this.interval = 1,
    this.days = const [],
    this.lastDay = false,
    this.nth,
    this.until,
    this.count,
  });

  final RepeatFreq freq;

  /// Every this many days, weeks, months or years, 1 to
  /// [maxRepeatInterval].
  final int interval;

  /// The weekdays of a weekly rule, in the order of [repeatDays]; none
  /// keeps the weekday of the start.
  final List<String> days;

  /// Whether a monthly rule falls on the last day of the month.
  final bool lastDay;

  /// The weekday of the month a monthly rule falls on; never together with
  /// [lastDay].
  final MonthWeekday? nth;

  /// The last day of the series, `YYYY-MM-DD`; at most one of [until] and
  /// [count].
  final String? until;

  /// How many occurrences the series has, 1 to [maxRepeatCount].
  final int? count;

  RuleRepeat copyWith({
    RepeatFreq? freq,
    int? interval,
    List<String>? days,
    bool? lastDay,
    MonthWeekday? Function()? nth,
    String? Function()? until,
    int? Function()? count,
  }) => RuleRepeat(
    freq ?? this.freq,
    interval: interval ?? this.interval,
    days: days ?? this.days,
    lastDay: lastDay ?? this.lastDay,
    nth: nth == null ? this.nth : nth(),
    until: until == null ? this.until : until(),
    count: count == null ? this.count : count(),
  );

  @override
  bool operator ==(Object other) =>
      other is RuleRepeat &&
      other.freq == freq &&
      other.interval == interval &&
      other.days.join(',') == days.join(',') &&
      other.lastDay == lastDay &&
      other.nth == nth &&
      other.until == until &&
      other.count == count;

  @override
  int get hashCode =>
      Object.hash(freq, interval, days.join(','), lastDay, nth, until, count);

  @override
  String toString() => 'RuleRepeat(${ruleOf(this)})';
}

/// A rule the form cannot show: several weekdays of a monthly rule, another
/// day of the month, an end both ways. It came from
/// elsewhere and stays as it is.
final class ForeignRepeat extends Repeat {
  const ForeignRepeat(this.rule);

  final String rule;

  @override
  bool operator ==(Object other) =>
      other is ForeignRepeat && other.rule == rule;

  @override
  int get hashCode => rule.hashCode;

  @override
  String toString() => 'ForeignRepeat($rule)';
}

final _until = RegExp(r'^(\d{4})(\d{2})(\d{2})(T\d{6}Z?)?$');
final _interval = RegExp(r'^\d{1,2}$');
final _count = RegExp(r'^\d{1,4}$');
final _numbered = RegExp(r'^\+?(-1|[1-4])(MO|TU|WE|TH|FR|SA|SU)$');
final _position = RegExp(r'^\+?(-1|[1-4])$');

/// What the stored [rule] means to the form. Only what the web app's form
/// writes is one of its own; an `INTERVAL=1` and an end with a time of day
/// count as that.
Repeat repeatOf(String? rule) {
  if (rule == null || rule.trim().isEmpty) return const NoRepeat();
  final foreign = ForeignRepeat(rule);
  final parts = <String, String>{};
  // A rule read from a connected calendar carries the name of its line, as
  // the web app's `parseRRule` knows it.
  final bare = rule.replaceFirst(RegExp('^RRULE:', caseSensitive: false), '');
  for (final part in bare.split(';')) {
    final at = part.indexOf('=');
    if (at <= 0 || parts.containsKey(part.substring(0, at))) return foreign;
    parts[part.substring(0, at)] = part.substring(at + 1);
  }
  const known = {
    'FREQ',
    'INTERVAL',
    'BYDAY',
    'BYSETPOS',
    'BYMONTHDAY',
    'UNTIL',
    'COUNT',
  };
  if (!parts.keys.every(known.contains)) return foreign;
  final freq = RepeatFreq.values
      .where((f) => f.code == parts['FREQ'])
      .firstOrNull;
  if (freq == null) return foreign;

  var interval = 1;
  if (parts['INTERVAL'] case final text?) {
    if (!_interval.hasMatch(text)) return foreign;
    interval = int.parse(text);
    if (interval < 1) return foreign;
  }

  // "The third Sunday" is written `3SU` or, by other calendars, as `SU`
  // with a position.
  MonthWeekday? nth;
  if (freq == RepeatFreq.monthly && parts.containsKey('BYDAY')) {
    final day = parts.remove('BYDAY')!;
    final position = parts.remove('BYSETPOS');
    if (parts.containsKey('BYMONTHDAY')) return foreign;
    if (position == null) {
      final match = _numbered.firstMatch(day);
      if (match == null) return foreign;
      nth = MonthWeekday(int.parse(match[1]!), match[2]!);
    } else {
      final match = _position.firstMatch(position);
      if (match == null || !repeatDays.contains(day)) return foreign;
      nth = MonthWeekday(int.parse(match[1]!), day);
    }
  }
  if (parts.containsKey('BYSETPOS')) return foreign;

  var days = const <String>[];
  if (parts['BYDAY'] case final text?) {
    if (freq != RepeatFreq.weekly) return foreign;
    final named = text.split(',');
    if (!named.every(repeatDays.contains) ||
        named.toSet().length != named.length) {
      return foreign;
    }
    days = [
      for (final day in repeatDays)
        if (named.contains(day)) day,
    ];
  }

  var lastDay = false;
  if (parts['BYMONTHDAY'] case final text?) {
    if (freq != RepeatFreq.monthly || text != '-1') return foreign;
    lastDay = true;
  }

  String? until;
  if (parts['UNTIL'] case final text?) {
    final match = _until.firstMatch(text);
    if (match == null) return foreign;
    until = '${match.group(1)}-${match.group(2)}-${match.group(3)}';
  }

  int? count;
  if (parts['COUNT'] case final text?) {
    if (!_count.hasMatch(text) || until != null) return foreign;
    count = int.parse(text);
    if (count < 1) return foreign;
  }

  return RuleRepeat(
    freq,
    interval: interval,
    days: days,
    lastDay: lastDay,
    nth: nth,
    until: until,
    count: count,
  );
}

/// The rule the server is sent for [repeat], as the web app builds it;
/// `null` for an appointment that takes place once. The end is a plain day.
String? ruleOf(Repeat repeat) => switch (repeat) {
  NoRepeat() => null,
  ForeignRepeat(:final rule) => rule,
  RuleRepeat(
    :final freq,
    :final interval,
    :final days,
    :final lastDay,
    :final nth,
    :final until,
    :final count,
  ) =>
    [
      'FREQ=${freq.code}',
      if (interval > 1) 'INTERVAL=$interval',
      if (freq == RepeatFreq.weekly && days.isNotEmpty)
        'BYDAY=${days.join(',')}',
      if (freq == RepeatFreq.monthly && lastDay)
        'BYMONTHDAY=-1'
      else if (freq == RepeatFreq.monthly && nth != null)
        'BYDAY=$nth',
      if (count != null)
        'COUNT=$count'
      else if (until != null)
        'UNTIL=${until.replaceAll('-', '')}',
    ].join(';'),
};

/// Whether a series that starts on [firstDay] (`YYYY-MM-DD`) would end
/// before it begins. An end on the day it starts is a series of one.
bool endsBeforeStart(Repeat repeat, String firstDay) =>
    repeat is RuleRepeat &&
    repeat.until != null &&
    repeat.until!.compareTo(firstDay) < 0;

/// The weekday of [day] (`YYYY-MM-DD`) as the rule names it.
String? repeatDayOf(String day) {
  final date = DateTime.tryParse(day);
  return date == null ? null : repeatDays[date.weekday - 1];
}

/// The days a weekly rule shows as chosen: its own or, where it has none,
/// the weekday of the start [startDay].
List<String> shownRepeatDays(List<String> days, String startDay) {
  if (days.isNotEmpty) return days;
  final own = repeatDayOf(startDay);
  return own == null ? const [] : [own];
}

/// The days after a tap on [day], as the web app's form has it: the tap
/// changes what is shown, and nothing left means the weekday of the start
/// again.
List<String> tappedRepeatDays(List<String> days, String startDay, String day) {
  final shown = shownRepeatDays(days, startDay);
  final on = !shown.contains(day);
  return [
    for (final each in repeatDays)
      if (each == day ? on : shown.contains(each)) each,
  ];
}
