import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_origins.dart';
import 'package:yuvomi_mobile/core/sync/background_sync.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_controller.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/widgets/no_access.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import 'support/fake_jobs.dart';
import 'support/fake_notifier.dart';
import 'support/fake_server.dart';
import 'support/memory_session_store.dart';

/// What the app does with the areas the household has switched off.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeServer server;
  late AppDatabase db;

  const ada = 1;

  Session session({
    Map<String, String> modules = const {
      'tasks': 'write',
      'shopping': 'write',
      'calendar': 'write',
      'rewards': 'write',
      'meals': 'write',
      'contacts': 'write',
      'inventory': 'write',
    },
    Set<String> disabled = const {},
  }) => Session(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    account: Account(
      user: const SessionUser(
        id: ada,
        username: 'ada',
        displayName: 'Ada',
        avatarColor: '#FF2D55',
      ),
      modules: modules,
    ),
    disabledModules: disabled,
  );

  setUpAll(initializeDateFormatting);

  setUp(() {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
    server
      ..setParticipant(ada, true)
      ..addBonus(ada, 28);
  });

  tearDown(() => db.close());

  group('the server', () {
    test('names what is switched off and goes on answering', () async {
      server.disabledModules = ['rewards', 'tasks'];
      final api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      );
      final preferences = await api.get('/preferences') as Map;
      expect((preferences['data'] as Map)['disabled_modules'], [
        'rewards',
        'tasks',
      ]);
      expect(await api.get('/tasks'), isA<Map>());
      expect(await api.get('/rewards/overview'), isA<Map>());
    });
  });

  group('the engine', () {
    late OutboxQueue queue;
    late SyncEngine engine;
    late DateTime now;

    setUp(() {
      now = DateTime.utc(2026, 11, 28, 12);
      server.clock = () => now;
      queue = OutboxQueue(db);
      engine = SyncEngine(
        db: db,
        queue: queue,
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
        clock: () => now,
      )..readableModules = const {'shopping', 'tasks', 'calendar', 'rewards'};
    });

    test('keeps what the household has switched off, and a run somebody '
        'asked for reads it again at once', () async {
      await engine.run();
      expect(await readDisabledModules(db), isEmpty);

      server.disabledModules = ['rewards'];
      // Read a moment ago: a run that comes round on its own waits.
      await engine.run();
      expect(await readDisabledModules(db), isEmpty);
      await engine.run(fresh: true);
      expect(await readDisabledModules(db), {'rewards'});
    });

    test('goes on with what it knew when the settings cannot be '
        'read', () async {
      server.disabledModules = ['rewards'];
      await engine.run(fresh: true);
      server
        ..disabledModules = []
        ..preferencesBroken = true;

      final report = await engine.run(fresh: true);

      expect(report.busy, isFalse);
      expect(await readDisabledModules(db), {'rewards'});
    });

    test('sends a change that waited when its area was switched '
        'off', () async {
      final id = server.addTask('Müll rausbringen');
      await engine.run();
      final tasks = TasksRepository(db: db, queue: queue, onChanged: () {});
      final task = await (db.select(
        db.tasks,
      )..where((t) => t.serverId.equals(id))).getSingle();
      await tasks.setStatus(task.id, 'done');

      // Meanwhile the household switches the tasks off, and the device has
      // learnt of it.
      server.disabledModules = ['tasks'];
      engine.readableModules = const {'shopping', 'calendar', 'rewards'};
      await engine.run(fresh: true);

      expect(server.tasks[id]!['status'], 'done');
    });
  });

  group('the open app', () {
    late ProviderContainer app;
    late SyncController sync;
    late MemorySessionStore store;

    setUp(() async {
      store = MemorySessionStore(session());
      app = ProviderContainer(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          databaseProvider.overrideWithValue(db),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
        ],
      );
      await app.read(authProvider.future);
      app.listen(syncProvider, (_, _) {});
      sync = app.read(syncProvider.notifier);
    });

    tearDown(() => app.dispose());

    test('drops the rewards when the household switches them off and reads '
        'them again when it switches them on', () async {
      await sync.syncNow();
      expect(await db.select(db.rewardStandings).get(), hasLength(1));
      expect(app.read(authProvider).value!.canRead('rewards'), isTrue);

      server.disabledModules = ['rewards'];
      await sync.syncNow();

      final off = app.read(authProvider).value!;
      expect(off.canRead('rewards'), isFalse);
      expect(off.switchedOff('rewards'), isTrue);
      expect(off.canRead('tasks'), isTrue);
      expect(await db.select(db.rewardStandings).get(), isEmpty);
      // The switch outlasts a restart without a connection.
      expect((await store.read())!.switchedOff('rewards'), isTrue);

      server.disabledModules = [];
      await sync.syncNow();

      expect(app.read(authProvider).value!.canRead('rewards'), isTrue);
      expect(await db.select(db.rewardStandings).get(), hasLength(1));
    });
  });

  test('a run in the background leaves out what the last run found switched '
      'off, although the stored sign-in does not know yet', () async {
    final store = MemorySessionStore(session());
    await db.writeMeta(disabledModulesKey, '["rewards"]');

    final outcome = await runBackgroundSync(
      store: store,
      db: db,
      notifier: FakeNotifier(),
      jobs: FakeJobs(),
      httpClient: server.client,
      clock: DateTime.now,
      texts: () => lookupAppLocalizations(const Locale('de')),
    );

    expect(outcome, BackgroundOutcome.synced);
    expect(await db.select(db.rewardStandings).get(), isEmpty);
    expect(server.requests, isNot(contains('GET /rewards/overview')));
  });

  group('links into the web app', () {
    bool offered(Session s, WebArea a) =>
        (a.module == null || s.canRead(a.module!)) &&
        (a.switchName == null || !s.switchedOff(a.switchName!));

    test('leave out an area the household has switched off', () {
      final s = session(disabled: {'inventory'});
      expect(offered(s, WebArea.inventory), isFalse);
      expect(offered(s, WebArea.contacts), isTrue);
      expect(offered(s, WebArea.settings), isTrue);
    });

    test('birthdays and recipes follow their own switch', () {
      final s = session(disabled: {'birthdays', 'recipes'});
      expect(offered(s, WebArea.birthdays), isFalse);
      expect(offered(s, WebArea.recipes), isFalse);
      expect(offered(s, WebArea.contacts), isTrue);
      expect(offered(s, WebArea.meals), isTrue);
      expect(s.canRead('calendar'), isTrue);
    });
  });

  group('an area that cannot be opened', () {
    Future<void> show(WidgetTester tester, Session s) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(MemorySessionStore(s)),
            databaseProvider.overrideWithValue(db),
          ],
          child: const MaterialApp(
            locale: Locale('de'),
            localizationsDelegates: [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: NoAccessState(module: 'tasks')),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('says that the household has switched it off', (tester) async {
      await show(tester, session(disabled: {'tasks'}));
      expect(find.text('Vom Haushalt abgeschaltet'), findsOneWidget);
      expect(find.text('Kein Zugriff'), findsNothing);
    });

    testWidgets('says "no access" where the account lacks the right', (
      tester,
    ) async {
      await show(tester, session(modules: const {'shopping': 'write'}));
      expect(find.text('Kein Zugriff'), findsOneWidget);
      expect(find.text('Vom Haushalt abgeschaltet'), findsNothing);
    });
  });
}
