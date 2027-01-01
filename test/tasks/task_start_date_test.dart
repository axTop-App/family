import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/day_keys.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/clock.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/reminders_controller.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/tasks/task_filter.dart';
import 'package:yuvomi_mobile/features/tasks/task_reminder.dart';
import 'package:yuvomi_mobile/features/tasks/task_screen.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// The day [ahead] days after today, `YYYY-MM-DD`.
String _day(int ahead) => dayKey(DateTime.now().add(Duration(days: ahead)));

TaskRow _row(int id, String title, {String? start, String? due, int? parent}) =>
    TaskRow(
      id: id,
      serverId: 100 + id,
      parentId: parent,
      title: title,
      category: 'misc',
      priority: 'none',
      status: 'open',
      startDate: start,
      dueDate: due,
      assigneeIds: '[]',
      createdBy: 1,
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
    );

final _session = Session(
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

/// The start date of a task, as the web app's form sets it: until then the
/// list leaves the task out, but with "Geplante anzeigen".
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

    test('the sync reads it and the draft carries it', () async {
      final id = server.addTask('Balkon bepflanzen');
      server.tasks[id]!['start_date'] = '2027-03-01';
      await engine.run();

      final task = await local(id);
      expect(task.startDate, '2027-03-01');
      expect(TaskDraft.of(task).startDate, '2027-03-01');
    });

    test('a new task sends it, and only when it has one', () async {
      final planned = await tasks.createTask(
        const TaskDraft(title: 'Balkon bepflanzen', startDate: '2027-03-01'),
      );
      expect((await byId(planned)).startDate, '2027-03-01');
      await engine.run();
      expect(server.bodies['POST /tasks']!['start_date'], '2027-03-01');
      expect(
        server.tasks[(await byId(planned)).serverId]!['start_date'],
        '2027-03-01',
      );

      await tasks.createTask(const TaskDraft(title: 'Sofort'));
      await engine.run();
      expect(server.bodies['POST /tasks']!.containsKey('start_date'), isFalse);
    });

    test('a subtask has none', () async {
      final parent = await tasks.createTask(const TaskDraft(title: 'Umzug'));
      final sub = await tasks.createTask(
        const TaskDraft(title: 'Kisten', startDate: '2027-03-01'),
        parentId: parent,
      );
      expect((await byId(sub)).startDate, isNull);
      await engine.run();
      expect(server.bodies['POST /tasks']!.containsKey('start_date'), isFalse);
    });

    test('setting it sends only the date, also offline', () async {
      final id = server.addTask('Balkon bepflanzen');
      await engine.run();
      final task = await local(id);

      server.offline = true;
      await tasks.updateTask(
        task,
        TaskDraft(
          title: task.title,
          category: task.category,
          priority: task.priority,
          startDate: '2027-03-01',
        ),
      );
      expect((await local(id)).startDate, '2027-03-01');
      await expectLater(engine.run(), throwsA(anything));
      expect(server.tasks[id]!['start_date'], isNull);

      server.offline = false;
      await engine.run();
      expect(server.bodies['PUT /tasks/$id'], {'start_date': '2027-03-01'});
      expect(server.tasks[id]!['start_date'], '2027-03-01');
      expect((await local(id)).startDate, '2027-03-01');
    });

    test('taking it away sends null', () async {
      final id = server.addTask('Balkon bepflanzen');
      server.tasks[id]!['start_date'] = '2027-03-01';
      await engine.run();
      final task = await local(id);

      await tasks.updateTask(
        task,
        TaskDraft(
          title: task.title,
          category: task.category,
          priority: task.priority,
        ),
      );
      expect((await local(id)).startDate, isNull);
      await engine.run();
      expect(server.bodies['PUT /tasks/$id'], {'start_date': null});
      expect(server.tasks[id]!['start_date'], isNull);
    });
  });

  group('planned', () {
    test('only a task that starts after today', () {
      bool planned(String? start) =>
          isPlannedTask(_row(1, 'x', start: start), today: '2026-12-20');
      expect(planned(null), isFalse);
      expect(planned('2026-12-19'), isFalse);
      expect(planned('2026-12-20'), isFalse);
      expect(planned('2026-12-21'), isTrue);
      expect(planned('2026-12-21T00:00:00'), isTrue);
    });

    test('showing them counts as a filter, and resetting takes it away', () {
      const filter = TaskFilter(query: 'x', showPlanned: true);
      expect(filter.active, 1);
      expect(filter.withoutGroups.showPlanned, isFalse);
      expect(filter.copyWith(dueToday: true).showPlanned, isTrue);
    });
  });

  group('the list', () {
    setUpAll(initializeDateFormatting);

    final now = _row(1, 'Sofort');
    final begun = _row(2, 'Seit gestern', start: _day(-1));
    final planned = _row(3, 'Balkon bepflanzen', start: _day(7));
    final plannedDue = _row(4, 'Steuer', start: _day(7), due: _day(30));

    Future<AppDatabase> open(
      WidgetTester tester,
      List<TaskRow> all, {
      bool shown = false,
    }) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      if (shown) {
        await tester.runAsync(() => db.writeMeta('tasks_show_planned', '1'));
      }
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (context, state) => const TasksScreen()),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(_session),
            ),
            databaseProvider.overrideWithValue(db),
            tasksRepositoryProvider.overrideWithValue(_List(all)),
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
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      return db;
    }

    Future<void> toggle(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('task filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('filter planned')));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(20, 20));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
    }

    Future<String?> kept(WidgetTester tester, AppDatabase db) =>
        tester.runAsync<String?>(() => db.readMeta('tasks_show_planned'));

    testWidgets('a planned task is left out until it is asked for', (
      tester,
    ) async {
      final db = await open(tester, [now, begun, planned, plannedDue]);
      expect(find.text('Sofort'), findsOneWidget);
      expect(find.text('Seit gestern'), findsOneWidget);
      expect(find.text('Balkon bepflanzen'), findsNothing);
      expect(find.text('Steuer'), findsNothing);

      await toggle(tester);
      expect(find.text('Balkon bepflanzen'), findsOneWidget);
      expect(find.text('Steuer'), findsOneWidget);
      // Only the one without a due date says when it starts, with the
      // plain date.
      final day = numericDate(DateTime.parse(_day(7)));
      expect(find.text('Startet am $day'), findsOneWidget);
      expect(
        tester
            .widget<Badge>(
              find.descendant(
                of: find.byKey(const ValueKey('task filter')),
                matching: find.byType(Badge),
              ),
            )
            .isLabelVisible,
        isTrue,
      );
      expect(await kept(tester, db), '1');

      await toggle(tester);
      expect(find.text('Balkon bepflanzen'), findsNothing);
      expect(await kept(tester, db), '0');
    });

    testWidgets('the device keeps the choice', (tester) async {
      await open(tester, [now, planned], shown: true);
      expect(find.text('Balkon bepflanzen'), findsOneWidget);
    });

    testWidgets('only planned tasks read as no tasks', (tester) async {
      await open(tester, [planned]);
      expect(find.text('Keine Aufgaben'), findsOneWidget);
    });

    testWidgets('a task that starts tomorrow says the date, not "Morgen"', (
      tester,
    ) async {
      await open(tester, [_row(5, 'Ab morgen', start: _day(1))], shown: true);
      final day = numericDate(DateTime.parse(_day(1)));
      expect(find.text('Startet am $day'), findsOneWidget);
    });
  });

  group('the form', () {
    setUpAll(initializeDateFormatting);

    Future<_One> open(WidgetTester tester, TaskRow task) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final tasks = _One(task);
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
            builder: (context, state) => TaskScreen(taskId: task.id),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(_session),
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

    final field = find.byKey(const ValueKey('task start date'));

    testWidgets('a day is chosen and saved', (tester) async {
      final tasks = await open(tester, _row(7, 'Balkon bepflanzen'));
      expect(
        find.descendant(of: field, matching: find.text('Startdatum')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: field, matching: find.text('Kein Datum')),
        findsOneWidget,
      );

      await tester.tap(field);
      await tester.pumpAndSettle();
      // The picker opens on today.
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(tasks.saved.single.startDate, _day(0));
    });

    testWidgets('the date is taken away and saved', (tester) async {
      final tasks = await open(
        tester,
        _row(7, 'Balkon bepflanzen', start: _day(7)),
      );
      expect(
        find.descendant(of: field, matching: find.text('Kein Datum')),
        findsNothing,
      );

      await tester.tap(
        find.descendant(of: field, matching: find.byTooltip('Datum entfernen')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(tasks.saved.single.startDate, isNull);
    });

    testWidgets('a subtask has no start date', (tester) async {
      await open(tester, _row(8, 'Kisten', parent: 7));
      expect(field, findsNothing);
    });
  });
}

class _List implements TasksRepository {
  _List(this.all);

  final List<TaskRow> all;

  @override
  Stream<List<TaskRow>> watchAll() => Stream.value(all);

  @override
  Stream<List<MemberRow>> watchMembers() => Stream.value(const []);

  @override
  Stream<List<TaskCategoryRow>> watchCategories() => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _One implements TasksRepository {
  _One(this.task);

  final TaskRow task;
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
