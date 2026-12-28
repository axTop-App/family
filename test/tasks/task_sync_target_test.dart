import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/own_defaults.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/calendar/sync_targets.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/more/own_settings_screen.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// The reminder list a task is written into: read from the server, sent
/// with a new or changed task, and the own default in the own settings.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late OutboxQueue queue;
  late SyncEngine engine;
  late TasksRepository tasks;

  setUp(() {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
    queue = OutboxQueue(db);
    engine = SyncEngine(
      db: db,
      queue: queue,
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
    )..readableModules = const {'tasks'};
    tasks = TasksRepository(db: db, queue: queue, onChanged: () {});
  });

  tearDown(() => db.close());

  Future<TaskRow> local(int serverId) => (db.select(
    db.tasks,
  )..where((t) => t.serverId.equals(serverId))).getSingle();
  Future<TaskRow> byId(int id) =>
      (db.select(db.tasks)..where((t) => t.id.equals(id))).getSingle();

  List<Override> overrides({String tasks = 'write'}) => [
    sessionStoreProvider.overrideWithValue(
      MemorySessionStore(
        Session(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          account: Account(
            user: const SessionUser(
              id: 1,
              username: 'ada',
              displayName: 'Ada',
              avatarColor: '#FF2D55',
            ),
            modules: {'tasks': tasks, 'calendar': 'write'},
          ),
        ),
      ),
    ),
    databaseProvider.overrideWithValue(db),
    httpClientFactoryProvider.overrideWithValue(() => server.client),
    reminderNotifierProvider.overrideWithValue(FakeNotifier()),
    backgroundJobsProvider.overrideWithValue(FakeJobs()),
  ];

  const list = 'http://radicale/anna/aufgaben/';
  const erledigen = 'caldav:1|$list';
  void offerList() => server.taskSyncTargets = [
    {
      'accountId': 1,
      'accountName': 'Radicale',
      'listUrl': list,
      'listName': 'Erledigen',
    },
  ];

  test('the lists on offer, by account and name', () {
    final choices = taskSyncTargetsOf({
      'data': {
        'caldav': [
          {
            'accountId': 1,
            'accountName': 'Radicale',
            'listUrl': list,
            'listName': 'Erledigen',
          },
          {'accountId': 2, 'accountName': '', 'listUrl': 'u', 'listName': ''},
          {'accountId': 'x', 'listUrl': 'v'},
        ],
      },
    });

    expect(choices.map((c) => c.target.value), [erledigen, 'caldav:2|u']);
    expect(choices.first.name, 'Erledigen');
    expect(choices.first.account, 'Radicale');
    expect(choices.last.name, 'u');
    expect(choices.last.account, '2');
    expect(taskSyncTargetsOf({'data': {}}), isEmpty);
  });

  group('a new task', () {
    test('is sent with its list and, once mirrored, waits no more', () async {
      offerList();
      server.mirrorTasks = true;
      final id = await tasks.createTask(
        const TaskDraft(title: 'Fenster', syncTarget: erledigen),
      );
      expect((await byId(id)).syncTarget, erledigen);

      await engine.run();

      expect(server.bodies['POST /tasks']!['sync_target'], erledigen);
      final task = await byId(id);
      expect(task.externalSource, 'caldav');
      expect(task.syncTarget, null);
    });

    test('waiting for its list, it says so after the sync', () async {
      offerList();
      final id = await tasks.createTask(
        const TaskDraft(title: 'Fenster', syncTarget: erledigen),
      );
      await engine.run();

      final task = await byId(id);
      expect(task.externalSource, 'local');
      expect(task.syncTarget, erledigen);
    });

    test('without one says nothing about it', () async {
      await tasks.createTask(const TaskDraft(title: 'Fenster'));
      await engine.run();

      expect(server.bodies['POST /tasks']!.containsKey('sync_target'), isFalse);
    });

    test('a subtask has none', () async {
      offerList();
      final parent = server.addTask('Urlaub');
      await engine.run();

      await tasks.createTask(
        const TaskDraft(title: 'Pass', syncTarget: erledigen),
        parentId: (await local(parent)).id,
      );
      await engine.run();

      expect(server.bodies['POST /tasks']!.containsKey('sync_target'), isFalse);
    });

    test('set without a connection, it goes along later', () async {
      offerList();
      server.offline = true;
      await tasks.createTask(
        const TaskDraft(title: 'Fenster', syncTarget: erledigen),
      );
      try {
        await engine.run();
      } on Object {
        // Without a connection the run fails; the task waits.
      }
      server.offline = false;
      await engine.run();

      expect(server.bodies['POST /tasks']!['sync_target'], erledigen);
    });
  });

  group('changing a task', () {
    test('a local one gets a list and gives it back', () async {
      offerList();
      final id = server.addTask('Fenster');
      await engine.run();

      var task = await local(id);
      expect(TaskDraft.of(task).syncTarget, '');
      await tasks.updateTask(
        task,
        TaskDraft(title: task.title, syncTarget: erledigen),
      );
      await engine.run();
      expect(server.bodies['PUT /tasks/$id'], {'sync_target': erledigen});
      expect((await local(id)).syncTarget, erledigen);

      task = await local(id);
      await tasks.updateTask(
        task,
        TaskDraft(title: task.title, syncTarget: ''),
      );
      await engine.run();
      expect(server.bodies['PUT /tasks/$id'], {'sync_target': ''});
      expect((await local(id)).syncTarget, null);
    });

    test('a change elsewhere leaves the list alone', () async {
      offerList();
      final id = server.addTask('Fenster');
      server.tasks[id]!['target_caldav_account_id'] = 1;
      server.tasks[id]!['target_caldav_list_url'] = list;
      await engine.run();

      final task = await local(id);
      await tasks.updateTask(task, const TaskDraft(title: 'Fenster putzen'));
      await engine.run();

      expect(server.bodies['PUT /tasks/$id'], {'title': 'Fenster putzen'});
    });

    test('a mirrored one keeps its list whatever the form says', () async {
      offerList();
      final id = server.addTask('Fenster');
      server.tasks[id]!['external_source'] = 'caldav';
      await engine.run();

      final task = await local(id);
      await tasks.updateTask(
        task,
        TaskDraft(title: task.title, syncTarget: erledigen),
      );
      await engine.run();

      expect(server.bodies.containsKey('PUT /tasks/$id'), isFalse);
    });
  });

  group('the own default', () {
    late ProviderContainer c;

    setUp(() async {
      c = ProviderContainer(overrides: overrides());
      addTearDown(c.dispose);
      await c.read(authProvider.future);
    });

    test('is sent as the web app names it and kept', () async {
      await c.read(ownDefaultsProvider).save(taskTarget: erledigen);

      expect(server.bodies['PUT /preferences'], {
        'tasks_default_target': erledigen,
      });
      expect(server.taskDefaultTarget, erledigen);
      expect((await readTaskDefaults(db)).target, erledigen);
    });

    test('comes with the sync', () async {
      server.taskDefaultTarget = erledigen;
      await engine.run();

      expect((await readTaskDefaults(db)).target, erledigen);
    });

    test('the lists come with the device', () async {
      offerList();
      final lists = await c.read(taskSyncTargetsProvider.future);

      expect(lists.single.target.value, erledigen);
    });
  });

  group('the own settings', () {
    setUpAll(initializeDateFormatting);

    Future<void> show(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(800, 4000)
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

    testWidgets('choose the default reminder list', (tester) async {
      offerList();
      await show(tester);

      expect(find.text('Standard-Erinnerungsliste'), findsOneWidget);
      await tester.tap(find.text('Nur lokal speichern'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Erledigen · Radicale').last);
      await settle(tester);

      expect(server.bodies['PUT /preferences'], {
        'tasks_default_target': erledigen,
      });
      expect((await readTaskDefaults(db)).target, erledigen);
    });

    testWidgets('a list no longer on offer says so', (tester) async {
      offerList();
      await db.writeMeta('tasks_default_target', 'caldav:1|http://alt/');
      await show(tester);

      expect(
        find.text('Zuletzt gewählte Liste (nicht mehr verfügbar)'),
        findsOneWidget,
      );
    });

    testWidgets('no list for tasks: says who decides', (tester) async {
      await show(tester);

      expect(
        find.textContaining('Für Aufgaben ist noch keine Erinnerungsliste'),
        findsOneWidget,
      );
    });

    testWidgets('without a connection: says so', (tester) async {
      server.offline = true;
      await show(tester);

      expect(
        find.text(
          'Die Erinnerungslisten lassen sich nur mit Verbindung zum Server '
          'laden.',
        ),
        findsOneWidget,
      );
    });
  });

  group('the test server, as measured', () {
    test('refuses a list not enabled for tasks, and other targets', () async {
      offerList();
      final api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      );
      for (final (target, sentence) in [
        (
          'caldav:2|http://x/',
          'sync_target: this reminder list is not enabled for tasks.',
        ),
        (
          'google:abc',
          'sync_target: tasks sync only with a CalDAV reminder list.',
        ),
        ('quatsch', 'sync_target must be "caldav:<accountId>|<url>" or empty.'),
      ]) {
        await expectLater(
          api.post('/tasks', body: {'title': 'X', 'sync_target': target}),
          throwsA(
            isA<ApiException>().having((e) => e.message, 'message', sentence),
          ),
        );
      }
    });
  });
}
