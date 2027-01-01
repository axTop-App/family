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
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/tasks/task_archive.dart';
import 'package:yuvomi_mobile/core/areas/day_keys.dart' show dayKey;
import 'package:yuvomi_mobile/core/tasks/task_filter.dart';
import 'package:yuvomi_mobile/core/tasks/task_history.dart';
import 'package:yuvomi_mobile/features/tasks/task_archive_screen.dart';
import 'package:yuvomi_mobile/features/tasks/task_history_screen.dart';
import 'package:yuvomi_mobile/features/tasks/task_stats_section.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/leave_page.dart';
import '../support/memory_session_store.dart';

/// Tasks into the archive and back, and who did which task when.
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

  Future<TaskRow?> local(int serverId) => (db.select(
    db.tasks,
  )..where((t) => t.serverId.equals(serverId))).getSingleOrNull();

  List<Override> overrides({String access = 'write', int me = 1}) => [
    sessionStoreProvider.overrideWithValue(
      MemorySessionStore(
        Session(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          account: Account(
            user: SessionUser(
              id: me,
              username: me == 1 ? 'ada' : 'ben',
              displayName: me == 1 ? 'Ada' : 'Ben',
              avatarColor: '#FF2D55',
            ),
            modules: {'tasks': access},
          ),
        ),
      ),
    ),
    databaseProvider.overrideWithValue(db),
    httpClientFactoryProvider.overrideWithValue(() => server.client),
    reminderNotifierProvider.overrideWithValue(FakeNotifier()),
    backgroundJobsProvider.overrideWithValue(FakeJobs()),
  ];

  Future<ProviderContainer> container({int me = 1}) async {
    final c = ProviderContainer(overrides: overrides(me: me));
    addTearDown(c.dispose);
    await c.read(authProvider.future);
    return c;
  }

  String ago(Duration d) =>
      DateTime.now().subtract(d).toUtc().toIso8601String();

  group('the archive', () {
    test('lists the archived top-level tasks, newest first', () {
      final archived = archivedTasksOf({
        'data': [
          {
            'id': 1,
            'title': 'Alt',
            'archived_at': '2026-12-01T10:00:00Z',
            'locked': 0,
            'created_by': 1,
          },
          {
            'id': 2,
            'title': 'Neu',
            'archived_at': '2026-12-12T10:00:00Z',
            'locked': 1,
            'created_by': 2,
            'is_recurring': 1,
          },
          {'id': 3, 'title': 'Teil', 'parent_task_id': 2},
        ],
      });

      expect(archived.map((t) => t.title), ['Neu', 'Alt']);
      expect(archived.first.recurring, isTrue);
      expect(archived.first.mayRestore(1), isFalse);
      expect(archived.first.mayRestore(2), isTrue);
      expect(archived.last.mayRestore(1), isTrue);
    });

    test('archiving takes the task and its subtasks off the device', () async {
      final id = server.addTask('Fenster');
      server.addTask('Rahmen', parent: id);
      await engine.run();
      final c = await container();

      await c.read(taskArchiveProvider).archive(id);

      expect(server.tasks[id]!['archived_at'], isNotNull);
      expect(await db.select(db.tasks).get(), isEmpty);
      await engine.run();
      expect(await db.select(db.tasks).get(), isEmpty);
      expect(
        (await c.read(taskArchiveProvider).archived()).single.serverId,
        id,
      );
    });

    test('a waiting change keeps the task until it is through', () async {
      final id = server.addTask('Fenster');
      await engine.run();
      final c = await container();
      final task = (await local(id))!;
      await tasks.updateTask(task, const TaskDraft(title: 'Fenster putzen'));

      await c.read(taskArchiveProvider).archive(id);
      expect(await local(id), isNotNull);

      await engine.run();
      expect(server.tasks[id]!['title'], 'Fenster putzen');
      expect(await local(id), isNull);
    });

    test('restoring brings the task back with the next sync', () async {
      final id = server.addTask('Fenster');
      server.tasks[id]!['archived_at'] = '2026-12-12T10:00:00Z';
      await engine.run();
      expect(await local(id), isNull);
      final c = await container();

      await c.read(taskArchiveProvider).restore(id);
      expect(server.bodies['PATCH /tasks/$id/archive'], {'archived': false});
      await engine.run();

      expect((await local(id))!.title, 'Fenster');
    });

    test('a locked task of somebody else stays where it is', () async {
      final id = server.addTask('Steuer', by: 2, locked: true);
      await engine.run();
      final c = await container();

      await expectLater(
        c.read(taskArchiveProvider).archive(id),
        throwsA(
          isA<TaskArchiveException>().having(
            (e) => e.failure,
            'failure',
            TaskArchiveFailure.notAllowed,
          ),
        ),
      );
      expect(server.tasks[id]!['archived_at'], isNull);
      expect(await local(id), isNotNull);
    });

    test('without a connection nothing changes', () async {
      final id = server.addTask('Fenster');
      await engine.run();
      final c = await container();
      server.offline = true;

      await expectLater(
        c.read(taskArchiveProvider).archive(id),
        throwsA(
          isA<TaskArchiveException>().having(
            (e) => e.failure,
            'failure',
            TaskArchiveFailure.offline,
          ),
        ),
      );
      expect(await local(id), isNotNull);
    });
  });

  group('the history', () {
    test('reads who did it, ticked off by somebody else or a reminder app', () {
      final page = taskHistoryPageOf({
        'data': [
          {
            'id': 4,
            'task_id': 7,
            'completed_at': '2026-12-12T17:28:45Z',
            'user_id': 1,
            'user_name': 'Ada',
            'done_by_user_id': 2,
            'person_user_id': 2,
            'person_name': 'Ben',
            'title': 'Fenster putzen',
            'is_recurring': 0,
          },
          {
            'id': 3,
            'task_id': 9,
            'completed_at': '2026-12-12T17:00:00Z',
            'user_id': null,
            'source': 'caldav',
            'person_name': null,
            'title': 'Müll',
            'is_recurring': 1,
          },
        ],
        'has_more': true,
        'next_cursor': {'before_at': '2026-12-12T17:00:00Z', 'before_id': 3},
      });

      final [ben, sync] = page.entries;
      expect(ben.personName, 'Ben');
      expect(ben.tickedForSomebody, isTrue);
      expect(ben.userName, 'Ada');
      expect(ben.completedAt, DateTime.utc(2026, 12, 12, 17, 28, 45).toLocal());
      expect(sync.viaSync, isTrue);
      expect(sync.recurring, isTrue);
      expect(page.hasMore, isTrue);
      expect(page.cursor, (beforeAt: '2026-12-12T17:00:00Z', beforeId: 3));
    });

    test('pages of 50, by person, older ones after the cursor', () async {
      final id = server.addTask('Bad');
      for (var i = 0; i < 53; i++) {
        server.addCompletion(
          id,
          person: i.isEven ? 1 : 2,
          at: '2026-12-${(i % 9 + 1).toString().padLeft(2, '0')}T10:00:00Z',
        );
      }
      final c = await container();
      final history = c.read(taskHistoryProvider);

      final first = await history.page();
      expect(first.entries, hasLength(50));
      expect(first.hasMore, isTrue);
      final second = await history.page(after: first.cursor);
      expect(second.entries, hasLength(3));
      expect(second.hasMore, isFalse);
      expect({
        ...first.entries.map((e) => e.id),
        ...second.entries.map((e) => e.id),
      }, hasLength(53));

      final ben = await history.page(person: 2);
      expect(ben.entries.every((e) => e.personId == 2), isTrue);
      expect(ben.entries, hasLength(26));
    });

    test('ticking a task off adds it, for whom it was done', () async {
      final id = server.addTask('Fenster');
      await engine.run();
      final c = await container();
      final task = (await local(id))!;
      await tasks.setStatus(task.id, 'done');
      await engine.run();

      final entry = (await c.read(taskHistoryProvider).page()).entries.single;
      expect(entry.title, 'Fenster');
      expect(entry.personName, 'Ada');
      expect(entry.tickedForSomebody, isFalse);
    });

    test('the series of a recurring task, whole', () async {
      final first = server.addTask('Müll', rule: 'FREQ=DAILY');
      final second = server.addTask('Müll', rule: 'FREQ=DAILY');
      server.tasks[second]!['recurrence_series_id'] = first;
      server.addCompletion(first, at: ago(const Duration(days: 1)));
      server.addCompletion(second, person: 2, at: ago(Duration.zero));
      final other = server.addTask('Bad');
      server.addCompletion(other);
      final c = await container();

      final series = await c.read(taskHistoryProvider).series(second);

      expect(series.map((e) => e.personName), ['Ben', 'Ada']);
      expect(server.queries['GET /tasks/$second/completions']?['limit'], '10');
    });

    test('a private task of somebody else is left out, as measured', () async {
      final id = server.addTask('Geheim', by: 2, visibility: 'private');
      server.addCompletion(id, person: 2);
      server.addCompletion(server.addTask('Bad'));
      final c = await container();

      final page = await c.read(taskHistoryProvider).page();
      expect(page.entries.map((e) => e.title), ['Bad']);
    });

    test('without a connection it says so', () async {
      final c = await container();
      server.offline = true;

      await expectLater(
        c.read(taskHistoryProvider).page(),
        throwsA(
          isA<TaskHistoryException>().having(
            (e) => e.failure,
            'failure',
            TaskHistoryFailure.offline,
          ),
        ),
      );
    });
  });

  group('the pages', () {
    setUpAll(initializeDateFormatting);

    Future<void> show(
      WidgetTester tester,
      Widget page, {
      String access = 'write',
      int me = 1,
    }) async {
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await db.batch((b) {
        b.insertAllOnConflictUpdate(db.members, [
          MembersCompanion.insert(
            id: const Value(1),
            displayName: 'Ada',
            avatarColor: '#FF2D55',
          ),
          MembersCompanion.insert(
            id: const Value(2),
            displayName: 'Ben',
            avatarColor: '#0A84FF',
          ),
        ]);
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(access: access, me: me),
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: page,
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      await settle(tester);
    }

    testWidgets('the archive restores a task', (tester) async {
      final id = server.addTask('Fenster');
      server.tasks[id]!['archived_at'] = '2026-12-12T10:00:00Z';
      final locked = server.addTask('Steuer', by: 2, locked: true);
      server.tasks[locked]!['archived_at'] = '2026-12-11T10:00:00Z';
      await show(tester, const TaskArchiveScreen());

      expect(find.text('Archiviert'), findsOneWidget);
      expect(find.text('Fenster'), findsOneWidget);
      expect(find.textContaining('Archiviert am'), findsNWidgets(2));
      // Locked by Ben: only Ben restores it.
      expect(find.byTooltip('Aufgabe wiederherstellen'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);

      await tester.tap(find.byTooltip('Aufgabe wiederherstellen'));
      await settle(tester);

      expect(server.tasks[id]!['archived_at'], isNull);
      expect(find.text('Aufgabe wiederhergestellt.'), findsOneWidget);
      expect(find.text('Fenster'), findsNothing);
      expect(find.text('Steuer'), findsOneWidget);
    });

    testWidgets('a task restored while the page is left comes back to the '
        'list', (tester) async {
      final id = server.addTask('Fenster');
      server.tasks[id]!['archived_at'] = '2026-12-12T10:00:00Z';
      await show(tester, const TaskArchiveScreen());
      server.requests.clear();

      await leaveDuring(
        tester,
        server,
        'PATCH /tasks',
        () => tester.tap(find.byTooltip('Aufgabe wiederherstellen')),
      );

      expect(server.tasks[id]!['archived_at'], isNull);
      // The sync that brings it.
      expect(server.requests, contains('GET /tasks'));
    });

    testWidgets('who may only read restores nothing', (tester) async {
      final id = server.addTask('Fenster');
      server.tasks[id]!['archived_at'] = '2026-12-12T10:00:00Z';
      await show(tester, const TaskArchiveScreen(), access: 'read');

      expect(find.text('Fenster'), findsOneWidget);
      expect(find.byTooltip('Aufgabe wiederherstellen'), findsNothing);
    });

    testWidgets('an empty archive says what it is for', (tester) async {
      await show(tester, const TaskArchiveScreen());

      expect(find.text('Im Archiv liegt nichts.'), findsOneWidget);
    });

    testWidgets('the archive without a connection', (tester) async {
      server.offline = true;
      await show(tester, const TaskArchiveScreen());

      expect(
        find.text('Aufgaben konnten nicht geladen werden.'),
        findsOneWidget,
      );
      expect(
        find.text('Das geht nur mit Verbindung zum Server.'),
        findsOneWidget,
      );
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await settle(tester);
      expect(find.text('Im Archiv liegt nichts.'), findsOneWidget);
    });

    testWidgets('the history by day and by person', (tester) async {
      final bad = server.addTask('Bad');
      final fenster = server.addTask('Fenster');
      server.addCompletion(bad, at: ago(const Duration(days: 1)));
      server.addCompletion(fenster, person: 2, by: 1, at: ago(Duration.zero));
      await show(tester, const TaskHistoryScreen());

      expect(find.text('Verlauf'), findsOneWidget);
      expect(find.text('Heute'), findsOneWidget);
      expect(find.text('Gestern'), findsOneWidget);
      expect(find.textContaining('Ben · abgehakt von Ada'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Ada'));
      await settle(tester);
      expect(server.queries['GET /tasks/completions']?['user_id'], '1');
      expect(find.text('Bad'), findsOneWidget);
      expect(find.text('Fenster'), findsNothing);
    });

    testWidgets('more of the history on asking', (tester) async {
      final id = server.addTask('Bad');
      for (var i = 0; i < 52; i++) {
        server.addCompletion(id, at: ago(Duration(minutes: i)));
      }
      await show(tester, const TaskHistoryScreen());

      await tester.scrollUntilVisible(
        find.text('Mehr anzeigen'),
        400,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Mehr anzeigen'));
      await settle(tester);

      expect(server.queries['GET /tasks/completions']?['before_id'], isNotNull);
      expect(find.text('Mehr anzeigen'), findsNothing);
    });

    testWidgets('an empty history, for all and for one', (tester) async {
      await show(tester, const TaskHistoryScreen());

      expect(find.text('Noch nichts aufgezeichnet'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Ben'));
      await settle(tester);
      expect(
        find.text('Von dieser Person nichts aufgezeichnet'),
        findsOneWidget,
      );
    });

    testWidgets('the days counted: a chart of the range, a touch names the '
        'day, another range is asked for', (tester) async {
      final bad = server.addTask('Bad');
      for (final days in [0, 0, 2, 9]) {
        server.addCompletion(bad, at: ago(Duration(days: days)));
      }
      await show(tester, const TaskHistoryScreen());
      expect(server.queries['GET /tasks/stats']?['days'], '30');
      expect(find.text('Erledigt pro Tag'), findsOneWidget);
      expect(find.text('Höchstwert: 2'), findsOneWidget);
      double bar(int index) =>
          tester.getSize(find.byKey(ValueKey('task day $index'))).height;
      expect(bar(29), TaskDayChart.height - 1);
      expect(bar(27), bar(29) / 2);
      expect(bar(28), 0);

      await tester.tapAt(
        tester.getBottomRight(find.byKey(const ValueKey('task day 27'))) -
            const Offset(4, 4),
      );
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('task chart said'))).data,
        endsWith(': 1'),
      );

      await tester.tap(find.byKey(const ValueKey('task stats 7')));
      await settle(tester);
      expect(server.queries['GET /tasks/stats']?['days'], '7');
      expect(find.byKey(const ValueKey('task day 6')), findsOneWidget);
      expect(find.byKey(const ValueKey('task day 7')), findsNothing);
      expect(find.text('Höchstwert: 2'), findsOneWidget);
    });

    testWidgets('the three numbers follow the list, not its status', (
      tester,
    ) async {
      server.addTask('Bad', assignee: 1);
      server.addTask('Fenster', assignee: 2);
      server.addTask('Flur', assignee: 1, status: 'in_progress');
      final done = server.addTask('Keller', assignee: 1, status: 'done');
      server.addTask('Fach', parent: done);
      // Each turn done would count, so routines stay out.
      server.addTask('Lüften', rule: 'FREQ=DAILY', routine: true);
      await tester.runAsync(engine.run);

      int count(String key) => int.parse(
        tester.widget<Text>(find.byKey(ValueKey('task count $key'))).data!,
      );
      const note =
          'Die drei Zahlen folgen den Filtern deiner Aufgabenliste, das '
          'Diagramm nicht.';
      await show(tester, const TaskHistoryScreen());
      expect((count('open'), count('in_progress'), count('done')), (2, 1, 1));
      expect(find.text(note), findsNothing);
      expect(
        find.text('In diesen Tagen wurde nichts erledigt.'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
      await show(
        tester,
        const TaskHistoryScreen(
          selection: TaskSelection(
            onlyMine: true,
            filter: TaskFilter(statuses: {'done'}),
          ),
        ),
      );
      expect((count('open'), count('in_progress'), count('done')), (1, 1, 1));
      expect(find.text(note), findsOneWidget);
    });

    testWidgets('what is due by today lists routines too, the numbers do '
        'not', (tester) async {
      final today = dayKey(DateTime.now());
      server
        ..addTask('Müll', due: today)
        ..addTask('Blumen', rule: 'FREQ=DAILY', routine: true, due: today);
      await tester.runAsync(engine.run);
      await show(
        tester,
        const TaskHistoryScreen(
          selection: TaskSelection(filter: TaskFilter(dueToday: true)),
        ),
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('task count open'))).data,
        '1',
      );
    });

    testWidgets('numbers that cannot be read leave the history and a way '
        'back', (tester) async {
      server.addCompletion(server.addTask('Bad'), at: ago(Duration.zero));
      server.statsBroken = true;
      await show(tester, const TaskHistoryScreen());
      expect(
        find.text('Statistik konnte nicht geladen werden'),
        findsOneWidget,
      );
      expect(find.text('Bad'), findsOneWidget);

      server.statsBroken = false;
      await tester.tap(find.byKey(const ValueKey('task stats retry')));
      await settle(tester);
      expect(find.text('Höchstwert: 1'), findsOneWidget);
    });

    testWidgets('an older server does not count: the history alone', (
      tester,
    ) async {
      server.version = '2.95.0';
      server.addCompletion(server.addTask('Bad'), at: ago(Duration.zero));
      await show(tester, const TaskHistoryScreen());

      expect(find.text('Bad'), findsOneWidget);
      expect(find.text('Erledigt pro Tag'), findsNothing);
      expect(server.requests, isNot(contains('GET /tasks/stats')));
    });

    testWidgets('the history without a connection', (tester) async {
      server.offline = true;
      await show(tester, const TaskHistoryScreen());

      expect(find.text('Verlauf konnte nicht geladen werden'), findsOneWidget);
      expect(find.text('Erneut versuchen'), findsOneWidget);
    });
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pumpAndSettle();
}
