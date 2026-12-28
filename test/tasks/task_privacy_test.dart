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
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// Who sees a task and whether it is locked, on the way from the form to the
/// server and back, and the own defaults a new task starts with.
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

  group('a task read from the server', () {
    test('carries who sees it and its lock', () async {
      final id = server.addTask(
        'Geschenk',
        visibility: 'private',
        locked: true,
      );
      await engine.run();

      final task = await local(id);
      expect(task.visibility, 'private');
      expect(task.locked, isTrue);
      expect(TaskDraft.of(task).visibility, 'private');
      expect(TaskDraft.of(task).locked, isTrue);
    });

    test('a visibility the app does not know counts as all', () {
      expect(TaskVisibility.of('family'), TaskVisibility.all);
      expect(TaskVisibility.of(null), TaskVisibility.all);
      expect(TaskVisibility.of('assignees'), TaskVisibility.assignees);
    });
  });

  group('a new task', () {
    test('sends what the form chose and shows it before the sync', () async {
      final id = await tasks.createTask(
        const TaskDraft(
          title: 'Geschenk',
          visibility: TaskVisibility.private,
          locked: true,
        ),
      );

      final before = await byId(id);
      expect(before.visibility, 'private');
      expect(before.locked, isTrue);

      await engine.run();

      final body = server.bodies['POST /tasks']!;
      expect(body['visibility'], 'private');
      expect(body['locked'], true);
      final sent = server.tasks[(await byId(id)).serverId]!;
      expect(sent['visibility'], 'private');
      expect(sent['locked'], 1);
    });

    test('without a choice takes the own defaults the sync kept', () async {
      server
        ..taskDefaultVisibility = 'assignees'
        ..taskDefaultLocked = true;
      await engine.run();
      expect(
        await readTaskDefaults(db),
        const TaskDefaults(visibility: 'assignees', locked: true),
      );

      await tasks.createTask(const TaskDraft(title: 'Teilen'));
      await engine.run();

      final body = server.bodies['POST /tasks']!;
      expect(body['visibility'], 'assignees');
      expect(body['locked'], true);
    });

    test('without defaults is visible to all and not locked', () async {
      await tasks.createTask(const TaskDraft(title: 'Müll'));
      await engine.run();

      final body = server.bodies['POST /tasks']!;
      expect(body['visibility'], 'all');
      expect(body['locked'], false);
    });

    test('a subtask says nothing about either', () async {
      final parent = server.addTask('Urlaub');
      await engine.run();
      final row = await local(parent);

      await tasks.createTask(const TaskDraft(title: 'Pass'), parentId: row.id);
      await engine.run();

      final body = server.bodies['POST /tasks']!;
      expect(body.containsKey('visibility'), isFalse);
      expect(body.containsKey('locked'), isFalse);
    });
  });

  group('changing a task', () {
    test('sends only the visibility when only it changed', () async {
      final id = server.addTask('Flur');
      await engine.run();
      final task = await local(id);

      await tasks.updateTask(
        task,
        TaskDraft(
          title: task.title,
          visibility: TaskVisibility.assignees,
          locked: false,
        ),
      );
      final shown = await byId(task.id);
      expect(shown.visibility, 'assignees');
      await engine.run();

      expect(server.bodies['PUT /tasks/$id'], {'visibility': 'assignees'});
      expect(server.tasks[id]!['visibility'], 'assignees');
    });

    test('locking sends the lock', () async {
      final id = server.addTask('Flur');
      await engine.run();
      final task = await local(id);

      await tasks.updateTask(task, TaskDraft(title: task.title, locked: true));
      await engine.run();

      expect(server.bodies['PUT /tasks/$id'], {'locked': true});
      expect(server.tasks[id]!['locked'], 1);
      expect((await local(id)).locked, isTrue);
    });

    test('a change that does not name them keeps them', () async {
      final id = server.addTask('Geschenk', visibility: 'private');
      await engine.run();
      final task = await local(id);

      await tasks.updateTask(task, const TaskDraft(title: 'Geschenk kaufen'));
      await engine.run();

      expect(server.bodies['PUT /tasks/$id'], {'title': 'Geschenk kaufen'});
      expect((await local(id)).visibility, 'private');
    });
  });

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

  group('the own defaults', () {
    late ProviderContainer c;

    setUp(() async {
      c = ProviderContainer(overrides: overrides());
      addTearDown(c.dispose);
      await c.read(authProvider.future);
    });

    test('nothing kept: all and not locked', () async {
      expect(await readTaskDefaults(db), const TaskDefaults());
    });

    test('are sent as the web app names them and kept', () async {
      await c
          .read(ownDefaultsProvider)
          .save(taskVisibility: TaskVisibility.private);
      expect(server.bodies['PUT /preferences'], {
        'tasks_default_visibility': 'private',
      });
      await c.read(ownDefaultsProvider).save(taskLocked: true);
      expect(server.bodies['PUT /preferences'], {'tasks_default_locked': true});

      expect(server.taskDefaultVisibility, 'private');
      expect(server.taskDefaultLocked, isTrue);
      expect(
        await readTaskDefaults(db),
        const TaskDefaults(visibility: 'private', locked: true),
      );
    });

    test('without a connection nothing changes', () async {
      server.offline = true;
      await expectLater(
        c.read(ownDefaultsProvider).save(taskLocked: true),
        throwsA(
          isA<AccountException>().having(
            (e) => e.failure,
            'failure',
            AccountFailure.offline,
          ),
        ),
      );
      expect(await readTaskDefaults(db), const TaskDefaults());
    });
  });

  group('the own settings', () {
    setUpAll(initializeDateFormatting);

    Future<void> show(WidgetTester tester, {String tasks = 'write'}) async {
      tester.view
        ..physicalSize = const Size(800, 4000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(tasks: tasks),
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

    testWidgets('set the defaults for new tasks', (tester) async {
      await show(tester);

      expect(find.text('Neue Aufgaben'), findsOneWidget);
      expect(find.text('Standardsichtbarkeit'), findsOneWidget);
      await tester.tap(find.text('Alle Familienmitglieder'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nur ich').last);
      await settle(tester);
      expect(server.bodies['PUT /preferences'], {
        'tasks_default_visibility': 'private',
      });

      await tester.tap(find.text('Bearbeitung standardmäßig sperren'));
      await settle(tester);
      expect(server.bodies['PUT /preferences'], {'tasks_default_locked': true});
      expect(
        await readTaskDefaults(db),
        const TaskDefaults(visibility: 'private', locked: true),
      );
      expect(find.text('Nur ich'), findsOneWidget);
    });

    testWidgets('without a connection the default stays and says why', (
      tester,
    ) async {
      await show(tester);
      server.offline = true;

      await tester.tap(find.text('Bearbeitung standardmäßig sperren'));
      await settle(tester);

      expect(
        find.text('Das geht nur mit Verbindung zum Server.'),
        findsOneWidget,
      );
      expect(await readTaskDefaults(db), const TaskDefaults());
      final toggle = tester.widget<SwitchListTile>(
        find.widgetWithText(
          SwitchListTile,
          'Bearbeitung standardmäßig sperren',
        ),
      );
      expect(toggle.value, isFalse);
    });

    testWidgets('without a connection the visibility shows what is kept', (
      tester,
    ) async {
      await show(tester);
      server.offline = true;

      await tester.tap(find.text('Alle Familienmitglieder'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nur ich').last);
      await settle(tester);

      expect(
        find.text('Das geht nur mit Verbindung zum Server.'),
        findsOneWidget,
      );
      final field = find.ancestor(
        of: find.text('Standardsichtbarkeit'),
        matching: find.byWidgetPredicate(
          (w) => w is DropdownButtonFormField<String>,
        ),
      );
      expect(tester.state<FormFieldState<String>>(field).value, 'all');
    });

    testWidgets('who may only read tasks has no such section', (tester) async {
      await show(tester, tasks: 'read');

      expect(find.text('Neue Aufgaben'), findsNothing);
    });
  });

  group('the test server, as measured', () {
    test('refuses a visibility it does not know', () async {
      server.wrongOnPurpose = true;
      final id = server.addTask('Flur');
      final api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      );
      await expectLater(
        api.put('/tasks/$id', body: {'visibility': 'geheim'}),
        throwsA(anything),
      );
    });

    test('a locked task of somebody else is ticked off, not changed', () async {
      final id = server.addTask('Flur', locked: true, by: 2);
      final api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      );
      await expectLater(
        api.put('/tasks/$id', body: {'title': 'Neu'}),
        throwsA(anything),
      );
      await api.put('/tasks/$id', body: {'status': 'done'});
      expect(server.tasks[id]!['status'], 'done');
      expect(server.tasks[id]!['title'], 'Flur');
    });
  });
}
