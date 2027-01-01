import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/reminders_controller.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/tasks/task_reminder.dart';
import 'package:yuvomi_mobile/features/tasks/task_screen.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// A task that counts down on the overview, as the web app's form sets it,
/// and only to a due date.
void main() {
  group('the repository', () {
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

    TaskDraft edit(TaskRow task, {bool? countdown, String? dueDate}) =>
        TaskDraft(
          title: task.title,
          category: task.category,
          priority: task.priority,
          dueDate: dueDate,
          countdown: countdown,
        );

    test('the sync reads the flag', () async {
      final id = server.addTask('Steuer abgeben');
      server.tasks[id]!
        ..['due_date'] = '2027-01-10'
        ..['countdown'] = 1;
      await engine.run();

      final task = await local(id);
      expect(task.countdown, isTrue);
      expect(TaskDraft.of(task).countdown, isTrue);
    });

    test('a new task sends it only with a due date', () async {
      final counted = await tasks.createTask(
        const TaskDraft(
          title: 'Steuer abgeben',
          dueDate: '2027-01-10',
          countdown: true,
        ),
      );
      expect((await byId(counted)).countdown, isTrue);
      await engine.run();
      expect(server.bodies['POST /tasks']!['countdown'], true);
      expect(server.tasks[(await byId(counted)).serverId]!['countdown'], 1);

      final none = await tasks.createTask(
        const TaskDraft(title: 'Irgendwann', countdown: true),
      );
      expect((await byId(none)).countdown, isFalse);
      await engine.run();
      expect(server.bodies['POST /tasks']!.containsKey('countdown'), isFalse);
    });

    test('a subtask never counts down', () async {
      final parent = await tasks.createTask(const TaskDraft(title: 'Umzug'));
      final sub = await tasks.createTask(
        const TaskDraft(
          title: 'Kisten',
          dueDate: '2027-01-10',
          countdown: true,
        ),
        parentId: parent,
      );
      expect((await byId(sub)).countdown, isFalse);
    });

    test('switching it on sends only the flag, also offline', () async {
      final id = server.addTask('Steuer abgeben');
      server.tasks[id]!['due_date'] = '2027-01-10';
      await engine.run();

      server.offline = true;
      await tasks.updateTask(
        await local(id),
        edit(await local(id), countdown: true, dueDate: '2027-01-10'),
      );
      expect((await local(id)).countdown, isTrue);
      await expectLater(engine.run(), throwsA(anything));
      expect(server.tasks[id]!['countdown'], 0);

      server.offline = false;
      await engine.run();
      expect(server.bodies['PUT /tasks/$id'], {'countdown': true});
      expect(server.tasks[id]!['countdown'], 1);
      expect((await local(id)).countdown, isTrue);
    });

    test('taking the due date away takes the flag with it', () async {
      final id = server.addTask('Steuer abgeben');
      server.tasks[id]!
        ..['due_date'] = '2027-01-10'
        ..['countdown'] = 1;
      await engine.run();

      // The form says nothing of the flag, it still goes.
      await tasks.updateTask(await local(id), edit(await local(id)));
      expect((await local(id)).countdown, isFalse);
      await engine.run();
      expect(server.bodies['PUT /tasks/$id'], {
        'due_date': null,
        'countdown': false,
      });
      expect(server.tasks[id]!['countdown'], 0);
    });

    test('a change that does not name it keeps it', () async {
      final id = server.addTask('Steuer abgeben');
      server.tasks[id]!
        ..['due_date'] = '2027-01-10'
        ..['countdown'] = 1;
      await engine.run();

      final task = await local(id);
      await tasks.updateTask(
        task,
        TaskDraft(
          title: 'Steuer abgeben!',
          category: task.category,
          priority: task.priority,
          dueDate: task.dueDate,
        ),
      );
      await engine.run();
      expect(server.bodies['PUT /tasks/$id'], {'title': 'Steuer abgeben!'});
      expect((await local(id)).countdown, isTrue);
    });
  });

  group('the form', () {
    setUpAll(initializeDateFormatting);

    TaskRow row({String? dueDate, bool countdown = false, int? parent}) =>
        TaskRow(
          id: 7,
          serverId: 70,
          parentId: parent,
          title: 'Steuer abgeben',
          category: 'misc',
          priority: 'none',
          status: 'open',
          dueDate: dueDate,
          assigneeIds: '[]',
          createdBy: 1,
          isRecurring: false,
          recurrenceFromCompletion: false,
          rotationPool: '[]',
          points: 0,
          visibility: 'all',
          locked: false,
          countdown: countdown,
          isRoutine: false,
          tags: '[]',
          externalSource: 'local',
          pendingDelete: false,
        );

    Future<_Tasks> open(WidgetTester tester, {TaskRow? task}) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final tasks = _Tasks(task);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(body: Text('Liste')),
          ),
          GoRoute(
            path: '/task',
            builder: (context, state) => TaskScreen(taskId: task?.id),
          ),
        ],
      );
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
          modules: {'tasks': 'write'},
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
            databaseProvider.overrideWithValue(db),
            tasksRepositoryProvider.overrideWithValue(tasks),
            householdZoneProvider.overrideWith((ref) => Stream.value(null)),
            reminderStatusProvider.overrideWith(
              (ref) async => ReminderStatus.off,
            ),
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
      await tester.pump();
      unawaited(router.push('/task'));
      await tester.pumpAndSettle();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      return tasks;
    }

    final toggle = find.byKey(const ValueKey('task countdown'));
    SwitchListTile shown(WidgetTester tester) =>
        tester.widget<SwitchListTile>(toggle);
    const needsDue =
        'Ohne Fälligkeitsdatum gibt es nichts, worauf gezählt werden kann.';

    testWidgets('with a due date it is switched on and saved', (tester) async {
      final tasks = await open(tester, task: row(dueDate: '2027-01-10'));
      expect(find.text('Auf der Übersicht herunterzählen'), findsOneWidget);
      expect(shown(tester).value, isFalse);

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(tasks.saved.single.countdown, isTrue);
    });

    testWidgets('without a due date it is locked and says why when tapped', (
      tester,
    ) async {
      await open(tester, task: row());
      expect(shown(tester).onChanged, isNull);
      expect(find.text(needsDue), findsNothing);

      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(shown(tester).value, isFalse);
      expect(find.text(needsDue), findsOneWidget);
    });

    testWidgets('taking the due date away switches it off', (tester) async {
      final tasks = await open(
        tester,
        task: row(dueDate: '2027-01-10', countdown: true),
      );
      expect(shown(tester).value, isTrue);

      await tester.tap(find.byTooltip('Datum entfernen'));
      await tester.pumpAndSettle();

      expect(shown(tester).value, isFalse);
      expect(find.text(needsDue), findsOneWidget);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(tasks.saved.single.countdown, isFalse);
    });

    testWidgets('a subtask has none', (tester) async {
      await open(tester, task: row(dueDate: '2027-01-10', parent: 3));
      expect(toggle, findsNothing);
    });
  });
}

/// The tasks of the device as far as the form asks for them.
class _Tasks implements TasksRepository {
  _Tasks(this.task);

  final TaskRow? task;
  final saved = <TaskDraft>[];

  @override
  Stream<TaskRow?> watchTask(int id) => Stream.value(task);

  @override
  Stream<List<TaskRow>> watchSubtasks(int id) => Stream.value(const []);

  @override
  Stream<TaskReminderState> watchReminder(int id) =>
      Stream.value(const TaskReminderState(known: true));

  @override
  Stream<List<MemberRow>> watchMembers() => Stream.value(const []);

  @override
  Stream<List<TaskCategoryRow>> watchCategories() => Stream.value(const []);

  @override
  Future<void> updateTask(
    TaskRow before,
    TaskDraft draft, {
    ReminderChange reminder = const KeepReminder(),
  }) async => saved.add(draft);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
