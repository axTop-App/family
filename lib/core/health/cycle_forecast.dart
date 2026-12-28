import 'dart:math' as math;

import 'cycle.dart';

// The forecast of the web app (`public/utils/health-cycle.js`), carried
// over rule for rule: the cycle's statistics, the next period, ovulation
// and the fertile window by the calendar method, a rise of the basal
// temperature that confirms ovulation, pregnancy, the month's phases and
// the ring. test/health/cycle_reference.json holds what the web app's own
// code gives for the same histories (tool/cycle_reference.mjs).

const _defaultCycle = 28;
const _defaultPeriod = 5;
const _defaultLuteal = 14;
const _fertileWindowDays = 6;
const _maxHistory = 6;

/// From this many gaps between periods on, their mean counts.
const cycleMinHistoryGaps = 3;
const _gestationDays = 280;
const _plausibleGapMin = 10;
const _plausibleGapMax = 90;
const _longGapMax = 365;
const _tempShiftC = 0.2;
const _tempBaseline = 6;
const _tempSustained = 3;

/// The methods of contraception that pause the fertile window.
const cycleHormonalContraception = {
  'pill',
  'hormonal_iud',
  'implant',
  'injection',
  'patch',
  'ring',
};

/// All methods the server takes, in the web app's order.
const cycleContraception = [
  'none',
  'pill',
  'hormonal_iud',
  'copper_iud',
  'implant',
  'injection',
  'patch',
  'ring',
  'condom',
  'other',
];

enum CyclePhase { menstruation, follicular, fertile, ovulation, luteal }

/// Where the length of a cycle comes from.
enum CycleSource { settings, history, insufficientHistory, defaults }

String _addDays(String key, int days) =>
    cycleKey(cycleDay(key)!.add(Duration(days: days)));

int _between(String from, String to) => cycleDaysBetween(from, to);

int? _clamp(num? value, int low, int high) =>
    value == null ? null : math.min(high, math.max(low, value.round()));

/// The mean as the web app takes it: summed from the first, then divided.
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

class CycleStats {
  const CycleStats({
    required this.count,
    required this.avgCycle,
    required this.avgPeriod,
    required this.lutealLength,
    required this.minCycle,
    required this.maxCycle,
    required this.variation,
    required this.regular,
    required this.trackFertility,
    required this.excludedGaps,
    required this.plausibleGapCount,
    required this.source,
  });

  final int count;
  final int avgCycle;
  final int avgPeriod;
  final int lutealLength;
  final int? minCycle;
  final int? maxCycle;
  final int? variation;

  /// `null` with fewer than two gaps and in perimenopause mode.
  final bool? regular;
  final bool trackFertility;
  final int excludedGaps;
  final int plausibleGapCount;
  final CycleSource source;
}

/// The statistics of the history (`cycleStats`): the person's settings come
/// first, then the mean of the last six plausible gaps once there are
/// three, then the defaults.
CycleStats cycleStats(
  List<CyclePeriod> periods,
  CycleSettings settings,
  String today,
) {
  final asc = _ascending(periods);
  final plausible = <int>[];
  final long = <int>[];
  final chronological = <int>[];
  var excluded = 0;
  var raw = 0;
  for (var i = 1; i < asc.length; i++) {
    final before = asc[i - 1].start;
    final start = asc[i].start;
    final gap = _between(before, start);
    if (gap <= 0) continue;
    raw++;
    final future = _between(today, before) > 0 || _between(today, start) > 0;
    if (future || gap < _plausibleGapMin || gap > _longGapMax) {
      excluded++;
      continue;
    }
    if (gap > _plausibleGapMax) {
      long.add(gap);
    } else {
      plausible.add(gap);
    }
    chronological.add(gap);
  }
  // Long gaps count only where the plausible ones alone are too few.
  final rescue =
      plausible.length < cycleMinHistoryGaps &&
      plausible.length + long.length >= cycleMinHistoryGaps;
  final all = rescue ? chronological : plausible;
  final gaps = all.length > _maxHistory
      ? all.sublist(all.length - _maxHistory)
      : all;
  final allLengths = [
    for (final period in asc)
      if (period.length case final int n when n > 0 && n <= 15) n,
  ];
  final lengths = allLengths.length > _maxHistory
      ? allLengths.sublist(allLengths.length - _maxHistory)
      : allLengths;
  final derivedCycle = gaps.length >= cycleMinHistoryGaps
      ? _clamp(_mean(gaps), 15, 60)
      : null;
  final derivedPeriod = lengths.length >= cycleMinHistoryGaps
      ? _clamp(_mean(lengths), 1, 15)
      : null;
  final settingCycle = _clamp(settings.cycleLength, 15, 60);
  final settingPeriod = _clamp(settings.periodLength, 1, 15);
  final luteal = _clamp(settings.lutealLength, 8, 18) ?? _defaultLuteal;
  final minCycle = gaps.isEmpty ? null : gaps.reduce(math.min);
  final maxCycle = gaps.isEmpty ? null : gaps.reduce(math.max);
  final variation = minCycle == null ? null : maxCycle! - minCycle;
  return CycleStats(
    count: asc.length,
    avgCycle: settingCycle ?? derivedCycle ?? _defaultCycle,
    avgPeriod: settingPeriod ?? derivedPeriod ?? _defaultPeriod,
    lutealLength: luteal,
    minCycle: minCycle,
    maxCycle: maxCycle,
    variation: variation,
    regular: settings.perimenopause || gaps.length < 2 ? null : variation! <= 7,
    trackFertility: settings.trackFertility,
    excludedGaps: excluded + (rescue ? 0 : long.length),
    plausibleGapCount: gaps.length,
    source: settingCycle != null
        ? CycleSource.settings
        : derivedCycle != null
        ? CycleSource.history
        : raw > 0
        ? CycleSource.insufficientHistory
        : CycleSource.defaults,
  );
}

class CyclePregnancy {
  const CyclePregnancy({
    required this.active,
    this.dueDate,
    this.daysUntilDue,
    this.gestationalDays,
  });

  final bool active;

  /// `YYYY-MM-DD`.
  final String? dueDate;
  bool get hasDue => dueDate != null;

  /// Only while active with a due date.
  final int? daysUntilDue;
  final int? gestationalDays;

  int? get weeks => gestationalDays == null ? null : gestationalDays! ~/ 7;
  int? get days => gestationalDays == null ? null : gestationalDays! % 7;
  int? get trimester => switch (weeks) {
    null => null,
    final w when w < 14 => 1,
    final w when w < 28 => 2,
    _ => 3,
  };
  bool get overdue => (daysUntilDue ?? 0) < 0;
  double? get progress => gestationalDays == null
      ? null
      : math.max(0, math.min(1, gestationalDays! / _gestationDays));

  /// The first day of the last period before it, by Naegele's rule.
  String? get lastPeriod =>
      dueDate == null || !active ? null : _addDays(dueDate!, -_gestationDays);
}

/// The pregnancy by the due date (`pregnancyInfo`).
CyclePregnancy cyclePregnancy(CycleSettings settings, String today) {
  final due = settings.pregnancyDueDate;
  if (!settings.pregnancyMode || due == null) {
    return CyclePregnancy(active: settings.pregnancyMode, dueDate: due);
  }
  final until = _between(today, due);
  return CyclePregnancy(
    active: true,
    dueDate: due,
    daysUntilDue: until,
    gestationalDays: math.max(
      0,
      math.min(_gestationDays, _gestationDays - until),
    ),
  );
}

double _celsius(double value, String? unit) =>
    unit == 'f' ? (value - 32) * 5 / 9 : value;

/// The first day of a rise of the basal temperature since [cycleStart]
/// that confirms ovulation (`detectTemperatureShift`): at least 0.2 °C over
/// the mean of the six readings before, and held for three readings.
String? cycleTemperatureShift(List<CycleDay> days, String cycleStart) {
  final readings = [
    for (final day in days)
      if (day.basalTemp case final double temp
          when day.date.compareTo(cycleStart) >= 0)
        (day.date, _celsius(temp, day.basalTempUnit)),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  if (readings.length < _tempBaseline + _tempSustained) return null;
  for (var i = _tempBaseline; i <= readings.length - _tempSustained; i++) {
    final baseline = _mean([
      for (final reading in readings.sublist(i - _tempBaseline, i)) reading.$2,
    ])!;
    final threshold = baseline + _tempShiftC;
    final held = readings
        .sublist(i, i + _tempSustained)
        .every((reading) => reading.$2 >= threshold);
    if (held) return readings[i].$1;
  }
  return null;
}

bool cycleSuppressesFertility(CycleSettings settings) =>
    cycleHormonalContraception.contains(settings.contraception);

/// The latest start that is not in the future, else the latest of all.
String _anchor(List<CyclePeriod> asc, String today) {
  final past = [
    for (final period in asc)
      if (_between(period.start, today) >= 0) period,
  ];
  return (past.isNotEmpty ? past.last : asc.last).start;
}

/// Where the cycle stands and what comes next (`predictCycle`).
class CycleForecast {
  const CycleForecast({
    required this.hasData,
    required this.isPregnant,
    required this.pregnancy,
    required this.stats,
    required this.trackFertility,
    required this.fertilitySuppressed,
    this.lastStart,
    this.cycleDay,
    this.nextStart,
    this.daysUntilNext,
    this.ovulationDate,
    this.ovulationConfirmed = false,
    this.fertileStart,
    this.fertileEnd,
    this.daysUntilOvulation,
    this.phase,
    this.inLoggedPeriod = false,
    this.perimenopause = false,
    this.nextStartRange,
  });

  final bool hasData;
  final bool isPregnant;
  final CyclePregnancy pregnancy;
  final CycleStats stats;
  final bool trackFertility;

  /// Whether a hormonal contraception pauses the fertile window.
  final bool fertilitySuppressed;
  final String? lastStart;

  /// Day 1 is the first day of the period.
  final int? cycleDay;
  final String? nextStart;
  final int? daysUntilNext;
  final String? ovulationDate;
  final bool ovulationConfirmed;
  final String? fertileStart;
  final String? fertileEnd;
  final int? daysUntilOvulation;
  final CyclePhase? phase;
  final bool inLoggedPeriod;
  final bool perimenopause;

  /// In perimenopause mode with enough history: the earliest and the
  /// latest likely start of the next period.
  final (String, String)? nextStartRange;

  bool get isOverdue => (daysUntilNext ?? 0) < 0;
  int get avgCycle => stats.avgCycle;
  int get avgPeriod => stats.avgPeriod;
  int get lutealLength => stats.lutealLength;
}

CycleForecast cycleForecast(
  List<CyclePeriod> periods,
  CycleSettings settings,
  String today, [
  List<CycleDay> days = const [],
]) {
  final asc = _ascending(periods);
  final stats = cycleStats(asc, settings, today);
  final pregnancy = cyclePregnancy(settings, today);
  final suppressed = cycleSuppressesFertility(settings);
  if (pregnancy.active) {
    return CycleForecast(
      hasData: asc.isNotEmpty,
      isPregnant: true,
      pregnancy: pregnancy,
      stats: stats,
      trackFertility: false,
      fertilitySuppressed: suppressed,
    );
  }
  final trackFertility = stats.trackFertility && !suppressed;
  if (asc.isEmpty) {
    return CycleForecast(
      hasData: false,
      isPregnant: false,
      pregnancy: pregnancy,
      stats: stats,
      trackFertility: trackFertility,
      fertilitySuppressed: suppressed,
    );
  }
  final lastStart = _anchor(asc, today);
  final cycleDay = _between(lastStart, today) + 1;
  final nextStart = _addDays(lastStart, stats.avgCycle);
  final daysUntilNext = _between(today, nextStart);
  final inLoggedPeriod = cycleInPeriod(today, asc, stats.avgPeriod);
  var ovulation = _addDays(nextStart, -stats.lutealLength);
  var confirmed = false;
  if (trackFertility) {
    final shift = cycleTemperatureShift(days, lastStart);
    if (shift != null) {
      ovulation = shift;
      confirmed = true;
    }
  }
  final fertileStart = _addDays(ovulation, -(_fertileWindowDays - 1));
  final CyclePhase phase;
  if (inLoggedPeriod || (cycleDay >= 1 && cycleDay <= stats.avgPeriod)) {
    phase = CyclePhase.menstruation;
  } else if (trackFertility && _between(today, ovulation) == 0) {
    phase = CyclePhase.ovulation;
  } else if (trackFertility &&
      _between(fertileStart, today) >= 0 &&
      _between(today, ovulation) >= 0) {
    phase = CyclePhase.fertile;
  } else if (_between(ovulation, today) > 0) {
    phase = CyclePhase.luteal;
  } else {
    phase = CyclePhase.follicular;
  }
  final range =
      settings.perimenopause && stats.plausibleGapCount >= cycleMinHistoryGaps
      ? (
          _addDays(lastStart, stats.minCycle!),
          _addDays(lastStart, stats.maxCycle!),
        )
      : null;
  return CycleForecast(
    hasData: true,
    isPregnant: false,
    pregnancy: pregnancy,
    stats: stats,
    trackFertility: trackFertility,
    fertilitySuppressed: suppressed,
    lastStart: lastStart,
    cycleDay: cycleDay,
    nextStart: nextStart,
    daysUntilNext: daysUntilNext,
    ovulationDate: trackFertility ? ovulation : null,
    ovulationConfirmed: trackFertility && confirmed,
    fertileStart: trackFertility ? fertileStart : null,
    fertileEnd: trackFertility ? ovulation : null,
    daysUntilOvulation: trackFertility ? _between(today, ovulation) : null,
    phase: phase,
    inLoggedPeriod: inLoggedPeriod,
    perimenopause: settings.perimenopause,
    nextStartRange: range,
  );
}

/// A period to come by the calendar method.
class CycleProjection {
  const CycleProjection({
    required this.start,
    required this.end,
    required this.ovulation,
    required this.fertileStart,
  });

  final String start;
  final String end;
  final String ovulation;
  final String fertileStart;
  String get fertileEnd => ovulation;
}

/// The next three cycles (`projectFutureCycles`); none while pregnant or
/// without history.
List<CycleProjection> cycleProjection(
  List<CyclePeriod> periods,
  CycleSettings settings,
  String today,
) {
  final asc = _ascending(periods);
  if (asc.isEmpty || cyclePregnancy(settings, today).active) return const [];
  final stats = cycleStats(asc, settings, today);
  final lastStart = _anchor(asc, today);
  return [
    for (var k = 1; k <= 3; k++)
      () {
        final start = _addDays(lastStart, stats.avgCycle * k);
        final ovulation = _addDays(start, -stats.lutealLength);
        return CycleProjection(
          start: start,
          end: _addDays(start, stats.avgPeriod - 1),
          ovulation: ovulation,
          fertileStart: _addDays(ovulation, -(_fertileWindowDays - 1)),
        );
      }(),
  ];
}

/// The phase of a day in the month (`buildCycleCalendar`).
class CycleCell {
  const CycleCell(this.phase, {this.predicted = false, this.confirmed = false});

  final CyclePhase? phase;

  /// Forecast rather than logged.
  final bool predicted;

  /// Ovulation confirmed by the basal temperature.
  final bool confirmed;
}

/// Gives each day its phase: logged periods, the three periods to come,
/// the current fertile window as [cycleForecast] has it (with a confirmed
/// ovulation) and the later ones by the calendar method.
class CycleCalendarPlan {
  CycleCalendarPlan({
    required List<CyclePeriod> periods,
    required List<CycleDay> days,
    required CycleSettings settings,
    required String today,
  }) : _periods = _ascending(periods),
       _avgPeriod = cycleStats(periods, settings, today).avgPeriod,
       _projected = cycleProjection(periods, settings, today),
       forecast = cycleForecast(periods, settings, today, days);

  final List<CyclePeriod> _periods;
  final int _avgPeriod;
  final List<CycleProjection> _projected;
  final CycleForecast forecast;

  CycleCell cell(String key) {
    if (cycleInPeriod(key, _periods, _avgPeriod)) {
      return const CycleCell(CyclePhase.menstruation);
    }
    for (final c in _projected) {
      if (_between(c.start, key) >= 0 && _between(key, c.end) >= 0) {
        return const CycleCell(CyclePhase.menstruation, predicted: true);
      }
    }
    if (!forecast.trackFertility) return const CycleCell(null);
    final start = forecast.fertileStart;
    final end = forecast.fertileEnd;
    if (start != null &&
        end != null &&
        _between(start, key) >= 0 &&
        _between(key, end) >= 0) {
      final confirmed = forecast.ovulationConfirmed;
      return CycleCell(
        _between(forecast.ovulationDate!, key) == 0
            ? CyclePhase.ovulation
            : CyclePhase.fertile,
        predicted: !confirmed,
        confirmed: confirmed,
      );
    }
    for (final c in _projected.skip(1)) {
      if (_between(c.ovulation, key) == 0) {
        return const CycleCell(CyclePhase.ovulation, predicted: true);
      }
      if (_between(c.fertileStart, key) >= 0 &&
          _between(key, c.fertileEnd) >= 0) {
        return const CycleCell(CyclePhase.fertile, predicted: true);
      }
    }
    return const CycleCell(null);
  }
}

/// A stretch of the ring, as fractions of the cycle from its first day.
typedef CycleArc = ({CyclePhase phase, double start, double end});

class CycleRing {
  const CycleRing({
    required this.total,
    required this.arcs,
    required this.ovulationAt,
    required this.todayAt,
    required this.ovulationConfirmed,
  });

  final int total;
  final List<CycleArc> arcs;
  final double? ovulationAt;
  final double todayAt;
  final bool ovulationConfirmed;
}

/// The ring of the forecast (`cycleRing`); `null` without history and
/// while pregnant.
CycleRing? cycleRing(CycleForecast forecast) {
  if (!forecast.hasData || forecast.isPregnant) return null;
  final total = forecast.avgCycle;
  CycleArc arc(CyclePhase phase, int from, int to) => (
    phase: phase,
    start: math.max(0, (from - 1) / total).toDouble(),
    end: math.min(1, to / total).toDouble(),
  );
  final arcs = <CycleArc>[arc(CyclePhase.menstruation, 1, forecast.avgPeriod)];
  double? ovulationAt;
  if (forecast.trackFertility) {
    var day = total - forecast.lutealLength;
    if (forecast.ovulationConfirmed &&
        forecast.lastStart != null &&
        forecast.ovulationDate != null) {
      day = _between(forecast.lastStart!, forecast.ovulationDate!) + 1;
    }
    final fertile = arc(
      CyclePhase.fertile,
      day - (_fertileWindowDays - 1),
      day,
    );
    if (fertile.end > fertile.start) arcs.add(fertile);
    arcs.add(arc(CyclePhase.ovulation, day, day));
    ovulationAt = (day - 0.5) / total;
  }
  final today = math.min(math.max(forecast.cycleDay!, 1), total);
  return CycleRing(
    total: total,
    arcs: arcs,
    ovulationAt: ovulationAt,
    todayAt: (today - 0.5) / total,
    ovulationConfirmed: forecast.ovulationConfirmed,
  );
}
