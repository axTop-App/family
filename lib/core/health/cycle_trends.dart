import 'dart:math' as math;

import 'package:collection/collection.dart';

import 'cycle.dart';
import 'cycle_forecast.dart';

// The trends of the web app (`public/utils/health-cycle.js`), carried over
// rule for rule: symptoms and feelings by phase, a symptom's pattern over
// the cycle days and the days it is likely, pain, bleeding, the PMS window
// and the series behind the charts. test/health/cycle_reference.json holds
// what the web app's own code gives for the same histories.

/// The generally usual cycle length (`TYPICAL_CYCLE_RANGE`).
const cycleTypicalMin = 24;
const cycleTypicalMax = 38;

bool cycleTypicalLength(int days) =>
    days >= cycleTypicalMin && days <= cycleTypicalMax;

/// The symptoms counted as pain (`PAIN_SYMPTOM_VALUES`).
const cyclePainSymptoms = ['cramps', 'headache', 'backache', 'joint_pain'];

/// The three buckets of a day in a past cycle: the logged bleeding, the
/// luteal phase before the next period, and the rest.
enum CycleBucket { menstruation, luteal, other }

String _addDays(String key, int days) =>
    cycleKey(cycleDay(key)!.add(Duration(days: days)));

int _between(String from, String to) => cycleDaysBetween(from, to);

double? _mean(Iterable<num> values) {
  if (values.isEmpty) return null;
  var sum = 0.0;
  for (final value in values) {
    sum += value;
  }
  return sum / values.length;
}

List<CyclePeriod> _ascending(List<CyclePeriod> periods) =>
    [...periods]..sort((a, b) {
      final byDay = a.start.compareTo(b.start);
      return byDay != 0 ? byDay : a.id.compareTo(b.id);
    });

final _symptomKey = RegExp(r'^[a-z0-9_]{1,32}$');

/// A day's symptoms as the web app reads them (`normalizeSymptomEntries`).
Map<String, int?> cycleSymptomEntries(CycleDay day) {
  final out = <String, int?>{};
  for (final MapEntry(:key, :value) in day.symptoms.entries) {
    final name = key.trim().toLowerCase();
    if (!_symptomKey.hasMatch(name)) continue;
    out[name] = value != null && value >= 1 && value <= 3 ? value : null;
  }
  return out;
}

/// A day's known feelings, each once (`normalizeFeelingEntries`). The
/// server always sends the list, so the old single mood never stands in.
List<String> _feelingEntries(CycleDay day) {
  final seen = <String>{};
  return [
    for (final raw in day.feelings)
      if (cycleFeelings.contains(raw.trim().toLowerCase()) &&
          seen.add(raw.trim().toLowerCase()))
        raw.trim().toLowerCase(),
  ];
}

/// One past cycle (`reconstructCycles`): the last one runs the average
/// length.
class _Span {
  const _Span(this.start, this.next, this.bleedingEnd, this.lutealStart);

  final String start;
  final String next;
  final String bleedingEnd;
  final String lutealStart;

  bool holds(String day) =>
      _between(start, day) >= 0 && _between(day, next) > 0;

  CycleBucket bucket(String day) {
    if (_between(start, day) >= 0 && _between(day, bleedingEnd) >= 0) {
      return CycleBucket.menstruation;
    }
    if (_between(lutealStart, day) >= 0) return CycleBucket.luteal;
    return CycleBucket.other;
  }
}

List<_Span> _spans(
  List<CyclePeriod> periods,
  CycleSettings settings,
  String today,
) {
  final asc = _ascending(periods);
  if (asc.isEmpty) return const [];
  final stats = cycleStats(asc, settings, today);
  return [
    for (var i = 0; i < asc.length; i++)
      () {
        final start = asc[i].start;
        final next = i + 1 < asc.length
            ? asc[i + 1].start
            : _addDays(start, stats.avgCycle);
        return _Span(
          start,
          next,
          asc[i].end ?? _addDays(start, stats.avgPeriod - 1),
          _addDays(next, -stats.lutealLength),
        );
      }(),
  ];
}

/// The days between one period's start and the next (`cycleLengthTrend`),
/// over the whole history, outliers included.
List<({String date, int days})> cycleLengthTrend(List<CyclePeriod> periods) {
  final asc = _ascending(periods);
  return [
    for (var i = 1; i < asc.length; i++)
      if (_between(asc[i - 1].start, asc[i].start) case final days
          when days > 0)
        (date: asc[i].start, days: days),
  ];
}

/// How often a symptom or feeling fell in each bucket.
class CycleFrequency {
  const CycleFrequency({
    required this.key,
    required this.menstruation,
    required this.luteal,
    required this.other,
    this.avgIntensity,
  });

  final String key;
  final int menstruation;
  final int luteal;
  final int other;
  final double? avgIntensity;

  int get total => menstruation + luteal + other;

  int of(CycleBucket bucket) => switch (bucket) {
    CycleBucket.menstruation => menstruation,
    CycleBucket.luteal => luteal,
    CycleBucket.other => other,
  };
}

List<CycleFrequency> _frequency(
  List<CycleDay> days,
  List<CyclePeriod> periods,
  CycleSettings settings,
  String today,
  Iterable<(String, int?)> Function(CycleDay) entries,
) {
  final spans = _spans(periods, settings, today);
  if (spans.isEmpty) return const [];
  final counts = <String, List<int>>{};
  final strengths = <String, List<int>>{};
  for (final day in days) {
    final span = spans.firstWhereOrNull((s) => s.holds(day.date));
    if (span == null) continue;
    final bucket = span.bucket(day.date).index;
    for (final (key, intensity) in entries(day)) {
      (counts[key] ??= [0, 0, 0])[bucket]++;
      final list = strengths[key] ??= [];
      if (intensity != null) list.add(intensity);
    }
  }
  final out = [
    for (final MapEntry(:key, value: c) in counts.entries)
      CycleFrequency(
        key: key,
        menstruation: c[0],
        luteal: c[1],
        other: c[2],
        avgIntensity: _mean(strengths[key]!),
      ),
  ];
  // Stable, as the web app's sort: equal totals keep their first order.
  mergeSort(out, compare: (a, b) => b.total.compareTo(a.total));
  return out;
}

/// Symptoms by bucket, most frequent first (`symptomFrequencyByPhase`).
List<CycleFrequency> cycleSymptomFrequency(
  List<CycleDay> days,
  List<CyclePeriod> periods,
  CycleSettings settings,
  String today,
) => _frequency(
  days,
  periods,
  settings,
  today,
  (day) => [
    for (final MapEntry(:key, :value) in cycleSymptomEntries(day).entries)
      (key, value),
  ],
);

/// Feelings by bucket, most frequent first (`feelingFrequencyByPhase`).
List<CycleFrequency> cycleFeelingFrequency(
  List<CycleDay> days,
  List<CyclePeriod> periods,
  CycleSettings settings,
  String today,
) => _frequency(
  days,
  periods,
  settings,
  today,
  (day) => [for (final key in _feelingEntries(day)) (key, null)],
);

/// The strengths a symptom was logged with, by date
/// (`symptomIntensityTrend`).
List<({String date, int intensity})> cycleSymptomIntensity(
  List<CycleDay> days,
  String symptom,
) {
  final out = [
    for (final day in days)
      if (cycleSymptomEntries(day)[symptom] case final int n)
        (date: day.date, intensity: n),
  ];
  mergeSort(out, compare: (a, b) => a.date.compareTo(b.date));
  return out;
}

/// One cycle of a symptom's pattern.
class CyclePatternRow {
  const CyclePatternRow({
    required this.start,
    required this.length,
    required this.days,
    required this.buckets,
  });

  final String start;
  final int length;

  /// The cycle days (from 1) the symptom was logged on.
  final List<int> days;

  /// The bucket of each cycle day.
  final List<CycleBucket> buckets;
}

/// A symptom over the last cycles (`symptomCyclePattern`).
class CyclePattern {
  const CyclePattern({
    this.cycles = const [],
    this.occurred = 0,
    this.commonBucket,
    this.daysBeforePeriod,
  });

  /// Newest first.
  final List<CyclePatternRow> cycles;

  /// The cycles it came up in.
  final int occurred;
  final CycleBucket? commonBucket;

  /// The days before the period it typically comes, from two alike.
  final int? daysBeforePeriod;

  int get total => cycles.length;
}

CyclePattern cycleSymptomPattern(
  List<CycleDay> days,
  List<CyclePeriod> periods,
  CycleSettings settings,
  String symptom,
  String today, {
  int maxCycles = 6,
}) {
  final spans = _spans(periods, settings, today);
  if (spans.isEmpty) return const CyclePattern();
  final recent = spans.reversed.take(maxCycles).toList();
  final hits = [for (final _ in recent) <int>[]];
  final bucketCounts = [0, 0, 0];
  for (final day in days) {
    final index = recent.indexWhere((s) => s.holds(day.date));
    if (index < 0) continue;
    if (!cycleSymptomEntries(day).containsKey(symptom)) continue;
    final span = recent[index];
    hits[index].add(_between(span.start, day.date) + 1);
    bucketCounts[span.bucket(day.date).index]++;
  }
  final cycles = [
    for (var i = 0; i < recent.length; i++)
      () {
        final span = recent[i];
        final length = _between(span.start, span.next);
        return CyclePatternRow(
          start: span.start,
          length: length,
          days: hits[i]..sort(),
          buckets: [
            for (var d = 0; d < math.max(0, length); d++)
              span.bucket(_addDays(span.start, d)),
          ],
        );
      }(),
  ];
  final most = bucketCounts.reduce(math.max);
  final daysBefore = <int, int>{};
  for (final cycle in cycles) {
    for (final day in cycle.days) {
      if (cycle.buckets[day - 1] != CycleBucket.luteal) continue;
      final before = cycle.length - day + 1;
      daysBefore[before] = (daysBefore[before] ?? 0) + 1;
    }
  }
  int? typical;
  var best = 1;
  for (final MapEntry(:key, :value) in daysBefore.entries) {
    if (value > best) {
      best = value;
      typical = key;
    }
  }
  return CyclePattern(
    cycles: cycles,
    occurred: cycles.where((c) => c.days.isNotEmpty).length,
    commonBucket: most > 0
        ? CycleBucket.values[bucketCounts.indexOf(most)]
        : null,
    daysBeforePeriod: typical,
  );
}

/// The days a symptom is likely by its pattern
/// (`predictSymptomLikelihood`): in this cycle and the next.
class CycleLikelihood {
  const CycleLikelihood({
    this.dates = const [],
    this.todayCycleDay = 0,
    this.today = false,
    this.next,
  });

  final List<String> dates;
  final int todayCycleDay;
  final bool today;

  /// The first likely day after today.
  final String? next;
}

CycleLikelihood cycleSymptomLikelihood(
  List<CycleDay> days,
  List<CyclePeriod> periods,
  CycleSettings settings,
  String symptom,
  String today,
) {
  final asc = _ascending(periods);
  if (asc.isEmpty) return const CycleLikelihood();
  final lastStart = asc.last.start;
  final todayCycleDay = _between(lastStart, today) + 1;
  final pattern = cycleSymptomPattern(days, periods, settings, symptom, today);
  if (pattern.total < cycleMinHistoryGaps) {
    return CycleLikelihood(todayCycleDay: todayCycleDay);
  }
  final maxDay = pattern.cycles.map((c) => c.length).reduce(math.max);
  final likely = <int>[];
  for (var day = 1; day <= maxDay; day++) {
    final eligible = pattern.cycles.where((c) => c.length >= day).toList();
    if (eligible.length < 2) continue;
    final hits = eligible.where((c) => c.days.contains(day)).length;
    if (hits / eligible.length >= 0.5) likely.add(day);
  }
  final next = cycleProjection(asc, settings, today).firstOrNull;
  final dates = [
    for (final day in likely) _addDays(lastStart, day - 1),
    if (next != null)
      for (final day in likely) _addDays(next.start, day - 1),
  ];
  final future = dates.where((d) => _between(today, d) > 0).toList()..sort();
  return CycleLikelihood(
    dates: dates,
    todayCycleDay: todayCycleDay,
    today: likely.contains(todayCycleDay),
    next: future.firstOrNull,
  );
}

/// The pain logged (`painSummary`); `null` without any.
class CyclePain {
  const CyclePain({
    required this.currentDays,
    this.avgDaysPerCycle,
    this.avgIntensity,
  });

  /// Days with pain in the current cycle up to today.
  final int currentDays;

  /// Over the cycles before it.
  final double? avgDaysPerCycle;
  final double? avgIntensity;
}

Map<String, int?> _painEntries(CycleDay day) => {
  for (final MapEntry(:key, :value) in cycleSymptomEntries(day).entries)
    if (cyclePainSymptoms.contains(key)) key: value,
};

CyclePain? cyclePainSummary(
  List<CycleDay> days,
  List<CyclePeriod> periods,
  CycleSettings settings,
  String today,
) {
  if (!days.any((day) => _painEntries(day).isNotEmpty)) return null;
  final spans = _spans(periods, settings, today);
  final painDays = [for (final _ in spans) <String>{}];
  final strengths = <int>[];
  for (final day in days) {
    final entries = _painEntries(day);
    if (entries.isEmpty) continue;
    strengths.addAll(entries.values.nonNulls);
    final index = spans.indexWhere((s) => s.holds(day.date));
    if (index >= 0) painDays[index].add(day.date);
  }
  final current = painDays.isEmpty
      ? 0
      : painDays.last.where((d) => _between(d, today) >= 0).length;
  final past = [
    for (final set in painDays.take(math.max(0, painDays.length - 1)))
      set.length,
  ];
  return CyclePain(
    currentDays: current,
    avgDaysPerCycle: past.isEmpty ? null : _mean(past),
    avgIntensity: _mean(strengths),
  );
}

/// The cycle day a pain symptom is strongest by the past cycles
/// (`peakPainDay`): from two cycles and an average strength of 2.
typedef CyclePeakPain = ({
  int cycleDay,
  String symptom,
  double avgIntensity,
  int cycles,
});

CyclePeakPain? cyclePeakPainDay(
  List<CycleDay> days,
  List<CyclePeriod> periods,
  CycleSettings settings,
  String today,
) {
  final all = _spans(periods, settings, today);
  if (all.length - 1 < 2) return null;
  final past = all.sublist(0, all.length - 1);
  final strengths = <String, List<int>>{};
  final cycles = <String, Set<int>>{};
  var maxDay = 0;
  for (final day in days) {
    final index = past.indexWhere((s) => s.holds(day.date));
    if (index < 0) continue;
    final cycleDay = _between(past[index].start, day.date) + 1;
    maxDay = math.max(maxDay, cycleDay);
    for (final MapEntry(:key, :value) in cycleSymptomEntries(day).entries) {
      if (!cyclePainSymptoms.contains(key) || value == null) continue;
      (strengths['$key|$cycleDay'] ??= []).add(value);
      (cycles['$key|$cycleDay'] ??= {}).add(index);
    }
  }
  CyclePeakPain? best;
  for (var cycleDay = 1; cycleDay <= maxDay; cycleDay++) {
    for (final symptom in cyclePainSymptoms) {
      final seen = cycles['$symptom|$cycleDay'];
      if (seen == null || seen.length < 2) continue;
      final avg = _mean(strengths['$symptom|$cycleDay']!)!;
      if (avg < 2) continue;
      if (best == null || avg > best.avgIntensity) {
        best = (
          cycleDay: cycleDay,
          symptom: symptom,
          avgIntensity: avg,
          cycles: seen.length,
        );
      }
    }
  }
  return best;
}

/// The bleeding logged in a period (`periodFlowStats`): the strongest,
/// the sum of the ranks (1 spotting to 4 heavy) and the days.
typedef CycleFlowStats = ({String heaviest, int load, int days});

CycleFlowStats? cycleFlowStats(
  CyclePeriod period,
  List<CycleDay> days,
  int avgPeriod,
) {
  final (from, to) = cyclePeriodRange(period, avgPeriod);
  var rank = 0;
  var load = 0;
  var logged = 0;
  for (final day in days) {
    final flow = day.flow;
    if (flow == null) continue;
    if (_between(from, day.date) < 0 || _between(day.date, to) < 0) continue;
    logged++;
    final level = cycleFlows.indexOf(flow) + 1;
    load += level;
    rank = math.max(rank, level);
  }
  return logged == 0
      ? null
      : (heaviest: cycleFlows[rank - 1], load: load, days: logged);
}

/// Why the last five ended periods may be worth a doctor's word
/// (`heavyBleedingSignal`).
enum CycleBleeding { heavy, long }

CycleBleeding? cycleBleedingSignal(
  List<CyclePeriod> periods,
  List<CycleDay> days,
) {
  final ended = _ascending(periods).where((p) => p.end != null).toList();
  final last = ended.sublist(math.max(0, ended.length - 5));
  if (last.isEmpty) return null;
  final heavy = last
      .where((p) => cycleFlowStats(p, days, 5)?.heaviest == 'heavy')
      .length;
  if (heavy >= 3) return CycleBleeding.heavy;
  if (last.any((p) => p.length! > 7)) return CycleBleeding.long;
  return null;
}

/// The days before the next period the logged symptoms usually come
/// (`pmsWindow`); never in pregnancy or with the window switched off.
typedef CyclePms = ({String start, String end, List<String> symptoms});

CyclePms? cyclePmsWindow(
  List<CycleDay> days,
  List<CyclePeriod> periods,
  CycleSettings settings,
  String today,
) {
  if (!settings.showPms) return null;
  if (cyclePregnancy(settings, today).active) return null;
  final forecast = cycleForecast(periods, settings, today, days);
  final next = forecast.nextStart;
  if (!forecast.hasData || next == null) return null;
  final before = <String, int>{};
  for (final symptom in cycleSymptoms) {
    final typical = cycleSymptomPattern(
      days,
      periods,
      settings,
      symptom,
      today,
    ).daysBeforePeriod;
    if (typical != null) before[symptom] = typical;
  }
  if (before.isEmpty) return null;
  final least = math.max(2, before.values.reduce(math.min));
  final most = math.max(before.values.reduce(math.max), least);
  return (
    start: _addDays(next, -most),
    end: _addDays(next, -least),
    symptoms: before.keys.toList(),
  );
}

/// All basal temperatures in °C by date (`bbtSeries`).
List<({String date, double celsius})> cycleTemperatures(List<CycleDay> days) {
  final out = [
    for (final day in days)
      if (day.basalTemp case final double t)
        (
          date: day.date,
          celsius: day.basalTempUnit == 'f' ? (t - 32) * 5 / 9 : t,
        ),
  ];
  mergeSort(out, compare: (a, b) => a.date.compareTo(b.date));
  return out;
}

/// What the today card may say from the trends, worked out once: the
/// strongest pain day, each symptom's likely days and the PMS window.
class CycleSigns {
  CycleSigns._(this.today, this.peakPain, this.likelihoods, this.pms);

  factory CycleSigns.of(
    List<CycleDay> days,
    List<CyclePeriod> periods,
    CycleSettings settings,
    String today,
  ) => CycleSigns._(today, cyclePeakPainDay(days, periods, settings, today), {
    for (final symptom in cycleSymptoms)
      symptom: cycleSymptomLikelihood(days, periods, settings, symptom, today),
  }, cyclePmsWindow(days, periods, settings, today));

  final String today;
  final CyclePeakPain? peakPain;

  /// In the order of [cycleSymptoms].
  final Map<String, CycleLikelihood> likelihoods;
  final CyclePms? pms;
}

/// The symptoms whose pattern is worth picking in the month: three cycles
/// or more and come up at least once (`symptomLikelihoodMarkup`).
List<String> cyclePatternSymptoms(
  List<CycleDay> days,
  List<CyclePeriod> periods,
  CycleSettings settings,
  String today,
) => [
  for (final symptom in cycleSymptoms)
    if (cycleSymptomPattern(days, periods, settings, symptom, today)
        case final p when p.total >= cycleMinHistoryGaps && p.occurred > 0)
      symptom,
];
