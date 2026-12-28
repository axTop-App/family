import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/displays/display_people.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/tasks/task_bulk.dart';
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

/// The tasks as a board: Offen, In Bearbeitung, Erledigt, one step on with
/// the card's button, and the done ones archived together.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;
  late OutboxQueue queue;
  late SyncEngine engine;
  late int windows;
  late int room;
  late int locked;

  setUp(() async {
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
    windows = server.addTask('Fenster putzen');
    server.addTask('Geschenk kaufen');
    server.addTask('Rechnung prüfen', status: 'in_progress');
    room = server.addTask('Zimmer aufräumen', status: 'done');
    locked = server.addTask(
      'Gesperrt von Ben',
      by: 2,
      locked: true,
      status: 'done',
    );
    await engine.run();
  });

  tearDown(() => db.close());

  List<Override> overrides({String access = 'write', bool display = false}) => [
    sessionStoreProvider.overrideWithValue(
      MemorySessionStore(
        Session(
          server: Uri.parse('https://yuvomi.test'),
          credential: display ? server.displayCredential! : server.credential,
          display: display,
          account: Account(
            user: const SessionUser(
              id: 1,
              username: 'ada',
              displayName: 'Ada',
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
    if (display)
      displayPeopleProvider.overrideWithValue(
        const DisplayPeople(tickOff: {1, 2}),
      ),
  ];

  Future<TaskRow?> local(int serverId) => (db.select(
    db.tasks,
  )..where((t) => t.serverId.equals(serverId))).getSingleOrNull();

  test('archiving goes to the server 500 at a time', () async {
    final c = ProviderContainer(overrides: overrides());
    addTearDown(c.dispose);
    await c.read(authProvider.future);
    final ids = [windows, for (var i = 0; i < 500; i++) 900000 + i];
    final result = await c.read(taskBulkProvider).archive(ids, me: 1);

    final bodies = server.bulkBodies['archive']!;
    expect([for (final b in bodies) (b['ids'] as List).length], [500, 1]);
    expect(result.changed, 1);
    expect(await local(windows), isNull);
  });

  Future<void> open(
    WidgetTester tester, {
    String access = 'write',
    bool display = false,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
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
        overrides: overrides(access: access, display: display),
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

  Future<void> chooseBoard(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Ansicht'));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('task view kanban')));
    await _settle(tester);
  }

  Finder tab(String text) =>
      find.descendant(of: find.byType(TabBar), matching: find.text(text));

  Future<void> page(WidgetTester tester, String name) async {
    await tester.tap(
      find.descendant(
        of: find.byType(TabBar),
        matching: find.textContaining(name),
      ),
    );
    await _settle(tester);
  }

  testWidgets('the board counts its columns and the device keeps it', (
    tester,
  ) async {
    await open(tester);
    await chooseBoard(tester);

    expect(tab('Offen 2'), findsOne);
    expect(tab('In Bearbeitung 1'), findsOne);
    expect(tab('Erledigt 2'), findsOne);
    expect(find.text('Fenster putzen'), findsOne);
    expect(find.text('Geschenk kaufen'), findsOne);
    expect(find.text('Rechnung prüfen'), findsNothing);
    expect(await db.readMeta('tasks_group_mode'), 'kanban');

    await tester.tap(find.text('Fenster putzen'));
    await _settle(tester);
    expect(find.textContaining('Aufgabe '), findsOne);
  });

  testWidgets('Starten, Erledigen, Wieder öffnen go on through the outbox', (
    tester,
  ) async {
    await tester.runAsync(() => db.writeMeta('tasks_group_mode', 'kanban'));
    await open(tester);
    final id = (await tester.runAsync(() => local(windows)))!.id;

    // The step is a node of its own, named with the task.
    final semantics = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.byKey(ValueKey('task card next $id'))),
      isSemantics(
        label: 'Fenster putzen in Bearbeitung setzen',
        isButton: true,
      ),
    );
    semantics.dispose();

    await tester.tap(find.byKey(ValueKey('task card next $id')));
    await _settle(tester);
    expect(tab('Offen 1'), findsOne);
    expect(tab('In Bearbeitung 2'), findsOne);

    await page(tester, 'In Bearbeitung');
    expect(find.text('Erledigen'), findsNWidgets(2));
    await tester.tap(find.byKey(ValueKey('task card next $id')));
    await _settle(tester);
    expect(tab('Erledigt 3'), findsOne);

    await page(tester, 'Erledigt');
    await tester.tap(find.byKey(ValueKey('task card next $id')));
    await _settle(tester);
    expect(tab('Offen 2'), findsOne);
    expect((await tester.runAsync(() => local(windows)))!.status, 'open');
    expect(await tester.runAsync(queue.next), isNotNull);
  });

  testWidgets('everything done is archived after asking; the locked one '
      'of somebody else stays', (tester) async {
    await tester.runAsync(() => db.writeMeta('tasks_group_mode', 'kanban'));
    await open(tester);
    await page(tester, 'Erledigt');

    await tester.tap(find.byKey(const ValueKey('task board archive done')));
    await _settle(tester);
    expect(
      find.text('Alle erledigten Aufgaben in dieser Spalte archivieren?'),
      findsOne,
    );
    await tester.tap(find.text('Archivieren'));
    await _settle(tester);

    expect(
      server.bulkBodies['archive']!.single['ids'],
      unorderedEquals([room, locked]),
    );
    expect(server.tasks[room]!['archived_at'], isNotNull);
    expect(find.textContaining('übersprungen'), findsOne);
    expect(find.text('Zimmer aufräumen'), findsNothing);
    expect(find.text('Gesperrt von Ben'), findsOne);
  });

  testWidgets('without a connection it says so and nothing goes', (
    tester,
  ) async {
    await tester.runAsync(() => db.writeMeta('tasks_group_mode', 'kanban'));
    await open(tester);
    await page(tester, 'Erledigt');
    server.offline = true;
    await tester.tap(find.byKey(const ValueKey('task board archive done')));
    await _settle(tester);
    await tester.tap(find.text('Archivieren'));
    await _settle(tester);

    expect(server.tasks[room]!['archived_at'], isNull);
    expect(find.text('Zimmer aufräumen'), findsOne);
    expect(find.byType(SnackBar), findsOne);
  });

  testWidgets('read only: no step on and no archiving', (tester) async {
    await tester.runAsync(() => db.writeMeta('tasks_group_mode', 'kanban'));
    await open(tester, access: 'read');
    expect(find.text('Starten'), findsNothing);
    await page(tester, 'Erledigt');
    expect(find.text('Zimmer aufräumen'), findsOne);
    expect(find.text('Wieder öffnen'), findsNothing);
    expect(find.byKey(const ValueKey('task board archive done')), findsNothing);
  });

  testWidgets('a wall display ticks a card off for the person chosen, '
      'and has no step on', (tester) async {
    server.displayCredential = 'yuvomi_display_1';
    await tester.runAsync(() => db.writeMeta('tasks_group_mode', 'kanban'));
    await open(tester, access: 'read', display: true);
    expect(find.text('Starten'), findsNothing);
    final row = await tester.runAsync(() => local(windows));
    await tester.tap(find.byKey(ValueKey('task card display done ${row!.id}')));
    await _settle(tester);
    await tester.tap(
      find.descendant(of: find.byType(BottomSheet), matching: find.text('Ben')),
    );
    await _settle(tester);
    expect((await tester.runAsync(() => local(windows)))!.status, 'done');
    final waiting = await tester.runAsync(() => db.select(db.outbox).get());
    expect(OutboxQueue.decodePayload(waiting!.single), {
      'status': 'done',
      'done_by_user_id': 2,
    });
  });

  testWidgets('the search counts on the board, the status is no filter '
      'there', (tester) async {
    await tester.runAsync(() => db.writeMeta('tasks_group_mode', 'kanban'));
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('task search open')));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const ValueKey('task search')),
      'fenster',
    );
    await _settle(tester);
    expect(tab('Offen 1'), findsOne);
    expect(tab('Erledigt 0'), findsOne);

    await tester.tap(find.byKey(const ValueKey('task filter')));
    await _settle(tester);
    expect(find.text('Status'), findsNothing);
  });
}
