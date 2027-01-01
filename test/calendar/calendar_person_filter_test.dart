import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart'
    show calendarWindowKey;
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_person_filter.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

CalendarEventRow _event(
  List<int> people, {
  String? birthday,
  List<int>? names,
}) => CalendarEventRow(
  eventId: 1,
  occurrence: '2026-12-14',
  title: 'T',
  startsAt: '2026-12-14T10:00',
  allDay: false,
  countdown: false,
  isMarker: false,
  birthdayPeople: names == null ? null : jsonEncode(names),
  visibility: 'all',
  externalSource: 'local',
  assignees: jsonEncode([
    for (final id in people) {'id': id, 'name': 'P$id'},
  ]),
  birthdayName: birthday,
);

/// The calendar narrows its appointments to people as the web app's
/// filter sheet: "assigned to me", a choice of people and "unassigned".
void main() {
  setUpAll(initializeDateFormatting);

  group('the filter', () {
    const known = {1, 2, 3};

    test('no choice shows everything', () {
      const filter = CalendarPersonFilter();
      expect(filter.active, 0);
      expect(filter.matches(_event([]), me: 1), isTrue);
      expect(filter.matches(_event([2]), me: 1), isTrue);
    });

    test('a person keeps what they are assigned to; unassigned the rest', () {
      final ben = const CalendarPersonFilter().toggle(2, known: known);
      expect(ben.active, 1);
      expect(ben.matches(_event([1, 2]), me: 1), isTrue);
      expect(ben.matches(_event([1]), me: 1), isFalse);
      expect(ben.matches(_event([]), me: 1), isFalse);

      final nobody = const CalendarPersonFilter().toggle(null, known: known);
      expect(nobody.matches(_event([]), me: 1), isTrue);
      expect(nobody.matches(_event([2]), me: 1), isFalse);
    });

    test('"assigned to me" and a choice of people both hold', () {
      final filter = const CalendarPersonFilter(mine: true)
          .toggle(2, known: known);
      expect(filter.active, 2);
      expect(filter.matches(_event([1, 2]), me: 1), isTrue);
      expect(filter.matches(_event([1]), me: 1), isFalse);
      expect(filter.matches(_event([2]), me: 1), isFalse);
    });

    test('a birthday that names nobody stays whatever is chosen', () {
      const filter = CalendarPersonFilter(mine: true, people: {2});
      expect(filter.matches(_event([], birthday: 'Oma'), me: 1), isTrue);
    });

    test('a birthday that names somebody goes by whom it names', () {
      const mine = CalendarPersonFilter(mine: true);
      expect(mine.matches(_event([1], birthday: 'Oma'), me: 1), isTrue);
      expect(mine.matches(_event([2], birthday: 'Oma'), me: 1), isFalse);
      const chosen = CalendarPersonFilter(people: {2});
      expect(chosen.matches(_event([2], birthday: 'Oma'), me: 1), isTrue);
      expect(chosen.matches(_event([1], birthday: 'Oma'), me: 1), isFalse);
    });

    test('a changed birthday from a connected calendar goes by whom it '
        'names', () {
      const mine = CalendarPersonFilter(mine: true);
      expect(mine.matches(_event([], names: []), me: 1), isTrue);
      expect(mine.matches(_event([], names: [1]), me: 1), isTrue);
      expect(mine.matches(_event([], names: [2]), me: 1), isFalse);
      const chosen = CalendarPersonFilter(people: {2});
      expect(chosen.matches(_event([1], names: [2]), me: 1), isTrue);
    });

    test('choosing everybody is no filter', () {
      var filter = const CalendarPersonFilter();
      for (final id in [1, 2, 3]) {
        filter = filter.toggle(id, known: known);
      }
      expect(filter.people, known);
      filter = filter.toggle(null, known: known);
      expect(filter.choosing, isFalse);
      expect(filter.active, 0);
    });

    test('is kept and read back without people the household lost', () {
      const filter = CalendarPersonFilter(
        mine: true,
        people: {2, 9},
        unassigned: true,
      );
      final read = CalendarPersonFilter.decode(filter.encode(), known);
      expect(read.mine, isTrue);
      expect(read.people, {2});
      expect(read.unassigned, isTrue);
      expect(
        CalendarPersonFilter.decode('kaputt', known),
        const CalendarPersonFilter(),
      );
      expect(
        CalendarPersonFilter.decode(
          '{"people":[1,2,3],"unassigned":true}',
          known,
        ).active,
        0,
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
      Map<String, dynamic> person(int id, String name) => {
        'id': id,
        'display_name': name,
        'color': '#0A84FF',
      };
      server
        ..addEvent(
          'Elternabend',
          '2026-12-14T19:00',
          fields: {
            'assigned_to': 1,
            'assigned_users': [person(1, 'Ada'), person(2, 'Ben')],
          },
        )
        ..addEvent(
          'Zahnarzt Ben',
          '2026-12-14T09:00',
          fields: {
            'assigned_to': 2,
            'assigned_users': [person(2, 'Ben')],
          },
        )
        ..addEvent('Weihnachtsmarkt', '2026-12-14T17:00')
        ..addEvent(
          'Geburtstag: Oma Hilde',
          '2026-12-14',
          allDay: true,
          fields: {
            'birthday_name': 'Oma Hilde',
            'birthday_date': '1950-12-14',
            'birthday_event_kind': 'birthday',
          },
        );
    });

    tearDown(() => db.close());

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        // December is not kept, so the page reads it from the server.
        await db.writeMeta(calendarWindowKey, '2027-01-01..2027-11-30');
        for (final (id, name) in [(1, 'Ada'), (2, 'Ben'), (3, 'Clara')]) {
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
        initialLocation: '/calendar?day=2026-12-14',
        routes: [
          GoRoute(
            path: '/calendar',
            builder: (context, state) =>
                CalendarScreen(day: state.uri.queryParameters['day']),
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
      await settle(tester);
    }

    Future<void> choose(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await settle(tester);
    }

    Future<void> close(WidgetTester tester) async {
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);
    }

    List<String> shown() => [
      for (final title in [
        'Elternabend',
        'Zahnarzt Ben',
        'Weihnachtsmarkt',
        'Oma Hilde',
      ])
        if (find.textContaining(title).evaluate().isNotEmpty) title,
    ];

    testWidgets('beside the views the button has room for its label; many '
        'names end in dots inside it', (tester) async {
      await pump(tester);
      // The test font is twice as wide as the app's: a wide phone.
      tester.view.devicePixelRatio = 2;
      await tester.pump();
      final button = find.byKey(const ValueKey('calendar filter'));
      RenderParagraph label() => tester.renderObject<RenderParagraph>(
        find.descendant(of: button, matching: find.byType(RichText)).last,
      );
      expect(label().text.toPlainText(), 'Alle');
      expect(label().didExceedMaxLines, isFalse);
      expect(label().size.width, greaterThan(0));

      await choose(tester, 'calendar filter');
      await choose(tester, 'calendar person 1');
      await choose(tester, 'calendar person 2');
      await choose(tester, 'calendar person 3');
      await close(tester);
      expect(label().text.toPlainText(), 'Ada, Ben, Clara');
      expect(label().didExceedMaxLines, isTrue);
      expect(
        tester.getRect(button).right,
        lessThan(
          tester.getRect(find.byType(SegmentedButton<CalendarView>)).left,
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('one person, then unassigned, then reset', (tester) async {
      await pump(tester);
      expect(shown(), hasLength(4));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('calendar filter')),
          matching: find.text('Alle'),
        ),
        findsOneWidget,
      );

      await choose(tester, 'calendar filter');
      expect(find.text('Mir zugewiesen'), findsOneWidget);
      await choose(tester, 'calendar person 2');
      await close(tester);
      expect(shown(), ['Elternabend', 'Zahnarzt Ben', 'Oma Hilde']);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('calendar filter')),
          matching: find.text('Ben'),
        ),
        findsOneWidget,
      );

      await choose(tester, 'calendar filter');
      await choose(tester, 'calendar person 2');
      await choose(tester, 'calendar person none');
      await close(tester);
      expect(shown(), ['Weihnachtsmarkt', 'Oma Hilde']);

      await choose(tester, 'calendar filter');
      await choose(tester, 'calendar filter reset');
      await close(tester);
      expect(shown(), hasLength(4));
    });

    testWidgets('"assigned to me" is kept for the next visit', (tester) async {
      await pump(tester);
      await choose(tester, 'calendar filter');
      await choose(tester, 'calendar mine');
      await close(tester);
      expect(shown(), ['Elternabend', 'Oma Hilde']);
      final kept = await tester.runAsync(
        () => db.readMeta(calendarPersonFilterKey),
      );
      expect(CalendarPersonFilter.decode(kept, {1, 2, 3}).mine, isTrue);

      await tester.pumpWidget(const SizedBox());
      await pump(tester);
      expect(shown(), ['Elternabend', 'Oma Hilde']);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('calendar filter')),
          matching: find.text('Mir zugewiesen'),
        ),
        findsOneWidget,
      );
    });
  });
}

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}
