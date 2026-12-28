import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/own_account.dart';
import 'package:yuvomi_mobile/core/account/own_defaults.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/more/own_settings_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import 'support/fake_jobs.dart';
import 'support/fake_notifier.dart';
import 'support/fake_server.dart';
import 'support/memory_session_store.dart';

/// The own defaults for new appointments, as the web app keeps them.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeServer server;
  late AppDatabase db;
  late MemorySessionStore store;

  setUpAll(initializeDateFormatting);

  setUp(() {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
    store = MemorySessionStore(
      Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        account: const Account(
          user: SessionUser(
            id: 1,
            username: 'ada',
            displayName: 'Ada',
            avatarColor: '#FF2D55',
          ),
          modules: {'calendar': 'write'},
        ),
      ),
    );
  });

  tearDown(() => db.close());

  List<Override> overrides() => [
    sessionStoreProvider.overrideWithValue(store),
    databaseProvider.overrideWithValue(db),
    httpClientFactoryProvider.overrideWithValue(() => server.client),
    reminderNotifierProvider.overrideWithValue(FakeNotifier()),
    backgroundJobsProvider.overrideWithValue(FakeJobs()),
  ];

  test('nothing kept: no reminders, nobody, one hour', () async {
    expect(await readEventDefaults(db), const EventDefaults());
  });

  test('reads what was kept in the order of the lead times, and leaves out '
      'what the app does not offer', () {
    final kept = {
      eventRemindersKey: '[1440,15,30,15]',
      eventAssignMeKey: '1',
      eventLengthKey: '30',
    };
    expect(
      eventDefaultsOf((key) => kept[key]),
      const EventDefaults(
        leads: [Duration(minutes: 15), Duration(days: 1)],
        assignMe: true,
        length: Duration(minutes: 30),
      ),
    );
    expect(
      eventDefaultsOf((key) => key == eventRemindersKey ? 'kaputt' : null),
      const EventDefaults(),
    );
  });

  test('the sync keeps what the account and the household chose', () async {
    server
      ..defaultReminders = [60, 0]
      ..defaultAssignMe = true
      ..defaultDuration = 45
      ..defaultTarget = 'google:ada@example.com';
    final engine = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
    )..readableModules = const {'calendar'};

    await engine.run();

    expect(
      await readEventDefaults(db),
      const EventDefaults(
        leads: [Duration.zero, Duration(hours: 1)],
        assignMe: true,
        length: Duration(minutes: 45),
        target: 'google:ada@example.com',
      ),
    );
  });

  group('saving', () {
    late ProviderContainer c;

    setUp(() async {
      c = ProviderContainer(overrides: overrides());
      addTearDown(c.dispose);
      await c.read(authProvider.future);
    });

    test('sends the minutes and keeps what the server answers', () async {
      await c
          .read(ownDefaultsProvider)
          .save(leads: const [Duration(minutes: 15), Duration(days: 2)]);
      await c.read(ownDefaultsProvider).save(assignMe: true);

      expect(server.bodies['PUT /preferences'], {
        'calendar_default_assign_me': true,
      });
      expect(server.defaultReminders, [15, 2880]);
      expect(
        await readEventDefaults(db),
        const EventDefaults(
          leads: [Duration(minutes: 15), Duration(days: 2)],
          assignMe: true,
        ),
      );
    });

    test('without a connection nothing changes', () async {
      server.offline = true;
      await expectLater(
        c.read(ownDefaultsProvider).save(assignMe: true),
        throwsA(
          isA<AccountException>().having(
            (e) => e.failure,
            'failure',
            AccountFailure.offline,
          ),
        ),
      );
      expect(await readEventDefaults(db), const EventDefaults());
    });
  });

  group('the page', () {
    Future<void> show(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(800, 3000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(),
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const OwnSettingsScreen(),
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        // The database lets go of what the page watched on the next turn.
        await tester.pump(const Duration(seconds: 1));
      });
      await tester.pumpAndSettle();
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pumpAndSettle();
    }

    FilterChip chip(WidgetTester tester, String label) =>
        tester.widget<FilterChip>(find.widgetWithText(FilterChip, label));

    testWidgets('chooses reminders and the own person, at once', (
      tester,
    ) async {
      await show(tester);

      expect(find.text('Neue Termine'), findsOneWidget);
      expect(find.byType(FilterChip), findsNWidgets(7));

      await tester.tap(find.text('15 Minuten vorher'));
      await settle(tester);
      await tester.tap(find.text('1 Tag vorher'));
      await settle(tester);
      expect(server.defaultReminders, [15, 1440]);
      expect(chip(tester, '15 Minuten vorher').selected, isTrue);

      await tester.tap(find.text('15 Minuten vorher'));
      await settle(tester);
      expect(server.defaultReminders, [1440]);

      await tester.tap(find.widgetWithText(SwitchListTile, 'Mir zuordnen'));
      await settle(tester);
      expect(server.defaultAssignMe, isTrue);
      expect(
        tester
            .widget<SwitchListTile>(
              find.widgetWithText(SwitchListTile, 'Mir zuordnen'),
            )
            .value,
        isTrue,
      );
    });

    testWidgets('without connected calendars there is no default calendar', (
      tester,
    ) async {
      await show(tester);
      expect(find.text('Standard-Kalender'), findsNothing);
    });

    testWidgets('chooses the default calendar among the targets', (
      tester,
    ) async {
      server.syncTargets = {
        'google': <Map<String, dynamic>>[],
        'caldav': [
          {
            'accountId': 4,
            'accountName': 'Radicale',
            'calendarUrl': 'http://dav.test/familie/',
            'calendarName': 'Familie',
            'defaultAssigneeUserIds': [2],
          },
        ],
        'outlook': [
          {
            'accountId': 7,
            'accountName': 'Büro',
            'calendarId': 'AAMk',
            'calendarName': 'Arbeit',
          },
        ],
      };
      await show(tester);
      await settle(tester);
      expect(find.text('Standard-Kalender'), findsOneWidget);
      expect(find.text('Nur lokal speichern'), findsOneWidget);

      await tester.tap(find.text('Nur lokal speichern'));
      await settle(tester);
      await tester.tap(find.text('Arbeit · Outlook · Büro').last);
      await settle(tester);

      expect(server.defaultTarget, 'outlook:7|AAMk');
      expect(await db.readMeta(eventTargetKey), 'outlook:7|AAMk');
      expect(find.textContaining('einseitig nach Outlook'), findsOneWidget);
    });

    testWidgets('a default no longer offered says so', (tester) async {
      server.syncTargets = {
        'google': <Map<String, dynamic>>[],
        'caldav': [
          {
            'accountId': 4,
            'accountName': 'Radicale',
            'calendarUrl': 'http://dav.test/familie/',
            'calendarName': 'Familie',
          },
        ],
        'outlook': <Map<String, dynamic>>[],
      };
      await db.writeMeta(eventTargetKey, 'google:weg');
      await show(tester);
      await settle(tester);

      expect(
        find.text('Zuletzt gewählter Kalender (nicht mehr verfügbar)'),
        findsOneWidget,
      );
    });

    testWidgets('without a connection a chosen default says it cannot load', (
      tester,
    ) async {
      await db.writeMeta(eventTargetKey, 'google:ada@example.com');
      server.offline = true;
      await show(tester);
      await settle(tester);

      expect(
        find.text('Die Ziele lassen sich nur mit Verbindung zum Server laden.'),
        findsOneWidget,
      );
    });

    testWidgets('offers no sixth reminder', (tester) async {
      await db.writeMeta(eventRemindersKey, '[0,15,60,1440,2880]');
      await show(tester);

      expect(chip(tester, '1 Woche vorher').onSelected, isNull);
      expect(chip(tester, '2 Wochen vorher').onSelected, isNull);
      expect(chip(tester, 'Zum Beginn').onSelected, isNotNull);
    });

    testWidgets('without a connection the choice stays and says why', (
      tester,
    ) async {
      await show(tester);
      server.offline = true;

      await tester.tap(find.text('15 Minuten vorher'));
      await settle(tester);

      expect(chip(tester, '15 Minuten vorher').selected, isFalse);
      expect(
        find.text('Das geht nur mit Verbindung zum Server.'),
        findsOneWidget,
      );
    });
  });
}
