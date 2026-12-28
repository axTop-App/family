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
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/tasks/task_archive.dart';
import 'package:yuvomi_mobile/core/tasks/task_bulk.dart';
import 'package:yuvomi_mobile/core/tasks/task_tags.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// Several tasks at once, as the web app's multiple selection: done or open
/// and deleted through the outbox, archived and tagged through the server's
/// bulk routes, a locked task of somebody else passed over.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late OutboxQueue queue;
  late SyncEngine engine;
  late int windows;
  late int gift;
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
    gift = server.addTask('Geschenk kaufen');
    server.tasks[gift]!['tags'] = ['Weihnachten'];
    locked = server.addTask('Gesperrt von Ben', by: 2, locked: true);
    await engine.run();
  });

  tearDown(() => db.close());

  List<Override> overrides() => [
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
  ];

  Future<TaskRow?> local(int serverId) => (db.select(
    db.tasks,
  )..where((t) => t.serverId.equals(serverId))).getSingleOrNull();

  group('the bulk routes', () {
    Future<ProviderContainer> container() async {
      final c = ProviderContainer(overrides: overrides());
      addTearDown(c.dispose);
      await c.read(authProvider.future);
      return c;
    }

    test(
      'archive takes the archived off the device, the locked stay',
      () async {
        final c = await container();
        final result = await c.read(taskBulkProvider).archive([
          windows,
          locked,
        ], me: 1);

        expect(result.changed, 1);
        expect(result.skipped, 1);
        expect(server.bulkBodies['archive']!.single, {
          'ids': [windows, locked],
        });
        expect(server.tasks[windows]!['archived_at'], isNotNull);
        expect(server.tasks[locked]!['archived_at'], isNull);
        expect(await local(windows), isNull);
      },
    );

    test('a tag is added and taken away as the server keeps it', () async {
      final c = await container();
      final bulk = c.read(taskBulkProvider);
      final added = await bulk.applyTag(
        [windows, gift, locked],
        ' Garten ',
        add: true,
        me: 1,
      );
      expect(added.changed, 2);
      expect(added.skipped, 1);
      expect(server.bulkBodies['tags']!.single, {
        'ids': [windows, gift, locked],
        'add': ['Garten'],
      });
      expect(decodeTags((await local(gift))!.tags), ['Weihnachten', 'Garten']);
      expect(decodeTags((await local(locked))!.tags), isEmpty);

      final removed = await bulk.applyTag(
        [gift],
        'weihnachten',
        add: false,
        me: 1,
      );
      expect(removed.changed, 1);
      expect(server.tasks[gift]!['tags'], ['Garten']);
      expect(decodeTags((await local(gift))!.tags), ['Garten']);
    });

    test('without a connection nothing changes', () async {
      final c = await container();
      server.offline = true;
      await expectLater(
        c.read(taskBulkProvider).archive([windows], me: 1),
        throwsA(
          isA<TaskArchiveException>().having(
            (e) => e.failure,
            'failure',
            TaskArchiveFailure.offline,
          ),
        ),
      );
      expect(await local(windows), isNotNull);
    });
  });

  group('the list', () {
    setUpAll(initializeDateFormatting);

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (context, state) => const TasksScreen()),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(),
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
      await settle(tester);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
    }

    Future<void> select(WidgetTester tester, List<String> titles) async {
      await tester.tap(find.byTooltip('Mehr'));
      await settle(tester);
      await tester.tap(find.text('Mehrfachauswahl'));
      await settle(tester);
      for (final title in titles) {
        await tester.tap(find.text(title));
        await settle(tester);
      }
    }

    Future<void> menu(WidgetTester tester, String action) async {
      await tester.tap(find.byKey(const ValueKey('bulk menu')));
      await settle(tester);
      await tester.tap(find.text(action));
      await settle(tester);
    }

    testWidgets('chosen ones are ticked off without a connection', (
      tester,
    ) async {
      await open(tester);
      await select(tester, ['Fenster putzen', 'Geschenk kaufen']);
      expect(find.text('2 ausgewählt'), findsOneWidget);
      // No FAB while choosing.
      expect(find.text('Neue Aufgabe'), findsNothing);

      server.offline = true;
      await tester.tap(find.byKey(const ValueKey('bulk status')));
      await settle(tester);

      expect(find.text('Status geändert.'), findsOneWidget);
      expect(find.text('2 ausgewählt'), findsNothing);
      final rows = await tester.runAsync(
        () async => [
          (await local(windows))!.status,
          (await local(gift))!.status,
        ],
      );
      expect(rows, ['done', 'done']);
      final ops = await tester.runAsync(() => db.select(db.outbox).get());
      expect(ops!.map((o) => o.op), everyElement('status'));
    });

    testWidgets('all chosen done offers "Offen"', (tester) async {
      server.tasks[windows]!['status'] = 'done';
      await tester.runAsync(engine.run);
      await open(tester);
      await tester.tap(find.byTooltip('Erledigte zeigen'));
      await settle(tester);
      await select(tester, ['Fenster putzen']);

      expect(
        find.descendant(
          of: find.byKey(const ValueKey('bulk status')),
          matching: find.text('Offen'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('archiving passes over the locked one and says so', (
      tester,
    ) async {
      await open(tester);
      await select(tester, ['Fenster putzen', 'Gesperrt von Ben']);
      await menu(tester, 'Archivieren');

      expect(
        find.text('Aufgaben archiviert. 1 gesperrte Aufgabe übersprungen.'),
        findsOneWidget,
      );
      expect(server.tasks[windows]!['archived_at'], isNotNull);
      expect(find.text('Fenster putzen'), findsNothing);
      expect(find.text('Gesperrt von Ben'), findsOneWidget);
    });

    testWidgets('archiving without a connection keeps the choice', (
      tester,
    ) async {
      await open(tester);
      await select(tester, ['Fenster putzen']);
      server.offline = true;
      await menu(tester, 'Archivieren');

      expect(find.text('1 ausgewählt'), findsOneWidget);
      expect(find.text('Fenster putzen'), findsOneWidget);
      expect(server.tasks[windows]!['archived_at'], isNull);
    });

    testWidgets('a tag for the chosen ones', (tester) async {
      await open(tester);
      await select(tester, ['Fenster putzen', 'Geschenk kaufen']);
      await menu(tester, 'Tag hinzufügen');

      expect(
        find.text('Wird auf 2 ausgewählte Aufgaben angewendet.'),
        findsOneWidget,
      );
      await tester.enterText(find.byKey(const ValueKey('bulk tag')), 'Garten');
      await tester.tap(find.widgetWithText(FilledButton, 'Tag hinzufügen'));
      await settle(tester);

      expect(find.text('2 Aufgaben aktualisiert'), findsOneWidget);
      expect(server.tasks[windows]!['tags'], ['Garten']);
    });

    testWidgets('taking a tag offers those the chosen carry', (tester) async {
      await open(tester);
      await select(tester, ['Geschenk kaufen']);
      await menu(tester, 'Tag entfernen');

      await tester.tap(find.widgetWithText(ActionChip, 'Weihnachten'));
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Tag entfernen'));
      await settle(tester);

      expect(find.text('1 Aufgabe aktualisiert'), findsOneWidget);
      expect(server.tasks[gift]!['tags'], isEmpty);
    });

    testWidgets('deleting asks and leaves the locked one', (tester) async {
      await open(tester);
      await select(tester, ['Fenster putzen', 'Gesperrt von Ben']);
      await menu(tester, 'Löschen');

      expect(find.text('2 Aufgaben löschen?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Löschen'));
      await settle(tester);

      expect(
        find.text('Aufgaben gelöscht. 1 gesperrte Aufgabe übersprungen.'),
        findsOneWidget,
      );
      expect(find.text('Fenster putzen'), findsNothing);
      expect(find.text('Gesperrt von Ben'), findsOneWidget);
    });

    testWidgets('back ends the choice', (tester) async {
      await open(tester);
      await select(tester, ['Fenster putzen']);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('1 ausgewählt'), findsNothing);
      expect(find.text('Neue Aufgabe'), findsOneWidget);
    });
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pumpAndSettle();
}
