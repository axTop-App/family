import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_statistics.dart';
import 'package:yuvomi_mobile/features/schedule/statistics_report.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// What the evaluation says, and how the text to share and the sheet to
/// print repeat it.
void main() {
  setUpAll(initializeDateFormatting);

  final de = lookupAppLocalizations(const Locale('de'));
  final en = lookupAppLocalizations(const Locale('en'));

  ShiftDay shift(
    int day, {
    String? name = 'Frühschicht',
    int type = 2,
    String? start = '06:00',
    String? end = '14:00',
    String color = '#EA580C',
  }) => ShiftDay(
    userId: 1,
    day: DateTime.utc(2026, 12, day),
    source: ShiftSource.pattern,
    name: name,
    typeId: name == null ? null : type,
    start: name == null ? null : start,
    end: name == null ? null : end,
    color: color,
  );

  StatisticsSnapshot december(List<ShiftDay> days) => StatisticsSnapshot(
    from: DateTime.utc(2026, 12),
    to: DateTime.utc(2026, 12, 31),
    loadedAt: DateTime.utc(2026, 12, 10, 12),
    days: days,
  );

  StatisticsReport report(
    List<ShiftDay> days, {
    OvertimeSetting setting = const OvertimeSetting(),
    AppLocalizations? l,
  }) => StatisticsReport.of(l ?? de, december(days), setting);

  final nine = [
    for (final day in [1, 2, 3, 4, 5, 8, 9, 10, 11]) shift(day),
    shift(12, name: null),
    shift(13, name: null),
  ];

  group('what it says', () {
    test('the range, the two numbers and both lists', () {
      final told = report(nine);

      expect(told.isEmpty, isFalse);
      expect(told.period, 'Di., 1. Dez. 2026 bis Do., 31. Dez. 2026');
      expect(told.metrics, [
        (
          label: 'Schichtanzahl',
          value: '9',
          note: 'Schichten · Freie Tage: 2',
          warning: false,
        ),
        (
          label: 'Stunden gesamt',
          value: '72 h',
          note: 'geplant',
          warning: false,
        ),
      ]);
      expect(told.sections.map((section) => section.title), [
        'Schichtanzahl',
        'Stunden je Schichtart',
      ]);
      expect(told.sections[0].rows, [
        (name: 'Frühschicht', value: '9', size: 9, color: '#EA580C'),
      ]);
      expect(told.sections[1].rows, [
        (name: 'Frühschicht', value: '72 h', size: 4320, color: '#EA580C'),
      ]);
    });

    test('overtime is the third number, marked', () {
      final told = report([for (var day = 1; day <= 6; day++) shift(day)]);

      expect(told.metrics, hasLength(3));
      expect(told.metrics.last, (
        label: 'Überstunden',
        value: '+8 h',
        note: 'Über 40 Std. in 7 aufeinanderfolgenden Tagen dieses Zeitraums',
        warning: true,
      ));
    });

    test('switched off, overtime is not said', () {
      final told = report([
        for (var day = 1; day <= 6; day++) shift(day),
      ], setting: const OvertimeSetting(enabled: false));

      expect(told.metrics, hasLength(2));
    });

    test('a range that holds nothing says only its days', () {
      final told = report([]);

      expect(told.isEmpty, isTrue);
      expect(told.period, 'Di., 1. Dez. 2026 bis Do., 31. Dez. 2026');
      expect(told.sections, isEmpty);
    });
  });

  group('the text', () {
    test('names the person, the range, the numbers and the kinds', () {
      expect(
        statisticsReportText(de, report(nine), name: 'Dev'),
        '''
Auswertung des Schichtplans
Dev · Di., 1. Dez. 2026 bis Do., 31. Dez. 2026

Schichtanzahl: 9 (Schichten · Freie Tage: 2)
Stunden gesamt: 72 h (geplant)

Schichtanzahl
Frühschicht: 9

Stunden je Schichtart
Frühschicht: 72 h'''
            .trimLeft(),
      );
    });

    test('without a name the range stands alone', () {
      final lines = statisticsReportText(
        de,
        report(nine),
        name: '  ',
      ).split('\n');

      expect(lines[1], 'Di., 1. Dez. 2026 bis Do., 31. Dez. 2026');
    });

    test('says overtime with the weekly hours it was counted against', () {
      final text = statisticsReportText(
        de,
        report([
          for (var day = 1; day <= 6; day++) shift(day),
        ], setting: const OvertimeSetting(weeklyHours: 35)),
      );

      expect(
        text,
        contains(
          'Überstunden: +13 h (Über 35 Std. in 7 aufeinanderfolgenden '
          'Tagen dieses Zeitraums)',
        ),
      );
    });

    test('only kinds without times: the hours say so', () {
      final text = statisticsReportText(
        de,
        report([shift(1, name: 'Bereitschaft', start: null, end: null)]),
      );

      expect(
        text,
        endsWith(
          'Stunden je Schichtart\n'
          'Keine Schichtart in diesem Zeitraum hat Zeiten.',
        ),
      );
    });

    test('only days off: the list of counts is left out', () {
      final text = statisticsReportText(de, report([shift(1, name: null)]));

      expect(text, contains('Schichtanzahl: 0 (Schichten · Freie Tage: 1)'));
      expect('Schichtanzahl'.allMatches(text), hasLength(1));
    });

    test('keeps a name as it is', () {
      final text = statisticsReportText(
        de,
        report([shift(1, name: 'Früh <A&B>')]),
      );

      expect(text, contains('Früh <A&B>: 1'));
    });

    test('speaks English', () {
      final text = statisticsReportText(en, report(nine, l: en), name: 'Dev');

      expect(
        text,
        startsWith('Schedule statistics\nDev · Tue, Dec 1, 2026 to'),
      );
      expect(text, contains('Shift count: 9 (Shifts · Days off: 2)'));
    });
  });

  group('the sheet', () {
    test('is one page with heading, person, numbers and lists', () {
      final page = statisticsReportHtml(de, report(nine), name: 'Dev');

      expect(page, startsWith('<!DOCTYPE html><html lang="de">'));
      expect(page, endsWith('</body></html>'));
      expect(page, contains('<h1>Auswertung des Schichtplans</h1>'));
      expect(
        page,
        contains(
          '<p class="who">Dev · Di., 1. Dez. 2026 bis Do., 31. Dez. 2026</p>',
        ),
      );
      expect(page, contains('<div class="label">Schichtanzahl</div>'));
      expect(page, contains('<div class="value">9</div>'));
      expect(page, contains('<div class="value">72 h</div>'));
      expect(page, contains('<h2>Stunden je Schichtart</h2>'));
      expect(
        page,
        contains(
          '<span class="name">Frühschicht</span>'
          '<span class="value">72 h</span>',
        ),
      );
    });

    test('runs no script and names no other source', () {
      final page = statisticsReportHtml(de, report(nine), name: 'Dev');

      expect(page, isNot(contains('<script')));
      expect(page, isNot(contains('http')));
      expect(page, isNot(contains('url(')));
      expect(page, isNot(contains('@import')));
    });

    test('escapes every text that comes from the server', () {
      final page = statisticsReportHtml(
        de,
        report([shift(1, name: 'Früh <A&B> "x"')]),
        name: '<b>Dev</b>',
      );

      expect(page, contains('Früh &lt;A&amp;B&gt; &quot;x&quot;'));
      expect(page, contains('&lt;b&gt;Dev&lt;&#47;b&gt; · '));
      expect(page, isNot(contains('<A&B>')));
      expect(page, isNot(contains('<b>')));
    });

    test('a bar is as wide as its share of the largest, in the colour of '
        'the kind', () {
      final page = statisticsReportHtml(
        de,
        report([
          for (var day = 1; day <= 4; day++) shift(day),
          shift(5, name: 'Nachtschicht', type: 1, color: '#1D4ED8'),
        ]),
      );

      expect(page, contains('style="width:100%;border-color:#EA580C"'));
      expect(page, contains('style="width:25%;border-color:#1D4ED8"'));
    });

    test('the smallest bar keeps a width', () {
      final page = statisticsReportHtml(
        de,
        report([
          for (var day = 1; day <= 31; day++) ...[shift(day), shift(day)],
          shift(5, name: 'Nachtschicht', type: 1, color: '#1D4ED8'),
        ]),
      );

      expect(page, contains('style="width:3%;border-color:#1D4ED8"'));
    });

    test('a colour that is no hex colour becomes grey', () {
      expect(sheetColor('#EA580C'), '#EA580C');
      expect(sheetColor('#ea580c'), '#ea580c');
      expect(sheetColor(null), '#666666');
      expect(sheetColor(''), '#666666');
      expect(sheetColor('red'), '#666666');
      expect(sheetColor('#FFF'), '#666666');
      expect(sheetColor('#EA580C;background:url(x)'), '#666666');

      final page = statisticsReportHtml(
        de,
        report([shift(1, color: 'red;width:900%')]),
      );
      expect(page, contains('style="width:100%;border-color:#666666"'));
      expect(page, isNot(contains('900')));
    });

    test('only kinds without times: the hours say so', () {
      final page = statisticsReportHtml(
        de,
        report([shift(1, name: 'Bereitschaft', start: null, end: null)]),
      );

      expect(
        page,
        contains('<p>Keine Schichtart in diesem Zeitraum hat Zeiten.</p>'),
      );
    });

    test('speaks English', () {
      final page = statisticsReportHtml(en, report(nine, l: en));

      expect(page, startsWith('<!DOCTYPE html><html lang="en">'));
      expect(page, contains('<h1>Schedule statistics</h1>'));
    });
  });
}
