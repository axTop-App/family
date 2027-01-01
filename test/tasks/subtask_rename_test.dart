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
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

TaskRow _row(
  int id,
  String title, {
  int? parent,
  String status = 'open',
  bool recurring = false,
}) => TaskRow(
  id: id,
  serverId: 100 + id,
  parentId: parent,
  title: title,
  category: 'misc',
  priority: 'none',
  status: status,
  assigneeIds: '[]',
  createdBy: 1,
  isRecurring: recurring,
  recurrenceRule: recurring ? 'FREQ=WEEKLY' : null,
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
);

Session _session(String tasks) => Session(
  server: Uri.parse('https://yuvomi.test'),
  credential: 'secret',
  account: Account(
    user: const SessionUser(
      id: 1,
      username: 'ada',
      displayName: 'Ada',
      avatarColor: '#FF2D55',
    ),
    modules: {'tasks': tasks},
  ),
);

/// Renaming a subtask, and the hint about open subtasks when their task is
/// finished, both as in the web app.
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

    test('renaming a subtask sends only the title, also offline', () async {
      final parent = server.addTask('Umzug');
      final sub = server.addTask('Kisten', parent: parent);
      await engine.run();
      final row = await local(sub);

      server.offline = true;
      await tasks.updateTask(row, TaskDraft.of(row).withTitle('Kisten packen'));
      expect((await local(sub)).title, 'Kisten packen');
      await expectLater(engine.run(), throwsA(anything));
      expect(server.tasks[sub]!['title'], 'Kisten');

      server.offline = false;
      await engine.run();
      expect(server.bodies['PUT /tasks/$sub'], {'title': 'Kisten packen'});
      expect(server.tasks[sub]!['title'], 'Kisten packen');
    });

    test('the open subtasks of a task', () async {
      final parent = server.addTask('Umzug');
      server.addTask('Kisten', parent: parent);
      server.addTask('Transporter', parent: parent, status: 'done');
      server.addTask('Nachsendeauftrag', parent: parent);
      server.addTask('Etwas anderes');
      await engine.run();

      final open = await tasks.openSubtasks((await local(parent)).id);
      expect(
        {for (final sub in open) sub.title},
        {'Kisten', 'Nachsendeauftrag'},
      );
    });
  });

  group('renaming in the task', () {
    setUpAll(initializeDateFormatting);

    final parent = _row(7, 'Umzug');
    final sub = _row(8, 'Kisten', parent: 7);

    Future<_One> open(WidgetTester tester, {String access = 'write'}) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final tasks = _One(parent, [sub]);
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
            builder: (context, state) => TaskScreen(taskId: parent.id),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(_session(access)),
            ),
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

    final pencil = find.byKey(const ValueKey('subtask rename 8'));
    final field = find.byKey(const ValueKey('subtask title'));
    final save = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Speichern'),
    );

    testWidgets('the pencil asks for the title and saves it', (tester) async {
      final tasks = await open(tester);
      await tester.tap(pencil);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Teilaufgabe'),
        ),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(field).controller!.text, 'Kisten');

      await tester.enterText(field, '  Kisten packen ');
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(tasks.renamed, [(8, 'Kisten packen')]);
    });

    testWidgets('an empty title cannot be saved, the same one saves nothing', (
      tester,
    ) async {
      final tasks = await open(tester);
      await tester.tap(pencil);
      await tester.pumpAndSettle();
      await tester.enterText(field, '   ');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.ancestor(of: save, matching: find.byType(FilledButton)),
            )
            .onPressed,
        isNull,
      );

      await tester.enterText(field, 'Kisten');
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(tasks.renamed, isEmpty);
    });

    testWidgets('who may only read has no pencil', (tester) async {
      await open(tester, access: 'read');
      expect(find.text('Kisten'), findsOneWidget);
      expect(pencil, findsNothing);
    });
  });

  group('finishing a task with open subtasks', () {
    setUpAll(initializeDateFormatting);

    Future<_List> open(WidgetTester tester, List<TaskRow> all) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final tasks = _List(all);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (context, state) => const TasksScreen()),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(_session('write')),
            ),
            databaseProvider.overrideWithValue(db),
            tasksRepositoryProvider.overrideWithValue(tasks),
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
      await tester.pumpAndSettle();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      return tasks;
    }

    Future<void> tick(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Als erledigt markieren').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 750));
    }

    testWidgets('says how many stay open and ticks them all off', (
      tester,
    ) async {
      final tasks = await open(tester, [
        _row(1, 'Umzug'),
        _row(2, 'Kisten', parent: 1),
        _row(3, 'Transporter', parent: 1),
        _row(4, 'Schlüssel', parent: 1, status: 'done'),
      ]);
      await tick(tester);
      expect(tasks.set, [(1, 'done')]);
      expect(
        find.text('„Umzug“ erledigt - 2 Teilaufgaben noch offen.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Alle abhaken'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 750));
      expect(tasks.set, [(1, 'done'), (2, 'done'), (3, 'done')]);
      expect(
        find.text('„Umzug“ und alle Teilaufgaben erledigt.'),
        findsOneWidget,
      );
    });

    testWidgets('one open subtask reads as one', (tester) async {
      await open(tester, [_row(1, 'Umzug'), _row(2, 'Kisten', parent: 1)]);
      await tick(tester);
      expect(
        find.text('„Umzug“ erledigt - eine Teilaufgabe noch offen.'),
        findsOneWidget,
      );
    });

    testWidgets('without open subtasks nothing is said', (tester) async {
      final tasks = await open(tester, [
        _row(1, 'Umzug'),
        _row(2, 'Kisten', parent: 1, status: 'done'),
      ]);
      await tick(tester);
      expect(tasks.set, [(1, 'done')]);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a series says nothing: its next task carries them on', (
      tester,
    ) async {
      final tasks = await open(tester, [
        _row(1, 'Putzen', recurring: true),
        _row(2, 'Bad', parent: 1),
      ]);
      await tick(tester);
      expect(tasks.set, [(1, 'done')]);
      expect(find.byType(SnackBar), findsNothing);
    });
  });
}

class _One implements TasksRepository {
  _One(this.task, this.subtasks);

  final TaskRow task;
  final List<TaskRow> subtasks;
  final renamed = <(int, String)>[];

  @override
  Stream<TaskRow?> watchTask(int id) => Stream.value(task);

  @override
  Stream<List<TaskRow>> watchSubtasks(int id) => Stream.value(subtasks);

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
  }) async => renamed.add((before.id, draft.title));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _List implements TasksRepository {
  _List(this.all);

  final List<TaskRow> all;
  final set = <(int, String)>[];

  @override
  Stream<List<TaskRow>> watchAll() => Stream.value(all);

  @override
  Stream<List<MemberRow>> watchMembers() => Stream.value(const []);

  @override
  Stream<List<TaskCategoryRow>> watchCategories() => Stream.value(const []);

  @override
  Future<List<TaskRow>> openSubtasks(int taskId) async => [
    for (final task in all)
      if (task.parentId == taskId && task.status != TaskStatus.done) task,
  ];

  @override
  Future<void> setStatus(int taskId, String status, {int? doneBy}) async =>
      set.add((taskId, status));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
