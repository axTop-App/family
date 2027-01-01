// Routines (Yuvomi 2.104.0): a kind of repeating task that is never overdue.
// What a rule means for one, as `public/shared/routine.ts` of the web app
// reads it, and in which order they need doing.

import '../db/database.dart';

const _weekdays = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

({String freq, int interval, int days, List<int> weekdays}) _parts(
  String rule,
) {
  final parts = {
    for (final segment
        in rule
            .replaceFirst(RegExp('^RRULE:', caseSensitive: false), '')
            .split(';'))
      if (segment.split('=') case [final key, final value, ...])
        key.toUpperCase(): value.toUpperCase(),
  };
  final byDay = [
    for (final day in (parts['BYDAY'] ?? '').split(','))
      if (day.isNotEmpty) day,
  ];
  final interval = int.tryParse(parts['INTERVAL'] ?? '') ?? 1;
  return (
    freq: parts['FREQ'] ?? '',
    interval: interval < 1 ? 1 : interval,
    days: byDay.length,
    weekdays: [
      for (final (at, name) in _weekdays.indexed)
        if (byDay.any((day) => day.endsWith(name))) at,
    ],
  );
}

/// Days between two turns, roughly: only to compare routines.
double routinePeriodDays(String rule) {
  final (:freq, :interval, :days, weekdays: _) = _parts(rule);
  return switch (freq) {
    'DAILY' => days > 0 ? 1 : interval.toDouble(),
    'WEEKLY' => 7 * interval / (days < 1 ? 1 : days),
    'YEARLY' => 365.0 * interval,
    _ => 30.0 * interval,
  };
}

/// Whether a missed day is let go and the routine moves on to its next turn:
/// one that comes round at least once a week. Anything longer waits until it
/// is done and counts its next turn from that day.
bool routineMovesOn(String rule) {
  final (:freq, :interval, :days, weekdays: _) = _parts(rule);
  if (freq == 'DAILY') return days > 0 || interval <= 7;
  return freq == 'WEEKLY' && interval == 1;
}

/// So many days ahead a reminder can no longer ring: a routine that moves on
/// reaches a turn only when the one before has passed. `null` for one that
/// waits, where any lead does.
int? routineLeadLimitDays(String rule) {
  if (!routineMovesOn(rule)) return null;
  final (:freq, :interval, :days, :weekdays) = _parts(rule);
  if (freq == 'DAILY' && days == 0) return interval;
  if (weekdays.length < 2 || interval > 1) return 7;
  // The longest gap between two weekdays, the one across Sunday included.
  var longest = 0;
  for (final (at, day) in weekdays.indexed) {
    final next = at + 1 < weekdays.length
        ? weekdays[at + 1]
        : weekdays.first + 7;
    if (next - day > longest) longest = next - day;
  }
  return longest;
}

DateTime? _day(String? text) {
  if (text == null || text.length < 10) return null;
  final day = DateTime.tryParse(text.substring(0, 10));
  // Reckoned in UTC, where every day has 24 hours.
  return day == null ? null : DateTime.utc(day.year, day.month, day.day);
}

/// So many days until the turn of [task], negative once it has passed.
int? routineDaysLeft(TaskRow task, {required String today}) =>
    switch ((_day(task.dueDate), _day(today))) {
      (final due?, final now?) => due.difference(now).inDays,
      _ => null,
    };

/// Whether [task] is overdue: open, due before [today] (`YYYY-MM-DD`), and no
/// routine, which moves on or waits instead.
bool isOverdueTask(TaskRow task, {required String today}) =>
    !task.isRoutine &&
    task.status != 'done' &&
    task.dueDate != null &&
    task.dueDate!.compareTo(today) < 0;

/// The open routines of [tasks]: those whose turn it is, the longest waiting
/// first measured by how often they come round, and those coming up.
({List<TaskRow> now, List<TaskRow> later}) sortRoutines(
  Iterable<TaskRow> tasks, {
  required String today,
}) {
  int left(TaskRow task) => routineDaysLeft(task, today: today) ?? 0;
  double urgency(TaskRow task) {
    final period = routinePeriodDays(task.recurrenceRule ?? '');
    return -left(task) / (period < 1 ? 1 : period);
  }

  int byTitle(TaskRow a, TaskRow b) =>
      a.title.toLowerCase().compareTo(b.title.toLowerCase());

  final now = <TaskRow>[];
  final later = <TaskRow>[];
  for (final task in tasks) {
    (left(task) <= 0 ? now : later).add(task);
  }
  now.sort((a, b) {
    final by = urgency(b).compareTo(urgency(a));
    return by != 0 ? by : byTitle(a, b);
  });
  later.sort((a, b) {
    final by = left(a).compareTo(left(b));
    return by != 0 ? by : byTitle(a, b);
  });
  return (now: now, later: later);
}
