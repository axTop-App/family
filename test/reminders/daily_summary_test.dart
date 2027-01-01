import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/clock.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/daily_summary.dart';
import 'package:yuvomi_mobile/core/reminders/daily_summary_settings.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_answers.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_notifier.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_origins.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_service.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/sync/sync_lock.dart';
import 'package:yuvomi_mobile/features/more/daily_summary_section.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/events.dart';
import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

const _ada = (id: 1, name: 'Ada', color: '#FF2D55');
const _ben = (id: 2, name: 'Ben', color: '#34C759');

/// The daily summary: what it says, when the device plans it, and the
/// choice on the settings page.
void main() {
  setUpAll(initializeDateFormatting);

  final german = lookupAppLocalizations(const Locale('de'));

  group('what a day says', () {
    // Wednesday, 06:00 in Berlin.
    final now = DateTime.utc(2026, 11, 25, 5);
    late AppDatabase db;

    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    Future<void> task(
      String title,
      String? due, {
      String? time,
      String? start,
      String status = 'open',
      String people = '[]',
      int? parent,
      int? server,
      bool gone = false,
    }) => db
        .into(db.tasks)
        .insert(
          TasksCompanion.insert(
            title: title,
            dueDate: Value(due),
            dueTime: Value(time),
            startDate: Value(start),
            status: Value(status),
            assigneeIds: Value(people),
            parentId: Value(parent),
            serverId: Value(server),
            pendingDelete: Value(gone),
          ),
        );

    Future<List<DaySummary>> days(
      List<CalendarEventRow> events, {
      DailySummary summary = const DailySummary(enabled: true),
      HouseholdFormats formats = const HouseholdFormats(),
      DateTime? at,
      int ahead = 7,
      String zone = 'Europe/Berlin',
    }) async => daySummaries(
      summary: summary,
      events: events,
      tasks: await db.select(db.tasks).get(),
      me: 1,
      now: at ?? now,
      l: german,
      formats: formats,
      zone: zone,
      days: ahead,
    );

    test('whole days first, then by time, then the tasks; mine and '
        'nobody\'s', () async {
      await task('Steuer', '2026-11-25', server: 9);
      await task(
        'Müll',
        '2026-11-25',
        time: '18:00',
        people: '[1]',
        server: 12,
      );
      await task('Bens Aufgabe', '2026-11-25', people: '[2]');
      final found = await days([
        event('Zahnarzt', '2026-11-25T09:30:00'),
        event('Ferien', '2026-11-25', allDay: true),
        event('Bens Termin', '2026-11-25T10:00:00', assignees: [_ben]),
        event('Meiner', '2026-11-25T08:00:00', assignees: [_ada, _ben]),
        event('Abgesagt', '2026-11-25T08:00', providerStatus: 'CANCELLED'),
        event('Bens Name', '2026-11-25', allDay: true, birthdayPeople: '[2]'),
      ]);

      expect(found, hasLength(1));
      expect(
        found.single.body,
        'Ferien\n08:00 Meiner\n09:30 Zahnarzt\nAufgaben: Müll, Steuer',
      );
      // 07:00 in Berlin.
      expect(found.single.at, DateTime.utc(2026, 11, 25, 6));
      expect(found.single.day, '2026-11-25');
      expect(found.single.id, isNegative);
    });

    test('the time is the household\'s, wherever the device is', () async {
      await task('Steuer', '2026-11-26');
      final found = await days(const [], zone: 'Asia/Tokyo');
      // 07:00 of the 26th in Tokyo.
      expect(found.single.at, DateTime.utc(2026, 11, 25, 22));
    });

    test('an empty day has none, each day its own', () async {
      await task('Übermorgen', '2026-11-27');
      final found = await days([event('Morgen', '2026-11-26T20:00:00')]);

      expect([for (final d in found) d.day], ['2026-11-26', '2026-11-27']);
      expect({for (final d in found) d.id}, hasLength(2));
      expect(found.last.body, 'Aufgaben: Übermorgen');
    });

    test('a day whose time has passed has none, and only so many days are '
        'looked at', () async {
      final events = [
        for (var day = 25; day <= 30; day++)
          event('Tag $day', '2026-11-$day', allDay: true),
      ];
      final found = await days(
        events,
        at: DateTime.utc(2026, 11, 25, 6),
        ahead: 2,
      );

      expect([for (final d in found) d.day], ['2026-11-26', '2026-11-27']);
    });

    test('what is over by then is left out; what began before has no '
        'time', () async {
      final found = await days(
        [
          event('Früh', '2026-11-25T05:00:00', end: '2026-11-25T07:00:00'),
          event('Nachtzug', '2026-11-24T22:00:00', end: '2026-11-25T08:00:00'),
          event('Läuft', '2026-11-25T06:30:00', end: '2026-11-25T09:00:00'),
        ],
        // The day the clock of the household shows, not that of UTC.
        at: DateTime.utc(2026, 11, 24, 23, 30),
      );

      expect(found.single.body, 'Nachtzug\n06:30 Läuft');
    });

    test('no task that is done, going, below another, without a day, '
        'overdue or not begun', () async {
      await task('Ja', '2026-11-25', start: '2026-11-25');
      await task('Erledigt', '2026-11-25', status: 'done');
      await task('Gelöscht', '2026-11-25', gone: true);
      await task('Schritt', '2026-11-25', parent: 1);
      await task('Ohne Tag', null);
      await task('Überfällig', '2026-11-24');
      await task('Später', '2026-11-25', start: '2026-11-26');

      expect((await days(const [])).single.body, 'Aufgaben: Ja');
    });

    test('six are named, the rest is a number; long titles are cut', () async {
      for (var i = 1; i <= 8; i++) {
        await task('T$i', '2026-11-25', server: i);
      }
      final body = (await days([
        for (var i = 1; i <= 7; i++)
          event(i == 1 ? 'x' * 90 : 'E$i', '2026-11-25T1$i:00:00'),
      ])).single.body.split('\n');

      expect(body, hasLength(8));
      expect(body.first, '11:00 ${'x' * 77}...');
      expect(body[6], '+1');
      expect(body.last, 'Aufgaben: T1, T2, T3, T4, T5, T6, +2');
    });

    test('at the time chosen, in the formats of the household', () async {
      final found = await days(
        [event('Kino', '2026-11-25T20:15:00')],
        summary: const DailySummary(enabled: true, time: '18:45'),
        formats: const HouseholdFormats(time: '12h'),
      );

      expect(found.single.at, DateTime.utc(2026, 11, 25, 17, 45));
      expect(found.single.body, '8:15 PM Kino');
    });

    test('switched off there is none', () async {
      expect(
        await days([
          event('Kino', '2026-11-25T20:15:00'),
        ], summary: const DailySummary()),
        isEmpty,
      );
    });

    test('reads the choice, also one it kept', () {
      final read = DailySummary.of({
        'data': {'enabled': true, 'time': '06:30', 'locale': 'de'},
      })!;
      expect((read.enabled, read.hour, read.minute), (true, 6, 30));
      final kept = DailySummary.decode(read.encode())!;
      expect((kept.enabled, kept.time, kept.locale), (true, '06:30', 'de'));
      expect(DailySummary.of(const {}), isNull);
      expect(DailySummary.decode('kaputt'), isNull);
      expect(DailySummary.decode(null), isNull);
      expect(
        DailySummary.of(const {
          'data': {'enabled': true, 'time': '25:00'},
        })!.time,
        '07:00',
      );
    });
  });

  group('on the device', () {
    late FakeServer server;
    late AppDatabase db;
    late FakeNotifier notifier;
    late MemorySessionStore store;
    late SyncEngine engine;
    late ReminderService reminders;
    late DateTime now;
    var language = const Locale('de');

    setUp(() {
      now = DateTime.utc(2026, 11, 25, 5);
      language = const Locale('de');
      DateTime clock() => now;
      server = FakeServer()
        ..clock = clock
        ..dailySummary = {'enabled': true, 'time': '07:00', 'locale': 'de'};
      db = AppDatabase(NativeDatabase.memory());
      notifier = FakeNotifier();
      store = MemorySessionStore();
      final api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      );
      engine = SyncEngine(
        db: db,
        queue: OutboxQueue(db, clock: clock),
        api: api,
        lock: SyncLock(db, clock: clock),
        clock: clock,
      );
      reminders = ReminderService(
        db: db,
        queue: OutboxQueue(db, clock: clock),
        notifier: notifier,
        settings: store,
        api: api,
        me: 1,
        lock: SyncLock(db, clock: clock),
        clock: clock,
        texts: () => lookupAppLocalizations(language),
      );
    });

    tearDown(() => db.close());

    List<int> summaries() => [
      for (final id in notifier.planned.keys)
        if (id < 0) id,
    ];

    test('the days ahead are planned, without "Later", and again only where '
        'something changed', () async {
      final task = server.addTask('Steuer', due: '2026-11-26');
      await engine.run();
      await reminders.refresh();

      final planned = notifier.planned[summaries().single]!;
      expect(planned.at, DateTime.utc(2026, 11, 26, 6));
      expect(planned.exact, isTrue);
      expect(planned.notification.title, 'Tagesübersicht');
      expect(planned.notification.body, 'Aufgaben: Steuer');
      expect(planned.notification.channel, ReminderChannel.summary);
      expect(planned.notification.completable, isFalse);
      expect(planned.notification.postponable, isFalse);

      notifier.calls.clear();
      await reminders.refresh();
      expect(notifier.calls.where((c) => c.startsWith('schedule')), isEmpty);

      server.tasks[task]!['title'] = 'Steuererklärung';
      server.tasks[task]!['updated_at'] = '2026-11-25T05:30:00Z';
      await engine.run(fresh: true);
      await reminders.refresh();
      expect(
        notifier.planned[summaries().single]!.notification.body,
        'Aufgaben: Steuererklärung',
      );

      language = const Locale('en');
      await reminders.refresh();
      expect(
        notifier.planned[summaries().single]!.notification.title,
        'Daily summary',
      );

      notifier.exactTimingAllowed = false;
      await reminders.refresh();
      expect(notifier.planned[summaries().single]!.exact, isFalse);

      // The day is empty now.
      server.tasks[task]!['due_date'] = null;
      server.tasks[task]!['updated_at'] = '2026-11-25T05:40:00Z';
      await engine.run(fresh: true);
      await reminders.refresh();
      expect(summaries(), isEmpty);
    });

    test('switched off at the server or on the device it goes', () async {
      server.addTask('Steuer', due: '2026-11-26');
      await engine.run();
      await reminders.refresh();
      expect(summaries(), hasLength(1));

      server.dailySummary!['enabled'] = false;
      await reminders.refresh();
      expect(summaries(), isEmpty);

      server.dailySummary!['enabled'] = true;
      await reminders.refresh();
      expect(summaries(), hasLength(1));
      await store.setRemindersEnabled(false);
      await reminders.refresh();
      expect(summaries(), isEmpty);
    });

    test('signing out takes it away, and the next sign-in plans it '
        'again', () async {
      server.addTask('Steuer', due: '2026-11-26');
      await engine.run();
      await reminders.refresh();

      await reminders.removeAll();
      expect(summaries(), isEmpty);
      await reminders.refresh();
      expect(summaries(), hasLength(1));
    });

    test('one that has appeared stays', () async {
      server.addTask('Heute', due: '2026-11-25');
      await engine.run();
      await reminders.refresh();
      final id = summaries().single;

      now = DateTime.utc(2026, 11, 25, 7);
      notifier.fireDue(now);
      await reminders.refresh();
      expect(notifier.visible, contains(id));
    });

    test('without an answer the choice last read counts; an older server '
        'has none', () async {
      server.addTask('Steuer', due: '2026-11-26');
      server.addTask('Bank', due: '2026-11-27');
      await engine.run();
      await reminders.refresh();
      expect(summaries(), hasLength(2));

      server.dailySummaryBroken = true;
      await reminders.refresh();
      expect(summaries(), hasLength(2));

      server
        ..dailySummaryBroken = false
        ..version = '2.95.0';
      await reminders.refresh();
      expect(summaries(), isEmpty);

      // And nothing of it is left for the next time without an answer.
      server
        ..version = '2.104.0'
        ..dailySummaryBroken = true;
      await reminders.refresh();
      expect(summaries(), isEmpty);
    });

    test('a tap leads to "Today" and tells the server nothing', () async {
      server.addTask('Heute', due: '2026-11-25');
      await engine.run();
      await reminders.refresh();
      final id = summaries().single;
      notifier.fireDue(DateTime.utc(2026, 11, 25, 7));
      final answers = ReminderAnswers(
        db: db,
        reminders: reminders,
        tasks: TasksRepository(
          db: db,
          queue: OutboxQueue(db),
          onChanged: () {},
          reminders: reminders,
        ),
        jobs: FakeJobs(),
      );

      final payload = ReminderPayload.decode(notifier.visible[id]!.payload)!;
      expect(await answers.tapped(payload), '/today');
      expect(notifier.visible, isEmpty);
      expect(await db.select(db.outbox).get(), isEmpty);
      expect(await db.select(db.reminderPlan).get(), isEmpty);
    });
  });

  group('the choice', () {
    late FakeServer server;
    late AppDatabase db;
    late ProviderContainer container;
    late FakeNotifier notifier;

    setUp(() {
      server = FakeServer();
      notifier = FakeNotifier();
      db = AppDatabase(NativeDatabase.memory());
      final List<Override> overrides = [
        sessionStoreProvider.overrideWithValue(
          MemorySessionStore(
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
                modules: {'tasks': 'write'},
              ),
            ),
          ),
        ),
        databaseProvider.overrideWithValue(db),
        httpClientFactoryProvider.overrideWithValue(() => server.client),
        reminderNotifierProvider.overrideWithValue(notifier),
        backgroundJobsProvider.overrideWithValue(FakeJobs()),
      ];
      container = ProviderContainer(overrides: overrides);
    });

    tearDown(() => db.close());

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pumpAndSettle();
    }

    Future<void> show(WidgetTester tester) async {
      await tester.runAsync(() => container.read(authProvider.future));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            locale: Locale('de'),
            localizationsDelegates: [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: DailySummarySection()),
          ),
        ),
      );
      await settle(tester);
    }

    Future<void> done(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      container.dispose();
      await tester.pump(const Duration(seconds: 1));
    }

    final toggle = find.byKey(const ValueKey('daily summary'));
    final time = find.byKey(const ValueKey('daily summary time'));

    testWidgets('goes on with the language of the app, and then has a time', (
      tester,
    ) async {
      await show(tester);
      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
      expect(time, findsNothing);

      await tester.tap(toggle);
      await settle(tester);
      expect(server.bodies['PUT /push/daily-summary'], {
        'enabled': true,
        'locale': 'de',
      });
      expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
      expect(
        find.descendant(of: time, matching: find.text('07:00')),
        findsOneWidget,
      );

      await tester.tap(time);
      await settle(tester);
      await tester.tap(find.byIcon(Icons.keyboard_outlined));
      await settle(tester);
      await tester.enterText(find.byType(TextFormField).first, '6');
      await tester.enterText(find.byType(TextFormField).last, '5');
      await tester.tap(find.text('OK'));
      await settle(tester);
      expect(server.bodies['PUT /push/daily-summary'], {
        'time': '06:05',
        'locale': 'de',
      });
      expect(
        find.descendant(of: time, matching: find.text('06:05')),
        findsOneWidget,
      );
      await done(tester);
    });

    testWidgets('once chosen, the days ahead are planned at once', (
      tester,
    ) async {
      final due = DateTime.now().add(const Duration(days: 2));
      await db
          .into(db.tasks)
          .insert(
            TasksCompanion.insert(
              title: 'Steuer',
              dueDate: Value(due.toIso8601String().substring(0, 10)),
            ),
          );
      await show(tester);
      expect(notifier.planned, isEmpty);
      await tester.tap(toggle);
      await settle(tester);
      expect(notifier.planned.values.map((p) => p.notification.body), [
        endsWith(': Steuer'),
      ]);
      await done(tester);
    });

    testWidgets('a refused change goes back and says why', (tester) async {
      await show(tester);
      server.offline = true;
      await tester.tap(toggle);
      await settle(tester);

      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
      expect(
        find.text('Das geht nur mit Verbindung zum Server.'),
        findsOneWidget,
      );
      await done(tester);
    });

    testWidgets('an older server shows nothing of it', (tester) async {
      server.version = '2.95.0';
      await show(tester);

      expect(toggle, findsNothing);
      expect(find.text('Tagesübersicht'), findsNothing);
      expect(server.requests, isNot(contains('GET /push/daily-summary')));
      await done(tester);
    });

    testWidgets('where it cannot be read the page offers to try again', (
      tester,
    ) async {
      server.dailySummaryBroken = true;
      await show(tester);
      expect(toggle, findsNothing);

      server.dailySummaryBroken = false;
      await tester.tap(find.text('Erneut versuchen'));
      await settle(tester);
      expect(toggle, findsOneWidget);
      await done(tester);
    });

    testWidgets('another language is told when the page opens', (tester) async {
      server.dailySummary = {'enabled': true, 'time': '07:00', 'locale': 'en'};
      await show(tester);
      expect(server.dailySummary!['locale'], 'de');
      expect(server.bodies['PUT /push/daily-summary'], {'locale': 'de'});
      await done(tester);
    });

    test('the language is told only where a summary is on and it '
        'changed', () async {
      addTearDown(container.dispose);
      await container.read(authProvider.future);
      final settings = container.read(dailySummarySettingsProvider);
      int puts() =>
          server.requests.where((r) => r == 'PUT /push/daily-summary').length;

      await settings.tellLanguage('en');
      await settings.read();
      await settings.tellLanguage('en');
      expect(puts(), 0);

      server.dailySummary = {'enabled': true, 'time': '07:00', 'locale': 'de'};
      await settings.read();
      await settings.tellLanguage('de');
      expect(puts(), 0);
      await settings.tellLanguage('en');
      await settings.tellLanguage('en');
      expect(puts(), 1);
    });
  });
}
