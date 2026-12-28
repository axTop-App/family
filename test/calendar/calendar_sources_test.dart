import 'package:drift/drift.dart' show Value;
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
import 'package:yuvomi_mobile/features/calendar/calendar_person_filter.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_screen.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_sources.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/events.dart';
import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

const _verein = CalendarSource(key: 'sub:1', name: 'Verein', color: '#34C759');
const _familie = CalendarSource(
  key: 'cal:1',
  name: 'Familie',
  color: '#E67E22',
);
const _yuvomi = CalendarSource(key: 'local:1', name: 'Yuvomi');

CalendarEventRow _from(String? key) =>
    event('T', '2026-12-14T10:00').copyWith(sourceKey: Value(key));

void main() {
  setUpAll(initializeDateFormatting);

  group('Woher ein Termin stammt', () {
    test('a subscription, else a connected calendar, else an own one, as '
        'the web app reads it', () {
      expect(eventSourceKey({'subscription_id': 1}), 'sub:1');
      expect(
        eventSourceKey({'subscription_id': 2, 'local_calendar_id': 1}),
        'sub:2',
      );
      expect(
        eventSourceKey({'source_calendar_ref_id': 4, 'calendar_ref_id': 4}),
        'cal:4',
      );
      // Not written into its calendar yet: the target stands for it.
      expect(
        eventSourceKey({'source_calendar_ref_id': 7, 'calendar_ref_id': null}),
        'cal:7',
      );
      expect(eventSourceKey({'calendar_ref_id': 3}), 'cal:3');
      expect(eventSourceKey({'local_calendar_id': 1}), 'local:1');
      expect(eventSourceKey({'local_calendar_id': null}), isNull);
      expect(eventSourceKey({'subscription_id': '1'}), isNull);
      expect(eventSourceKey(const {}), isNull);
    });

    test('the device keeps it with the appointment', () {
      final row = eventFromJson({
        'id': 5,
        'title': 'Training',
        'start_datetime': '2026-12-15T17:00:00Z',
        'subscription_id': 1,
        'cal_name': 'Verein',
        'cal_color': '#34C759',
      })!;
      expect(row.sourceKey, 'sub:1');
      expect(sourceOf(row), _verein);
      expect(sourceOf(_from(null)), isNull);
      // An own calendar names itself in other fields.
      final own = eventFromJson({
        'id': 6,
        'title': 'Musikschule',
        'start_datetime': '2026-12-15T15:00',
        'local_calendar_id': 1,
        'local_calendar_name': 'Yuvomi',
      })!;
      expect(sourceOf(own), _yuvomi);
    });
  });

  group('Ausgeblendete Kalender', () {
    final hidden = const CalendarPersonFilter().withSource(
      _verein,
      shown: false,
    );

    test('leave out their appointments and no others', () {
      expect(hidden.matches(_from('sub:1'), me: 1), isFalse);
      expect(hidden.matches(_from('cal:1'), me: 1), isTrue);
      expect(hidden.matches(_from(null), me: 1), isTrue);
      // What has no calendar is not asked: shifts, tasks, pickups.
      expect(hidden.matchesPeople(const [], me: 1), isTrue);
    });

    test('count as one filter, however many', () {
      expect(const CalendarPersonFilter().active, 0);
      expect(hidden.active, 1);
      expect(hidden.withSource(_familie, shown: false).active, 1);
      expect(hidden.copyWith(mine: true).active, 2);
      expect(hidden.withSource(_verein, shown: true).active, 0);
      expect(
        hidden.withSource(_verein, shown: true),
        const CalendarPersonFilter(),
      );
      expect(hidden, isNot(const CalendarPersonFilter()));
    });

    test('stay hidden while people are chosen', () {
      final chosen = hidden.toggle(2, known: {1, 2});
      expect(chosen.hidden.keys, ['sub:1']);
      expect(chosen.copyWith(mine: true).hidden.keys, ['sub:1']);
    });

    test('are kept with name and colour and read back; rubbish is not', () {
      final stored = encodeHiddenSources({
        _verein.key: _verein,
        _yuvomi.key: _yuvomi,
      });
      expect(decodeHiddenSources(stored), {
        'sub:1': _verein,
        'local:1': _yuvomi,
      });
      expect(decodeHiddenSources(null), isEmpty);
      expect(decodeHiddenSources('nonsense'), isEmpty);
      expect(decodeHiddenSources('{"key":"sub:1"}'), isEmpty);
      expect(
        decodeHiddenSources(
          '[{"key":"sub:x"},{"key":"web:1"},7,'
          '{"key":"cal:9","name":5,"color":"red"}]',
        ),
        {'cal:9': const CalendarSource(key: 'cal:9')},
      );
      expect(hiddenSourcesKeyOf(null), isNull);
      expect(hiddenSourcesKeyOf(2), 'calendar_hidden_sources:2');
    });

    test('the sheet lists every calendar once, by name, and a hidden one '
        'without an appointment as well', () {
      final sources = calendarSources(
        [
          _yuvomi,
          const CalendarSource(key: 'cal:1'),
          _familie,
          _yuvomi,
          const CalendarSource(key: 'cal:1', name: 'Anders', color: '#000000'),
        ],
        {'sub:1': _verein},
      );
      expect(sources, [_familie, _verein, _yuvomi]);
      // What an appointment does not say, the kept entry does.
      expect(
        calendarSources(
          [const CalendarSource(key: 'sub:1')],
          {'sub:1': _verein},
        ),
        [_verein],
      );
    });
  });

  group('Kalender im Filterblatt', () {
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
        ..addEvent('Musikschule', '2026-12-14T15:00')
        ..addEvent(
          'Training',
          '2026-12-14T17:00',
          fields: {
            'external_source': 'ics',
            'subscription_id': 1,
            'local_calendar_id': null,
            'local_calendar_name': null,
            'cal_name': 'Verein',
            'cal_color': '#34C759',
          },
        )
        ..addEvent(
          'Elterncafe',
          '2026-12-14T09:00',
          fields: {
            'external_source': 'caldav',
            'calendar_ref_id': 1,
            'source_calendar_ref_id': 1,
            'local_calendar_id': null,
            'local_calendar_name': null,
            'cal_name': 'Familie',
            'cal_color': '#E67E22',
          },
        )
        ..addEvent(
          'Geburtstag: Oma Hilde',
          '2026-12-14',
          allDay: true,
          fields: {
            'local_calendar_id': null,
            'local_calendar_name': null,
            'birthday_name': 'Oma Hilde',
            'birthday_date': '1950-12-14',
            'birthday_event_kind': 'birthday',
          },
        );
    });

    tearDown(() => db.close());

    Future<void> pump(WidgetTester tester, {int account = 1}) async {
      tester.view.physicalSize = const Size(1080, 2800);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        // December is not kept, so the page reads it from the server.
        await db.writeMeta(calendarWindowKey, '2027-01-01..2027-11-30');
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
        account: Account(
          user: SessionUser(
            id: account,
            username: 'user$account',
            displayName: 'User $account',
            avatarColor: '#FF2D55',
          ),
          modules: const {'calendar': 'read'},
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

    Future<void> choose(WidgetTester tester, String key) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(key)));
      await settle(tester);
    }

    Future<void> close(WidgetTester tester) async {
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);
    }

    List<String> shown() => [
      for (final title in [
        'Musikschule',
        'Training',
        'Elterncafe',
        'Oma Hilde',
      ])
        if (find.textContaining(title).evaluate().isNotEmpty) title,
    ];

    Finder onButton(String text) => find.descendant(
      of: find.byKey(const ValueKey('calendar filter')),
      matching: find.text(text),
    );

    bool isOn(WidgetTester tester, String key) => tester
        .widget<SwitchListTile>(find.byKey(ValueKey('calendar source $key')))
        .value;

    testWidgets('one switch for each calendar; off takes its appointments '
        'away, the reset brings them back', (tester) async {
      await pump(tester);
      expect(shown(), hasLength(4));

      await choose(tester, 'calendar filter');
      expect(find.text('Kalender'), findsOneWidget);
      for (final (key, name) in [
        ('cal:1', 'Familie'),
        ('sub:1', 'Verein'),
        ('local:1', 'Yuvomi'),
      ]) {
        final tile = find.byKey(ValueKey('calendar source $key'));
        expect(
          find.descendant(of: tile, matching: find.text(name)),
          findsOneWidget,
        );
        expect(isOn(tester, key), isTrue);
      }
      await choose(tester, 'calendar source sub:1');
      expect(isOn(tester, 'sub:1'), isFalse);
      await close(tester);
      expect(shown(), ['Musikschule', 'Elterncafe', 'Oma Hilde']);
      expect(onButton('1 Filter aktiv'), findsOneWidget);

      await choose(tester, 'calendar filter');
      await choose(tester, 'calendar source cal:1');
      await choose(tester, 'calendar source local:1');
      await close(tester);
      // What has no calendar stays.
      expect(shown(), ['Oma Hilde']);
      expect(onButton('1 Filter aktiv'), findsOneWidget);

      await choose(tester, 'calendar filter');
      await choose(tester, 'calendar filter reset');
      await close(tester);
      expect(shown(), hasLength(4));
      expect(onButton('Alle'), findsOneWidget);
      expect(
        await tester.runAsync<String?>(
          () => db.readMeta('calendar_hidden_sources:1'),
        ),
        '[]',
      );
    });

    testWidgets('the choice is kept for the account, with the name of a '
        'calendar that is gone, and is not another account\'s', (tester) async {
      await pump(tester);
      await choose(tester, 'calendar filter');
      await choose(tester, 'calendar source sub:1');
      await close(tester);
      expect(
        decodeHiddenSources(
          await tester.runAsync<String?>(
            () => db.readMeta('calendar_hidden_sources:1'),
          ),
        ),
        {'sub:1': _verein},
      );

      // The subscription is gone; the next visit still knows its switch.
      server.events.removeWhere((e) => e['subscription_id'] == 1);
      await tester.pumpWidget(const SizedBox());
      await pump(tester);
      expect(shown(), ['Musikschule', 'Elterncafe', 'Oma Hilde']);
      expect(onButton('1 Filter aktiv'), findsOneWidget);
      await choose(tester, 'calendar filter');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('calendar source sub:1')),
          matching: find.text('Verein'),
        ),
        findsOneWidget,
      );
      expect(isOn(tester, 'sub:1'), isFalse);
      await close(tester);

      await tester.pumpWidget(const SizedBox());
      await pump(tester, account: 2);
      expect(onButton('Alle'), findsOneWidget);
      await choose(tester, 'calendar filter');
      expect(find.byKey(const ValueKey('calendar source sub:1')), findsNothing);
      expect(isOn(tester, 'cal:1'), isTrue);
    });
  });
}

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}
