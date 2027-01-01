import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/calendar/own_calendars.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_providers.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_screen.dart';
import 'package:yuvomi_mobile/features/calendar/own_calendars_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// The household's own calendars, managed as in the web app.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late ApiClient api;

  setUp(() {
    server = FakeServer()..clock = () => _now.toUtc();
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
  });

  group('the writer', () {
    late int refreshed;
    late int rightsRead;
    late OwnCalendarWriter writer;

    setUp(() {
      refreshed = 0;
      rightsRead = 0;
      writer = OwnCalendarWriter(
        api: api,
        refresh: () async => refreshed++,
        refreshRights: () async => rightsRead++,
        sessionEnded: () async {},
      );
    });

    test('files a calendar, then reads the calendar again', () async {
      expect(await writer.create('  Arbeit ', '#ea580c', key: 'k1'), isNull);
      expect(server.bodies['POST /calendar/calendars'], {
        'name': 'Arbeit',
        'color': '#ea580c',
      });
      final calendars = await readOwnCalendars(api);
      expect([for (final c in calendars) c.name], ['Yuvomi', 'Arbeit']);
      expect(calendars.last.color, '#EA580C');
      expect(calendars.first.isDefault, isTrue);
      expect(refreshed, 1);

      expect(
        await writer.create('x' * 81, '#EA580C', key: 'k2'),
        OwnCalendarFailure.nameInvalid,
      );
      expect(refreshed, 1);
    });

    test('sends only what changed, and nothing where nothing did', () async {
      await writer.create('Arbeit', '#EA580C', key: 'k1');
      final arbeit = (await readOwnCalendars(api)).last;

      expect(
        await writer.change(arbeit, name: 'Arbeit ', color: '#ea580c'),
        isNull,
      );
      expect(server.requests.where((r) => r.startsWith('PUT')), isEmpty);

      expect(
        await writer.change(arbeit, name: 'Büro', color: '#EA580C'),
        isNull,
      );
      expect(server.bodies['PUT /calendar/calendars/${arbeit.id}'], {
        'name': 'Büro',
      });
      expect((await readOwnCalendars(api)).last.name, 'Büro');
    });

    test('says what new appointments start with, and only what changed of '
        'it', () async {
      const parents = NewEventPresets(people: [2], visibility: 'assignees');
      expect(
        await writer.create('Eltern', '#EA580C', key: 'k1', newEvents: parents),
        isNull,
      );
      expect(server.bodies['POST /calendar/calendars'], {
        'name': 'Eltern',
        'color': '#EA580C',
        'default_assignee_user_ids': [2],
        'default_visibility': 'assignees',
      });
      final made = (await readOwnCalendars(api)).last;
      expect(made.newEvents!.people, [2]);
      expect(made.newEvents!.visibility, 'assignees');

      await writer.change(
        made,
        name: made.name,
        color: made.color,
        newEvents: const NewEventPresets(people: [2]).changeFrom(parents),
      );
      expect(server.bodies['PUT /calendar/calendars/${made.id}'], {
        'default_visibility': 'all',
      });
      // Somebody who left the household does not fall out by itself.
      expect(
        const NewEventPresets(people: [2])
            .changeFrom(const NewEventPresets(people: [9, 2]).among({1, 2})),
        isEmpty,
      );
    });

    test('an older server keeps no such thing', () async {
      server.version = '2.95.0';
      await writer.create('Eltern', '#EA580C', key: 'k1');
      expect((await readOwnCalendars(api)).last.newEvents, isNull);
    });

    test('deleting moves the appointments to the default calendar; one '
        'already gone counts as deleted', () async {
      await writer.create('Arbeit', '#EA580C', key: 'k1');
      final arbeit = (await readOwnCalendars(api)).last;
      server.addEvent(
        'Kundentermin',
        '2026-12-16T10:00',
        fields: {'local_calendar_id': arbeit.id},
      );
      expect((await readOwnCalendars(api)).last.eventCount, 1);

      expect(await writer.delete(arbeit), isNull);
      final left = await readOwnCalendars(api);
      expect([for (final c in left) c.name], ['Yuvomi']);
      expect(left.single.eventCount, 1);
      expect(server.events.single['local_calendar_id'], 1);

      expect(await writer.delete(arbeit), isNull);
    });

    test('deleting with a choice: the appointments go along, or move to the '
        'calendar named; an older server is not asked', () async {
      expect(await writer.offersDeleteChoice(), isTrue);
      await writer.create('Arbeit', '#EA580C', key: 'k1');
      await writer.create('Sport', '#16A34A', key: 'k2');
      final [_, arbeit, sport] = await readOwnCalendars(api);
      server
        ..addEvent(
          'Kundentermin',
          '2026-12-16T10:00',
          fields: {'local_calendar_id': arbeit.id},
        )
        ..addEvent(
          'Lauftreff',
          '2026-12-17T18:00',
          fields: {'local_calendar_id': sport.id},
        );

      expect(
        await writer.delete(sport, events: MoveCalendarEvents(arbeit.id)),
        isNull,
      );
      expect(
        [for (final e in server.events) e['local_calendar_id']],
        [arbeit.id, arbeit.id],
      );
      expect(
        await writer.delete(arbeit, events: const DeleteCalendarEvents()),
        isNull,
      );
      expect(server.events, isEmpty);

      server.version = '2.95.0';
      expect(await writer.offersDeleteChoice(), isFalse);
    });

    test('says what the server refuses', () async {
      final yuvomi = (await readOwnCalendars(api)).single;
      expect(await writer.delete(yuvomi), OwnCalendarFailure.failed);

      await writer.create('Sport', '#16A34A', key: 'k1');
      final sport = (await readOwnCalendars(api)).last;
      server.exportedCalendars.add(sport.id);
      expect(await writer.delete(sport), OwnCalendarFailure.feedAdminOnly);

      expect(await writer.reorder([sport.id]), OwnCalendarFailure.orderChanged);
      expect(await writer.reorder([sport.id, yuvomi.id]), isNull);
      expect(
        [for (final c in await readOwnCalendars(api)) c.name],
        ['Sport', 'Yuvomi'],
      );

      server.calendar = 'read';
      expect(
        await writer.create('Chor', '#16A34A', key: 'k2'),
        OwnCalendarFailure.notAllowed,
      );
      expect(rightsRead, 1);

      server
        ..calendar = 'write'
        ..offline = true;
      expect(
        await writer.change(sport, name: 'Fußball', color: sport.color),
        OwnCalendarFailure.offline,
      );
    });
  });

  group('the page', () {
    late AppDatabase db;

    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    Future<void> pump(
      WidgetTester tester, {
      String right = 'write',
      String location = '/calendar/calendars',
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      server.calendar = right;
      final router = GoRouter(
        initialLocation: location,
        routes: [
          GoRoute(
            path: '/calendar',
            builder: (context, state) => const CalendarScreen(),
          ),
          GoRoute(
            path: '/calendar/calendars',
            builder: (context, state) => const OwnCalendarsScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);
      final session = Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: 'secret',
        account: Account(
          user: const SessionUser(
            id: 2,
            username: 'ben',
            displayName: 'Ben',
            avatarColor: '#0A84FF',
          ),
          modules: {'calendar': right},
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
      await settle(tester);
    }

    testWidgets('files, renames and deletes a calendar; the default one '
        'offers no deleting', (tester) async {
      server.addEvent('Zahnarzt', '2026-12-15T09:00');
      await pump(tester);
      expect(find.text('Yuvomi'), findsOneWidget);
      expect(find.text('Standardkalender · 1 Termin'), findsOneWidget);

      await tester.tap(find.text('Neuer Kalender'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Arbeit');
      await tester.tap(find.text('Speichern'));
      await settle(tester);
      expect(find.text('Arbeit'), findsOneWidget);
      expect(find.text('0 Termine'), findsOneWidget);
      expect(server.localCalendars.last['color'], ownCalendarColorDefault);

      await tester.tap(find.text('Arbeit'));
      await tester.pumpAndSettle();
      expect(find.text('Kalender bearbeiten'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Büro');
      await tester.tap(find.text('Speichern'));
      await settle(tester);
      expect(find.text('Büro'), findsOneWidget);

      await tester.tap(find.text('Büro'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('"Büro" löschen?'), findsOneWidget);
      expect(
        find.textContaining('in den Standardkalender verschoben'),
        findsOneWidget,
      );
      await tester.tap(find.text('Löschen').last);
      await settle(tester);
      expect(find.text('Büro'), findsNothing);

      // With appointments in it the person chooses what becomes of them.
      server.localCalendars.add({
        'id': 7,
        'name': 'Sport',
        'color': '#16A34A',
        'is_default': false,
        'sort_order': 1,
      });
      server.addEvent(
        'Lauftreff',
        '2026-12-17T18:00',
        fields: {'local_calendar_id': 7},
      );
      // The page reads again, as after pulling down.
      ProviderScope.containerOf(tester.element(find.byType(OwnCalendarsScreen)))
          .invalidate(ownCalendarsProvider);
      await settle(tester);
      await tester.tap(find.text('Sport'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen'));
      await settle(tester);
      expect(find.text('In diesen Kalender verschieben'), findsOneWidget);
      await tester.tap(find.text('Auch die Termine löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen').last);
      await settle(tester);
      expect(find.text('Sport'), findsNothing);
      expect(server.events.where((e) => e['title'] == 'Lauftreff'), isEmpty);

      await tester.tap(find.text('Yuvomi'));
      await tester.pumpAndSettle();
      expect(find.text('Kalender bearbeiten'), findsOneWidget);
      expect(find.text('Löschen'), findsNothing);
    });

    testWidgets('puts the calendars in the order dragged', (tester) async {
      server.localCalendars.add({
        'id': 50,
        'name': 'Sport',
        'color': '#16A34A',
        'is_default': false,
        'sort_order': 1,
      });
      await pump(tester);
      final handles = find.byIcon(Icons.drag_handle);
      expect(handles, findsNWidgets(2));
      final gesture = await tester.startGesture(tester.getCenter(handles.last));
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, -8));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await settle(tester);
      expect(server.bodies['PATCH /calendar/calendars/reorder'], {
        'order': [50, 1],
      });
      expect(
        tester.getTopLeft(find.text('Sport')).dy,
        lessThan(tester.getTopLeft(find.text('Yuvomi')).dy),
      );
    });

    testWidgets('only shows the calendars to an account that may only read '
        'them', (tester) async {
      await pump(tester, right: 'read');
      expect(find.text('Yuvomi'), findsOneWidget);
      expect(find.text('Neuer Kalender'), findsNothing);
      expect(find.byIcon(Icons.drag_handle), findsNothing);
      await tester.tap(find.text('Yuvomi'));
      await tester.pumpAndSettle();
      expect(find.text('Kalender bearbeiten'), findsNothing);
    });

    testWidgets('opens from the menu of the calendar', (tester) async {
      await pump(tester, right: 'read', location: '/calendar');
      await tester.tap(find.byTooltip('Mehr'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kalender verwalten'));
      await settle(tester);
      expect(find.text('Standardkalender · 0 Termine'), findsOneWidget);
    });

    testWidgets('says that it needs a connection, and tries again', (
      tester,
    ) async {
      server.offline = true;
      await pump(tester);
      expect(
        find.text('Kalender verwalten geht nur mit Verbindung zum Server.'),
        findsOneWidget,
      );
      expect(find.text('Neuer Kalender'), findsNothing);

      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await settle(tester);
      expect(find.text('Yuvomi'), findsOneWidget);
    });
  });
}

/// Lets the fake server answer, then the page settle.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pumpAndSettle();
  }
}
