import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/core/today/countdowns.dart';
import 'package:yuvomi_mobile/core/today/day_notes.dart';
import 'package:yuvomi_mobile/core/today/weather.dart';
import 'package:yuvomi_mobile/features/today/today_extras.dart';
import 'package:yuvomi_mobile/features/today/today_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../account/account_pages.dart';
import '../support/fake_server.dart';

class _Morning extends ClockNotifier {
  @override
  DateTime build() => DateTime(2026, 12, 13, 9);
}

/// The weather and the countdowns of "Today", as the web app's overview
/// shows them.
void main() {
  setUpAll(() => initializeDateFormatting('de'));

  final cologne = {
    'provider': 'open-meteo',
    'city': 'Köln',
    'units': 'metric',
    'current': {
      'temp': 8,
      'feels_like': 5,
      'humidity': 87,
      'icon': 'cloud-drizzle',
      'desc': 'wmo.51',
      'wind_speed': 18,
    },
    'today': {
      'date': '2026-12-13',
      'temp_min': 5,
      'temp_max': 10,
      'icon': 'cloud-rain',
      'desc': 'wmo.61',
    },
    'forecast': [
      {
        'date': '2026-12-14',
        'temp_min': 8,
        'temp_max': 10,
        'icon': 'cloud-drizzle',
        'desc': 'wmo.53',
      },
      {
        'date': '2026-12-15',
        'temp_min': 9,
        'temp_max': 12,
        'icon': 'cloud',
        'desc': 'wmo.3',
      },
    ],
  };

  Map<String, dynamic> countdown(
    String source,
    int id,
    String title,
    String date, {
    String? icon,
  }) => {
    'source': source,
    'id': id,
    'title': title,
    'date': date,
    'days_until': 0,
    'icon': icon,
    'color': null,
    'recurring': false,
  };

  group('the words of a countdown', () {
    test('exact up to a month, rough above, as the web app counts', () {
      final cases = {
        -2: (CountdownWords.overdue, 2),
        0: (CountdownWords.today, 0),
        1: (CountdownWords.tomorrow, 1),
        30: (CountdownWords.days, 30),
        31: (CountdownWords.weeks, 4),
        60: (CountdownWords.weeks, 9),
        61: (CountdownWords.months, 2),
        364: (CountdownWords.months, 12),
        365: (CountdownWords.years, 1),
        901: (CountdownWords.years, 2),
      };
      for (final MapEntry(key: days, value: (words, count)) in cases.entries) {
        final phrase = countdownPhrase(days);
        expect((phrase.words, phrase.count), (words, count), reason: '$days');
      }
      expect(countdownRank(-1), CountdownRank.overdue);
      expect(countdownRank(1), CountdownRank.now);
      expect(countdownRank(30), CountdownRank.soon);
      expect(countdownRank(31), CountdownRank.later);
    });

    test('the device counts the days itself and lets go after the grace '
        'period', () {
      final notes = DayNotes.decode(
        DayNotes.fromOverview({
          'countdowns': [
            countdown('event', 5, 'Führerschein', '2027-03-01'),
            countdown('event', 8, 'Abgabe', '2026-12-11'),
            countdown('task', 1, 'Steuererklärung', '2026-12-20'),
          ],
          'countdownTotal': 7,
        }).encode(),
      );
      expect(notes.countdownTotal, 7);
      final today = countdownsOn(notes.countdowns, '2026-12-13', 7);
      expect(
        [for (final e in today) (e.countdown.title, e.days)],
        [('Abgabe', -2), ('Steuererklärung', 7), ('Führerschein', 78)],
      );
      // A week later, offline: "Abgabe" is over for longer than a week.
      final later = countdownsOn(notes.countdowns, '2026-12-19', 7);
      expect(
        [for (final e in later) e.countdown.title],
        ['Steuererklärung', 'Führerschein'],
      );
    });
  });

  group('the weather', () {
    test('is read, kept and told by its WMO code', () {
      final read = weatherOfAnswer({
        'data': cologne,
      }, DateTime.utc(2026, 12, 13, 12));
      final weather = Weather.decode(read.weather!.encode())!;
      expect(weather.city, 'Köln');
      expect(weather.temperature, 8);
      expect(wmoCode(weather.description), 51);
      expect(weather.today!.high, 10);
      expect(weather.forecast.map((d) => d.date), ['2026-12-14', '2026-12-15']);
      expect(weatherOn(weather, '2026-12-13'), isNotNull);
      expect(weatherOn(weather, '2026-12-14'), isNull);

      final none = weatherOfAnswer({
        'data': null,
        'reason': 'not_configured',
      }, DateTime.now());
      expect((none.weather, none.configured), (null, false));
      final failed = weatherOfAnswer({
        'data': null,
        'reason': 'upstream_error',
      }, DateTime.now());
      expect((failed.weather, failed.configured), (null, true));
    });

    test('a sync keeps it and the countdowns, lets a failed provider leave '
        'it and forgets it where nothing is set up', () async {
      final server = FakeServer()
        ..weather = cologne
        ..countdownGrace = 3
        ..countdowns = [countdown('task', 1, 'Steuererklärung', '2026-12-20')];
      server.clock = () => DateTime.utc(2026, 12, 13, 12);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final engine = SyncEngine(
        db: db,
        queue: OutboxQueue(db),
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
        clock: () => DateTime.utc(2026, 12, 13, 12),
      )..readableModules = const {'tasks'};
      await engine.run(fresh: true);
      expect(Weather.decode(await db.readMeta(weatherKey))?.city, 'Köln');
      expect(await db.readMeta(countdownGraceKey), '3');
      expect(
        DayNotes.decode(await db.readMeta(dayNotesKey)).countdowns.single.title,
        'Steuererklärung',
      );

      server
        ..weather = null
        ..weatherReason = 'upstream_error';
      await engine.run(fresh: true);
      expect(Weather.decode(await db.readMeta(weatherKey))?.city, 'Köln');

      server.weatherReason = 'not_configured';
      await engine.run(fresh: true);
      expect(await db.readMeta(weatherKey), isNull);
    });
  });

  group('on the page', () {
    Future<List<String>> show(
      WidgetTester tester,
      Widget Function(BuildContext context) build,
    ) async {
      final opened = <String>[];
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: ListView(children: [Builder(builder: build)]),
            ),
          ),
          for (final path in [
            '/tasks',
            '/tasks/:id',
            '/calendar/event/:id',
            '/more/documents/:id',
          ])
            GoRoute(
              path: path,
              builder: (_, state) {
                opened.add(state.uri.toString());
                return const SizedBox();
              },
            ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp.router(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      );
      await tester.pumpAndSettle();
      return opened;
    }

    testWidgets('the weather card says what the web app says', (tester) async {
      final weather = Weather.of(cologne, DateTime.utc(2026, 12, 13, 8))!;
      await show(
        tester,
        (_) =>
            WeatherCard(weather: weather, now: DateTime.utc(2026, 12, 13, 8)),
      );
      expect(find.text('8° · Leichter Nieselregen'), findsOneWidget);
      expect(
        find.text('Köln · Gefühlt 5° · 87% · Wind 18\u00a0km/h'),
        findsOneWidget,
      );
      expect(find.text('Höchstwert 10°, Tiefstwert 5°'), findsOneWidget);
      expect(find.textContaining('Stand'), findsNothing);
      expect(find.text('10° / 8°'), findsOneWidget);
      expect(find.text('Mo'), findsOneWidget);

      await show(
        tester,
        (_) =>
            WeatherCard(weather: weather, now: DateTime.utc(2026, 12, 13, 11)),
      );
      expect(find.textContaining('Stand '), findsOneWidget);
    });

    testWidgets('a countdown tells its days and opens what it counts to', (
      tester,
    ) async {
      const task = TaskRow(
        id: 42,
        serverId: 1,
        title: 'Steuererklärung',
        category: 'misc',
        priority: 'none',
        status: 'open',
        assigneeIds: '[]',
        isRecurring: false,
        recurrenceFromCompletion: false,
        rotationPool: '[]',
        points: 0,
        visibility: 'family',
        locked: false,
        countdown: false,
        isRoutine: false,
        tags: '[]',
        externalSource: 'local',
        pendingDelete: false,
      );
      final countdowns = [
        for (final json in [
          countdown('task', 1, 'Steuererklärung', '2026-12-20'),
          countdown('event', 5, 'Führerschein', '2027-03-01', icon: 'car'),
          countdown('document', 3, 'Reisepass', '2027-01-10'),
        ])
          Countdown.of(json)!,
      ];
      late BuildContext context;
      final opened = await show(tester, (inner) {
        context = inner;
        return Column(
          children: [
            for (final entry in countdownsOn(countdowns, '2026-12-13', 7))
              CountdownTile(
                countdown: entry.countdown,
                days: entry.days,
                onTap: () => openCountdown(
                  inner,
                  countdown: entry.countdown,
                  tasks: [task],
                  events: const [],
                ),
              ),
          ],
        );
      });
      expect(find.text('7 Tage'), findsOneWidget);
      expect(find.text('ca. 3 Monate'), findsOneWidget);
      expect(find.text('28 Tage'), findsOneWidget);
      expect(context.mounted, isTrue);

      Future<void> open(String title) async {
        await tester.tap(find.text(title));
        await tester.pumpAndSettle();
        tester.state<NavigatorState>(find.byType(Navigator).last).pop();
        await tester.pumpAndSettle();
      }

      await open('Steuererklärung');
      await open('Führerschein');
      await open('Reisepass');
      expect(opened, ['/tasks/42', '/calendar/event/5', '/more/documents/3']);
    });

    testWidgets('"Today" shows the weather above and the countdowns after '
        'the notes, and drops yesterday\'s weather', (tester) async {
      final app = AccountPages();
      await app.show(
        tester,
        const TodayScreen(),
        overrides: [clockProvider.overrideWith(_Morning.new)],
      );
      // The database lets go of what the page watched on the next turn.
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      await app.db.writeMeta(
        weatherKey,
        Weather.of(cologne, DateTime.now().toUtc())!.encode(),
      );
      await app.db.writeMeta(
        dayNotesKey,
        DayNotes.fromOverview({
          'countdowns': [
            countdown('event', 8, 'Abgabe', '2026-12-11'),
            countdown('task', 1, 'Steuererklärung', '2026-12-20'),
          ],
          'countdownTotal': 4,
        }).encode(),
      );
      await app.settle(tester);

      expect(find.byKey(const Key('today weather')), findsOneWidget);
      expect(find.text('Stichtage'), findsOneWidget);
      expect(find.text('vor 2 Tagen'), findsOneWidget);
      // The search over every area opens from here.
      expect(find.byTooltip('Suchen'), findsOneWidget);
      expect(find.text('7 Tage'), findsOneWidget);
      expect(find.text('+2 weitere'), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(const Key('today weather'))).dy,
        lessThan(tester.getTopLeft(find.text('Stichtage')).dy),
      );

      // The weather of another day is not today's.
      await app.db.writeMeta(
        weatherKey,
        Weather.of({
          ...cologne,
          'today': <String, dynamic>{
            ...cologne['today']! as Map<String, dynamic>,
            'date': '2026-12-12',
          },
        }, DateTime.now().toUtc())!.encode(),
      );
      await app.settle(tester);
      expect(find.byKey(const Key('today weather')), findsNothing);
      expect(find.text('Stichtage'), findsOneWidget);
    });
  });
}
