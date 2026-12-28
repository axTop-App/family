// Who works when, side by side: the lanes of the web app's schedule
// overview (`buildOverviewLanes` and `overviewEntryBlock` in
// `public/pages/schedule.js`), worked out from the entries the device
// holds.

import 'dart:convert';

import '../areas/day_keys.dart';
import '../calendar/time_grid.dart';
import 'schedule_days.dart';

/// Where the device keeps whom it compares and whether by week or day.
const scheduleCompareKey = 'schedule_compare';

/// One block of a lane: an entry, or the part after midnight of a night
/// shift that began the day before.
class CompareEntry {
  const CompareEntry(this.entry, {this.continuation = false});

  final ShiftDay entry;

  /// The part of a night shift on the day after it began.
  final bool continuation;

  /// Whether it stands in the hours; days off and shifts without times
  /// stand above them.
  bool get timed => entry.start != null && entry.end != null;
}

/// The entries of one person on one day.
typedef CompareLane = ({int userId, List<CompareEntry> entries});

/// A day with a lane for each person compared.
typedef CompareDay = ({String day, List<CompareLane> lanes});

int _minutes(String clock) =>
    int.parse(clock.substring(0, 2)) * 60 + int.parse(clock.substring(3, 5));

/// Whether [entry] ends on the day after it begins: its end is not after
/// its start.
bool _overnight(ShiftDay entry) {
  final start = entry.start;
  final end = entry.end;
  return start != null && end != null && end.compareTo(start) <= 0;
}

/// The lanes of [days], one for each of [people] in their order, even an
/// empty one. A night shift goes on on the next day from midnight, and a
/// day off of that day goes. Within a lane the part of a night shift
/// first, then what has no times, then by start.
List<CompareDay> compareLanes(
  List<ShiftDay> entries,
  List<String> days,
  List<int> people,
) {
  final byDayAndUser = <String, List<CompareEntry>>{};
  String key(String day, int user) => '$day:$user';
  for (final entry in entries) {
    byDayAndUser
        .putIfAbsent(key(dayKey(entry.day), entry.userId), () => [])
        .add(CompareEntry(entry));
  }
  // From the entries as read, never from parts already added.
  for (final entry in entries) {
    if (!_overnight(entry)) continue;
    final next = key(shiftDay(dayKey(entry.day), 1), entry.userId);
    byDayAndUser[next] = [
      for (final held in byDayAndUser[next] ?? const <CompareEntry>[])
        if (!held.entry.isFree) held,
      CompareEntry(entry, continuation: true),
    ];
  }
  int start(CompareEntry block) =>
      block.continuation || !block.timed ? -1 : _minutes(block.entry.start!);
  for (final lane in byDayAndUser.values) {
    // Stable, as the web app's sort: equal starts keep the order read.
    final order = [for (var i = 0; i < lane.length; i++) (i, lane[i])]
      ..sort((a, b) {
        final byStart = start(a.$2).compareTo(start(b.$2));
        return byStart != 0 ? byStart : a.$1.compareTo(b.$1);
      });
    lane
      ..clear()
      ..addAll([for (final (_, block) in order) block]);
  }
  return [
    for (final day in days)
      (
        day: day,
        lanes: [
          for (final user in people)
            (
              userId: user,
              entries: byDayAndUser[key(day, user)] ?? const <CompareEntry>[],
            ),
        ],
      ),
  ];
}

/// Where a timed block stands, in minutes of its day: the part of a night
/// shift from midnight to its end, a night shift on its first day to
/// midnight; at least half an hour.
GridSlot compareSlot(CompareEntry block) {
  final entry = block.entry;
  final start = block.continuation ? 0 : _minutes(entry.start!);
  final endRaw = _minutes(entry.end!);
  final end = block.continuation
      ? endRaw
      : endRaw <= start
      ? 24 * 60
      : endRaw;
  final shown = end - start < 30 ? start + 30 : end;
  return (start: start, end: shown > 24 * 60 ? 24 * 60 : shown);
}

/// Whom the device compares, and whether by day rather than by week.
class CompareChoice {
  const CompareChoice({this.people, this.byDay = false});

  /// Who was chosen; `null` where nobody chose yet, which means the own
  /// person, as in the web app.
  final Set<int>? people;
  final bool byDay;

  /// The lanes: who is chosen among [members], in the order of the
  /// household, not in the order they were tapped.
  List<int> lanes(List<ScheduleMember> members, int? me) {
    final chosen = people ?? {?me};
    return [
      for (final member in members)
        if (chosen.contains(member.id)) member.id,
    ];
  }

  /// [id] chosen or taken away, among the [lanes] shown now.
  CompareChoice toggle(int id, List<int> lanes) {
    final chosen = {...lanes};
    if (!chosen.remove(id)) chosen.add(id);
    return CompareChoice(people: chosen, byDay: byDay);
  }

  CompareChoice withDay(bool byDay) =>
      CompareChoice(people: people, byDay: byDay);

  String encode() =>
      jsonEncode({'people': ?people?.toList(), 'view': byDay ? 'day' : 'week'});

  /// What the device kept; anything it cannot read counts as nothing.
  static CompareChoice decode(String? stored) {
    if (stored == null) return const CompareChoice();
    try {
      final data = jsonDecode(stored);
      if (data is! Map) return const CompareChoice();
      final people = data['people'];
      return CompareChoice(
        people: people is List ? {...people.whereType<int>()} : null,
        byDay: data['view'] == 'day',
      );
    } on FormatException {
      return const CompareChoice();
    }
  }
}
