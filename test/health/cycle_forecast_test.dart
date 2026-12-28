import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/health/cycle.dart';
import 'package:yuvomi_mobile/core/health/cycle_forecast.dart';

/// The forecast against what the web app's own code gives for the same
/// histories: test/health/cycle_reference.json, written by
/// tool/cycle_reference.mjs from public/utils/health-cycle.js.
void main() {
  final reference = jsonDecode(
    File('test/health/cycle_reference.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final histories = reference['histories'] as Map<String, dynamic>;
  final allSettings = reference['settings'] as Map<String, dynamic>;
  final cases = (reference['cases'] as List).cast<Map<String, dynamic>>();

  List<CyclePeriod> periodsOf(String name) => [
    for (final row
        in (histories[name] as Map<String, dynamic>)['periods'] as List)
      CyclePeriod.of({...row as Map, 'user_id': 1})!,
  ];
  List<CycleDay> daysOf(String name) => [
    for (final row in (histories[name] as Map<String, dynamic>)['logs'] as List)
      CycleDay.of({...row as Map, 'user_id': 1})!,
  ];

  String? phaseName(CyclePhase? phase) => phase?.name;
  String sourceName(CycleSource source) => switch (source) {
    CycleSource.settings => 'settings',
    CycleSource.history => 'history',
    CycleSource.insufficientHistory => 'insufficient_history',
    CycleSource.defaults => 'default',
  };

  test('the reference covers what the forecast can say', () {
    expect(cases.length, greaterThan(500));
    final phases = {for (final c in cases) c['prediction']['phase']};
    expect(
      phases,
      containsAll(<String?>[
        'menstruation',
        'follicular',
        'fertile',
        'ovulation',
        'luteal',
        null,
      ]),
    );
    expect(
      cases.where((c) => c['prediction']['ovulationConfirmed'] == true),
      isNotEmpty,
    );
    expect(
      cases.where((c) => c['prediction']['nextStartRange'] != null),
      isNotEmpty,
    );
  });

  test('statistics, pregnancy, forecast, ring, projection and month are '
      'those of the web app', () {
    final wrong = <String>[];
    void same(String what, Object? got, Object? want) {
      final equal = got is double && want is num
          ? (got - want).abs() < 1e-12
          : got == want;
      if (!equal) wrong.add('$what: $got, web app $want');
    }

    for (final c in cases) {
      final name = '${c['history']}/${c['setting']}/${c['today']}';
      final periods = periodsOf(c['history'] as String);
      final days = daysOf(c['history'] as String);
      final settings = CycleSettings.of(allSettings[c['setting']]);
      final today = c['today'] as String;

      final stats = cycleStats(periods, settings, today);
      final s = c['stats'] as Map<String, dynamic>;
      same('$name stats.count', stats.count, s['count']);
      same('$name stats.avgCycle', stats.avgCycle, s['avgCycle']);
      same('$name stats.avgPeriod', stats.avgPeriod, s['avgPeriod']);
      same('$name stats.luteal', stats.lutealLength, s['lutealLength']);
      same('$name stats.minCycle', stats.minCycle, s['minCycle']);
      same('$name stats.maxCycle', stats.maxCycle, s['maxCycle']);
      same('$name stats.variation', stats.variation, s['variation']);
      same('$name stats.regular', stats.regular, s['regular']);
      same('$name stats.fertility', stats.trackFertility, s['trackFertility']);
      same('$name stats.excluded', stats.excludedGaps, s['excludedGaps']);
      same(
        '$name stats.plausible',
        stats.plausibleGapCount,
        s['plausibleGapCount'],
      );
      same('$name stats.source', sourceName(stats.source), s['source']);

      final pregnancy = cyclePregnancy(settings, today);
      final p = c['pregnancy'] as Map<String, dynamic>;
      same('$name pregnancy.active', pregnancy.active, p['active']);
      same('$name pregnancy.due', pregnancy.dueDate, p['dueDate']);
      same('$name pregnancy.hasDue', pregnancy.hasDue, p['hasDue']);
      if (p.containsKey('gestationalDays')) {
        same('$name pregnancy.lmp', pregnancy.lastPeriod, p['lmpDate']);
        same(
          '$name pregnancy.until',
          pregnancy.daysUntilDue,
          p['daysUntilDue'],
        );
        same(
          '$name pregnancy.days',
          pregnancy.gestationalDays,
          p['gestationalDays'],
        );
        same('$name pregnancy.weeks', pregnancy.weeks, p['gestWeeks']);
        same('$name pregnancy.dayOfWeek', pregnancy.days, p['gestDays']);
        same('$name pregnancy.trimester', pregnancy.trimester, p['trimester']);
        same('$name pregnancy.overdue', pregnancy.overdue, p['overdue']);
        same('$name pregnancy.progress', pregnancy.progress, p['progress']);
      }

      final forecast = cycleForecast(periods, settings, today, days);
      final f = c['prediction'] as Map<String, dynamic>;
      same('$name hasData', forecast.hasData, f['hasData']);
      same('$name isPregnant', forecast.isPregnant, f['isPregnant']);
      same(
        '$name trackFertility',
        forecast.trackFertility,
        f['trackFertility'],
      );
      same(
        '$name suppressed',
        forecast.fertilitySuppressed ? 'contraception' : null,
        f['fertilitySuppressed'],
      );
      if (f.containsKey('nextStart')) {
        same('$name lastStart', forecast.lastStart, f['lastStart']);
        same('$name cycleDay', forecast.cycleDay, f['cycleDay']);
        same('$name avgCycle', forecast.avgCycle, f['avgCycle']);
        same('$name avgPeriod', forecast.avgPeriod, f['avgPeriod']);
        same('$name luteal', forecast.lutealLength, f['lutealLength']);
        same('$name nextStart', forecast.nextStart, f['nextStart']);
        same('$name daysUntilNext', forecast.daysUntilNext, f['daysUntilNext']);
        same('$name ovulation', forecast.ovulationDate, f['ovulationDate']);
        same(
          '$name confirmed',
          forecast.ovulationConfirmed,
          f['ovulationConfirmed'],
        );
        same('$name fertileStart', forecast.fertileStart, f['fertileStart']);
        same('$name fertileEnd', forecast.fertileEnd, f['fertileEnd']);
        same(
          '$name untilOvulation',
          forecast.daysUntilOvulation,
          f['daysUntilOvulation'],
        );
        same('$name phase', phaseName(forecast.phase), f['phase']);
        same('$name inLogged', forecast.inLoggedPeriod, f['inLoggedPeriod']);
        same('$name overdue', forecast.isOverdue, f['isPredictedOverdue']);
        same('$name peri', forecast.perimenopause, f['perimenopause']);
        final range = f['nextStartRange'] as Map<String, dynamic>?;
        same('$name range', forecast.nextStartRange?.$1, range?['min']);
        same('$name range', forecast.nextStartRange?.$2, range?['max']);
      }

      final ring = cycleRing(forecast);
      final r = c['ring'] as Map<String, dynamic>?;
      same('$name ring', ring == null, r == null);
      if (ring != null && r != null) {
        same('$name ring.total', ring.total, r['total']);
        same('$name ring.ovulation', ring.ovulationAt, r['ovulationFrac']);
        same('$name ring.today', ring.todayAt, r['currentFrac']);
        same(
          '$name ring.confirmed',
          ring.ovulationConfirmed,
          r['ovulationConfirmed'],
        );
        final segments = (r['segments'] as List).cast<Map<String, dynamic>>();
        same('$name ring.arcs', ring.arcs.length, segments.length);
        for (final (i, arc) in ring.arcs.indexed.take(segments.length)) {
          same('$name ring.$i.phase', arc.phase.name, segments[i]['phase']);
          same('$name ring.$i.start', arc.start, segments[i]['start']);
          same('$name ring.$i.end', arc.end, segments[i]['end']);
        }
      }

      final projected = cycleProjection(periods, settings, today);
      final want = (c['projected'] as List).cast<Map<String, dynamic>>();
      same('$name projected', projected.length, want.length);
      for (final (i, cycle) in projected.indexed.take(want.length)) {
        same(
          '$name projected.$i',
          [
            cycle.start,
            cycle.end,
            cycle.ovulation,
            cycle.fertileStart,
            cycle.fertileEnd,
          ].join(' '),
          [
            for (final key in [
              'start',
              'end',
              'ovulation',
              'fertileStart',
              'fertileEnd',
            ])
              want[i][key],
          ].join(' '),
        );
      }

      final plan = CycleCalendarPlan(
        periods: periods,
        days: days,
        settings: settings,
        today: today,
      );
      final byDate = {for (final day in days) day.date: day};
      for (final month
          in (c['calendars'] as List).cast<Map<String, dynamic>>()) {
        final anchor = cycleDay(month['anchor'] as String)!;
        final keys = cycleMonthDays(anchor);
        final cells = (month['cells'] as List).cast<List>();
        same('$name month ${month['anchor']}', keys.length, cells.length);
        for (final (i, key) in keys.indexed) {
          final want = cells[i];
          final cell = plan.cell(key);
          same('$name ${want[0]} key', key, want[0]);
          same('$name $key phase', phaseName(cell.phase), want[1]);
          same('$name $key predicted', cell.predicted, want[2]);
          same('$name $key confirmed', cell.confirmed, want[3]);
          same('$name $key entry', byDate[key]?.hasEntry ?? false, want[4]);
          same('$name $key flow', byDate[key]?.flow, want[5]);
        }
      }
    }
    expect(wrong.take(20).toList(), isEmpty, reason: '${wrong.length} differ');
  });
}
