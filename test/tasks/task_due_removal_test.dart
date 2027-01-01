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
import 'package:yuvomi_mobile/core/reminders/task_reminder_notes.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/tasks/task_due_notice.dart';
import 'package:yuvomi_mobile/features/tasks/task_reminder.dart';
import 'package:yuvomi_mobile/features/tasks/task_screen.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/router.dart' show HomeShell;

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// A server after v2.100.0 removes every reminder of a task that loses its
/// due date, also those of other members, and says so in the answer.
void main() {
  setUpAll(initializeDateFormatting);

  final soon = DateTime.now().toUtc().add(const Duration(hours: 3));

  group('what the sync notes', () {
    late FakeServer server;
    late AppDatabase db;
    late OutboxQueue queue;
    late SyncEngine engine;
    late TasksRepository tasks;
    late int bins;
    late int windows;

    setUp(() {
      server = FakeServer()
        ..reminderFlags = true
        ..dueClearRemovesReminders = true;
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
      bins = server.addTask('Müll rausbringen');
      windows = server.addTask('Fenster putzen');
      server.tasks[bins]!['due_date'] = '2027-01-10';
      server.tasks[windows]!['due_date'] = '2027-01-12';
    });

    tearDown(() => db.close());

    Future<TaskRow> local(int serverId) => (db.select(
      db.tasks,
    )..where((t) => t.serverId.equals(serverId))).getSingle();

    Future<List<String>> noted() async =>
        decodeTaskDueNotice(await db.readMeta(taskDueNoticeKey));

    /// Takes the due date away as the form does, with what it sends about
    /// the reminder.
    Future<void> clearDue(
      int serverId, {
      ReminderChange reminder = const ClearReminder(),
    }) async {
      final task = await local(serverId);
      await tasks.updateTask(
        task,
        TaskDraft(
          title: task.title,
          category: task.category,
          priority: task.priority,
        ),
        reminder: reminder,
      );
    }

    int remindersOf(int task) => server.reminders.values
        .where((r) => r['entity_type'] == 'task' && r['entity_id'] == task)
        .length;

    test("somebody else's reminder went with the due date: the task is "
        'noted by its title', () async {
      server
        ..addReminder('task', bins, soon)
        ..addReminder('task', bins, soon, {'created_by': 2});
      await engine.run();

      await clearDue(bins);
      expect(await noted(), isEmpty);
      await engine.run();

      expect(server.tasks[bins]!['due_date'], isNull);
      expect(remindersOf(bins), 0);
      expect(await noted(), ['Müll rausbringen']);
    });

    test('only my own went: nothing to tell', () async {
      server.addReminder('task', bins, soon);
      await engine.run();

      await clearDue(bins);
      await engine.run();

      expect(remindersOf(bins), 0);
      expect(await noted(), isEmpty);
    });

    test('two tasks in one run are both noted, oldest first, and a later '
        'run adds nothing', () async {
      server
        ..addReminder('task', bins, soon, {'created_by': 2})
        ..addReminder('task', windows, soon, {'created_by': 3});
      await engine.run();

      server.offline = true;
      await clearDue(bins);
      await clearDue(windows);
      server.offline = false;
      await engine.run();
      expect(await noted(), ['Müll rausbringen', 'Fenster putzen']);

      await engine.run();
      expect(await noted(), ['Müll rausbringen', 'Fenster putzen']);

      await clearTaskDueNotice(db);
      expect(await noted(), isEmpty);
    });

    test('another change of the task says nothing', () async {
      server.addReminder('task', bins, soon, {'created_by': 2});
      await engine.run();
      final task = await local(bins);

      await tasks.updateTask(
        task,
        TaskDraft(
          title: 'Müll und Papier',
          category: task.category,
          priority: task.priority,
          dueDate: task.dueDate,
        ),
      );
      await engine.run();

      expect(server.tasks[bins]!['title'], 'Müll und Papier');
      expect(remindersOf(bins), 1);
      expect(await noted(), isEmpty);
    });

    test('a server before that says nothing and keeps the reminders of '
        'the others', () async {
      server
        ..dueClearRemovesReminders = false
        ..addReminder('task', bins, soon)
        ..addReminder('task', bins, soon, {'created_by': 2});
      await engine.run();

      await clearDue(bins);
      await engine.run();

      expect(server.tasks[bins]!['due_date'], isNull);
      // Mine went with the app's own request, the other one stays.
      expect(remindersOf(bins), 1);
      expect(await noted(), isEmpty);
    });

    test('where the app sent nothing about my reminder and the server took '
        'it along, the device follows', () async {
      server.addReminder('task', bins, soon);
      await engine.run();
      final task = await local(bins);
      await TaskReminderNotes(db: db, queue: queue).note(task.id, soon);
      expect((await tasks.reminderOf(task.id)).remindAt, isNotNull);
      expect(await tasks.reminderMarks(), {task.id});

      // An account that may only read the calendar keeps its reminder as
      // far as the app is concerned.
      server.failures.add((method: 'GET', path: '/tasks', status: 500));
      await clearDue(bins, reminder: const KeepReminder());
      try {
        await engine.run();
      } on Object {
        // The change went out; the list did not come back.
      }

      expect(remindersOf(bins), 0);
      final after = await tasks.reminderOf(task.id);
      expect(after.known, isTrue);
      expect(after.remindAt, isNull);
      expect((await local(bins)).hasReminder, isFalse);
      expect(await tasks.reminderMarks(), isEmpty);
      expect(await noted(), isEmpty);
    });

    test('a reminder set elsewhere since the device noted none: the list '
        'says so, and the note is forgotten', () async {
      await engine.run();
      final task = await local(bins);
      final other = await local(windows);
      final notes = TaskReminderNotes(db: db, queue: queue);
      await notes.note(task.id, null);
      await notes.note(other.id, null);
      expect((await tasks.reminderOf(task.id)).known, isTrue);

      // In the web app, say.
      server.addReminder('task', bins, soon);
      await engine.run();

      expect((await local(bins)).hasReminder, isTrue);
      expect((await tasks.reminderOf(task.id)).known, isFalse);
      // Where the list agrees with the note, the note stays.
      expect((await tasks.reminderOf(other.id)).known, isTrue);
    });

    test('a reminder the device noted with its moment stays noted', () async {
      server.addReminder('task', bins, soon);
      await engine.run();
      final task = await local(bins);
      await TaskReminderNotes(db: db, queue: queue).note(task.id, soon);

      await engine.run();

      final state = await tasks.reminderOf(task.id);
      expect(state.known, isTrue);
      expect(state.remindAt, isNotNull);
    });

    test('a reminder I took away here and that still waits is not asked '
        'about again', () async {
      server.addReminder('task', bins, soon);
      await engine.run();
      final task = await local(bins);

      // The removal cannot go out; the list still says there is one.
      server.failures.add((method: 'DELETE', path: '/reminders', status: 500));
      await tasks.updateTask(
        task,
        TaskDraft.of(task),
        reminder: const ClearReminder(),
      );
      try {
        await engine.run();
      } on Object {
        // The run ends at the change that failed.
      }

      final state = await tasks.reminderOf(task.id);
      expect(state.known, isTrue);
      expect(state.remindAt, isNull);
      expect(state.waiting, isTrue);
    });

    test('a run that took my reminder along says that the plan of the '
        'device is out of date', () async {
      server.addReminder('task', bins, soon);
      await engine.run();

      await clearDue(bins, reminder: const KeepReminder());
      final report = await engine.run();

      expect(report.remindersChanged, isTrue);
    });
  });

  group('the answer of the server', () {
    test('counts only what it says', () {
      expect(othersRemindersRemoved({'reminders_removed_others': 2}), 2);
      expect(othersRemindersRemoved({'reminders_removed_others': 0}), 0);
      expect(othersRemindersRemoved({'reminders_removed_others': '2'}), 0);
      expect(othersRemindersRemoved({'id': 4}), 0);
      expect(othersRemindersRemoved(null), 0);

      expect(
        ownRemindersRemoved({
          'reminders_removed_own': [
            {'remind_at': '2026-12-28T16:00:00', 'sent': false},
          ],
        }),
        isTrue,
      );
      expect(ownRemindersRemoved({'reminders_removed_own': <Object>[]}), false);
      expect(ownRemindersRemoved({'id': 4}), isFalse);
      expect(ownRemindersRemoved(null), isFalse);
    });

    test('a notice nobody can read holds nothing', () {
      expect(decodeTaskDueNotice(null), isEmpty);
      expect(decodeTaskDueNotice(''), isEmpty);
      expect(decodeTaskDueNotice('{'), isEmpty);
      expect(decodeTaskDueNotice('{"a":1}'), isEmpty);
      expect(decodeTaskDueNotice('["Müll", 3, "Fenster"]'), [
        'Müll',
        'Fenster',
      ]);
    });

    test('keeps the newest fifty', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      for (var i = 1; i <= 52; i++) {
        await addTaskDueNotice(db, 'Aufgabe $i');
      }
      final kept = decodeTaskDueNotice(await db.readMeta(taskDueNoticeKey));
      expect(kept, hasLength(50));
      expect(kept.first, 'Aufgabe 3');
      expect(kept.last, 'Aufgabe 52');
    });
  });

  group('the message', () {
    late FakeServer server;
    late AppDatabase db;

    setUp(() {
      server = FakeServer();
      db = AppDatabase(NativeDatabase.memory());
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pump(const Duration(milliseconds: 800));
    }

    GoRoute route(String path) => GoRoute(
      path: path,
      builder: (context, state) =>
          Scaffold(appBar: AppBar(title: Text('Seite $path'))),
    );

    Future<void> show(WidgetTester tester) async {
      final router = GoRouter(
        initialLocation: '/today',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, shell) => HomeShell(shell: shell),
            branches: [
              for (final path in const [
                '/today',
                '/calendar',
                '/tasks',
                '/shopping',
                '/more',
              ])
                StatefulShellBranch(routes: [route(path)]),
            ],
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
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
                    modules: {'tasks': 'write', 'calendar': 'write'},
                  ),
                ),
              ),
            ),
            databaseProvider.overrideWithValue(db),
            httpClientFactoryProvider.overrideWithValue(() => server.client),
            reminderNotifierProvider.overrideWithValue(FakeNotifier()),
            backgroundJobsProvider.overrideWithValue(FakeJobs()),
          ],
          child: MaterialApp.router(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
        await db.close();
      });
      await settle(tester);
    }

    const one =
        '„Müll rausbringen“: Mit der Fälligkeit sind auch die Erinnerungen '
        'anderer Mitglieder entfernt.';
    const two =
        '2 Aufgaben: Mit der Fälligkeit sind auch die Erinnerungen anderer '
        'Mitglieder entfernt.';

    testWidgets('names the task and is then done with', (tester) async {
      await show(tester);
      expect(find.text(one), findsNothing);

      await tester.runAsync(() => addTaskDueNotice(db, 'Müll rausbringen'));
      await settle(tester);

      expect(find.text(one), findsOneWidget);
      expect(await tester.runAsync(() => db.readMeta(taskDueNoticeKey)), null);
    });

    testWidgets('says how many when there are several', (tester) async {
      await show(tester);

      await tester.runAsync(
        () => db.transaction(() async {
          await addTaskDueNotice(db, 'Müll rausbringen');
          await addTaskDueNotice(db, 'Fenster putzen');
        }),
      );
      await settle(tester);

      expect(find.text(two), findsOneWidget);
    });

    testWidgets('what a run in the background noted shows when the app '
        'opens', (tester) async {
      await tester.runAsync(() => addTaskDueNotice(db, 'Müll rausbringen'));

      await show(tester);

      expect(find.text(one), findsOneWidget);
      expect(await tester.runAsync(() => db.readMeta(taskDueNoticeKey)), null);
    });
  });

  group('the form', () {
    TaskRow row({String? dueDate, bool? hasReminder}) => TaskRow(
      id: 7,
      serverId: 70,
      title: 'Müll rausbringen',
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
      countdown: false,
      isRoutine: false,
      tags: '[]',
      externalSource: 'local',
      pendingDelete: false,
      hasReminder: hasReminder,
    );

    Future<_Tasks> open(
      WidgetTester tester, {
      required TaskRow task,
      TaskReminderState reminder = const TaskReminderState(known: true),
      String calendar = 'write',
    }) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final tasks = _Tasks(task, reminder);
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
      final session = Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: 'secret',
        account: Account(
          user: const SessionUser(
            id: 1,
            username: 'ada',
            displayName: 'Ada',
            avatarColor: '#FF2D55',
          ),
          modules: {'tasks': 'write', 'calendar': calendar},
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

    // The line carries it below its value, in one text.
    final said = find.textContaining(
      'Die Erinnerung wird beim Speichern mit entfernt.',
      findRichText: true,
    );
    final at = DateTime.utc(2027, 1, 9, 22, 59, 59);

    testWidgets('taking the due date away from a task with a reminder of '
        'mine says that the reminder goes too', (tester) async {
      final tasks = await open(
        tester,
        task: row(dueDate: '2027-01-10'),
        reminder: TaskReminderState(known: true, remindAt: at),
      );
      expect(said, findsNothing);
      expect(find.text('Erinnerung'), findsOneWidget);

      await tester.tap(find.byTooltip('Datum entfernen'));
      await tester.pumpAndSettle();

      expect(said, findsOneWidget);
      expect(find.text('Erinnerung'), findsNothing);

      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(tasks.saved.single.dueDate, isNull);
      expect(tasks.sent.single, isA<ClearReminder>());
    });

    testWidgets('"Fälligkeit entfernen" in the menu: one step, my reminder '
        'goes along, and "Rückgängig" sets both again', (tester) async {
      final tasks = await open(
        tester,
        task: row(dueDate: '2027-01-10'),
        reminder: TaskReminderState(known: true, remindAt: at),
      );
      await tester.tap(find.byTooltip('Mehr'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fälligkeit entfernen'));
      await tester.pumpAndSettle();

      expect(tasks.saved.single.dueDate, isNull);
      expect(tasks.sent.single, isA<ClearReminder>());
      expect(find.text('Liste'), findsOneWidget);
      expect(find.text('Fälligkeit und Erinnerung entfernt.'), findsOneWidget);

      await tester.tap(find.text('Rückgängig'));
      await tester.pumpAndSettle();
      expect(tasks.saved.last.dueDate, '2027-01-10');
      expect(tasks.sent.last, isA<SetReminder>());
    });

    testWidgets('"Fälligkeit entfernen" is not offered where my reminder '
        'could not go along, nor without a due date', (tester) async {
      await open(
        tester,
        task: row(dueDate: '2027-01-10'),
        reminder: TaskReminderState(known: true, remindAt: at),
        calendar: 'read',
      );
      await tester.tap(find.byTooltip('Mehr'));
      await tester.pumpAndSettle();
      expect(find.text('Fälligkeit entfernen'), findsNothing);
    });

    testWidgets('without a reminder of mine there is nothing to say', (
      tester,
    ) async {
      await open(tester, task: row(dueDate: '2027-01-10'));

      await tester.tap(find.byTooltip('Datum entfernen'));
      await tester.pumpAndSettle();

      expect(said, findsNothing);
    });

    testWidgets('before the server was asked, the bell of the list '
        'counts', (tester) async {
      await open(
        tester,
        task: row(dueDate: '2027-01-10', hasReminder: true),
        reminder: const TaskReminderState(),
      );

      await tester.tap(find.byTooltip('Datum entfernen'));
      await tester.pumpAndSettle();

      expect(said, findsOneWidget);
    });

    testWidgets('a task that never had a due date says nothing', (
      tester,
    ) async {
      await open(
        tester,
        task: row(),
        reminder: TaskReminderState(known: true, remindAt: at),
      );

      expect(said, findsNothing);
    });

    testWidgets('an account that may only read the calendar is not told '
        'what the app does not do', (tester) async {
      final tasks = await open(
        tester,
        task: row(dueDate: '2027-01-10'),
        reminder: TaskReminderState(known: true, remindAt: at),
        calendar: 'read',
      );

      await tester.tap(find.byTooltip('Datum entfernen'));
      await tester.pumpAndSettle();

      expect(said, findsNothing);
      // The reminder stays on show; the app sends nothing about it.
      expect(find.text('Erinnerung'), findsOneWidget);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(tasks.sent.single, isA<KeepReminder>());
    });
  });
}

/// The tasks of the device as far as the form asks for them.
class _Tasks implements TasksRepository {
  _Tasks(this.task, this.reminder);

  final TaskRow task;
  final TaskReminderState reminder;
  final saved = <TaskDraft>[];
  final sent = <ReminderChange>[];

  @override
  Stream<TaskRow?> watchTask(int id) => Stream.value(task);

  @override
  Stream<List<TaskRow>> watchSubtasks(int id) => Stream.value(const []);

  @override
  Stream<TaskReminderState> watchReminder(int id) => Stream.value(reminder);

  @override
  Stream<List<MemberRow>> watchMembers() => Stream.value(const []);

  @override
  Stream<List<TaskCategoryRow>> watchCategories() => Stream.value(const []);

  @override
  Future<void> updateTask(
    TaskRow before,
    TaskDraft draft, {
    ReminderChange reminder = const KeepReminder(),
  }) async {
    saved.add(draft);
    sent.add(reminder);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
