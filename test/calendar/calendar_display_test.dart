import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/waste/waste_held.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_held.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/calendar/time_grid.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart'
    show calendarWindowKey;
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/core/waste/waste_pickups.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_display.dart';
import 'package:yuvomi_mobile/features/calendar/person_marks.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_layers.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_person_filter.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_screen.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_views.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/events.dart';
import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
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

Map<String, dynamic> _shift(
  int user,
  String day,
  int type,
  String name,
  String code, {
  String? start,
  String? end,
  String color = '#D97706',
}) => {
  'user_id': user,
  'date_key': day,
  // As the server marks a shift that does not end after it began.
  'crosses_midnight': start != null && end != null && end.compareTo(start) <= 0,
  'source': 'extra',
  'extra_id': user * 10 + type,
  'shift_type_id': type,
  'is_free': false,
  'shift_type': {
    'id': type,
    'name': name,
    'short_code': code,
    'start_time': start,
    'end_time': end,
    'color': color,
    'fields': [],
  },
};

final _scheduleRows = <Map<String, dynamic>>[
  {'id': 1, 'display_name': 'Ada', 'avatar_color': '#FF2D55'},
  {'id': 2, 'display_name': 'Ben', 'avatar_color': '#0A84FF'},
  _shift(2, _day(1), 1, 'Frühschicht', 'F', start: '06:00', end: '14:00'),
  _shift(1, _day(1), 2, 'Nachtschicht', 'N', start: '22:00', end: '06:00'),
  _shift(1, _day(1), 3, 'Bereitschaft', 'B', color: '#6B7280'),
];

Map<String, dynamic> _pickup(int type, String name, String color) => {
  'key': '$type:${_day(1)}',
  'date_key': _day(1),
  'type_id': type,
  'type_name': name,
  'type_color': color,
  'origins': [
    {'kind': 'one_off', 'one_off_id': type, 'moved': false},
  ],
};

final _wasteRows = [
  _pickup(1, 'Restmüll', '#6B7280'),
  _pickup(2, 'Papier', '#2563EB'),
];

void main() {
  setUpAll(initializeDateFormatting);
  final l = lookupAppLocalizations(const Locale('de'));

  group('Wie der Kalender zeigt', () {
    test('starts as in the web app, is kept and read back', () {
      const display = CalendarDisplay();
      expect(display.scheduleBlocks, isTrue);
      expect(display.monthTitles, isFalse);
      final chosen = display.copyWith(scheduleBlocks: false, monthTitles: true);
      expect(CalendarDisplay.decode(chosen.encode()), chosen);
      expect(
        CalendarDisplay.decode('{"month_titles":true}'),
        display.copyWith(monthTitles: true),
      );
      expect(CalendarDisplay.decode(null), display);
      expect(CalendarDisplay.decode('kaputt'), display);
      expect(CalendarDisplay.decode('[1]'), display);
    });

    test('a shift with times stands in the hours: to midnight where it '
        'goes on, never under half an hour', () {
      expect(shiftBand('06:00', '14:00'), (start: 360, end: 840));
      expect(shiftBand('22:00', '06:00'), (start: 1320, end: 1440));
      expect(shiftBand('10:00', '10:10'), (start: 600, end: 630));
      expect(shiftBand('23:50', '23:55'), (start: 1430, end: 1440));
      expect(shiftBand('06:00:00', '14:00:00'), (start: 360, end: 840));
      // A shift of the whole day, and one that does not say when.
      expect(shiftBand('08:00', '08:00'), isNull);
      expect(shiftBand('08:00', null), isNull);
      expect(shiftBand(null, null), isNull);
      expect(shiftBand('früh', '14:00'), isNull);
    });

    test('the rest of a shift past midnight stands on the day after: from '
        'midnight to its end, never under half an hour', () {
      expect(shiftTailBand('22:00', '06:00'), (start: 0, end: 360));
      expect(shiftTailBand('20:00', '04:00'), (start: 0, end: 240));
      expect(shiftTailBand('23:00', '00:10'), (start: 0, end: 30));
      expect(shiftTailBand('22:00:00', '06:00:00'), (start: 0, end: 360));
      // Ending at midnight sharp, nothing is left for the day after.
      expect(shiftTailBand('16:00', '00:00'), isNull);
      // Within its day, of the whole day, without times.
      expect(shiftTailBand('06:00', '14:00'), isNull);
      expect(shiftTailBand('08:00', '08:00'), isNull);
      expect(shiftTailBand('22:00', null), isNull);
      expect(shiftTailBand(null, '06:00'), isNull);
      expect(shiftTailBand('spät', '06:00'), isNull);
    });

    test('the week of the year is counted as ISO 8601 does', () {
      expect(isoWeek('2026-12-21'), 52);
      expect(isoWeek('2026-12-27'), 52);
      expect(isoWeek('2026-12-28'), 53);
      expect(isoWeek('2027-01-03'), 53);
      expect(isoWeek('2027-01-04'), 1);
      expect(isoWeek('2026-01-01'), 1);
      expect(isoWeek('2024-12-30'), 1);
      expect(isoWeek('2021-01-03'), 53);
      expect(isoWeek('2026-06-15'), 25);
    });

    test('the field of a month knows the appointments its marks stand '
        'for', () {
      final grid = buildMonthGrid(
        year: 2026,
        month: 12,
        firstWeekday: DateTime.monday,
        events: [
          for (final (title, time) in [
            ('Vier', '16:00'),
            ('Eins', '08:00'),
            ('Drei', '12:00'),
            ('Zwei', '10:00'),
          ])
            PlacedEvent(
              event(title, '2026-12-14T$time'),
              eventSpan(start: '2026-12-14T$time', end: null, allDay: false)!,
            ),
        ],
      );
      final cell = grid.weeks
          .expand((week) => week)
          .firstWhere((c) => c.day == '2026-12-14');
      expect(
        [for (final e in cell.shown) e.event.title],
        ['Eins', 'Zwei', 'Drei'],
      );
      expect(cell.more, 1);
    });
  });

  group('Abfallarten der Ebene', () {
    const known = {1, 2, 3};
    final on = const CalendarLayers().copyWith(waste: true);

    test('none chosen means all; the first one left out leaves the '
        'others, and all of them again is all', () {
      expect(on.showsWasteType(7), isTrue);
      final without2 = on.withWasteType(2, shown: false, known: known);
      expect(without2.wasteTypes, {1, 3});
      expect(without2.showsWasteType(2), isFalse);
      expect(without2.showsWasteType(1), isTrue);
      // A kind that comes later is not among the chosen.
      expect(without2.showsWasteType(7), isFalse);
      final only3 = without2.withWasteType(1, shown: false, known: known);
      expect(only3.wasteTypes, {3});
      final all = only3
          .withWasteType(1, shown: true, known: known)
          .withWasteType(2, shown: true, known: known);
      expect(all.wasteTypes, isEmpty);
      expect(all, on);
    });

    test('a choice counts as a filter while the collections are on', () {
      int hidden(CalendarLayers layers, {bool readable = true}) =>
          layers.hidden(
            publicHeld: false,
            schoolHeld: false,
            scheduleReadable: false,
            wasteReadable: readable,
          );
      final chosen = on.withWasteType(2, shown: false, known: known);
      expect(hidden(on), 0);
      expect(hidden(chosen), 1);
      expect(hidden(chosen.copyWith(waste: false)), 0);
      expect(hidden(chosen, readable: false), 0);
    });

    test('is kept and read back; an old entry has none', () {
      final chosen = on.withWasteType(2, shown: false, known: known);
      expect(CalendarLayers.decode(chosen.encode()), chosen);
      expect(CalendarLayers.decode('{"waste":true}').wasteTypes, isEmpty);
      expect(CalendarLayers.decode('{"waste_types":[1,"x",3]}').wasteTypes, {
        1,
        3,
      });
    });

    test('only the chosen kinds are shown on a day', () {
      final day = layerDays(
        schedule: ScheduleHeld(const []),
        waste: WasteHeld(_wasteRows),
      )[_day(1)]!;
      List<String> shown(CalendarLayers layers) => [
        for (final p
            in day.visible(layers, const CalendarPersonFilter(), me: 1).pickups)
          p.name,
      ];
      expect(shown(on), ['Restmüll', 'Papier']);
      expect(shown(on.withWasteType(2, shown: false, known: {1, 2})), [
        'Restmüll',
      ]);
      expect(shown(const CalendarLayers()), isEmpty);
    });
  });

  group('Die Seite', () {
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
      server
        ..addEvent('Zahnarzt', '${_day(1)}T09:00', end: '${_day(1)}T10:00')
        ..addEvent('Elternabend', '${_day(1)}T19:00')
        ..addEvent('Chor', '${_day(1)}T20:00')
        ..addEvent('Spät', '${_day(1)}T21:00');
      server.wasteOccurrences.addAll(_wasteRows);
      for (final row in _scheduleRows) {
        (row.containsKey('date_key')
                ? server.scheduleEntries
                : server.scheduleMembers)
            .add(row);
      }
    });

    tearDown(() => db.close());

    Future<void> pump(
      WidgetTester tester, {
      double width = 1080,
      double height = 3600,
      String? day,
    }) async {
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        // The month is not kept, so the page reads it from the server.
        await db.writeMeta(calendarWindowKey, '2030-01-01..2030-12-31');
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
        initialLocation: '/calendar?day=${day ?? _day(1)}',
        routes: [
          GoRoute(
            path: '/calendar',
            builder: (context, state) =>
                CalendarScreen(day: state.uri.queryParameters['day']),
          ),
          GoRoute(
            path: '/more/schedule',
            builder: (context, state) => const Text('Schichtplanseite'),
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
            reminderNotifierProvider.overrideWithValue(FakeNotifier()),
            backgroundJobsProvider.overrideWithValue(FakeJobs()),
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

    Future<void> view(WidgetTester tester, String name) async {
      await tester.tap(find.byTooltip(name));
      await settle(tester);
    }

    Finder band(int user, int start) => find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith(
            'grid shift ${_day(1)} $user $start ',
          ),
    );

    testWidgets('a shift with times is a band in the hours of the week, '
        'one without stays a chip; the appointment in its time gives way', (
      tester,
    ) async {
      await pump(tester);
      await view(tester, 'Woche');

      // Ben's early shift and Ada's night, each from its start.
      expect(band(2, 360), findsOneWidget);
      expect(band(1, 1320), findsOneWidget);
      expect(
        find.bySemanticsLabel('Schichtplan: F · Ben, 06:00 – 14:00'),
        findsOneWidget,
      );
      const hour = 56.0;
      expect(tester.getSize(band(2, 360)).height, 8 * hour - 2);
      expect(tester.getSize(band(1, 1320)).height, 2 * hour - 2);
      expect(tester.getSize(band(2, 360)).width, 14);
      // The shift without times is no band: it stays with the whole days.
      expect(find.text('B · Ada'), findsOneWidget);
      expect(find.text('F · Ben'), findsOneWidget);
      expect(
        find.descendant(of: band(2, 360), matching: find.text('F · Ben')),
        findsOneWidget,
      );

      // The dentist at nine stands beside the band, the evening does not.
      final day = find.byKey(ValueKey('grid day ${_day(1)}'));
      final left = tester.getTopLeft(day).dx;
      Finder block(String title) => find.bySemanticsLabel(RegExp('^$title, '));
      expect(tester.getTopLeft(block('Zahnarzt')).dx, left + 16 + 1);
      expect(tester.getTopLeft(block('Elternabend')).dx, left + 1);

      // The label stays in view: scrolled three hours into the shift it
      // stands three hours down its band, and near the end it stops while
      // there is band left to stand in.
      final label = find.descendant(
        of: band(2, 360),
        matching: find.text('F · Ben'),
      );
      final hours = tester
          .state<ScrollableState>(
            find
                .ancestor(of: band(2, 360), matching: find.byType(Scrollable))
                .first,
          )
          .position;
      double down() =>
          tester.getRect(label).top - tester.getRect(band(2, 360)).top;
      hours.jumpTo(4 * hour);
      await tester.pump();
      expect(down(), closeTo(3, 0.5));
      hours.jumpTo(9 * hour);
      await tester.pump();
      expect(down(), closeTo(3 * hour + 3, 0.5));
      hours.jumpTo(13.5 * hour);
      await tester.pump();
      expect(down(), closeTo(8 * hour - 2 - 48 + 3, 0.5));
      hours.jumpTo(8 * hour);
      await tester.pump();

      await tester.tap(band(2, 360));
      await settle(tester);
      expect(find.text('Schichtplanseite'), findsOneWidget);
    });

    Finder bandOn(String day, int user, int start) => find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith(
            'grid shift $day $user $start ',
          ),
    );

    testWidgets('a night shift goes on in the first hours of the day after: '
        'its rest is a band from midnight, what is in its time gives way', (
      tester,
    ) async {
      server
        ..addEvent('Frühsport', '${_day(2)}T05:00', end: '${_day(2)}T05:45')
        ..addEvent('Mittag', '${_day(2)}T12:00', end: '${_day(2)}T13:00');
      await pump(tester);
      await view(tester, 'Woche');

      const hour = 56.0;
      final night = bandOn(_day(1), 1, 1320);
      final rest = bandOn(_day(2), 1, 0);
      expect(night, findsOneWidget);
      expect(rest, findsOneWidget);
      expect(tester.getSize(rest).height, 6 * hour - 2);
      expect(tester.getSize(rest).width, 14);
      // In the first column of the bands of its day.
      final day = find.byKey(ValueKey('grid day ${_day(2)}'));
      expect(tester.getTopLeft(rest).dx, tester.getTopLeft(day).dx + 1);
      expect(
        find.descendant(of: rest, matching: find.text('N · Ada')),
        findsOneWidget,
      );
      // Read out: the night with both its days, the rest with its end.
      expect(
        find.bySemanticsLabel('Schichtplan: N · Ada, 22:00 – morgen 06:00'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Schichtplan: N · Ada, bis 06:00'),
        findsOneWidget,
      );
      // A shift within its day leaves nothing, and the row of whole days
      // names the night on the day it begins only: as band and as rest.
      expect(bandOn(_day(2), 2, 0), findsNothing);
      expect(find.text('N · Ada'), findsNWidgets(2));

      final left = tester.getTopLeft(day).dx;
      Finder block(String title) => find.bySemanticsLabel(RegExp('^$title, '));
      expect(tester.getTopLeft(block('Frühsport')).dx, left + 16 + 1);
      expect(tester.getTopLeft(block('Mittag')).dx, left + 1);
      // The rest begins at midnight: five hours above what begins at five.
      expect(
        tester.getTopLeft(block('Frühsport')).dy - tester.getTopLeft(rest).dy,
        5 * hour,
      );

      await tester.ensureVisible(rest);
      await tester.pumpAndSettle();
      await tester.tap(rest);
      await settle(tester);
      expect(find.text('Schichtplanseite'), findsOneWidget);
    });

    testWidgets('the rest stands in the day view, and in the first column '
        'of the days shown, where the night itself is not among them', (
      tester,
    ) async {
      await pump(tester, day: _day(2));
      await view(tester, 'Tag');
      expect(find.byKey(ValueKey('grid day ${_day(1)}')), findsNothing);
      expect(bandOn(_day(2), 1, 0), findsOneWidget);
      expect(tester.getSize(bandOn(_day(2), 1, 0)).height, 6 * 56.0 - 2);

      await view(tester, 'Woche');
      expect(find.byKey(ValueKey('grid day ${_day(1)}')), findsNothing);
      expect(find.byKey(ValueKey('grid day ${_day(2)}')), findsOneWidget);
      expect(bandOn(_day(2), 1, 0), findsOneWidget);
      // The day after that has nothing of the night.
      expect(bandOn(_day(3), 1, 0), findsNothing);
    });

    testWidgets('the rest follows the people filter and the switch of the '
        'time blocks', (tester) async {
      await pump(tester);
      await view(tester, 'Woche');
      expect(bandOn(_day(2), 1, 0), findsOneWidget);

      // Only Ben: Ada's night is gone, and so is its rest.
      await tap(tester, 'calendar filter');
      await tap(tester, 'calendar person 2');
      await close(tester);
      expect(bandOn(_day(1), 2, 360), findsOneWidget);
      expect(bandOn(_day(1), 1, 1320), findsNothing);
      expect(bandOn(_day(2), 1, 0), findsNothing);

      await tap(tester, 'calendar filter');
      await tap(tester, 'calendar person 2');
      await tap(tester, 'calendar schedule blocks');
      await close(tester);
      // As chips the night stands on the day it begins, and nowhere else.
      expect(bandOn(_day(2), 1, 0), findsNothing);
      expect(find.text('N · Ada'), findsOneWidget);
    });

    testWidgets('switched off, every shift is a chip again; the choice is '
        'kept and the legend names each kind once', (tester) async {
      await pump(tester);
      await view(tester, 'Woche');
      await tap(tester, 'calendar filter');
      expect(find.text('Darstellung'), findsOneWidget);
      expect(find.text(l.calendarScheduleBlocksHint), findsOneWidget);
      final legend = find.byKey(const ValueKey('calendar shift legend'));
      for (final line in [
        'B · Bereitschaft',
        'F · Frühschicht',
        'N · Nachtschicht',
      ]) {
        expect(
          find.descendant(of: legend, matching: find.text(line)),
          findsOneWidget,
        );
      }
      // Only what the people filter shows.
      await tap(tester, 'calendar person 2');
      expect(
        find.descendant(of: legend, matching: find.text('N · Nachtschicht')),
        findsNothing,
      );
      expect(
        find.descendant(of: legend, matching: find.text('F · Frühschicht')),
        findsOneWidget,
      );
      await tap(tester, 'calendar person 2');

      await tap(tester, 'calendar schedule blocks');
      await close(tester);
      expect(band(2, 360), findsNothing);
      expect(band(1, 1320), findsNothing);
      expect(find.text('F · Ben'), findsOneWidget);
      expect(find.text('N · Ada'), findsOneWidget);
      // No filter: the button still says everybody.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('calendar filter')),
          matching: find.text('Alle'),
        ),
        findsOneWidget,
      );
      final kept = await tester.runAsync<String?>(
        () => db.readMeta(calendarDisplayKey),
      );
      expect(CalendarDisplay.decode(kept).scheduleBlocks, isFalse);

      await tester.pumpWidget(const SizedBox());
      await pump(tester);
      await view(tester, 'Woche');
      expect(band(2, 360), findsNothing);
      expect(find.text('F · Ben'), findsOneWidget);
    });

    testWidgets('the kinds of waste stand under their layer once it is on, '
        'and one switched off is gone from the day', (tester) async {
      await pump(tester);
      await tap(tester, 'calendar filter');
      expect(find.byKey(const ValueKey('calendar waste type 1')), findsNothing);
      await tap(tester, 'calendar layer waste');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('calendar waste type 2')),
          matching: find.text('Papier'),
        ),
        findsOneWidget,
      );
      await tap(tester, 'calendar waste type 2');
      await close(tester);
      expect(find.text('Restmüll'), findsOneWidget);
      expect(find.text('Papier'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('calendar filter')),
          matching: find.text('1 Filter aktiv'),
        ),
        findsOneWidget,
      );

      // All of them again is no filter; so is the reset.
      await tap(tester, 'calendar filter');
      await tap(tester, 'calendar waste type 2');
      await close(tester);
      expect(find.text('Papier'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('calendar filter')),
          matching: find.text('Alle'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a tablet names the week of the year over the whole week, '
        'a phone keeps the month over its three days', (tester) async {
      final month = DateFormat.MMMM('de').format(DateTime.parse(_day(1)));
      final year = _day(1).substring(0, 4);
      final week = l.calendarWeekNumber('${isoWeek(_day(1))}', month, year);

      await pump(tester);
      await view(tester, 'Woche');
      expect(find.text(week), findsNothing);
      expect(find.text('$month $year'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await pump(tester, width: 2000);
      expect(find.text(week), findsNothing);
      await view(tester, 'Woche');
      expect(find.text(week), findsOneWidget);
      expect(week, startsWith('KW ${isoWeek(_day(1))} · '));
    });

    testWidgets('"Termintitel" names the appointments in the fields of the '
        'month, three and how many more, and is kept', (tester) async {
      await pump(tester);
      Finder title(String text) => find.descendant(
        of: find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith(
                'month title ${_day(1)} ',
              ),
        ),
        matching: find.text(text),
      );
      expect(title('Zahnarzt'), findsNothing);
      final toggle = find.byKey(const ValueKey('month titles'));
      expect(tester.widget<IconButton>(toggle).isSelected, isFalse);
      expect(find.byTooltip('Termintitel'), findsOneWidget);

      await tester.tap(toggle);
      await settle(tester);
      expect(tester.widget<IconButton>(toggle).isSelected, isTrue);
      expect(title('Zahnarzt'), findsOneWidget);
      expect(title('Elternabend'), findsOneWidget);
      expect(title('Chor'), findsOneWidget);
      expect(title('Spät'), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(ValueKey('month more ${_day(1)}'))).data,
        '+1',
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await pump(tester);
      expect(title('Zahnarzt'), findsOneWidget);
      await tester.tap(toggle);
      await settle(tester);
      expect(title('Zahnarzt'), findsNothing);
    });

    testWidgets('with titles the lower edge of a name shows whom it is '
        'for, the primary one first', (tester) async {
      server.events.clear();
      Map<String, Object> person(int id, String name, String color) => {
        'id': id,
        'display_name': name,
        'color': color,
      };
      server
        ..addEvent(
          'Zoo',
          '${_day(1)}T09:00',
          fields: {
            'assigned_to': 2,
            'assigned_users': [
              person(1, 'Ada', '#FF2D55'),
              person(2, 'Ben', '#0A84FF'),
            ],
          },
        )
        ..addEvent('Chor', '${_day(1)}T20:00');
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('month titles')));
      await settle(tester);
      final marks = [
        for (final chip in tester.widgetList<Container>(
          find.byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith(
                  'month title ${_day(1)} ',
                ),
          ),
        ))
          (chip.foregroundDecoration as PersonMarks?)?.colors,
      ];
      expect(marks, [
        [const Color(0xFF0A84FF), const Color(0xFFFF2D55)],
        null,
      ]);
    });

    testWidgets('with titles the month and its day are one page that '
        'scrolls on a phone, and the month shown stays', (tester) async {
      // 432 by 760 points: the fields with titles alone are 528 high.
      await pump(tester, height: 1900);
      String month(int ahead) {
        final first = DateTime.parse(_day(1));
        return DateFormat.yMMMM('de')
            .format(DateTime(first.year, first.month + ahead));
      }

      expect(find.text(month(0)), findsOneWidget);
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1200);
      await settle(tester);
      expect(find.text(month(1)), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('month titles')));
      await settle(tester);
      expect(tester.takeException(), isNull);
      // Still the month after: the grid kept its page on the way into the
      // list.
      expect(find.text(month(1)), findsOneWidget);
      // The button is under the fields, behind the button for a new
      // appointment; the page scrolls it clear.
      final before = tester.getCenter(
        find.byKey(const ValueKey('month titles')),
      );
      await tester.drag(find.byType(PageView), const Offset(0, -300));
      await settle(tester);
      expect(
        tester.getCenter(find.byKey(const ValueKey('month titles'))).dy,
        lessThan(before.dy - 50),
      );
      await tester.tap(find.byKey(const ValueKey('month titles')));
      await settle(tester);
      expect(find.text(month(1)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}
