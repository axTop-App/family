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
import 'package:yuvomi_mobile/core/tasks/task_tag_admin.dart';
import 'package:yuvomi_mobile/features/tasks/task_tags_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// The household's tags: listed, renamed, merged and removed everywhere.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late OutboxQueue queue;
  late SyncEngine engine;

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
  });

  tearDown(() => db.close());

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

  int tagged(
    String title,
    List<String> tags, {
    int by = 1,
    bool locked = false,
    String visibility = 'all',
  }) {
    final id = server.addTask(
      title,
      by: by,
      locked: locked,
      visibility: visibility,
    );
    server.tasks[id]!['tags'] = tags;
    return id;
  }

  TaskTagException failing(TaskTagFailure failure) => TaskTagException(failure);
  Matcher fails(TaskTagFailure failure) => throwsA(
    isA<TaskTagException>().having((e) => e.failure, 'failure', failure),
  );

  test('the tags of an answer, as the server orders them', () {
    expect(
      taskTagCountsOf([
        {'tag': 'Haus', 'count': 3},
        {'tag': '', 'count': 1},
        {'tag': 'Amt', 'count': 1},
      ]),
      [(tag: 'Haus', count: 3), (tag: 'Amt', count: 1)],
    );
    expect(taskTagCountsOf(null), isEmpty);
    expect(failing(TaskTagFailure.gone).failure, TaskTagFailure.gone);
  });

  group('the tags', () {
    test(
      'listed with their count, without what is private to others',
      () async {
        tagged('Fenster', ['Haus', 'Garten']);
        tagged('Bad', ['haus']);
        tagged('Geheim', ['Haus', 'Geheim'], by: 2, visibility: 'private');
        final c = await container();

        expect(await c.read(taskTagAdminProvider).list(), [
          (tag: 'Haus', count: 2),
          (tag: 'Garten', count: 1),
        ]);
      },
    );

    test('renamed with the path encoded, and the tasks follow', () async {
      final id = tagged('Bad', ['Bad/Küche']);
      await engine.run();
      final c = await container();

      final change = await c
          .read(taskTagAdminProvider)
          .rename('Bad/Küche', 'Bad');

      expect(server.requests.last, contains('/tasks/tags/Bad%2FK%C3%BCche'));
      expect(server.bodies['PUT /tasks/tags/Bad%2FK%C3%BCche'], {
        'name': 'Bad',
      });
      expect(change.updated, 1);
      expect(change.tags, [(tag: 'Bad', count: 1)]);
      await engine.run();
      final task = await (db.select(
        db.tasks,
      )..where((t) => t.serverId.equals(id))).getSingle();
      expect(task.tags, '["Bad"]');
    });

    test('a name in use merges both, the new spelling wins', () async {
      final both = tagged('Fenster', ['Haus', 'Garten']);
      tagged('Bad', ['Haus']);
      final c = await container();

      final change = await c
          .read(taskTagAdminProvider)
          .rename('Haus', 'garten');

      expect(server.tasks[both]!['tags'], ['garten']);
      expect(change.updated, 2);
      expect(change.tags, [(tag: 'garten', count: 2)]);
    });

    test(
      'a locked task of somebody else keeps its tag and is counted',
      () async {
        tagged('Fenster', ['Haus']);
        final locked = tagged('Vertrag', ['Haus', 'Amt'], by: 2, locked: true);
        final c = await container();

        final renamed = await c
            .read(taskTagAdminProvider)
            .rename('Haus', 'Heim');
        expect((renamed.updated, renamed.skipped), (1, 1));
        expect(server.tasks[locked]!['tags'], ['Haus', 'Amt']);

        final removed = await c.read(taskTagAdminProvider).remove('Amt');
        expect((removed.updated, removed.skipped), (0, 1));
      },
    );

    test('removed everywhere', () async {
      final a = tagged('Fenster', ['Haus', 'Garten']);
      final b = tagged('Bad', ['Haus']);
      final c = await container();

      final change = await c.read(taskTagAdminProvider).remove('haus');

      expect(change.updated, 2);
      expect(server.tasks[a]!['tags'], ['Garten']);
      expect(server.tasks[b]!['tags'], isEmpty);
      expect(change.tags, [(tag: 'Garten', count: 1)]);
    });

    test('a tag nobody carries, an empty name, no connection', () async {
      tagged('Fenster', ['Haus']);
      final c = await container();
      final admin = c.read(taskTagAdminProvider);

      await expectLater(admin.remove('Nix'), fails(TaskTagFailure.gone));
      await expectLater(admin.rename('Nix', 'X'), fails(TaskTagFailure.gone));
      await expectLater(
        admin.rename('Haus', '  '),
        throwsA(
          isA<TaskTagException>().having(
            (e) => e.detail,
            'detail',
            'name must be a non-empty tag.',
          ),
        ),
      );
      server.offline = true;
      await expectLater(admin.list(), fails(TaskTagFailure.offline));
    });
  });

  group('the page', () {
    setUpAll(initializeDateFormatting);

    Future<void> show(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(),
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const TaskTagsScreen(),
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      await settle(tester);
    }

    testWidgets('lists the tags with the hint', (tester) async {
      tagged('Fenster', ['Haus', 'Garten']);
      tagged('Bad', ['Haus']);
      await show(tester);

      expect(find.text('Tags verwalten'), findsOneWidget);
      expect(
        find.textContaining('Auf einen vorhandenen Tag umbenennen'),
        findsOneWidget,
      );
      expect(find.text('2 Aufgaben'), findsOneWidget);
      expect(find.text('1 Aufgabe'), findsOneWidget);
    });

    testWidgets('renames in a dialog and says what it did', (tester) async {
      tagged('Fenster', ['Haus']);
      tagged('Vertrag', ['Haus'], by: 2, locked: true);
      await show(tester);

      await tester.tap(find.byTooltip('Tag Haus umbenennen'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Heim');
      await tester.tap(find.text('Speichern'));
      await settle(tester);

      expect(
        find.text('1 Aufgabe aktualisiert 1 gesperrte Aufgabe übersprungen.'),
        findsOneWidget,
      );
      expect(find.text('Heim'), findsOneWidget);
      expect(find.text('Haus'), findsOneWidget);
    });

    testWidgets('the same name sends nothing', (tester) async {
      tagged('Fenster', ['Haus']);
      await show(tester);

      await tester.tap(find.byTooltip('Tag Haus umbenennen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await settle(tester);

      expect(
        server.bodies.keys.where((k) => k.startsWith('PUT /tasks/tags')),
        isEmpty,
      );
    });

    testWidgets('removes everywhere after asking', (tester) async {
      tagged('Fenster', ['Haus', 'Garten']);
      await show(tester);

      await tester.tap(find.byTooltip('Tag Garten überall entfernen'));
      await tester.pumpAndSettle();
      expect(find.text('Garten von 1 Aufgabe entfernen?'), findsOneWidget);
      await tester.tap(find.text('Löschen'));
      await settle(tester);

      expect(find.text('Tag von 1 Aufgabe entfernt'), findsOneWidget);
      expect(find.text('Garten'), findsNothing);
    });

    testWidgets('no tags yet', (tester) async {
      await show(tester);

      expect(find.text('Noch keine Tags vergeben.'), findsOneWidget);
    });

    testWidgets('without a connection', (tester) async {
      server.offline = true;
      await show(tester);

      expect(
        find.text('Die Tags konnten nicht geladen werden.'),
        findsOneWidget,
      );
      expect(
        find.text('Das geht nur mit Verbindung zum Server.'),
        findsOneWidget,
      );
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await settle(tester);
      expect(find.text('Noch keine Tags vergeben.'), findsOneWidget);
    });
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pumpAndSettle();
}
