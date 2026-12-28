import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/health/cycle.dart';
import 'package:yuvomi_mobile/core/health/cycle_forecast.dart';
import 'package:yuvomi_mobile/core/health/cycle_trends.dart';

/// The trends against what the web app's own code gives for the same
/// histories (the `trends` of test/health/cycle_reference.json).
void main() {
  final reference = jsonDecode(
    File('test/health/cycle_reference.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final histories = reference['histories'] as Map<String, dynamic>;
  final allSettings = reference['settings'] as Map<String, dynamic>;
  final cases = (reference['trends'] as List).cast<Map<String, dynamic>>();

  List<CyclePeriod> periodsOf(String name) => [
    for (final row
        in (histories[name] as Map<String, dynamic>)['periods'] as List)
      CyclePeriod.of({...row as Map, 'user_id': 1})!,
  ];
  List<CycleDay> daysOf(String name) => [
    for (final row in (histories[name] as Map<String, dynamic>)['logs'] as List)
      CycleDay.of({...row as Map, 'user_id': 1})!,
  ];
  Map<String, Object?> frequency(CycleFrequency f) => {
    'key': f.key,
    'menstruation': f.menstruation,
    'luteal': f.luteal,
    'other': f.other,
    'total': f.total,
    'avgIntensity': f.avgIntensity,
  };
  String? bucket(CycleBucket? b) => b?.name;

  test('the reference covers what the trends can say', () {
    expect(cases.length, greaterThan(100));
    expect(cases.where((c) => c['pms'] != null), isNotEmpty);
    expect(cases.where((c) => c['peakPain'] != null), isNotEmpty);
    expect({for (final c in cases) c['heavy']}, {false, 'heavy', 'long'});
    expect(
      cases.where(
        (c) => (c['perSymptom'] as Map).values.any(
          (s) => s['likelihood']['isLikelyToday'] == true,
        ),
      ),
      isNotEmpty,
    );
  });

  test('every trend is that of the web app', () {
    final wrong = <String>[];
    void same(String what, Object? got, Object? want) {
      final g = jsonEncode(got);
      final w = jsonEncode(want);
      if (g == w) return;
      // Doubles the web app writes as whole numbers.
      if (jsonDecode(g) is num && jsonDecode(w) is num) {
        if (((jsonDecode(g) as num) - (jsonDecode(w) as num)).abs() < 1e-12) {
          return;
        }
      }
      wrong.add('$what: $g, web app $w');
    }

    Object? deep(Object? value) => switch (value) {
      final double d when d == d.roundToDouble() => d.toInt(),
      final List list => [for (final v in list) deep(v)],
      final Map map => {
        for (final MapEntry(:key, :value) in map.entries) key: deep(value),
      },
      _ => value,
    };

    for (final c in cases) {
      final name = '${c['history']}/${c['setting']}/${c['today']}';
      final periods = periodsOf(c['history'] as String);
      final days = daysOf(c['history'] as String);
      final settings = CycleSettings.of(allSettings[c['setting']]);
      final today = c['today'] as String;
      final avgPeriod = cycleStats(periods, settings, today).avgPeriod;

      same('$name lengthTrend', [
        for (final e in cycleLengthTrend(periods))
          {'date': e.date, 'days': e.days},
      ], c['lengthTrend']);
      same(
        '$name symptoms',
        deep([
          for (final f in cycleSymptomFrequency(days, periods, settings, today))
            frequency(f),
        ]),
        deep(c['symptoms']),
      );
      same(
        '$name feelings',
        deep([
          for (final f in cycleFeelingFrequency(days, periods, settings, today))
            frequency(f),
        ]),
        deep(c['feelings']),
      );
      same(
        '$name bbt',
        deep([
          for (final t in cycleTemperatures(days))
            {'date': t.date, 'celsius': t.celsius},
        ]),
        deep(c['bbt']),
      );
      final byId = {for (final p in periods) p.id: p};
      for (final f in (c['flow'] as List).cast<Map<String, dynamic>>()) {
        final stats = cycleFlowStats(byId[f['id']]!, days, avgPeriod);
        same(
          '$name flow ${f['id']}',
          stats == null
              ? [null, null]
              : [
                  {'load': stats.load, 'loggedDays': stats.days},
                  {'heaviest': stats.heaviest, 'loggedDays': stats.days},
                ],
          [f['load'], f['summary']],
        );
      }
      same(
        '$name heavy',
        cycleBleedingSignal(periods, days)?.name ?? false,
        c['heavy'],
      );
      final pain = cyclePainSummary(days, periods, settings, today);
      same(
        '$name pain',
        deep(
          pain == null
              ? null
              : {
                  'currentCyclePainDays': pain.currentDays,
                  'avgPainDaysPerCycle': pain.avgDaysPerCycle,
                  'avgIntensity': pain.avgIntensity,
                },
        ),
        deep(c['pain']),
      );
      final peak = cyclePeakPainDay(days, periods, settings, today);
      same(
        '$name peakPain',
        deep(
          peak == null
              ? null
              : {
                  'cycleDay': peak.cycleDay,
                  'symptomKey': peak.symptom,
                  'avgIntensity': peak.avgIntensity,
                  'cycles': peak.cycles,
                },
        ),
        deep(c['peakPain']),
      );
      final pms = cyclePmsWindow(days, periods, settings, today);
      same(
        '$name pms',
        pms == null
            ? null
            : {'start': pms.start, 'end': pms.end, 'symptomKeys': pms.symptoms},
        c['pms'],
      );
      final perSymptom = c['perSymptom'] as Map<String, dynamic>;
      for (final MapEntry(:key, :value) in perSymptom.entries) {
        final want = value as Map<String, dynamic>;
        same('$name $key intensity', [
          for (final e in cycleSymptomIntensity(days, key))
            {'date': e.date, 'intensity': e.intensity},
        ], want['intensity']);
        final p = cycleSymptomPattern(days, periods, settings, key, today);
        same('$name $key pattern', {
          'cycles': [
            for (final row in p.cycles)
              {
                'cycleStart': row.start,
                'cycleLength': row.length,
                'occurredOnDays': row.days,
                'phaseByDay': [for (final b in row.buckets) b.name],
              },
          ],
          'occurredCount': p.occurred,
          'totalCount': p.total,
          'mostCommonPhase': bucket(p.commonBucket),
          'typicalDaysBeforePeriod': p.daysBeforePeriod,
        }, want['pattern']);
        final l = cycleSymptomLikelihood(days, periods, settings, key, today);
        same('$name $key likelihood', {
          'likelyDates': l.dates,
          'todayCycleDay': l.todayCycleDay,
          'isLikelyToday': l.today,
          'nextLikelyDate': l.next,
        }, want['likelihood']);
      }
    }
    expect(wrong.take(20).join('\n'), isEmpty, reason: '${wrong.length} wrong');
  });
}
