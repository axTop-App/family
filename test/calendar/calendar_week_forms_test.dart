import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/calendar/event_scope.dart';
import 'package:yuvomi_mobile/core/calendar/time_grid.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart'
    show calendarWindowKey;
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/core/waste/waste_pickups.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_display.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_layers.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_person_filter.dart';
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

Map<String, dynamic> _person(int id, String name) => {
  'id': id,
  'display_name': name,
  'color': '#2563EB',
};

LayerShift _shift(int user, String who, {String? start, String? end}) =>
    LayerShift(
      ShiftDay(
        userId: user,
        day: DateTime.utc(2026, 12, 22),
        source: ShiftSource.extra,
        name: 'Früh',
        shortCode: 'F',
        start: start,
        end: end,
      ),
      who,
    );

void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;
  late List<String> opened;

  setUp(() async {
    server = FakeServer()..clock = () => _now.toUtc();
    db = AppDatabase(NativeDatabase.memory());
    opened = [];
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    for (final (id, name) in [(1, 'Ada'), (2, 'Ben')]) {
      await db
          .into(db.members)
          .insert(MemberRow(id: id, displayName: name, avatarColor: '#FF2D55'));
    }
  });

  tearDown(() => db.close());

  Future<void> pump(
    WidgetTester tester, {
    double width = 432,
    double height = 960,
    String calendar = 'write',
    WeekForm form = WeekForm.hours,
    CalendarPersonFilter filter = const CalendarPersonFilter(),
    CalendarLayers layers = const CalendarLayers(),
    Map<String, LayerDay> layerDays = const {},
    double textScale = 1,
    Locale locale = const Locale('de'),
  }) async {
    tester.view.physicalSize = Size(width * 2, height * 2);
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await db.writeMeta(calendarWindowKey, '2027-02-01..2027-11-30');
      await db.writeMeta(
        calendarDisplayKey,
        CalendarDisplay(weekForm: form).encode(),
      );
      await db.writeMeta(calendarPersonFilterKey, filter.encode());
      await db.writeMeta(calendarLayersKey, layers.encode());
    });
    Widget page(BuildContext context, GoRouterState state) {
      opened.add(state.uri.toString());
      return Scaffold(appBar: AppBar(), body: Text('Seite ${state.uri}'));
    }

    final router = GoRouter(
      initialLocation: '/calendar?day=2026-12-21',
      routes: [
        GoRoute(
          path: '/calendar',
          builder: (context, state) =>
              CalendarScreen(day: state.uri.queryParameters['day']),
        ),
        for (final path in [
          '/calendar/new',
          '/calendar/event/:id',
          '/tasks/:id',
          '/more/schedule',
          '/more/waste',
        ])
          GoRoute(path: path, builder: page),
      ],
    );
    addTearDown(router.dispose);
    final session = Session(
      server: Uri.parse('https://yuvomi.test'),
      credential: 'secret',
      account: Account(
        user: const SessionUser(
          id: 1,
          username: 'ada',
          displayName: 'Ada',
          avatarColor: '#FF2D55',
        ),
        modules: {'calendar': calendar},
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
          calendarLayerDaysProvider.overrideWithValue(layerDays),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          locale: locale,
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

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await _settle(tester);
  }

  /// The titles among [titles] that stand in the widget with [within].
  List<String> inside(String within, List<String> titles) => [
    for (final title in titles)
      if (find
          .descendant(
            of: key(within),
            matching: find.textContaining(title, findRichText: true),
          )
          .evaluate()
          .isNotEmpty)
        title,
  ];

  test('the week of the year of a week that starts on a Sunday is that of '
      'its Thursday', () {
    // From Monday on it is the ISO week.
    expect(weekNumberOf('2026-12-27', DateTime.monday), 52);
    expect(weekNumberOf('2026-12-28', DateTime.monday), 53);
    // Sunday 27 December begins the week of Thursday 31.
    expect(weekNumberOf('2026-12-26', DateTime.sunday), 52);
    expect(weekNumberOf('2026-12-27', DateTime.sunday), 53);
    expect(weekNumberOf('2027-01-02', DateTime.sunday), 53);
    expect(weekNumberOf('2027-01-03', DateTime.sunday), 1);
    // And from Saturday on.
    expect(weekNumberOf('2026-12-26', DateTime.saturday), 53);
  });

  test('the form of the week is kept; an unknown one is the hours', () {
    const people = CalendarDisplay(weekForm: WeekForm.people);
    expect(CalendarDisplay.decode(people.encode()), people);
    expect(
      CalendarDisplay.decode('{"week_form":"kreis"}').weekForm,
      WeekForm.hours,
    );
    expect(
      CalendarDisplay.decode('{"month_titles":true}'),
      const CalendarDisplay(monthTitles: true),
    );
  });

  test('which columns a filter leaves', () {
    const none = CalendarPersonFilter();
    expect(none.showsColumn(null, me: 1), isTrue);
    expect(none.showsColumn(2, me: 1), isTrue);
    const ben = CalendarPersonFilter(people: {2});
    expect(ben.showsColumn(2, me: 1), isTrue);
    expect(ben.showsColumn(1, me: 1), isFalse);
    expect(ben.showsColumn(null, me: 1), isFalse);
    const nobody = CalendarPersonFilter(unassigned: true);
    expect(nobody.showsColumn(null, me: 1), isTrue);
    expect(nobody.showsColumn(1, me: 1), isFalse);
    const mine = CalendarPersonFilter(mine: true);
    expect(mine.showsColumn(1, me: 1), isTrue);
    expect(mine.showsColumn(2, me: 1), isFalse);
    expect(mine.showsColumn(null, me: 1), isFalse);
    // A wall display has no "me".
    expect(mine.showsColumn(2, me: null), isTrue);
    // What is mine and Ben's stands in Ben's column.
    const both = CalendarPersonFilter(mine: true, people: {2});
    expect(both.showsColumn(2, me: 1), isTrue);
    expect(both.showsColumn(1, me: 1), isFalse);
  });

  test('the way to a new appointment for somebody', () {
    expect(newEventRoute('2026-12-22'), '/calendar/new?day=2026-12-22');
    List<int>? people(List<int>? of) => peopleOfRoute(
      Uri.parse(newEventRoute('2026-12-22', people: of)).queryParameters['for'],
    );
    expect(people(null), isNull);
    expect(people([2]), [2]);
    expect(people([1, 2]), [1, 2]);
    // The whole family: chosen, and nobody.
    expect(people([]), isEmpty);
  });

  group('the month', () {
    testWidgets('names the week of the year before each row', (tester) async {
      await pump(tester);
      for (final week in [49, 50, 51, 52, 53]) {
        final number = key('month week $week');
        expect(number, findsOne, reason: '$week');
      }
      expect(find.bySemanticsLabel('Kalenderwoche 52'), findsOne);
      // Before the row with the 21st.
      final row = tester.getCenter(key('month week 52')).dy;
      expect(
        (tester.getCenter(find.text('21').last).dy - row).abs(),
        lessThan(12),
      );
      expect(
        tester.getCenter(key('month week 52')).dx,
        lessThan(tester.getCenter(find.text('21').last).dx),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('blocks', () {
    testWidgets('a block for each day of the week, from Monday, with the '
        'room for the button left free; the form is kept', (tester) async {
      server
        ..addEvent('Markt', '2026-12-21T17:00', end: '2026-12-21T20:00')
        ..addEvent('Lauf', '2026-12-27T10:00', end: '2026-12-27T12:00');
      // The test font is twice as wide as the app's.
      await pump(tester, width: 600 - 8);
      await tap(tester, find.byTooltip('Woche'));
      await tap(tester, find.text('Blöcke'));

      for (var day = 21; day <= 27; day++) {
        expect(key('block 2026-12-$day'), findsOne, reason: '$day');
      }
      expect(key('block 2026-12-28'), findsNothing);
      expect(find.text('KW 52 · Dez 2026'), findsOne);
      expect(inside('block 2026-12-21', ['Markt', 'Lauf']), ['Markt']);
      expect(inside('block 2026-12-27', ['Markt', 'Lauf']), ['Lauf']);

      // Two beside each other, all the same size, all on the screen.
      final monday = tester.getRect(key('block 2026-12-21'));
      final tuesday = tester.getRect(key('block 2026-12-22'));
      final sunday = tester.getRect(key('block 2026-12-27'));
      expect(tuesday.top, monday.top);
      expect(tuesday.left, greaterThan(monday.right));
      expect(sunday.size, monday.size);
      expect(sunday.left, monday.left);
      expect(sunday.bottom, lessThanOrEqualTo(960));
      expect(
        tester.getRect(find.byType(FloatingActionButton)).overlaps(sunday),
        isFalse,
      );

      final kept = await tester.runAsync(() => db.readMeta(calendarDisplayKey));
      expect(CalendarDisplay.decode(kept).weekForm, WeekForm.blocks);
    });

    testWidgets('on a tablet four beside each other', (tester) async {
      await pump(tester, width: 900, height: 700, form: WeekForm.blocks);
      await tap(tester, find.byTooltip('Woche'));
      final monday = tester.getRect(key('block 2026-12-21'));
      expect(tester.getRect(key('block 2026-12-24')).top, monday.top);
      expect(
        tester.getRect(key('block 2026-12-25')).top,
        greaterThan(monday.bottom),
      );
      expect(find.text('KW 52 · Dezember 2026'), findsOne);
    });

    testWidgets('what has no time first, the rest by the clock; a night '
        'says until when on its second day', (tester) async {
      server
        ..addEvent('Abends', '2026-12-22T19:00', end: '2026-12-22T21:00')
        ..addEvent('Morgens', '2026-12-22T08:00', end: '2026-12-22T09:00')
        ..addEvent('Ferien', '2026-12-22', allDay: true)
        ..addEvent('Nacht', '2026-12-21T22:00', end: '2026-12-22T02:00');
      await pump(
        tester,
        height: 1400,
        form: WeekForm.blocks,
        layerDays: {
          '2026-12-22': LayerDay(
            shifts: [_shift(2, 'Ben', start: '06:00', end: '14:00')],
          ),
        },
      );
      await tap(tester, find.byTooltip('Woche'));

      double top(String text) => tester
          .getTopLeft(
            find.descendant(
              of: key('block 2026-12-22'),
              matching: find.textContaining(text, findRichText: true),
            ),
          )
          .dy;
      final tops = [
        for (final text in ['Ferien', 'Nacht', 'F · Ben', 'Morgens', 'Abends'])
          top(text),
      ];
      expect(tops, [...tops]..sort());
      expect(tops.toSet(), hasLength(5));
      expect(
        find.textContaining('– 02:00 Nacht', findRichText: true),
        findsOne,
      );
      expect(find.textContaining('22:00 Nacht', findRichText: true), findsOne);
      expect(
        find.textContaining('08:00 Morgens', findRichText: true),
        findsOne,
      );
    });

    testWidgets('more than fit are counted, and the count opens the day', (
      tester,
    ) async {
      for (var i = 10; i < 22; i++) {
        server.addEvent('T$i', '2026-12-21T$i:00', end: '2026-12-21T$i:30');
      }
      await pump(tester, form: WeekForm.blocks);
      await tap(tester, find.byTooltip('Woche'));

      final titles = [for (var i = 10; i < 22; i++) 'T$i'];
      final shown = inside('block 2026-12-21', titles);
      expect(shown.length, inExclusiveRange(1, 12));
      expect(shown, titles.take(shown.length));
      final more = key('block more 2026-12-21');
      expect(
        find.descendant(
          of: more,
          matching: find.text('+${12 - shown.length} weitere'),
        ),
        findsOne,
      );
      // Whole inside its block, not cut off.
      expect(
        tester.getRect(more).bottom,
        lessThanOrEqualTo(tester.getRect(key('block 2026-12-21')).bottom),
      );
      expect(tester.takeException(), isNull);

      await tap(tester, more);
      expect(key('calendar day'), findsOne);
      expect(find.text('Dezember 2026'), findsOne);
    });

    testWidgets('an entry opens its page, the plus the form on its day; '
        'reading only there is no plus', (tester) async {
      final id = server.addEvent(
        'Markt',
        '2026-12-22T17:00',
        end: '2026-12-22T20:00',
      );
      await pump(tester, form: WeekForm.blocks);
      await tap(tester, find.byTooltip('Woche'));
      await tap(tester, find.textContaining('Markt', findRichText: true));
      expect(opened.last, '/calendar/event/$id');
      await tester.tap(find.byType(BackButton));
      await _settle(tester);
      await tap(tester, key('block add 2026-12-24'));
      expect(opened.last, '/calendar/new?day=2026-12-24');
    });

    testWidgets('reading only there is no plus', (tester) async {
      await pump(tester, form: WeekForm.blocks, calendar: 'read');
      await tap(tester, find.byTooltip('Woche'));
      expect(key('block 2026-12-24'), findsOne);
      expect(key('block add 2026-12-24'), findsNothing);
    });

    testWidgets('a swipe and the arrows turn the week, "today" comes back', (
      tester,
    ) async {
      await pump(tester, form: WeekForm.blocks);
      await tap(tester, find.byTooltip('Woche'));
      await tester.drag(key('calendar week'), const Offset(-500, 0));
      await _settle(tester);
      expect(key('block 2026-12-28'), findsOne);
      expect(key('block 2027-01-03'), findsOne);
      await tap(tester, find.byTooltip('Nächste Woche'));
      expect(key('block 2027-01-04'), findsOne);
      expect(find.text('KW 1 · Jan 2027'), findsOne);
      await tap(tester, find.byTooltip('Vorherige Woche'));
      expect(key('block 2026-12-28'), findsOne);
      await tap(tester, find.byTooltip('Heute'));
      expect(key('block 2026-12-21'), findsOne);
    });

    testWidgets('on a low screen the week scrolls', (tester) async {
      server.addEvent('Lauf', '2026-12-27T10:00', end: '2026-12-27T12:00');
      await pump(tester, height: 520, form: WeekForm.blocks);
      await tap(tester, find.byTooltip('Woche'));
      expect(tester.getRect(key('block 2026-12-27')).bottom, greaterThan(520));
      expect(inside('block 2026-12-27', ['Lauf']), ['Lauf']);
      await tester.ensureVisible(key('block 2026-12-27'));
      await _settle(tester);
      expect(
        tester.getRect(key('block 2026-12-27')).bottom,
        lessThanOrEqualTo(520),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('by person', () {
    void household() => server
      ..addEvent(
        'Zu zweit',
        '2026-12-22T19:00',
        end: '2026-12-22T21:00',
        fields: {
          'assigned_users': [_person(1, 'Ada'), _person(2, 'Ben')],
        },
      )
      ..addEvent(
        'Zahnarzt',
        '2026-12-22T09:00',
        end: '2026-12-22T10:00',
        fields: {
          'assigned_users': [_person(2, 'Ben')],
        },
      )
      ..addEvent('Besuch', '2026-12-22T15:00', end: '2026-12-22T16:00')
      ..addEvent(
        'Geburtstag',
        '2026-12-24',
        allDay: true,
        fields: {
          'birthday_name': 'Oma Hilde',
          'birthday_date': '1950-12-24',
          'birthday_event_kind': 'birthday',
        },
      );

    const all = ['Zu zweit', 'Zahnarzt', 'Besuch', 'Oma Hilde'];

    testWidgets('a column for the family and one for each member; what is '
        'for two stands with both; a birthday goes across', (tester) async {
      household();
      await pump(tester, form: WeekForm.people);
      await tap(tester, find.byTooltip('Woche'));

      expect(find.text('Ganze Familie'), findsOne);
      expect(inside('people head 1', ['Ada']), ['Ada']);
      expect(inside('people head 2', ['Ben']), ['Ben']);
      expect(inside('people cell 2026-12-22 none', all), ['Besuch']);
      expect(inside('people cell 2026-12-22 1', all), ['Zu zweit']);
      expect(inside('people cell 2026-12-22 2', all), ['Zu zweit', 'Zahnarzt']);
      expect(inside('people cell 2026-12-24 none', all), isEmpty);
      expect(find.textContaining('Oma Hilde', findRichText: true), findsOne);
      for (var day = 21; day <= 27; day++) {
        expect(key('people day 2026-12-$day'), findsOne, reason: '$day');
      }
      // Each name over its column.
      for (final id in ['none', '1', '2']) {
        expect(
          tester.getTopLeft(key('people head $id')).dx,
          moreOrLessEquals(
            tester.getTopLeft(key('people cell 2026-12-22 $id')).dx,
          ),
          reason: id,
        );
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('the people chosen are the columns; "assigned to me" beside '
        'them narrows what stands there', (tester) async {
      household();
      await pump(
        tester,
        form: WeekForm.people,
        filter: const CalendarPersonFilter(mine: true, people: {2}),
      );
      await tap(tester, find.byTooltip('Woche'));
      expect(key('people head none'), findsNothing);
      expect(key('people head 1'), findsNothing);
      expect(inside('people cell 2026-12-22 2', all), ['Zu zweit']);
    });

    testWidgets('a shift, a task and a collection; somebody who is no '
        'member has a column without a plus', (tester) async {
      await pump(
        tester,
        form: WeekForm.people,
        width: 700,
        layers: const CalendarLayers(waste: true),
        layerDays: {
          '2026-12-22': LayerDay(
            shifts: [
              _shift(2, 'Ben', start: '06:00', end: '14:00'),
              _shift(9, 'Olga'),
            ],
            pickups: [
              WastePickupDay(
                day: DateTime.utc(2026, 12, 22),
                typeId: 3,
                name: 'Papier',
              ),
            ],
            tasks: const [
              TaskRow(
                id: 5,
                title: 'Einkaufen',
                category: 'misc',
                status: 'open',
                priority: 'none',
                dueDate: '2026-12-22',
                dueTime: '17:00',
                assigneeIds: '[1]',
                isRecurring: false,
                recurrenceFromCompletion: false,
                rotationPool: '[]',
                points: 0,
                visibility: 'all',
                locked: false,
                countdown: false,
                isRoutine: false,
                tags: '[]',
                externalSource: 'local',
                pendingDelete: false,
              ),
            ],
          ),
        },
      );
      await tap(tester, find.byTooltip('Woche'));

      const entries = ['F · Ben', 'F · Olga', 'Papier', 'Einkaufen'];
      expect(inside('people cell 2026-12-22 1', entries), ['Einkaufen']);
      expect(inside('people cell 2026-12-22 2', entries), ['F · Ben']);
      expect(inside('people cell 2026-12-22 9', entries), ['F · Olga']);
      expect(inside('people cell 2026-12-22 none', entries), isEmpty);
      expect(find.textContaining('Papier', findRichText: true), findsOne);
      expect(key('people add 2026-12-22 2'), findsOne);
      expect(key('people add 2026-12-22 9'), findsNothing);

      await tap(tester, find.textContaining('Papier', findRichText: true));
      expect(opened.last, '/more/waste');
      await tester.tap(find.byType(BackButton));
      await _settle(tester);
      await tap(tester, find.textContaining('Einkaufen', findRichText: true));
      expect(opened.last, '/tasks/5');
    });

    testWidgets('the plus of a cell opens the form for that person, the '
        "family's for nobody", (tester) async {
      await pump(tester, form: WeekForm.people);
      await tap(tester, find.byTooltip('Woche'));
      await tap(tester, key('people add 2026-12-23 2'));
      expect(opened.last, '/calendar/new?day=2026-12-23&for=2');
      await tester.tap(find.byType(BackButton));
      await _settle(tester);
      await tap(tester, key('people add 2026-12-23 none'));
      expect(opened.last, '/calendar/new?day=2026-12-23&for');
    });

    testWidgets('five entries a cell, the rest is counted and opens the '
        'day; so does the date', (tester) async {
      for (var i = 10; i < 18; i++) {
        server.addEvent('T$i', '2026-12-21T$i:00', end: '2026-12-21T$i:30');
      }
      await pump(tester, form: WeekForm.people);
      await tap(tester, find.byTooltip('Woche'));
      expect(
        inside('people cell 2026-12-21 none', [
          for (var i = 10; i < 18; i++) 'T$i',
        ]),
        ['T10', 'T11', 'T12', 'T13', 'T14'],
      );
      expect(find.text('+3 weitere'), findsOne);
      await tap(tester, key('people more 2026-12-21 none'));
      expect(key('calendar day'), findsOne);
      await tap(tester, find.byTooltip('Woche'));
      await tap(tester, key('people day 2026-12-23'));
      expect(key('calendar day'), findsOne);
    });

    testWidgets('more people than fit scroll sideways, the names with them '
        'and the days not; the arrows still turn the week', (tester) async {
      await tester.runAsync(() async {
        for (var id = 3; id <= 6; id++) {
          await db
              .into(db.members)
              .insert(
                MemberRow(id: id, displayName: 'P$id', avatarColor: '#FF2D55'),
              );
        }
      });
      household();
      await pump(tester, form: WeekForm.people);
      await tap(tester, find.byTooltip('Woche'));
      final hilde = find.textContaining('Oma Hilde', findRichText: true);
      final across = tester.getTopLeft(hilde).dx;
      final date = tester.getTopLeft(key('people day 2026-12-21')).dx;
      expect(tester.getTopLeft(key('people head 6')).dx, greaterThan(432));

      await tester.drag(key('people columns'), const Offset(-600, 0));
      await _settle(tester);
      expect(key('people day 2026-12-21'), findsOne);
      expect(tester.getTopLeft(key('people day 2026-12-21')).dx, date);
      final head = tester.getRect(key('people head 6'));
      expect(head.right, lessThanOrEqualTo(432.5));
      expect(
        tester.getTopLeft(key('people cell 2026-12-21 6')).dx,
        moreOrLessEquals(head.left),
      );
      // What goes across keeps its name in view.
      expect(tester.getTopLeft(hilde).dx, moreOrLessEquals(across));

      await tap(tester, find.byTooltip('Nächste Woche'));
      expect(key('people day 2026-12-28'), findsOne);
    });

    testWidgets('by the hours a short appointment cuts very large text off '
        'instead of running over', (tester) async {
      server.addEvent('Kurz', '2026-12-21T13:00', end: '2026-12-21T13:15');
      await pump(tester, textScale: 3);
      await tap(tester, find.byTooltip('Woche'));
      expect(find.text('Kurz'), findsOne);
      expect(tester.takeException(), isNull);
    });

    testWidgets('large text in English on a small phone stays in its '
        'lines', (tester) async {
      household();
      await pump(
        tester,
        form: WeekForm.people,
        width: 360,
        height: 720,
        textScale: 2,
        locale: const Locale('en'),
      );
      await tap(tester, find.byTooltip('Week'));
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('Blocks'));
      expect(tester.takeException(), isNull);
      expect(key('block 2026-12-21'), findsOne);
      await tap(tester, find.text('Hours'));
      expect(tester.takeException(), isNull);
    });
  });
}
