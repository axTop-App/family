/// The patterns of the schedule: which shifts repeat in which cycle. The
/// server works the days of the schedule out of them; the device holds
/// them to show and to change the own ones.
library;

import '../areas/day_keys.dart';
import 'schedule_days.dart';

/// The longest name of a pattern, and how many days a cycle may have.
const patternNameMax = 200;
const patternCycleMax = 366;

/// How many shifts all days of a cycle may hold together, and how long
/// what a field of a shift holds may be.
const patternShiftsMax = 500;
const patternValueMax = 500;

/// A shift on a day of a cycle: its kind and what the fields of the kind
/// hold.
class PatternShift {
  const PatternShift({required this.typeId, this.values = const {}});

  final int typeId;

  /// Number of an extra field → what it holds.
  final Map<int, String> values;

  /// As the server takes the row at [position]; empty values are left out.
  Map<String, dynamic> row(int position) => {
    'position': position,
    'shift_type_id': typeId,
    'field_values': {
      for (final value in values.entries)
        if (value.value.trim().isNotEmpty) '${value.key}': value.value.trim(),
    },
  };

  static PatternShift? fromRow(Object? row) {
    if (row is! Map) return null;
    // A row without a kind is a day off, as is a day without a row.
    final type = row['shift_type_id'];
    if (type is! int) return null;
    final held = row['field_values'];
    return PatternShift(
      typeId: type,
      values: {
        if (held is Map)
          for (final value in held.entries)
            if (int.tryParse('${value.key}') case final id?)
              if (value.value is String) id: value.value as String,
      },
    );
  }
}

/// A pattern of somebody's schedule.
class ShiftPattern {
  const ShiftPattern({
    required this.id,
    required this.userId,
    required this.name,
    required this.anchor,
    required this.cycle,
    this.validFrom,
    this.validUntil,
    this.active = true,
    this.days = const {},
  });

  final int id;
  final int userId;
  final String name;

  /// The day the cycle begins with; days before it follow the same
  /// rhythm backwards.
  final DateTime anchor;

  /// How many days the cycle has.
  final int cycle;
  final DateTime? validFrom;
  final DateTime? validUntil;
  final bool active;

  /// Place in the cycle, from 0 → the shifts of that day. A day without
  /// an entry is off.
  final Map<int, List<PatternShift>> days;

  /// Whether the pattern says something about [day].
  bool covers(DateTime day) =>
      active &&
      (validFrom == null || !day.isBefore(validFrom!)) &&
      (validUntil == null || !day.isAfter(validUntil!));

  static ShiftPattern? fromRow(Map<String, dynamic> row) {
    if (scheduleRowId(row) != 'pattern:${row['id']}') return null;
    final user = row['user_id'];
    final name = row['name'];
    final anchor = parseDayKey(row['anchor_date']);
    final cycle = row['cycle_length'];
    if (user is! int || name is! String || anchor == null || cycle is! int) {
      return null;
    }
    final active = row['is_active'];
    final days = <int, List<PatternShift>>{};
    final held = row['days'];
    if (held is List) {
      for (final each in held) {
        final shift = PatternShift.fromRow(each);
        final position = each is Map ? each['position'] : null;
        if (shift == null || position is! int) continue;
        days.putIfAbsent(position, () => []).add(shift);
      }
    }
    return ShiftPattern(
      id: row['id'] as int,
      userId: user,
      name: name,
      anchor: anchor,
      cycle: cycle,
      validFrom: parseDayKey(row['valid_from']),
      validUntil: parseDayKey(row['valid_until']),
      active: active == true || active == 1,
      days: days,
    );
  }
}

/// The patterns among [rows], as the server ordered them.
List<ShiftPattern> shiftPatternsOf(List<Map<String, dynamic>> rows) => [
  for (final row in rows) ?ShiftPattern.fromRow(row),
];

/// Which place of a cycle of [cycle] days that began on [anchor] the day
/// [day] has, from 0; days before the beginning count backwards.
int cyclePosition(DateTime anchor, int cycle, DateTime day) =>
    // The remainder is never negative here, also for a day before.
    daysBetween(anchor, DateTime.utc(day.year, day.month, day.day)) % cycle;

/// The first day from [today] on that has the place [position] in the
/// cycle.
DateTime nextCycleDay(
  DateTime anchor,
  int cycle,
  int position,
  DateTime today,
) {
  final ahead = (position - cyclePosition(anchor, cycle, today)) % cycle;
  return DateTime.utc(today.year, today.month, today.day + ahead);
}

/// The day to name for the place [position] of a cycle: the next one the
/// pattern says something about, from [today] on and not before [from].
/// Where there is none until [until], it is the day of the first cycle.
DateTime cycleDayDate(
  DateTime anchor,
  int cycle,
  int position,
  DateTime today, {
  DateTime? from,
  DateTime? until,
}) {
  final start = from != null && from.isAfter(today) ? from : today;
  final next = nextCycleDay(anchor, cycle, position, start);
  return until != null && next.isAfter(until)
      ? DateTime.utc(anchor.year, anchor.month, anchor.day + position)
      : next;
}

/// Orders patterns as the server does where several cover a day: the one
/// that is valid from the later day first, one without such a day last,
/// then the newer one.
int _byPriority(ShiftPattern a, ShiftPattern b) {
  final from = a.validFrom;
  final other = b.validFrom;
  if (from != other) {
    if (from == null) return 1;
    if (other == null) return -1;
    return other.compareTo(from);
  }
  return b.id.compareTo(a.id);
}

/// Those of the [patterns] of one person that say something about [day],
/// the one the schedule follows first.
List<ShiftPattern> patternsCovering(
  Iterable<ShiftPattern> patterns,
  DateTime day,
) => [
  for (final pattern in patterns)
    if (pattern.covers(day)) pattern,
]..sort(_byPriority);

/// The first day after [today] from which another pattern is followed in
/// place of [pattern], and that pattern; `null` where none comes. A
/// pattern takes over on the day it becomes valid.
({DateTime day, ShiftPattern by})? laterHiddenBy(
  Iterable<ShiftPattern> patterns,
  ShiftPattern pattern,
  DateTime today,
) {
  final starts = [
    for (final other in patterns)
      if (other.id != pattern.id && other.active)
        if (other.validFrom case final from? when from.isAfter(today)) from,
  ]..sort();
  for (final day in starts) {
    if (!pattern.covers(day)) continue;
    final winner = patternsCovering(patterns, day).first;
    if (winner.id != pattern.id) return (day: day, by: winner);
  }
  return null;
}

/// Another active pattern among those of the person whose time overlaps
/// the time from [from] to [until] (`null`: open); `null` where there is
/// none. [except] is the pattern being changed.
ShiftPattern? overlappingPattern(
  Iterable<ShiftPattern> patterns, {
  DateTime? from,
  DateTime? until,
  int? except,
}) {
  for (final pattern in patterns) {
    if (!pattern.active || pattern.id == except) continue;
    final startsAfter =
        until != null &&
        pattern.validFrom != null &&
        pattern.validFrom!.isAfter(until);
    final endsBefore =
        from != null &&
        pattern.validUntil != null &&
        pattern.validUntil!.isBefore(from);
    if (!startsAfter && !endsBefore) return pattern;
  }
  return null;
}

/// A pattern as the person entered it.
class PatternDraft {
  const PatternDraft({
    required this.name,
    required this.anchor,
    required this.cycle,
    this.validFrom,
    this.validUntil,
    this.active = true,
    this.days = const {},
  });

  /// What [pattern] holds.
  PatternDraft.of(ShiftPattern pattern)
    : this(
        name: pattern.name,
        anchor: pattern.anchor,
        cycle: pattern.cycle,
        validFrom: pattern.validFrom,
        validUntil: pattern.validUntil,
        active: pattern.active,
        days: pattern.days,
      );

  final String name;
  final DateTime anchor;
  final int cycle;
  final DateTime? validFrom;
  final DateTime? validUntil;
  final bool active;
  final Map<int, List<PatternShift>> days;

  /// The pattern itself, as the server takes it.
  Map<String, dynamic> details() => {
    'name': name.trim(),
    'anchor_date': dayKey(anchor),
    'cycle_length': cycle,
    'valid_from': validFrom == null ? null : dayKey(validFrom!),
    'valid_until': validUntil == null ? null : dayKey(validUntil!),
    'is_active': active,
  };

  /// The shifts of the days of the cycle, in their order. What lies behind
  /// the end of the cycle is left out: the server refuses it.
  List<Map<String, dynamic>> dayRows() => [
    for (final position in days.keys.toList()..sort())
      if (position >= 0 && position < cycle)
        for (final shift in days[position]!) shift.row(position),
  ];
}
