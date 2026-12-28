import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/calendar/calendar_search.dart';
import 'package:yuvomi_mobile/core/calendar/holidays.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/core/widgets/common.dart' show formatDay;
import 'package:yuvomi_mobile/features/calendar/calendar_screen.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_search_screen.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_views.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

Holiday _public(String name, String day) => Holiday(
  name: name,
  first: DateTime.utc(2026, 12, int.parse(day)),
  last: DateTime.utc(2026, 12, int.parse(day)),
  color: '#FF3B30',
);

final _xmasBreak = Holiday(
  name: 'Weihnachtsferien',
  first: DateTime.utc(2026, 12, 23),
  last: DateTime.utc(2027, 1, 6),
  school: true,
  color: '#34C759',
);

/// The calendar finds appointments without their date and shows the
/// household's holidays on their days.
void main() {
  setUpAll(initializeDateFormatting);

  group('the list from today', () {
    test('gives a public holiday a day of its own and school holidays '
        'their first day, or today once they have begun', () {
      final days = buildAgenda(
        today: '2026-12-13',
        until: '2027-01-31',
        events: const [],
        holidays: [_xmasBreak, _public('1. Weihnachtstag', '25')],
      );
      expect([for (final d in days) d.day], ['2026-12-23', '2026-12-25']);
      expect(
        [for (final h in days.last.holidays) h.name],
        ['1. Weihnachtstag', 'Weihnachtsferien'],
      );

      final running = buildAgenda(
        today: '2026-12-28',
        until: '2027-01-31',
        events: const [],
        holidays: [_xmasBreak],
      );
      expect([for (final d in running) d.day], ['2026-12-28']);
    });

    test('leaves out what is over or beyond its end', () {
      expect(
        buildAgenda(
          today: '2026-12-27',
          until: '2026-12-24',
          events: const [],
          holidays: [_public('1. Weihnachtstag', '25')],
        ),
        isEmpty,
      );
      expect(
        buildAgenda(
          today: '2026-12-27',
          until: '2027-01-31',
          events: const [],
          holidays: [_public('1. Weihnachtstag', '25')],
        ),
        isEmpty,
      );
    });
  });

  group('screens', () {
    late FakeServer server;
    late AppDatabase db;
    late ApiClient api;

    setUp(() {
      server = FakeServer()..clock = () => _now.toUtc();
      db = AppDatabase(NativeDatabase.memory());
      api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      );
    });

    tearDown(() => db.close());

    Future<void> pump(WidgetTester tester, String location) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: location,
        routes: [
          GoRoute(
            path: '/calendar',
            builder: (context, state) =>
                CalendarScreen(day: state.uri.queryParameters['day']),
          ),
          GoRoute(
            path: '/calendar/search',
            builder: (context, state) => const CalendarSearchScreen(),
          ),
          GoRoute(
            path: '/calendar/event/:id',
            builder: (context, state) => Scaffold(
              body: Text(
                'Termin ${state.pathParameters['id']} '
                '${state.uri.queryParameters['occ'] ?? ''}',
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      final session = Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: 'secret',
        account: const Account(
          user: SessionUser(
            id: 2,
            username: 'ben',
            displayName: 'Ben',
            avatarColor: '#0A84FF',
          ),
          modules: {'calendar': 'read'},
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
            apiClientProvider.overrideWithValue(api),
            clockProvider.overrideWith(_FixedClock.new),
            householdZoneProvider.overrideWith((ref) => Stream.value(null)),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      await tester.pumpAndSettle();
    }

    group('holidays', () {
      Future<void> keep(WidgetTester tester) => tester.runAsync(() async {
        server
          ..addHoliday(
            'Weihnachtsferien',
            '2026-12-23',
            to: '2027-01-06',
            school: true,
          )
          ..addHoliday('1. Weihnachtstag', '2026-12-25');
        final rows = await readHolidayRows(api, '2026-11-30', '2027-12-01');
        await db.writeMeta(calendarWindowKey, '2026-12-01..2027-11-30');
        await db.writeMeta(calendarHolidaysKey, jsonEncode(rows));
      });

      testWidgets('stand under the chosen day and as strokes in the '
          'grid', (tester) async {
        await keep(tester);
        await pump(tester, '/calendar?day=2026-12-25');

        expect(find.text('1. Weihnachtstag'), findsOneWidget);
        expect(find.text('Weihnachtsferien'), findsOneWidget);
        expect(find.text('An diesem Tag steht nichts an.'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('holiday 2026-12-25 public')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('holiday 2026-12-25 school')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('holiday 2026-12-23 public')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('holiday 2026-12-22 school')),
          findsNothing,
        );
        expect(
          find.bySemanticsLabel(
            RegExp(
              r'25\. Dezember, Feiertag: 1\. Weihnachtstag, '
              r'Ferien: Weihnachtsferien, ',
            ),
          ),
          findsOneWidget,
        );
      });

      testWidgets('have days of their own in the list from today', (
        tester,
      ) async {
        await keep(tester);
        await pump(tester, '/calendar?day=2026-12-13');
        await tester.tap(find.byTooltip('Liste'));
        await tester.pumpAndSettle();

        expect(find.text('1. Weihnachtstag'), findsOneWidget);
        // Under the first day of the break and under Christmas Day.
        expect(find.text('Weihnachtsferien'), findsNWidgets(2));
      });

      testWidgets('of a month the device does not keep are read with it', (
        tester,
      ) async {
        await tester.runAsync(() async {
          server.addHoliday('Ostermontag', '2028-04-17');
          await db.writeMeta(calendarWindowKey, '2026-12-01..2027-11-30');
        });
        await pump(tester, '/calendar?day=2028-04-17');
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        expect(find.text('Ostermontag'), findsOneWidget);
      });
    });

    group('search', () {
      Future<void> search(WidgetTester tester, String term) async {
        await tester.enterText(
          find.byKey(const ValueKey('calendar search')),
          term,
        );
        await tester.pump(const Duration(milliseconds: 450));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
      }

      testWidgets('finds by part of a word, day by day, and opens the '
          'occurrence', (tester) async {
        await tester.runAsync(() async {
          final series = server.addOccurrence('Lauftreff', '2026-12-07T18:00');
          server
            ..addOccurrence('Lauftreff', '2026-12-21T18:00', series: series)
            ..addEvent('Lauftreff Vortreffen', '2026-11-02T18:00')
            ..addEvent(
              'Planung',
              '2027-03-02T18:00',
              fields: {'description': 'Strecke'},
            );
        });
        await pump(tester, '/calendar');
        await tester.tap(find.byTooltip('Termine suchen'));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Finde einen Termin - auch wenn du das Datum nicht kennst.',
          ),
          findsOneWidget,
        );
        await search(tester, 'l');
        expect(server.requests, isNot(contains('GET /calendar/search')));
        expect(
          find.text(
            'Finde einen Termin - auch wenn du das Datum nicht kennst.',
          ),
          findsOneWidget,
        );

        await search(tester, 'auftreff');
        expect(server.queries['GET /calendar/search'], {'q': 'auftreff'});
        expect(find.text('2 Treffer'), findsOneWidget);
        expect(find.textContaining('Vortreffen'), findsOneWidget);
        // The series at its next occurrence from today. The heading names
        // the day as the device's own date sees it: "Morgen" on 20.12.
        expect(
          find.text(
            formatDay(
              tester.element(find.byType(CalendarSearchScreen)),
              '2026-12-21',
            ),
          ),
          findsOneWidget,
        );
        expect(find.text('Mo., 7. Dez.'), findsNothing);

        await tester.tap(find.text('Lauftreff'));
        await tester.pumpAndSettle();
        expect(find.textContaining('2026-12-21T18:00'), findsOneWidget);
      });

      testWidgets('says when nothing is found and when the connection is '
          'missing', (tester) async {
        await pump(tester, '/calendar/search');
        await search(tester, 'Zahnarzt');
        expect(
          find.text('Keine Termine für „Zahnarzt“ gefunden.'),
          findsOneWidget,
        );

        server.offline = true;
        await search(tester, 'Zahnärztin');
        expect(
          find.text('Die Suche braucht eine Verbindung zum Server.'),
          findsOneWidget,
        );

        server
          ..offline = false
          ..addEvent('Zahnärztin', '2026-12-15T09:00');
        await tester.tap(find.text('Erneut versuchen'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
        expect(find.text('1 Treffer'), findsOneWidget);
      });
    });

    test('a capped answer tells how many there are in all', () async {
      for (var i = 0; i < 105; i++) {
        server.addEvent('Chor $i', '2026-12-14T19:00');
      }
      final found = await searchEvents(api, 'chor');
      expect(found.rows, hasLength(100));
      expect(found.total, 105);
      expect(found.capped, isTrue);
    });
  });
}
