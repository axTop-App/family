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
    String? Function()? until,
    int? Function()? count,
  }) => RuleRepeat(
    freq ?? this.freq,
    interval: interval ?? this.interval,
    days: days ?? this.days,
    lastDay: lastDay ?? this.lastDay,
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
      other.until == until &&
      other.count == count;

  @override
  int get hashCode =>
      Object.hash(freq, interval, days.join(','), lastDay, until, count);

  @override
  String toString() => 'RuleRepeat(${ruleOf(this)})';
}

/// A rule the form cannot show: weekdays of a monthly rule, another day of
/// the month, a weekday with a number, an end both ways. It came from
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
  const known = {'FREQ', 'INTERVAL', 'BYDAY', 'BYMONTHDAY', 'UNTIL', 'COUNT'};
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
    :final until,
    :final count,
  ) =>
    [
      'FREQ=${freq.code}',
      if (interval > 1) 'INTERVAL=$interval',
      if (freq == RepeatFreq.weekly && days.isNotEmpty)
        'BYDAY=${days.join(',')}',
      if (freq == RepeatFreq.monthly && lastDay) 'BYMONTHDAY=-1',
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
