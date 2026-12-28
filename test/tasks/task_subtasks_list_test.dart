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

/// The subtasks in the list: open or closed as the household chose
/// (`tasks_subtasks_expanded`), and at each task as the person does.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;
  late SyncEngine engine;
  late int gift;

  setUp(() {
    server = FakeServer();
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
    gift = server.addTask('Geschenk kaufen');
    server
      ..addTask('Papier holen', parent: gift)
      ..addTask('Fenster putzen');
  });

  tearDown(() => db.close());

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

  testWidgets('closed where the household did not choose it; opened at the '
      'task, and ticked off there', (tester) async {
    await open(tester);
    expect(find.text('0/1'), findsOne);
    expect(find.text('Papier holen'), findsNothing);

    // One button: the other task has no subtasks.
    await tester.tap(find.byTooltip('Unteraufgaben zeigen'));
    await _settle(tester);
    expect(find.text('Papier holen'), findsOne);

    await tester.tap(find.text('Papier holen'));
    await _settle(tester);
    expect(find.text('1/1'), findsOne);

    await tester.tap(find.byTooltip('Unteraufgaben ausblenden'));
    await _settle(tester);
    expect(find.text('Papier holen'), findsNothing);
  });

  testWidgets('open where the household chose it', (tester) async {
    server.subtasksExpanded = true;
    await open(tester);
    expect(find.text('Papier holen'), findsOne);
  });
}
