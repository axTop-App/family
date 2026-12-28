/// The evaluation of the own shifts over a range of days: how many shifts
/// of which kind, how many hours, and whether seven days in a row hold more
/// than the account's weekly hours. The server names the days; the device
/// counts, as the web app does.
library;

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/area_store.dart';
import '../areas/day_keys.dart';
import 'schedule_days.dart';
import 'schedule_writer.dart';

/// The name of the rows that keep the evaluation read last, one row a
/// person: the own under [scheduleStatisticsRowId]. The right is the one of
/// the schedule.
const scheduleStatisticsArea = 'schedule_statistics';
const scheduleStatisticsRowId = 'last';

/// The row that keeps the evaluation of another member read last.
String scheduleStatisticsRowOf(int person) => 'user:$person';

/// The longest range the server reads at once, in days.
const statisticsMaxDays = 731;

/// The weekly hours of an account that has set none, and what it may set.
const weeklyHoursDefault = 40;
const weeklyHoursMin = 1;
const weeklyHoursMax = 168;

/// Whether the account has overtime marked, and against how many hours a
/// week; [weeklyHours] is `null` where it has set none.
class OvertimeSetting {
  const OvertimeSetting({this.weeklyHours, this.enabled = true});

  final int? weeklyHours;
  final bool enabled;

  /// The hours the evaluation compares with.
  int get hours => weeklyHours ?? weeklyHoursDefault;
}

/// The setting among the rows of the schedule; what the server assumes
/// while the device has not read it.
OvertimeSetting overtimeSettingOf(List<Map<String, dynamic>> rows) {
  for (final row in rows) {
    if (!row.containsKey('reminderOffsetMinutes')) continue;
    final hours = row['weeklyHours'];
    return OvertimeSetting(
      weeklyHours: hours is int ? hours : null,
      enabled: row['overtimeEnabled'] != false,
    );
  }
  return const OvertimeSetting();
}

/// The weekly hours a person typed, or `null` where it is not a whole
/// number the server takes.
int? parseWeeklyHours(String text) {
  final hours = int.tryParse(text.trim());
  if (hours == null || hours < weeklyHoursMin || hours > weeklyHoursMax) {
    return null;
  }
  return hours;
}

/// How long a shift from [start] to [end] (`06:00`) lasts, in minutes;
/// `null` for a kind without times. A shift that does not end after it
/// begins runs into the next day.
int? shiftMinutes(String? start, String? end) {
  int? minutes(String? clock) {
    if (clock == null) return null;
    final parts = clock.split(':');
    if (parts.length < 2) return null;
    final hours = int.tryParse(parts[0]);
    final rest = int.tryParse(parts[1]);
    return hours == null || rest == null ? null : hours * 60 + rest;
  }

  final from = minutes(start);
  var to = minutes(end);
  if (from == null || to == null) return null;
  if (to <= from) to += 24 * 60;
  return to - from;
}

/// One kind of shift in a range: how often it stands there and how many
/// minutes that makes. [hasHours] is false for a kind without times.
class ShiftTotal {
  const ShiftTotal({
    required this.name,
    required this.count,
    required this.minutes,
    required this.hasHours,
    this.typeId,
    this.shortCode,
    this.color,
  });

  final int? typeId;
  final String name;
  final String? shortCode;
  final String? color;
  final int count;
  final int minutes;
  final bool hasHours;
}

/// What a range of days adds up to.
class ShiftStatistics {
  const ShiftStatistics({required this.types, required this.freeDays});

  /// The kinds of shift, the most frequent first, then by name.
  final List<ShiftTotal> types;

  /// The days that stand in the plan without a shift.
  final int freeDays;

  int get totalCount => types.fold(0, (sum, type) => sum + type.count);
  int get totalMinutes => types.fold(0, (sum, type) => sum + type.minutes);

  /// The kinds that have times, in the same order.
  List<ShiftTotal> get timed => [
    for (final type in types)
      if (type.hasHours) type,
  ];

  /// Whether the range holds nothing at all.
  bool get isEmpty => types.isEmpty && freeDays == 0;
}

/// Counts [days] by kind of shift. Two shifts on one day both count.
ShiftStatistics statisticsOf(Iterable<ShiftDay> days) {
  final totals = <Object, ShiftTotal>{};
  var free = 0;
  for (final day in days) {
    final name = day.name;
    if (name == null) {
      free += 1;
      continue;
    }
    final key = day.typeId ?? name;
    final minutes = shiftMinutes(day.start, day.end);
    final held = totals[key];
    totals[key] = ShiftTotal(
      typeId: day.typeId,
      name: name,
      shortCode: day.shortCode,
      color: day.color,
      count: (held?.count ?? 0) + 1,
      minutes: (held?.minutes ?? 0) + (minutes ?? 0),
      hasHours: (held?.hasHours ?? false) || minutes != null,
    );
  }
  final types = totals.values.toList()
    ..sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      if (byCount != 0) return byCount;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  return ShiftStatistics(types: types, freeDays: free);
}

/// By how many minutes the fullest seven days in a row of [days] exceed
/// [weeklyHours]; 0 where none do.
int overtimeMinutes(Iterable<ShiftDay> days, int weeklyHours) {
  final sorted = [
    for (final day in days)
      (day: day.day, minutes: shiftMinutes(day.start, day.end) ?? 0),
  ]..sort((a, b) => a.day.compareTo(b.day));
  var first = 0;
  var sum = 0;
  var worst = 0;
  for (final entry in sorted) {
    sum += entry.minutes;
    while (daysBetween(sorted[first].day, entry.day) > 6) {
      sum -= sorted[first].minutes;
      first += 1;
    }
    if (sum > worst) worst = sum;
  }
  final excess = worst - weeklyHours * 60;
  return excess > 0 ? excess : 0;
}

/// The first and the last day of a month.
({DateTime from, DateTime to}) monthRange(int year, int month) =>
    (from: DateTime.utc(year, month), to: DateTime.utc(year, month + 1, 0));

/// Why a range cannot be read.
enum RangeFault { reversed, tooLong }

/// What is wrong with the range from [from] to [to], or `null`.
RangeFault? rangeFault(DateTime from, DateTime to) {
  final days = daysBetween(from, to) + 1;
  if (days < 1) return RangeFault.reversed;
  if (days > statisticsMaxDays) return RangeFault.tooLong;
  return null;
}

/// The days of a range as the server named them at [loadedAt].
class StatisticsSnapshot {
  const StatisticsSnapshot({
    required this.from,
    required this.to,
    required this.loadedAt,
    required this.days,
  });

  final DateTime from;
  final DateTime to;
  final DateTime loadedAt;
  final List<ShiftDay> days;

  static StatisticsSnapshot? fromRow(Map<String, dynamic> row) {
    final from = parseDayKey(row['from']);
    final to = parseDayKey(row['to']);
    final loaded = row['loaded_at'];
    final loadedAt = loaded is String ? DateTime.tryParse(loaded) : null;
    final entries = row['entries'];
    if (from == null || to == null || loadedAt == null || entries is! List) {
      return null;
    }
    return StatisticsSnapshot(
      from: from,
      to: to,
      loadedAt: loadedAt,
      days: [
        for (final entry in entries)
          if (entry is Map<String, dynamic>) ?ShiftDay.fromRow(entry),
      ],
    );
  }
}

/// What the evaluation needs of a day, so that two years fit in one row.
Map<String, dynamic> _slim(Map<String, dynamic> entry) {
  final type = entry['shift_type'];
  return {
    'date_key': entry['date_key'],
    'user_id': entry['user_id'],
    'source': entry['source'],
    'is_free': entry['is_free'],
    'shift_type_id': entry['shift_type_id'],
    'shift_type': type is Map
        ? {
            'name': type['name'],
            'short_code': type['short_code'],
            'start_time': type['start_time'],
            'end_time': type['end_time'],
            'color': type['color'],
          }
        : null,
  };
}

/// Reads the own days of a range from the server and keeps the answer
/// read last on the device.
class ScheduleStatisticsReader {
  ScheduleStatisticsReader({
    required this.api,
    required this.store,
    required this.userId,
    required this.clock,
    required this.refreshRights,
    required this.sessionEnded,
  });

  final ApiClient api;
  final AreaStore store;
  final int userId;
  final DateTime Function() clock;
  final Future<void> Function() refreshRights;
  final Future<void> Function() sessionEnded;

  /// The row of [person]; the own where none is named.
  String _rowOf(int? person) => person == null || person == userId
      ? scheduleStatisticsRowId
      : scheduleStatisticsRowOf(person);

  /// The evaluation of [person] read last, or `null` where none was; the
  /// own where none is named.
  Future<StatisticsSnapshot?> held([int? person]) async {
    final whose = person ?? userId;
    for (final row in await store.read(scheduleStatisticsArea)) {
      // A row kept before it named the person is the own.
      if ((row['user_id'] ?? userId) == whose) {
        return StatisticsSnapshot.fromRow(row);
      }
    }
    return null;
  }

  /// Reads the days of [person] from [from] to [to]; the own where none is
  /// named. A failure leaves what the device holds as it is, unless the
  /// account lost the schedule.
  Future<({StatisticsSnapshot? snapshot, ScheduleFailure? failure})> read(
    DateTime from,
    DateTime to, [
    int? person,
  ]) async {
    final Object? answer;
    try {
      answer = await api.get(
        '/schedule/entries',
        query: {
          'from': dayKey(from),
          'to': dayKey(to),
          'user_id': '${person ?? userId}',
        },
      );
    } on ApiException catch (error) {
      final failure = scheduleFailureOf(error);
      if (failure == ScheduleFailure.signedOut) await sessionEnded();
      if (failure == ScheduleFailure.noAccess) {
        // What was read while the account had the schedule goes at once.
        await store.forget(scheduleStatisticsArea);
        await refreshRights();
      }
      return (snapshot: null, failure: failure);
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final entries = data is Map<String, dynamic> ? data['entries'] : null;
    if (entries is! List) {
      return (snapshot: null, failure: ScheduleFailure.unanswered);
    }
    final row = <String, dynamic>{
      'user_id': person ?? userId,
      'from': dayKey(from),
      'to': dayKey(to),
      'loaded_at': clock().toUtc().toIso8601String(),
      'entries': [
        for (final entry in entries)
          if (entry is Map<String, dynamic>) _slim(entry),
      ],
    };
    await store.put(scheduleStatisticsArea, _rowOf(person), row);
    return (snapshot: StatisticsSnapshot.fromRow(row), failure: null);
  }
}
