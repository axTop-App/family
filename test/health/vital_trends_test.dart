import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/day_keys.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/health/health.dart';
import 'package:yuvomi_mobile/core/health/vital_trends.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/health/health_screen.dart';
import 'package:yuvomi_mobile/features/health/vital_trend_sheet.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

// A Sunday.
final _today = DateTime.utc(2026, 12, 13, 9);

Map<String, dynamic> _vital(
  int id,
  String at,
  String type,
  num value, {
  int user = 2,
  num? value2,
  String? unit = 'kg',
}) => {
  'id': id,
  'user_id': user,
  'type': type,
  'measured_at': at,
  'value_num': value,
  'value_num2': value2,
  'unit': unit,
  'visibility': user == 2 ? 'private' : 'family',
};

String _days(TrendPeriod period) =>
    '${dayKey(period.from)} ${dayKey(period.to)} ${period.buckets.length}';

/// The course of the measurements and the share of the planned doses
/// taken, reckoned as the web app's `health-vitals.js` and
/// `health-meds.js` do.
void main() {
  setUpAll(() => initializeDateFormatting('de'));

  group('periods as the web app cuts them', () {
    const monday = DateTime.monday;

    test('a day is one step; back and forth go by days, never past '
        'today', () {
      expect(
        _days(trendPeriod(TrendRange.day, _today, _today, monday)),
        '2026-12-13 2026-12-13 1',
      );
      expect(trendHasNext(TrendRange.day, _today, _today, monday), isFalse);
      final before = stepTrendAnchor(
        TrendRange.day,
        _today,
        -1,
        _today,
        monday,
      );
      expect(dayKey(before), '2026-12-12');
      expect(trendHasNext(TrendRange.day, before, _today, monday), isTrue);
      expect(
        dayKey(stepTrendAnchor(TrendRange.day, before, 1, _today, monday)),
        '2026-12-13',
      );
      expect(
        dayKey(stepTrendAnchor(TrendRange.day, _today, 1, _today, monday)),
        '2026-12-13',
      );
      expect(isRollingTrend(TrendRange.day, _today, _today, monday), isFalse);
    });

    test('the measurements of a day, the earliest first, in one unit', () {
      final vitals = [
        Vital.fromRow(_vital(1, '2026-12-13T19:30:00', 'weight', 81.2))!,
        Vital.fromRow(_vital(2, '2026-12-13T07:10:00', 'weight', 80.4))!,
        Vital.fromRow(_vital(3, '2026-12-12T07:00:00', 'weight', 80.9))!,
        Vital.fromRow(
          _vital(4, '2026-12-13T08:00:00', 'bp', 120, value2: 80, unit: 'mmHg'),
        )!,
      ];
      final readings = dayReadings(vitals, 'weight', _today, 'kg');
      expect([for (final r in readings) r.value], [80.4, 81.2]);
      expect(readings.first.at.hour, 7);
      final pressure = dayReadings(vitals, 'bp', _today, 'mmHg').single;
      expect((pressure.value, pressure.value2), (120, 80));
      expect(
        dayReadings(vitals, 'weight', DateTime.utc(2026, 12, 11), 'kg'),
        isEmpty,
      );
    });

    test('the running week and month end today, a year is the calendar\'s', () {
      expect(
        _days(trendPeriod(TrendRange.week, _today, _today, monday)),
        '2026-12-07 2026-12-13 7',
      );
      expect(
        _days(trendPeriod(TrendRange.month, _today, _today, monday)),
        '2026-11-14 2026-12-13 30',
      );
      // On the 31st thirty days would leave out the first.
      final last = DateTime.utc(2026, 12, 31);
      expect(
        _days(trendPeriod(TrendRange.month, last, last, monday)),
        '2026-12-01 2026-12-31 31',
      );
      final year = trendPeriod(TrendRange.year, _today, _today, monday);
      expect(_days(year), '2026-01-01 2026-12-31 12');
      expect(year.byMonth, isTrue);
      expect(year.buckets[10].key, '2026-11');
    });

    test('stepping back leads into the calendar, forward to today again', () {
      final week = stepTrendAnchor(TrendRange.week, _today, -1, _today, monday);
      expect(
        _days(trendPeriod(TrendRange.week, week, _today, monday)),
        '2026-11-30 2026-12-06 7',
      );
      expect(trendHasNext(TrendRange.week, week, _today, monday), isTrue);
      final back = stepTrendAnchor(TrendRange.week, week, 1, _today, monday);
      expect(isRollingTrend(TrendRange.week, back, _today, monday), isTrue);
      expect(trendHasNext(TrendRange.week, back, _today, monday), isFalse);

      // A week starting on Sunday: today begins the running one, the
      // calendar week before it overlaps the last seven days.
      final sundays = stepTrendAnchor(
        TrendRange.week,
        _today,
        -1,
        _today,
        DateTime.sunday,
      );
      expect(
        _days(trendPeriod(TrendRange.week, sundays, _today, DateTime.sunday)),
        '2026-12-06 2026-12-12 7',
      );

      final month = stepTrendAnchor(
        TrendRange.month,
        _today,
        -1,
        _today,
        monday,
      );
      expect(
        _days(trendPeriod(TrendRange.month, month, _today, monday)),
        '2026-11-01 2026-11-30 30',
      );
      final again = stepTrendAnchor(TrendRange.month, month, 1, _today, monday);
      expect(dayKey(again), '2026-12-13');
      expect(
        dayKey(stepTrendAnchor(TrendRange.year, _today, -1, _today, monday)),
        '2025-01-01',
      );
    });
  });

  test('a series: the mean of a day, its spread, one unit', () {
    final vitals = [
      for (final row in [
        _vital(1, '2026-12-13T08:00', 'weight', 81),
        _vital(2, '2026-12-13T20:00', 'weight', 82),
        _vital(3, '2026-12-10T08:00', 'weight', 180, unit: 'lb'),
        _vital(4, '2026-12-01T08:00', 'weight', 80),
        _vital(5, '2026-11-05T08:00', 'weight', 83),
        _vital(6, '2026-12-12T08:00', 'bp', 120, value2: 80, unit: 'mmHg'),
      ])
        Vital.fromRow(row)!,
    ];
    final series = vitalSeries(
      vitals,
      'weight',
      trendPeriod(TrendRange.month, _today, _today, DateTime.monday),
    );
    expect(series.unit, 'kg');
    final shown = {
      for (final point in series.points) point.bucket.key: ?point.value,
    };
    expect(shown.keys, ['2026-12-01', '2026-12-10', '2026-12-13']);
    expect(shown['2026-12-13'], (mean: 81.5, low: 81, high: 82));
    expect(shown['2026-12-10']!.mean, closeTo(81.6466, 0.001));
    expect(series.enough, isTrue);
    expect(convertVital('temp', 98.6, '°F', '°C'), 37);
    expect(
      convertVital('glucose', 5.5, 'mmol/L', 'mg/dL'),
      closeTo(99.1, 0.01),
    );
    expect(trendUnitOf('weight', [vitals[2]]), 'lb');

    final pressure = vitalSeries(
      vitals,
      'bp',
      trendPeriod(TrendRange.week, _today, _today, DateTime.monday),
    );
    final day = pressure.points.firstWhere((p) => p.count > 0);
    expect((day.value!.mean, day.value2!.mean), (120, 80));
    expect(pressure.enough, isFalse);
  });

  group('adherence as the web app reckons it', () {
    DoseLog log(int id, String status, DateTime? at) => DoseLog(
      id: id,
      status: status,
      scheduleId: at == null ? null : 1,
      scheduledAt: at,
      takenAt: at,
    );

    test('the planned doses of seven days against the taken ones', () {
      final daily = Medication(
        id: 1,
        userId: 2,
        name: 'Metformin',
        schedules: const [
          DoseSchedule(id: 1, hour: 8, minute: 0),
          DoseSchedule(id: 2, hour: 20, minute: 0),
          // Mondays only: once in the seven days.
          DoseSchedule(id: 3, hour: 12, minute: 0, daysMask: 1),
        ],
        logs: [
          for (var day = 7; day <= 11; day++) ...[
            log(day * 10, 'taken', DateTime.utc(2026, 12, day, 8)),
            log(day * 10 + 1, 'taken', DateTime.utc(2026, 12, day, 20)),
          ],
          log(1, 'skipped', DateTime.utc(2026, 12, 12, 8)),
          // Before the seven days.
          log(2, 'taken', DateTime.utc(2026, 12, 6, 8)),
          // Taken when needed: no planned time, counts for nothing.
          log(3, 'taken', null),
        ],
      );
      const stopped = Medication(
        id: 2,
        userId: 2,
        name: 'Abgesetzt',
        active: false,
        schedules: [DoseSchedule(id: 9, hour: 8, minute: 0)],
      );
      final adherence = adherenceOf([daily, stopped], _today);
      expect(
        (adherence.planned, adherence.taken, adherence.skipped),
        (15, 10, 1),
      );
      expect(adherence.rate, closeTo(10 / 15, 1e-9));
    });

    test('a medication that has ended counts up to its last day', () {
      final ended = Medication(
        id: 1,
        userId: 2,
        name: 'Antibiotikum',
        endDate: DateTime.utc(2026, 12, 10),
        schedules: const [DoseSchedule(id: 1, hour: 8, minute: 0)],
        logs: [
          for (var day = 8; day <= 11; day++)
            log(day, 'taken', DateTime.utc(2026, 12, day, 8)),
        ],
      );
      // From the 7th to the 10th; the dose of the 11th came after the end.
      final adherence = adherenceOf([ended], _today);
      expect((adherence.planned, adherence.taken), (4, 3));
    });

    test('never above all, and nothing without a plan', () {
      final started = Medication(
        id: 1,
        userId: 2,
        name: 'Neu',
        schedules: [
          DoseSchedule(
            id: 1,
            hour: 8,
            minute: 0,
            startDate: DateTime.utc(2026, 12, 13),
          ),
        ],
        logs: [
          log(1, 'taken', DateTime.utc(2026, 12, 13, 8)),
          log(2, 'taken', DateTime.utc(2026, 12, 12, 8)),
        ],
      );
      expect(adherenceOf([started], _today).rate, 1);
      expect(adherenceOf(const [], _today).rate, isNull);
    });

    Future<void> card(WidgetTester tester, Adherence adherence) =>
        tester.pumpWidget(
          MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: AdherenceCard(title: 'Einnahmetreue', adherence: adherence),
            ),
          ),
        );

    testWidgets('the card: share, bar and count; no 0 % before the first', (
      tester,
    ) async {
      await card(tester, const Adherence(planned: 15, taken: 10, skipped: 1));
      expect(find.text('Letzte 7 Tage'), findsOneWidget);
      expect(find.text('67 %'), findsOneWidget);
      expect(find.text('10 von 15 genommen'), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        closeTo(10 / 15, 1e-9),
      );

      // The share is read once, not again by the bar.
      final semantics = tester.ensureSemantics();
      final node = tester.getSemantics(find.byType(Card));
      expect(node.label, startsWith('Einnahmetreue'));
      expect(node.value, isEmpty);
      semantics.dispose();

      await card(tester, const Adherence(planned: 4, taken: 0, skipped: 2));
      expect(find.text('Noch keine Einnahme protokolliert'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);

      await card(tester, const Adherence(planned: 0, taken: 0, skipped: 0));
      expect(
        find.text('Noch keine geplanten Dosen im Zeitraum.'),
        findsOneWidget,
      );
    });
  });

  group('the sheet of a course', () {
    late FakeServer server;
    late AppDatabase db;
    late List<Vital> held;

    setUp(() {
      server = FakeServer()
        ..userId = 2
        ..clock = (() => _today);
      server.healthVitals.addAll([
        _vital(1, '2026-12-13T08:00', 'weight', 81),
        _vital(2, '2026-12-13T20:00', 'weight', 82),
        _vital(3, '2026-12-10T08:00', 'weight', 180, unit: 'lb'),
        _vital(4, '2026-12-01T08:00', 'weight', 80),
        _vital(5, '2026-11-05T08:00', 'weight', 83),
        _vital(6, '2025-06-01T08:00', 'weight', 90),
        _vital(7, '2026-12-12T08:00', 'bp', 120, value2: 80, unit: 'mmHg'),
        _vital(8, '2026-12-13T08:00', 'bp', 125, value2: 82, unit: 'mmHg'),
        _vital(9, '2026-12-11T08:00', 'weight', 64, user: 1),
      ]);
      // What the sync keeps: the last 90 days.
      held = [
        for (final row in server.healthVitals)
          if ((row['measured_at'] as String).compareTo('2026-09-14') >= 0)
            Vital.fromRow(row)!,
      ];
      db = AppDatabase(NativeDatabase.memory());
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pumpAndSettle();
    }

    Future<void> show(WidgetTester tester, String type) async {
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(
                Session(
                  server: Uri.parse('https://yuvomi.test'),
                  credential: server.credential,
                  account: const Account(
                    user: SessionUser(
                      id: 2,
                      username: 'ben',
                      displayName: 'Ben',
                      avatarColor: '#34C759',
                    ),
                    modules: {'health': 'read'},
                  ),
                ),
              ),
            ),
            databaseProvider.overrideWithValue(db),
            httpClientFactoryProvider.overrideWithValue(() => server.client),
            reminderNotifierProvider.overrideWithValue(FakeNotifier()),
            backgroundJobsProvider.overrideWithValue(FakeJobs()),
          ],
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: VitalTrendSheet(
                type: type,
                vitals: held,
                today: _today,
                userId: 2,
                names: const {1: 'Ada', 2: 'Ben'},
              ),
            ),
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
        await db.close();
      });
      await settle(tester);
    }

    String period(WidgetTester tester) => tester
        .widget<Text>(find.byKey(const ValueKey('vital trend period')))
        .data!;

    Finder day(String key) => find.byKey(ValueKey('vital trend $key'));

    testWidgets('the month by day, from the server, then week and back', (
      tester,
    ) async {
      await show(tester, 'weight');
      expect(find.text('Gewicht: Verlauf'), findsOneWidget);
      expect(
        server.vitalQueries.single,
        jsonEncode({
          'user_id': '2',
          'type': 'weight',
          'from': '2026-11-14',
          'to': '2026-12-13T23:59',
        }),
      );
      expect(period(tester), '14. Nov. – 13. Dez. 2026');
      expect(find.byKey(const ValueKey('vital trend chart')), findsOneWidget);
      expect(
        find.descendant(of: day('2026-12-13'), matching: find.text('81,5 kg')),
        findsOneWidget,
      );
      expect(find.text('2 Messungen, von 81 kg bis 82 kg'), findsOneWidget);
      // The pounds in kilograms.
      expect(
        find.descendant(of: day('2026-12-10'), matching: find.text('81,6 kg')),
        findsOneWidget,
      );
      expect(day('2026-11-05'), findsNothing);
      expect(
        tester
            .widget<IconButton>(find.byKey(const ValueKey('vital trend next')))
            .onPressed,
        isNull,
      );

      await tester.tap(find.text('Woche'));
      await settle(tester);
      expect(day('2026-12-01'), findsNothing);
      expect(day('2026-12-10'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('vital trend previous')));
      await settle(tester);
      expect(period(tester), '30. Nov. – 6. Dez. 2026');
      expect(find.text('Zu wenige Messwerte für einen Trend.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('vital trend next')));
      await settle(tester);
      expect(period(tester), '7. Dez. – 13. Dez. 2026');

      await tester.tap(find.text('Monat'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('vital trend previous')));
      await settle(tester);
      expect(period(tester), 'November 2026');
      expect(day('2026-11-05'), findsOneWidget);
      expect(
        server.vitalQueries.last,
        contains('"from":"2026-11-01","to":"2026-11-30T23:59"'),
      );

      await tester.tap(find.text('Jahr'));
      await settle(tester);
      expect(period(tester), '2026');
      expect(day('2026-11'), findsOneWidget);
      expect(day('2026-12'), findsOneWidget);
      expect(find.byKey(const ValueKey('vital trend chart')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('vital trend previous')));
      await settle(tester);
      expect(period(tester), '2025');
      expect(day('2025-06'), findsOneWidget);
    });

    testWidgets('blood pressure as bars; another person by the chips', (
      tester,
    ) async {
      await show(tester, 'bp');
      expect(
        find.text('Balken: oben systolisch, unten diastolisch'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: day('2026-12-13'),
          matching: find.text('125/82 mmHg'),
        ),
        findsOneWidget,
      );
      expect(find.text('Eine Messung'), findsNWidgets(2));
      expect(find.byKey(const ValueKey('vital trend person 1')), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await show(tester, 'weight');
      await tester.tap(find.byKey(const ValueKey('vital trend person 1')));
      await settle(tester);
      expect(server.vitalQueries.last, contains('"user_id":"1"'));
      expect(day('2026-12-11'), findsOneWidget);
      expect(day('2026-12-13'), findsNothing);
    });

    testWidgets('without a connection: what the device holds, and says so', (
      tester,
    ) async {
      server.offline = true;
      await show(tester, 'weight');
      expect(day('2026-12-13'), findsOneWidget);
      expect(find.byKey(const ValueKey('vital trend offline')), findsNothing);
      await tester.tap(find.text('Jahr'));
      await settle(tester);
      expect(
        find.text('Ohne Verbindung: nur die Werte der letzten 90 Tage.'),
        findsOneWidget,
      );
      expect(day('2026-11'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('vital trend previous')));
      await settle(tester);
      expect(
        find.text('Keine Messwerte im gewählten Zeitraum.'),
        findsOneWidget,
      );
    });
  });
}
