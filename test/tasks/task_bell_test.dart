import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/tasks/task_reminder.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pumpAndSettle();
}

/// The bell of the lists: a reminder of the signed-in person will go off
/// for the task (`has_reminder` of `GET /tasks`, since v2.99.0).
void main() {
  setUpAll(initializeDateFormatting);

  final soon = DateTime.now().toUtc().add(const Duration(hours: 3));

  late FakeServer server;
  late AppDatabase db;
  late OutboxQueue queue;
  late SyncEngine engine;
  late TasksRepository tasks;
  late int gift;
  late int windows;
  late int room;

  setUp(() {
    server = FakeServer()..reminderFlags = true;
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
    gift = server.addTask('Geschenk kaufen');
    windows = server.addTask('Fenster putzen');
    room = server.addTask('Zimmer aufräumen', status: 'done');
    server
      ..addReminder('task', gift, soon)
      // Somebody else's reminder is not mine.
      ..addReminder('task', windows, soon, {'created_by': 2})
      // A done task reminds nobody.
      ..addReminder('task', room, soon);
  });

  tearDown(() => db.close());

  Future<TaskRow> local(int serverId) => (db.select(
    db.tasks,
  )..where((t) => t.serverId.equals(serverId))).getSingle();

  Future<void> change(int serverId, ReminderChange reminder) async {
    final task = await local(serverId);
    await tasks.updateTask(task, TaskDraft.of(task), reminder: reminder);
  }

  group('what the device keeps', () {
    test('the sync reads the bell of the list: mine, not somebody '
        "else's, not at a done task", () async {
      await engine.run();

      expect((await local(gift)).hasReminder, isTrue);
      expect((await local(windows)).hasReminder, isFalse);
      expect((await local(room)).hasReminder, isFalse);
      expect(await tasks.reminderMarks(), {(await local(gift)).id});
    });

    test('a server before v2.99.0 says nothing, and nothing carries the '
        'bell, a reminder set here neither', () async {
      server.reminderFlags = false;
      await engine.run();

      expect((await local(gift)).hasReminder, isNull);
      expect(await tasks.reminderMarks(), isEmpty);

      await change(windows, SetReminder(soon));
      expect(await tasks.reminderMarks(), isEmpty);
      await engine.run();
      expect((await local(windows)).hasReminder, isNull);
      expect(await tasks.reminderMarks(), isEmpty);
    });

    test('a reminder set or taken away without a connection counts at '
        'once', () async {
      await engine.run();
      final giftId = (await local(gift)).id;
      final windowsId = (await local(windows)).id;

      await change(windows, SetReminder(soon));
      expect(await tasks.reminderMarks(), {giftId, windowsId});
      // The server has not heard of it yet.
      expect((await local(windows)).hasReminder, isFalse);

      await change(gift, const ClearReminder());
      expect(await tasks.reminderMarks(), {windowsId});

      await engine.run();
      expect((await local(windows)).hasReminder, isTrue);
      expect((await local(gift)).hasReminder, isFalse);
      expect(await tasks.reminderMarks(), {windowsId});
    });

    test('once sent, the bell stays until the list is read again', () async {
      await engine.run();
      final windowsId = (await local(windows)).id;
      await change(windows, SetReminder(soon));

      // The change goes out, the list does not come back.
      server.failures.add((method: 'GET', path: '/tasks', status: 500));
      try {
        await engine.run();
      } on Object {
        // The run ends where the list fails.
      }

      expect(await queue.dirtyIds(OutboxEntity.taskReminder), isEmpty);
      expect((await local(windows)).hasReminder, isTrue);
      expect(await tasks.reminderMarks(), contains(windowsId));
    });

    test('the marks are told anew when a reminder changes', () async {
      await engine.run();
      final giftId = (await local(gift)).id;
      final windowsId = (await local(windows)).id;
      final seen = <Set<int>>[];
      final listening = tasks.watchReminderMarks().listen(seen.add);
      addTearDown(listening.cancel);
      await pumpEventQueue();
      expect(seen.last, {giftId});

      await change(windows, SetReminder(soon));
      await pumpEventQueue();
      expect(seen.last, {giftId, windowsId});
    });
  });

  group('the lists', () {
    List<Override> overrides({bool calendar = true}) => [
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
              modules: {'tasks': 'write', if (calendar) 'calendar': 'read'},
            ),
          ),
        ),
      ),
      databaseProvider.overrideWithValue(db),
      httpClientFactoryProvider.overrideWithValue(() => server.client),
      reminderNotifierProvider.overrideWithValue(FakeNotifier()),
      backgroundJobsProvider.overrideWithValue(FakeJobs()),
    ];

    Future<void> open(WidgetTester tester, {bool calendar = true}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.runAsync(engine.run);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (context, state) => const TasksScreen()),
          GoRoute(
            path: '/tasks/:id',
            builder: (context, state) =>
                Text('Aufgabe ${state.pathParameters['id']}'),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(calendar: calendar),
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
      await _settle(tester);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
    }

    final bell = find.byIcon(Icons.notifications_outlined);

    Finder bellAt(String title, Type row) => find.descendant(
      of: find.ancestor(of: find.text(title), matching: find.byType(row)).first,
      matching: bell,
    );

    testWidgets('the list shows the bell at the task that will remind me, '
        'named "Erinnerung"', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);

      expect(bellAt('Geschenk kaufen', ListTile), findsOne);
      expect(bellAt('Fenster putzen', ListTile), findsNothing);
      expect(bell, findsOne);
      // The row reads as one: its title and what stands under it.
      expect(
        find.bySemanticsLabel(RegExp('Geschenk kaufen[^]*Erinnerung')),
        findsOne,
      );
      handle.dispose();
    });

    testWidgets('the board shows it on the card', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('Ansicht'));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('task view kanban')));
      await _settle(tester);

      expect(find.text('Geschenk kaufen'), findsOne);
      expect(bell, findsOne);
    });

    testWidgets('ticked off, the bell goes at once', (tester) async {
      await open(tester);
      expect(bell, findsOne);

      await tester.tap(
        find.descendant(
          of: find
              .ancestor(
                of: find.text('Geschenk kaufen'),
                matching: find.byType(ListTile),
              )
              .first,
          matching: find.byTooltip('Als erledigt markieren'),
        ),
      );
      await _settle(tester);

      expect(bell, findsNothing);
    });

    testWidgets('an account that may not read the calendar sees no bell: '
        'the reminders are filed there', (tester) async {
      await open(tester, calendar: false);

      expect(find.text('Geschenk kaufen'), findsOne);
      expect(bell, findsNothing);
    });

    testWidgets('a server that does not say it: no bell', (tester) async {
      server.reminderFlags = false;
      await open(tester);

      expect(find.text('Geschenk kaufen'), findsOne);
      expect(bell, findsNothing);
    });
  });
}
