// How a task repeats. The server keeps a rule in the form of RFC 5545 and,
// when a task with one is ticked off, files the next one itself. The app
// writes the rules of the web app's form for tasks (`buildRRule` in
// `public/rrule-ui.js`) and reads them again; any other rule came from
// elsewhere and stays as it is.

/// How often a task comes back.
enum TaskRepeatFreq {
  daily('DAILY'),
  weekly('WEEKLY'),
  monthly('MONTHLY'),
  yearly('YEARLY');

  const TaskRepeatFreq(this.code);

  /// As the rule names it.
  final String code;
}

/// The weekdays as the rule names them, Monday first.
const taskRepeatDays = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

/// The largest interval the server takes.
const maxTaskRepeatInterval = 99;

sealed class TaskRepeat {
  const TaskRepeat();
}

/// The task does not repeat.
final class NoTaskRepeat extends TaskRepeat {
  const NoTaskRepeat();

  @override
  bool operator ==(Object other) => other is NoTaskRepeat;

  @override
  int get hashCode => 0;
}

/// A rule of the web app's form.
final class TaskRule extends TaskRepeat {
  const TaskRule(
    this.freq, {
    this.interval = 1,
    this.days = const [],
    this.lastDay = false,
    this.until,
  });

  final TaskRepeatFreq freq;

  /// Every this many days, weeks, months or years, 1 to
  /// [maxTaskRepeatInterval].
  final int interval;

  /// The weekdays of a weekly rule, in the order of [taskRepeatDays]; none
  /// keeps the weekday of the due date.
  final List<String> days;

  /// Whether a monthly rule falls on the last day of the month.
  final bool lastDay;

  /// The last day it may fall on, `YYYY-MM-DD`; `null` for no end.
  final String? until;

  TaskRule copyWith({
    TaskRepeatFreq? freq,
    int? interval,
    List<String>? days,
    bool? lastDay,
    String? Function()? until,
  }) => TaskRule(
    freq ?? this.freq,
    interval: interval ?? this.interval,
    days: days ?? this.days,
    lastDay: lastDay ?? this.lastDay,
    until: until == null ? this.until : until(),
  );

  @override
  bool operator ==(Object other) =>
      other is TaskRule &&
      other.freq == freq &&
      other.interval == interval &&
      other.days.join(',') == days.join(',') &&
      other.lastDay == lastDay &&
      other.until == until;

  @override
  int get hashCode =>
      Object.hash(freq, interval, days.join(','), lastDay, until);

  @override
  String toString() => 'TaskRule(${ruleOf(this)})';
}

/// A rule the form cannot show, such as one with a number of occurrences or
/// one a reminder list of another app wrote. It stays as it is.
final class ForeignTaskRule extends TaskRepeat {
  const ForeignTaskRule(this.rule);

  final String rule;

  @override
  bool operator ==(Object other) =>
      other is ForeignTaskRule && other.rule == rule;

  @override
  int get hashCode => rule.hashCode;
}

final _until = RegExp(r'^(\d{4})(\d{2})(\d{2})(T\d{6}Z?)?$');
final _interval = RegExp(r'^\d{1,2}$');

/// What the stored [rule] means to the form. Only what the web app's form
/// writes is one of its own.
TaskRepeat taskRepeatOf(String? rule) {
  if (rule == null || rule.trim().isEmpty) return const NoTaskRepeat();
  final parts = <String, String>{};
  for (final part in rule.split(';')) {
    final at = part.indexOf('=');
    if (at <= 0 || parts.containsKey(part.substring(0, at))) {
      return ForeignTaskRule(rule);
    }
    parts[part.substring(0, at)] = part.substring(at + 1);
  }
  const known = {'FREQ', 'INTERVAL', 'BYDAY', 'BYMONTHDAY', 'UNTIL'};
  if (!parts.keys.every(known.contains)) return ForeignTaskRule(rule);
  final freq = TaskRepeatFreq.values
      .where((f) => f.code == parts['FREQ'])
      .firstOrNull;
  if (freq == null) return ForeignTaskRule(rule);

  var interval = 1;
  if (parts['INTERVAL'] case final text?) {
    if (!_interval.hasMatch(text)) return ForeignTaskRule(rule);
    interval = int.parse(text);
    if (interval < 1) return ForeignTaskRule(rule);
  }

  var days = const <String>[];
  if (parts['BYDAY'] case final text?) {
    if (freq != TaskRepeatFreq.weekly) return ForeignTaskRule(rule);
    final named = text.split(',');
    if (!named.every(taskRepeatDays.contains) ||
        named.toSet().length != named.length) {
      return ForeignTaskRule(rule);
    }
    days = [
      for (final day in taskRepeatDays)
        if (named.contains(day)) day,
    ];
  }

  var lastDay = false;
  if (parts['BYMONTHDAY'] case final text?) {
    if (freq != TaskRepeatFreq.monthly || text != '-1') {
      return ForeignTaskRule(rule);
    }
    lastDay = true;
  }

  String? until;
  if (parts['UNTIL'] case final text?) {
    final match = _until.firstMatch(text);
    if (match == null) return ForeignTaskRule(rule);
    until = '${match.group(1)}-${match.group(2)}-${match.group(3)}';
  }

  return TaskRule(
    freq,
    interval: interval,
    days: days,
    lastDay: lastDay,
    until: until,
  );
}

/// The rule the server is sent for [repeat], as the web app builds it;
/// `null` for a task that does not repeat.
String? ruleOf(TaskRepeat repeat) => switch (repeat) {
  NoTaskRepeat() => null,
  ForeignTaskRule(:final rule) => rule,
  TaskRule(
    :final freq,
    :final interval,
    :final days,
    :final lastDay,
    :final until,
  ) =>
    [
      'FREQ=${freq.code}',
      if (interval > 1) 'INTERVAL=$interval',
      if (freq == TaskRepeatFreq.weekly && days.isNotEmpty)
        'BYDAY=${days.join(',')}',
      if (freq == TaskRepeatFreq.monthly && lastDay) 'BYMONTHDAY=-1',
      if (until != null) 'UNTIL=${until.replaceAll('-', '')}',
    ].join(';'),
};
