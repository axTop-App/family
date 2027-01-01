import 'package:drift/drift.dart' show Value;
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
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/tasks/recent_filters.dart';
import 'package:yuvomi_mobile/core/tasks/task_filter.dart';
import 'package:yuvomi_mobile/features/tasks/task_screen.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// The reminder list a task is kept in: held on the device, named on the
/// task, and a filter of the list.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late SyncEngine engine;
  late int milk;

  setUpAll(initializeDateFormatting);

  setUp(() async {
    server = FakeServer()
      ..reminderLists.addAll([
        {'id': 4, 'name': 'Erledigen', 'account': 'Anna'},
        {'id': 5, 'name': 'Erledigen', 'account': 'Otto'},
        {'id': 6, 'name': 'Haus', 'account': 'Anna'},
      ]);
    db = AppDatabase(NativeDatabase.memory());
    engine = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
    )..readableModules = const {'tasks'};
    milk = server.addTask('Milch');
    server.tasks[milk]!['external_source'] = 'caldav';
    server.reminderListOf[milk] = 4;
    server.reminderListOf[server.addTask('Lampe')] = 6;
    server.addTask('Bad');
    await engine.run();
  });

  tearDown(() => db.close());

  Future<TaskRow> task(String title) =>
      (db.select(db.tasks)..where((t) => t.title.equals(title))).getSingle();

  Future<List<TaskReminderList>> lists() async =>
      taskReminderLists(await db.select(db.tasks).get());

  Future<void> show(WidgetTester tester, Widget page) async {
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
                  modules: {'tasks': 'write'},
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
          routerConfig: GoRouter(
            routes: [GoRoute(path: '/', builder: (_, _) => page)],
          ),
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
    await settle(tester);
  }

  test('the device holds the list, with the account only where two have '
      'the same name', () async {
    expect((await lists()).map((l) => l.label), ['Erledigen', 'Haus']);
    expect(TaskReminderList.of(await task('Bad')), isNull);

    server.reminderListOf[server.addTask('Brot')] = 5;
    await engine.run();

    expect((await lists()).map((l) => (l.id, l.label)), [
      (4, 'Erledigen · Anna'),
      (5, 'Erledigen · Otto'),
      (6, 'Haus'),
    ]);
  });

  test('a list that is removed leaves the task', () async {
    server.reminderListOf.remove(milk);
    await engine.run();

    expect((await task('Milch')).syncedListId, isNull);
    expect((await lists()).map((l) => l.label), ['Haus']);
  });

  test('an older server names none', () async {
    server.version = '2.95.0';
    await engine.run();

    expect(await lists(), isEmpty);
  });

  test('the filter used last keeps the lists', () {
    const filter = TaskFilter(lists: {4, 6});
    final kept = decodeRecentTaskFilters(encodeRecentTaskFilters([filter]));

    expect(kept.single.lists, {4, 6});
    expect(sameTaskGroups(kept.single, filter), isTrue);
    expect(sameTaskGroups(const TaskFilter(lists: {4}), filter), isFalse);
  });

  testWidgets('the filter narrows to a list and lets it go once no task is '
      'in it', (tester) async {
    await show(tester, const TasksScreen());
    await tester.tap(find.byKey(const ValueKey('task filter')));
    await tester.pumpAndSettle();
    expect(find.text('Erinnerungsliste'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('filter list 4')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('Milch'), findsOneWidget);
    expect(find.text('Lampe'), findsNothing);
    expect(find.text('Bad'), findsNothing);

    await (db.update(db.tasks)..where((t) => t.title.equals('Milch'))).write(
      const TasksCompanion(
        syncedListId: Value(null),
        syncedListName: Value(null),
      ),
    );
    await settle(tester);
    expect(find.text('Lampe'), findsOneWidget);
    expect(find.text('Bad'), findsOneWidget);
  });

  testWidgets('without a list the filter does not offer any', (tester) async {
    server.reminderListOf.clear();
    await tester.runAsync(engine.run);
    await show(tester, const TasksScreen());
    await tester.tap(find.byKey(const ValueKey('task filter')));
    await tester.pumpAndSettle();

    expect(find.text('Filter zurücksetzen'), findsOneWidget);
    expect(find.text('Erinnerungsliste'), findsNothing);
  });

  testWidgets('the task names its list', (tester) async {
    final id = (await tester.runAsync(() => task('Milch')))!.id;
    await show(tester, TaskScreen(taskId: id));

    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('task reminder list')))
          .data,
      'Erledigen',
    );
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pumpAndSettle();
}
