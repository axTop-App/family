import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/waste/waste_held.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_held.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/calendar/holidays.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart'
    show calendarHolidaysKey, calendarWindowKey;
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/core/waste/waste_pickups.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_layers.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_person_filter.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

// The sync reads collections from the real day on, so the days of this
// test are counted from it.
final _now = () {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, 12);
}();

/// The day [ahead] days after today, `YYYY-MM-DD`.
String _day(int ahead) => dayOfClock(_now.add(Duration(days: ahead)));

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

final _scheduleRows = <Map<String, dynamic>>[
  {'id': 1, 'display_name': 'Ada', 'avatar_color': '#FF2D55'},
  {'id': 2, 'display_name': 'Ben', 'avatar_color': '#0A84FF'},
  for (final (user, day) in [(2, _day(1)), (1, _day(2))])
    {
      'user_id': user,
      'date_key': day,
      'source': 'extra',
      'extra_id': user,
      'shift_type_id': 1,
      'is_free': false,
      'shift_type': {
        'id': 1,
        'name': 'Frühschicht',
        'short_code': 'F',
        'start_time': '06:00',
        'end_time': '14:00',
        'color': '#D97706',
        'fields': [],
      },
    },
  {
    'user_id': 1,
    'date_key': _day(1),
    'source': 'pattern',
    'position': 3,
    'is_free': true,
  },
];

final _wasteRows = <Map<String, dynamic>>[
  {
    'key': '1:${_day(1)}',
    'date_key': _day(1),
    'type_id': 1,
    'type_name': 'Restmüll',
    'type_color': '#6B7280',
    'origins': [
      {'kind': 'one_off', 'one_off_id': 1, 'moved': false},
    ],
  },
];

/// The calendar lays the shifts of the schedule and the waste collections
/// over its appointments, and lets holidays, shifts, collections and
/// birthdays be switched off one by one, as the web app's layers.
void main() {
  setUpAll(initializeDateFormatting);

  group('the layers', () {
    test('start as in the web app and count what is off', () {
      const layers = CalendarLayers();
      expect(layers.waste, isFalse);
      int hidden(CalendarLayers l) =>
          l.hidden(publicHeld: true, schoolHeld: false, scheduleReadable: true);
      expect(hidden(layers), 0);
      expect(hidden(layers.copyWith(waste: true)), 0);
      expect(hidden(layers.copyWith(school: false)), 0);
      expect(hidden(layers.copyWith(holidays: false, birthdays: false)), 2);
      expect(hidden(layers.copyWith(schedule: false)), 1);
    });

    test('are kept and read back', () {
      final layers = const CalendarLayers().copyWith(
        waste: true,
        birthdays: false,
      );
      expect(CalendarLayers.decode(layers.encode()), layers);
      expect(CalendarLayers.decode('{"waste":true}').holidays, isTrue);
      expect(CalendarLayers.decode('kaputt'), const CalendarLayers());
    });

    test('hold shifts without days off and collections by day', () {
      final days = layerDays(
        schedule: ScheduleHeld(_scheduleRows),
        waste: WasteHeld(_wasteRows),
      );
      expect(days.keys.toSet(), {_day(1), _day(2)});
      final first = days[_day(1)]!;
      expect([for (final s in first.shifts) s.label], ['F · Ben']);
      expect([for (final p in first.pickups) p.name], ['Restmüll']);
      expect(first.colors, ['#6B7280', '#D97706']);

      const layers = CalendarLayers();
      expect(
        first.visible(layers, const CalendarPersonFilter(), me: 1).pickups,
        isEmpty,
      );
      final ada = const CalendarPersonFilter().toggle(1, known: {1, 2});
      expect(
        first.visible(layers.copyWith(waste: true), ada, me: 1),
        isA<LayerDay>()
            .having((d) => d.shifts, 'shifts', isEmpty)
            .having((d) => d.pickups.length, 'pickups', 1),
      );
    });
  });

  group('the page', () {
    late FakeServer server;
    late AppDatabase db;
    late ApiClient api;

    setUp(() async {
      server = FakeServer()..clock = () => _now.toUtc();
      db = AppDatabase(NativeDatabase.memory());
      api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      );
      server
        ..addEvent('Elternabend', '${_day(1)}T19:00')
        ..addEvent(
          'Geburtstag: Oma Hilde',
          _day(1),
          allDay: true,
          fields: {
            'birthday_name': 'Oma Hilde',
            'birthday_date': '1950${_day(1).substring(4)}',
            'birthday_event_kind': 'birthday',
          },
        )
        ..addHoliday('Probefeiertag', _day(1));
      // What the sync reads for the schedule and the waste collection.
      server.wasteOccurrences.addAll(_wasteRows);
      for (final row in _scheduleRows) {
        (row.containsKey('date_key')
                ? server.scheduleEntries
                : server.scheduleMembers)
            .add(row);
      }
    });

    tearDown(() => db.close());

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 3400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        // The month is not kept, so the page reads it from the server.
        await db.writeMeta(calendarWindowKey, '2030-01-01..2030-12-31');
        final holidays = await readHolidayRows(api, _day(-40), _day(400));
        await db.writeMeta(calendarHolidaysKey, jsonEncode(holidays));
        final store = AreaStore(db);
        await store.replace(scheduleArea, _scheduleRows, idOf: scheduleRowId);
        await store.replace(wasteArea, _wasteRows, idOf: wasteRowId);
        for (final (id, name) in [(1, 'Ada'), (2, 'Ben')]) {
          await db
              .into(db.members)
              .insertOnConflictUpdate(
                MembersCompanion.insert(
                  id: Value(id),
                  displayName: name,
                  avatarColor: '#0A84FF',
                ),
              );
        }
      });
      final router = GoRouter(
        initialLocation: '/calendar?day=${_day(1)}',
        routes: [
          GoRoute(
            path: '/calendar',
            builder: (context, state) =>
                CalendarScreen(day: state.uri.queryParameters['day']),
          ),
          GoRoute(
            path: '/more/waste',
            builder: (context, state) => const Text('Entsorgungsseite'),
          ),
        ],
      );
      addTearDown(router.dispose);
      final session = Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: 'secret',
        account: const Account(
          user: SessionUser(
            id: 1,
            username: 'ada',
            displayName: 'Ada',
            avatarColor: '#FF2D55',
          ),
          modules: {'calendar': 'read', 'schedule': 'read', 'waste': 'read'},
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

    Future<void> tap(WidgetTester tester, String key) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(key)));
      await settle(tester);
    }

    Future<void> close(WidgetTester tester) async {
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);
    }

    Finder button(String text) => find.descendant(
      of: find.byKey(const ValueKey('calendar filter')),
      matching: find.text(text),
    );

    testWidgets('shows the shift, the collection once switched on, and '
        'hides holidays and birthdays', (tester) async {
      await pump(tester);
      expect(find.text('F · Ben'), findsOneWidget);
      expect(find.text('Schichtplan · 06:00 – 14:00'), findsOneWidget);
      expect(find.text('Restmüll'), findsNothing);
      expect(find.text('Probefeiertag'), findsOneWidget);
      expect(find.textContaining('Oma Hilde'), findsOneWidget);
      expect(find.byKey(ValueKey('layer mark ${_day(1)} 0')), findsOne);

      await tap(tester, 'calendar filter');
      expect(find.text('Ebenen'), findsOneWidget);
      expect(find.text('Schulferien'), findsNothing);
      await tap(tester, 'calendar layer waste');
      await tap(tester, 'calendar layer holidays');
      await tap(tester, 'calendar layer birthdays');
      await close(tester);

      expect(find.text('Restmüll'), findsOneWidget);
      expect(find.text('Probefeiertag'), findsNothing);
      expect(find.textContaining('Oma Hilde'), findsNothing);
      expect(find.text('Elternabend'), findsOneWidget);
      expect(button('2 Filter aktiv'), findsOneWidget);
      expect(find.byKey(ValueKey('layer mark ${_day(1)} 1')), findsOneWidget);

      await tester.tap(find.text('Restmüll'));
      await settle(tester);
      expect(find.text('Entsorgungsseite'), findsOneWidget);
    });

    testWidgets('the people filter holds for shifts, the choice is kept', (
      tester,
    ) async {
      await pump(tester);
      await tap(tester, 'calendar filter');
      await tap(tester, 'calendar person 1');
      await tap(tester, 'calendar layer schedule');
      await tap(tester, 'calendar layer schedule');
      await close(tester);
      expect(find.text('F · Ben'), findsNothing);

      await tester.tap(find.byTooltip('Liste'));
      await settle(tester);
      // Ada's shift the day after has a day of its own in the list.
      expect(find.text('F · Ada'), findsOneWidget);

      await tap(tester, 'calendar filter');
      await tap(tester, 'calendar layer schedule');
      await close(tester);
      expect(find.text('F · Ada'), findsNothing);
      final kept = await tester.runAsync(() => db.readMeta(calendarLayersKey));
      expect(CalendarLayers.decode(kept).schedule, isFalse);

      await tester.pumpWidget(const SizedBox());
      await pump(tester);
      expect(find.text('F · Ben'), findsNothing);
      expect(button('2 Filter aktiv'), findsOneWidget);

      await tap(tester, 'calendar filter');
      await tap(tester, 'calendar filter reset');
      await close(tester);
      expect(find.text('F · Ben'), findsOneWidget);
      expect(button('Alle'), findsOneWidget);
    });
  });
}

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}
