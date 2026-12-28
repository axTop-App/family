import 'dart:math' as math;

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/day_keys.dart';
import 'health.dart';
import 'health_failure.dart';

// The course of the measurements and how faithfully the medications were
// taken, reckoned as the web app's `health-vitals.js` and `health-meds.js`
// do: the server only hands out rows.

/// How long a stretch the course shows.
enum TrendRange { day, week, month, year }

/// One step of a period: a day, or in a year a month.
class TrendBucket {
  const TrendBucket(this.day, {this.month = false});

  /// The day, or the first of the month; UTC midnight.
  final DateTime day;
  final bool month;

  String get key => month ? dayKey(day).substring(0, 7) : dayKey(day);
}

/// The stretch a course shows and its steps.
class TrendPeriod {
  const TrendPeriod({
    required this.from,
    required this.to,
    required this.buckets,
  });

  final DateTime from;
  final DateTime to;
  final List<TrendBucket> buckets;

  bool get byMonth => buckets.isNotEmpty && buckets.first.month;
}

DateTime _day(DateTime at) => DateTime.utc(at.year, at.month, at.day);

DateTime _addDays(DateTime day, int days) =>
    DateTime.utc(day.year, day.month, day.day + days);

DateTime _weekStart(DateTime day, int firstWeekday) =>
    _addDays(day, -((day.weekday - firstWeekday + 7) % 7));

DateTime _monthEnd(DateTime day) => DateTime.utc(day.year, day.month + 1, 0);

String _periodId(TrendRange range, DateTime day, int firstWeekday) =>
    switch (range) {
      TrendRange.day => dayKey(day),
      TrendRange.week => dayKey(_weekStart(day, firstWeekday)),
      _ => dayKey(day).substring(0, 7),
    };

DateTime _periodEnd(TrendRange range, DateTime day, int firstWeekday) =>
    range == TrendRange.week
    ? _addDays(_weekStart(day, firstWeekday), 6)
    : _monthEnd(day);

/// Whether the week or month of [anchor] is the running one, which ends
/// today instead of with the calendar.
bool isRollingTrend(
  TrendRange range,
  DateTime anchor,
  DateTime today,
  int firstWeekday,
) {
  // A year runs by the calendar, a day is a day.
  if (range == TrendRange.year || range == TrendRange.day) return false;
  final day = _day(anchor);
  final now = _day(today);
  return !day.isAfter(now) &&
      _periodId(range, day, firstWeekday) ==
          _periodId(range, now, firstWeekday);
}

/// The stretch [range] shows around [anchor]: the running week the last
/// seven days, the running month the last 30 (or the whole month from the
/// 31st), earlier ones and the rest of the running one by the calendar, a
/// year from January to December by month.
TrendPeriod trendPeriod(
  TrendRange range,
  DateTime anchor,
  DateTime today,
  int firstWeekday,
) {
  final day = _day(anchor);
  final now = _day(today);
  TrendPeriod days(DateTime from, int count) {
    final buckets = [
      for (var i = 0; i < count; i++) TrendBucket(_addDays(from, i)),
    ];
    return TrendPeriod(
      from: buckets.first.day,
      to: buckets.last.day,
      buckets: buckets,
    );
  }

  switch (range) {
    case TrendRange.day:
      // One step; the sheet lists its single measurements.
      return days(day.isAfter(now) ? now : day, 1);
    case TrendRange.year:
      final buckets = [
        for (var m = 1; m <= 12; m++)
          TrendBucket(DateTime.utc(day.year, m), month: true),
      ];
      return TrendPeriod(
        from: buckets.first.day,
        to: DateTime.utc(day.year, 12, 31),
        buckets: buckets,
      );
    case TrendRange.week:
      if (isRollingTrend(range, day, now, firstWeekday)) {
        return days(_addDays(now, -6), 7);
      }
      return days(_weekStart(day, firstWeekday), 7);
    case TrendRange.month:
      if (isRollingTrend(range, day, now, firstWeekday)) {
        final count = math.max(30, now.day);
        return days(_addDays(now, -(count - 1)), count);
      }
      final first = DateTime.utc(day.year, day.month);
      return days(first, _monthEnd(first).day);
  }
}

/// Where a step back ([dir] -1) or forward (+1) from [anchor] leads: from
/// the front first into the window that ends today, from the back first
/// into the calendar's with the rest of the running week or month.
DateTime stepTrendAnchor(
  TrendRange range,
  DateTime anchor,
  int dir,
  DateTime today,
  int firstWeekday,
) {
  final day = _day(anchor);
  final now = _day(today);
  if (range == TrendRange.year) return DateTime.utc(day.year + dir);
  if (range == TrendRange.day) {
    final next = _addDays(day, dir);
    return next.isAfter(now) ? now : next;
  }
  final current = _periodId(range, now, firstWeekday);
  final end = _periodEnd(range, now, firstWeekday);
  final hasRest = end.isAfter(now);
  if (_periodId(range, day, firstWeekday) == current) {
    if (!day.isAfter(now) && dir > 0 && hasRest) return end;
    if (day.isAfter(now) && dir < 0) return now;
  }
  final next = range == TrendRange.week
      ? _addDays(day, 7 * dir)
      : DateTime.utc(day.year, day.month + dir);
  if (_periodId(range, next, firstWeekday) != current) return next;
  return dir < 0 && hasRest ? end : now;
}

/// Whether there is anything after the period of [anchor] to step to.
bool trendHasNext(
  TrendRange range,
  DateTime anchor,
  DateTime today,
  int firstWeekday,
) => trendPeriod(range, anchor, today, firstWeekday).to.isBefore(_day(today));

// The units, as `utils/vital-units.js` converts them: to a base and back.
typedef _Unit = ({num Function(num) toBase, num Function(num) fromBase});

_Unit _linear(num factor) =>
    (toBase: (v) => v * factor, fromBase: (v) => v / factor);

final _pound = _linear(0.45359237);
final _celsius = _linear(1);
final _fahrenheit = (
  toBase: (num v) => (v - 32) * 5 / 9,
  fromBase: (num v) => v * 9 / 5 + 32,
);
final _lengths = {
  'cm': _linear(1),
  'mm': _linear(0.1),
  'm': _linear(100),
  'in': _linear(2.54),
};
final _conversions = <String, Map<String, _Unit>>{
  'weight': {
    'kg': _linear(1),
    'g': _linear(0.001),
    'lb': _pound,
    'lbs': _pound,
    'stone': _linear(0.45359237 * 14),
  },
  'height': _lengths,
  'head_circumference': _lengths,
  'glucose': {'mg/dl': _linear(1), 'mmol/l': _linear(18.0182)},
  'temp': {'°c': _celsius, 'c': _celsius, '°f': _fahrenheit, 'f': _fahrenheit},
};

/// The units the web app offers for a kind, the usual one first.
const trendUnits = {
  'bp': ['mmHg'],
  'glucose': ['mg/dL', 'mmol/L'],
  'weight': ['kg', 'lb'],
  'height': ['cm', 'in'],
  'head_circumference': ['cm', 'in'],
  'spo2': ['%'],
  'temp': ['°C', '°F'],
  'sleep': ['h'],
  'mood': <String>[],
};

_Unit? _unit(String type, String? unit) =>
    unit == null ? null : _conversions[type]?[unit.trim().toLowerCase()];

/// [value] of [type] from one unit into another, where both are known.
num convertVital(String type, num value, String? from, String? to) {
  final a = _unit(type, from);
  final b = _unit(type, to);
  if (a == null || b == null || identical(a, b)) return value;
  return (b.fromBase(a.toBase(value)) * 1e6).round() / 1e6;
}

/// The unit a course of [type] is shown in: the one of the offered units
/// most [vitals] carry, the first on a tie.
String? trendUnitOf(String type, Iterable<Vital> vitals) {
  final units = trendUnits[type] ?? const <String>[];
  if (units.length < 2) return units.firstOrNull;
  final counts = {for (final unit in units) unit.toLowerCase(): 0};
  for (final vital in vitals) {
    final key = vital.unit?.trim().toLowerCase() ?? '';
    if (counts.containsKey(key)) counts[key] = counts[key]! + 1;
  }
  var best = units.first;
  for (final unit in units) {
    if (counts[unit.toLowerCase()]! > counts[best.toLowerCase()]!) {
      best = unit;
    }
  }
  return best;
}

/// What one step holds of one value: the mean, the lowest and the highest.
typedef TrendValue = ({num mean, num low, num high});

/// One measurement of a day, in the unit of its course.
typedef DayReading = ({DateTime at, num value, num? value2});

/// What was measured of [type] on [day], the earliest first, in [unit].
List<DayReading> dayReadings(
  Iterable<Vital> vitals,
  String type,
  DateTime day,
  String? unit,
) {
  final wanted = _day(day);
  final rows = [
    for (final vital in vitals)
      if (vital.type == type && _day(vital.measuredAt) == wanted)
        if (vital.value case final num value)
          (
            at: vital.measuredAt,
            value: convertVital(type, value, vital.unit, unit),
            value2: vital.value2 == null
                ? null
                : convertVital(type, vital.value2!, vital.unit, unit),
          ),
  ];
  rows.sort((a, b) => a.at.compareTo(b.at));
  return rows;
}

/// One step of a course.
class TrendPoint {
  const TrendPoint({
    required this.bucket,
    required this.count,
    this.value,
    this.value2,
  });

  final TrendBucket bucket;

  /// How many measurements fell on it.
  final int count;

  /// The first value; for blood pressure the systolic.
  final TrendValue? value;

  /// Blood pressure: the diastolic.
  final TrendValue? value2;
}

/// The course of one kind over a period.
class VitalSeries {
  const VitalSeries({
    required this.type,
    required this.period,
    required this.points,
    this.unit,
  });

  final String type;
  final TrendPeriod period;
  final List<TrendPoint> points;
  final String? unit;

  bool get hasData => points.any((point) => point.count > 0);

  /// Whether there is enough to draw a course: two steps with a value.
  bool get enough => points.where((point) => point.value != null).length >= 2;
}

/// The course of [type] among [vitals] over [period], in one unit.
VitalSeries vitalSeries(
  Iterable<Vital> vitals,
  String type,
  TrendPeriod period,
) {
  final own = [
    for (final vital in vitals)
      if (vital.type == type) vital,
  ];
  final unit = trendUnitOf(type, own);
  final index = {
    for (final (i, bucket) in period.buckets.indexed) bucket.key: i,
  };
  final values = [for (final _ in period.buckets) <num>[]];
  final values2 = [for (final _ in period.buckets) <num>[]];
  final counts = List.filled(period.buckets.length, 0);
  num? convert(num? value, String? from) =>
      value == null ? null : convertVital(type, value, from, unit);
  for (final vital in own) {
    final day = _day(vital.measuredAt);
    if (day.isBefore(period.from) || day.isAfter(period.to)) continue;
    final key = period.byMonth ? dayKey(day).substring(0, 7) : dayKey(day);
    final i = index[key];
    if (i == null) continue;
    counts[i]++;
    if (convert(vital.value, vital.unit) case final num value) {
      values[i].add(value);
    }
    if (convert(vital.value2, vital.unit) case final num value) {
      values2[i].add(value);
    }
  }
  TrendValue? summary(List<num> list) => list.isEmpty
      ? null
      : (
          mean: list.reduce((a, b) => a + b) / list.length,
          low: list.reduce(math.min),
          high: list.reduce(math.max),
        );
  return VitalSeries(
    type: type,
    period: period,
    unit: unit,
    points: [
      for (final (i, bucket) in period.buckets.indexed)
        TrendPoint(
          bucket: bucket,
          count: counts[i],
          value: summary(values[i]),
          value2: summary(values2[i]),
        ),
    ],
  );
}

/// How faithfully the planned doses were taken.
class Adherence {
  const Adherence({
    required this.planned,
    required this.taken,
    required this.skipped,
  });

  final int planned;
  final int taken;
  final int skipped;

  /// Taken among the planned, never above all; `null` without any.
  double? get rate {
    final base = math.max(planned, taken);
    return base == 0 ? null : taken / base;
  }
}

/// The days the card looks back on, today among them.
const adherenceDays = 7;

/// How faithfully the doses of [medications] were taken from [days] days
/// back to [today]: planned are the doses the plans of the medications
/// taken at present ask for, today's later ones too; taken counts what was
/// filed for a planned time in that stretch. A dose taken when needed has
/// no planned time and counts for nothing, as in the web app. A medication
/// that has ended counts up to its last day.
Adherence adherenceOf(
  Iterable<Medication> medications,
  DateTime today, {
  int days = adherenceDays,
}) {
  final last = _day(today);
  final first = _addDays(last, -(days - 1));
  var planned = 0;
  var taken = 0;
  var skipped = 0;
  for (final medication in medications) {
    if (!medication.active) continue;
    for (var day = first; !day.isAfter(last); day = _addDays(day, 1)) {
      for (final schedule in medication.schedules) {
        if (medication.plannedOn(schedule, day)) planned++;
      }
    }
    for (final log in medication.logs) {
      final at = log.scheduledAt;
      if (at == null) continue;
      final day = _day(at);
      if (day.isBefore(first) || day.isAfter(last)) continue;
      if (medication.endedOn(day)) continue;
      if (log.taken) taken++;
      if (log.skipped) skipped++;
    }
  }
  return Adherence(planned: planned, taken: taken, skipped: skipped);
}

/// Why the course of a period could not be read.
class VitalTrendException implements Exception {
  const VitalTrendException(this.failure);

  final HealthFailure failure;
}

/// Reads the measurements of a period from the server, which holds more
/// than the last 90 days the sync keeps.
class VitalTrendClient {
  VitalTrendClient({
    required this.api,
    required this.sessionEnded,
    required this.refreshRights,
  });

  final ApiClient api;
  final Future<void> Function() sessionEnded;
  final Future<void> Function() refreshRights;

  /// The measurements of [type] of [userId] from [from] to [to], the days
  /// included: the server compares `to` as text, so the last day needs its
  /// last minute.
  Future<List<Vital>> vitals(
    int userId,
    String type,
    DateTime from,
    DateTime to,
  ) async {
    try {
      final answer = await api.get(
        '/health/vitals',
        query: {
          'user_id': '$userId',
          'type': type,
          'from': dayKey(from),
          'to': '${dayKey(to)}T23:59',
        },
      );
      return [
        if (answer case {'data': final List rows})
          for (final row in rows)
            if (row is Map<String, dynamic>) ?Vital.fromRow(row),
      ];
    } on ApiException catch (e) {
      final failure = healthFailureOf(e);
      switch (failure) {
        case HealthFailure.signedOut:
          await sessionEnded();
        case HealthFailure.readOnly || HealthFailure.noAccess:
          await refreshRights();
        default:
          break;
      }
      throw VitalTrendException(failure);
    }
  }
}
