import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/calendar/calendar_reader.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart'
    show calendarWindowKey;
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

// Monday, 21 December 2026, noon.
final _now = DateTime(2026, 12, 21, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(initializeDateFormatting);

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
      ..addEvent('Weihnachtsmarkt', '2026-12-21T17:00', end: '2026-12-21T20:00')
      ..addEvent('Elternabend', '2026-12-22T19:00', end: '2026-12-22T21:00')
      ..addEvent('Kinderturnen', '2026-12-22T18:30', end: '2026-12-22T19:30')
      ..addEvent('Zahnarzt Ben', '2026-12-23T09:00', end: '2026-12-23T10:00')
      ..addEvent('Nachtschicht', '2026-12-23T22:00', end: '2026-12-24T02:00')
      ..addEvent('Silvesterlauf', '2026-12-31T10:00', end: '2026-12-31T12:00')
      ..addEvent(
        'Geburtstag: Oma Hilde',
        '2026-12-24',
        allDay: true,
        fields: {
          'birthday_name': 'Oma Hilde',
          'birthday_date': '1950-12-24',
          'birthday_event_kind': 'birthday',
        },
      );
  });

  tearDown(() => db.close());

  /// The calendar at 21 December, at [width] logical points.
  Future<void> pump(WidgetTester tester, {double width = 432}) async {
    tester.view.physicalSize = Size(width * 2.5, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.runAsync(
      // December and January are not kept: the page reads them.
      () => db.writeMeta(calendarWindowKey, '2027-02-01..2027-11-30'),
    );
    final router = GoRouter(
      initialLocation: '/calendar?day=2026-12-21',
      routes: [
        GoRoute(
          path: '/calendar',
          builder: (context, state) =>
              CalendarScreen(day: state.uri.queryParameters['day']),
        ),
        GoRoute(
          path: '/calendar/event/:id',
          builder: (context, state) =>
              Text('Termin ${state.pathParameters['id']}'),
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
    await _settle(tester);
  }

  Finder day(String key) => find.byKey(ValueKey('grid day $key'));

  Future<void> view(WidgetTester tester, String name) async {
    await tester.tap(find.byTooltip(name));
    await _settle(tester);
  }

  Future<void> swipe(WidgetTester tester, String view) async {
    await tester.drag(
      find.byKey(ValueKey('calendar $view')),
      const Offset(-500, 0),
    );
    await _settle(tester);
  }

  double widthOf(WidgetTester tester, String title) => tester
      .getSize(
        find
            .ancestor(of: find.text(title), matching: find.byType(InkWell))
            .first,
      )
      .width;

  testWidgets('the week on a phone: three days from the one chosen, by the '
      'clock; those at the same time side by side', (tester) async {
    await pump(tester);
    await view(tester, 'Woche');

    expect(day('2026-12-21'), findsOne);
    expect(day('2026-12-22'), findsOne);
    expect(day('2026-12-23'), findsOne);
    expect(day('2026-12-24'), findsNothing);
    expect(find.text('Dezember 2026'), findsOne);
    for (final title in [
      'Weihnachtsmarkt',
      'Elternabend',
      'Kinderturnen',
      'Zahnarzt Ben',
      'Nachtschicht',
    ]) {
      expect(find.text(title), findsOne, reason: title);
    }
    expect(
      find.descendant(
        of: find
            .ancestor(
              of: find.text('Weihnachtsmarkt'),
              matching: find.byType(InkWell),
            )
            .first,
        matching: find.textContaining('20:00'),
      ),
      findsOne,
    );
    // Today has the line of the time.
    expect(find.byKey(const ValueKey('grid now')), findsOne);

    final whole = widthOf(tester, 'Weihnachtsmarkt');
    final half = widthOf(tester, 'Elternabend');
    expect(widthOf(tester, 'Kinderturnen'), half);
    expect(half, lessThan(whole * 0.6));
    final elternabend = tester.getTopLeft(find.text('Elternabend'));
    final kinderturnen = tester.getTopLeft(find.text('Kinderturnen'));
    expect(kinderturnen.dy, lessThan(elternabend.dy));
    expect(kinderturnen.dx, isNot(elternabend.dx));
  });

  testWidgets('swiping turns three days on; the night goes on past '
      'midnight, the birthday stands among whole days', (tester) async {
    await pump(tester);
    await view(tester, 'Woche');
    await swipe(tester, 'week');

    expect(day('2026-12-24'), findsOne);
    expect(day('2026-12-26'), findsOne);
    expect(day('2026-12-21'), findsNothing);
    expect(find.text('Nachtschicht'), findsOne);
    expect(find.textContaining('Oma Hilde'), findsOne);
    expect(find.text('ganztägig'), findsOne);
    expect(find.byKey(const ValueKey('grid now')), findsNothing);

    await tester.tap(find.byTooltip('Heute'));
    await _settle(tester);
    expect(day('2026-12-21'), findsOne);
    expect(find.text('Weihnachtsmarkt'), findsOne);
  });

  testWidgets('a head opens its day; the day turns by one; an appointment '
      'opens its page', (tester) async {
    await pump(tester);
    await view(tester, 'Woche');
    await tester.tap(day('2026-12-22'));
    await _settle(tester);

    expect(day('2026-12-22'), findsNothing);
    expect(find.text('Elternabend'), findsOne);
    expect(find.text('Kinderturnen'), findsOne);
    expect(find.text('Weihnachtsmarkt'), findsNothing);

    await swipe(tester, 'day');
    expect(find.text('Zahnarzt Ben'), findsOne);
    expect(find.text('Elternabend'), findsNothing);

    await tester.tap(find.text('Zahnarzt Ben'));
    await _settle(tester);
    expect(find.textContaining('Termin '), findsOne);
  });

  testWidgets('a tablet shows the whole week from Monday', (tester) async {
    await pump(tester, width: 800);
    await view(tester, 'Woche');
    for (final d in ['21', '22', '23', '24', '25', '26', '27']) {
      expect(day('2026-12-$d'), findsOne, reason: d);
    }
    expect(day('2026-12-28'), findsNothing);
  });

  testWidgets('turned wide and back, the week starts around the day chosen', (
    tester,
  ) async {
    await pump(tester);
    await view(tester, 'Woche');
    await swipe(tester, 'week');
    expect(day('2026-12-24'), findsOne);

    tester.view.physicalSize = const Size(800 * 2.5, 2400);
    await _settle(tester);
    for (final d in ['21', '22', '23', '24', '25', '26', '27']) {
      expect(day('2026-12-$d'), findsOne, reason: d);
    }

    tester.view.physicalSize = const Size(432 * 2.5, 2400);
    await _settle(tester);
    expect(day('2026-12-24'), findsOne);
    expect(day('2026-12-26'), findsOne);
    expect(day('2026-12-23'), findsNothing);
  });

  testWidgets('without network it says so over the grid', (tester) async {
    await pump(tester);
    server.offline = true;
    await view(tester, 'Woche');
    await swipe(tester, 'week');
    await swipe(tester, 'week');
    await swipe(tester, 'week');
    // 30 December to 1 January: January is not read either.
    expect(day('2027-01-01'), findsOne);
    expect(find.byKey(const ValueKey('grid not loaded')), findsOne);
    expect(
      find.text('Dieser Monat kann ohne Netz nicht geladen werden.'),
      findsOne,
    );
    // December, read before, stays.
    expect(find.text('Silvesterlauf'), findsOne);
  });

  group('the bell of an appointment a reminder of mine goes off for', () {
    final bell = find.byIcon(Icons.notifications_outlined);
    final inHours = find.byKey(const ValueKey('grid event bell'));

    int idOf(String title) =>
        server.events.firstWhere((e) => e['title'] == title)['id'] as int;

    test('the reader takes has_reminder as the server says it, and nothing '
        'where it does not', () {
      Map<String, dynamic> row([Object? flag]) => {
        'id': 5,
        'title': 'Chorprobe',
        'start_datetime': '2026-12-23T19:00',
        'all_day': 0,
        'has_reminder': ?flag,
      };
      expect(eventFromJson(row(true))!.hasReminder, isTrue);
      expect(eventFromJson(row(false))!.hasReminder, isFalse);
      expect(eventFromJson(row())!.hasReminder, isNull);
    });

    testWidgets('in the list of the day and in the hours; not for '
        "somebody else's reminder, not in a narrow block", (tester) async {
      server
        ..reminderFlags = true
        ..addReminder(
          'event',
          idOf('Weihnachtsmarkt'),
          DateTime.utc(2026, 12, 21, 15),
        )
        ..addReminder(
          'event',
          idOf('Zahnarzt Ben'),
          DateTime.utc(2026, 12, 23, 7),
          {'created_by': 2},
        )
        // Stands beside Elternabend: no room for a mark.
        ..addReminder(
          'event',
          idOf('Kinderturnen'),
          DateTime.utc(2026, 12, 22, 17),
        );
      await pump(tester);

      // Under the month: the day chosen.
      expect(
        find.descendant(
          of: find
              .ancestor(
                of: find.text('Weihnachtsmarkt'),
                matching: find.byType(ListTile),
              )
              .first,
          matching: bell,
        ),
        findsOne,
      );
      expect(bell, findsOne);

      await view(tester, 'Woche');
      expect(inHours, findsOne);
      expect(
        find.descendant(
          of: find.byKey(
            ValueKey('grid event ${idOf('Weihnachtsmarkt')}  2026-12-21'),
          ),
          matching: inHours,
        ),
        findsOne,
      );
      expect(find.text('Zahnarzt Ben'), findsOne);
      expect(find.text('Kinderturnen'), findsOne);

      // On a day of its own half the width is room enough.
      await tester.tap(day('2026-12-22'));
      await _settle(tester);
      expect(inHours, findsOne);
      expect(find.text('Elternabend'), findsOne);
      expect(find.text('Kinderturnen'), findsNothing);
      expect(find.textContaining('Kinderturnen'), findsOne);
    });

    testWidgets('of a series only the occurrence the reminder belongs to', (
      tester,
    ) async {
      server.reminderFlags = true;
      final series = server.addOccurrence(
        'Frühsport',
        '2026-12-21T07:00',
        end: '2026-12-21T07:45',
      );
      server
        ..addOccurrence(
          'Frühsport',
          '2026-12-22T07:00',
          end: '2026-12-22T07:45',
          series: series,
        )
        ..addOccurrence(
          'Frühsport',
          '2026-12-23T07:00',
          end: '2026-12-23T07:45',
          series: series,
        )
        // After the first, before the second.
        ..addReminder('event', series, DateTime.utc(2026, 12, 21, 18));
      await pump(tester);
      await view(tester, 'Woche');

      expect(inHours, findsOne);
      expect(
        find.descendant(
          of: find.byKey(
            ValueKey('grid event $series 2026-12-22T07:00:00 2026-12-22'),
          ),
          matching: inHours,
        ),
        findsOne,
      );
    });

    testWidgets('a server that does not say it: no bell', (tester) async {
      server.reminderFlags = false;
      server.addReminder(
        'event',
        idOf('Weihnachtsmarkt'),
        DateTime.utc(2026, 12, 21, 15),
      );
      await pump(tester);

      expect(find.text('Weihnachtsmarkt'), findsWidgets);
      expect(bell, findsNothing);
      await view(tester, 'Woche');
      expect(find.text('Weihnachtsmarkt'), findsOne);
      expect(inHours, findsNothing);
    });
  });
}
