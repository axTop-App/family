import 'package:drift/drift.dart' show OrderingTerm;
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
import 'package:yuvomi_mobile/core/tasks/task_category_admin.dart';
import 'package:yuvomi_mobile/features/tasks/task_categories_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// The household's categories of tasks: added, renamed, ordered, deleted.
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

  Future<List<(String, String?, int)>> stored() async => [
    for (final c in await (db.select(
      db.taskCategories,
    )..orderBy([(c) => OrderingTerm.asc(c.sortOrder)])).get())
      (c.key, c.name, c.sortOrder),
  ];

  Matcher fails(TaskCategoryFailure failure) => throwsA(
    isA<TaskCategoryException>().having((e) => e.failure, 'failure', failure),
  );

  group('the categories', () {
    test('come onto the device as the server has them', () async {
      final c = await container();
      await c.read(taskCategoryAdminProvider).refresh();

      expect(await stored(), [('household', null, 0), ('misc', null, 7)]);
    });

    test('a new one goes at the end, a name in use is refused', () async {
      final c = await container();
      final admin = c.read(taskCategoryAdminProvider);

      await admin.add('Küche & Bad');
      expect(server.bodies['POST /tasks/categories'], {'name': 'Küche & Bad'});
      expect((await stored()).last, ('kuche_bad', 'Küche & Bad', 8));

      await expectLater(
        admin.add('küche & bad'),
        fails(TaskCategoryFailure.exists),
      );
      await expectLater(
        admin.add('Household'),
        fails(TaskCategoryFailure.exists),
      );
      await expectLater(
        admin.add(' '),
        throwsA(
          isA<TaskCategoryException>().having(
            (e) => e.detail,
            'detail',
            'name must not be empty.',
          ),
        ),
      );
    });

    test('a built-in one renamed keeps its key', () async {
      final c = await container();
      final admin = c.read(taskCategoryAdminProvider);

      await admin.rename('household', 'Wohnung');

      expect((await stored()).first, ('household', 'Wohnung', 0));
      expect(server.taskCategories.first['label_key'], isNull);
      await expectLater(
        admin.rename('misc', 'wohnung'),
        fails(TaskCategoryFailure.exists),
      );
      await expectLater(
        admin.rename('nix', 'X'),
        fails(TaskCategoryFailure.gone),
      );
    });

    test('ordered for the household', () async {
      final c = await container();

      await c.read(taskCategoryAdminProvider).reorder(['misc', 'household']);

      expect(server.bodies['PATCH /tasks/categories/reorder'], {
        'order': ['misc', 'household'],
      });
      expect(await stored(), [('misc', null, 0), ('household', null, 1)]);
    });

    test('one in use stays, counted over every task', () async {
      final id = server.addTask('Geheim', by: 2, visibility: 'private');
      server.tasks[id]!['category'] = 'household';
      final c = await container();

      await expectLater(
        c.read(taskCategoryAdminProvider).remove('household'),
        throwsA(
          isA<TaskCategoryException>()
              .having((e) => e.failure, 'failure', TaskCategoryFailure.inUse)
              .having((e) => e.count, 'count', 1),
        ),
      );
    });

    test('a free one goes; one gone already counts as gone', () async {
      server.tasks.clear();
      final c = await container();
      final admin = c.read(taskCategoryAdminProvider);
      await admin.add('Garten');

      await admin.remove('garten');
      expect((await stored()).map((c) => c.$1), ['household', 'misc']);

      await admin.remove('garten');
      expect(
        server.requests.where((r) => r.contains('/categories/garten')),
        hasLength(2),
      );
    });

    test('the last one stays', () async {
      server.taskCategories.removeLast();
      final c = await container();

      await expectLater(
        c.read(taskCategoryAdminProvider).remove('household'),
        fails(TaskCategoryFailure.last),
      );
    });

    test('the sync writes them as well', () async {
      server.taskCategories.add({
        'key': 'garten',
        'name': 'Garten',
        'label_key': null,
        'sort_order': 8,
      });
      await engine.run();

      expect((await stored()).last, ('garten', 'Garten', 8));
    });

    test('without a connection nothing changes', () async {
      final c = await container();
      final admin = c.read(taskCategoryAdminProvider);
      await admin.refresh();
      server.offline = true;

      await expectLater(
        admin.add('Garten'),
        fails(TaskCategoryFailure.offline),
      );
      expect(await stored(), hasLength(2));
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
            home: const TaskCategoriesScreen(),
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      await settle(tester);
    }

    testWidgets('lists the categories and adds one', (tester) async {
      await show(tester);

      expect(find.text('Kategorien verwalten'), findsOneWidget);
      expect(
        find.text('Hinzufügen, umbenennen, sortieren oder löschen.'),
        findsOneWidget,
      );
      expect(find.text('Haushalt'), findsOneWidget);
      expect(find.text('Sonstiges'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Garten');
      await tester.tap(find.text('Hinzufügen'));
      await settle(tester);

      expect(find.text('Kategorie hinzugefügt'), findsOneWidget);
      expect(find.text('Garten'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '',
      );
    });

    testWidgets('a name in use says so', (tester) async {
      await show(tester);

      await tester.enterText(find.byType(TextField), 'misc');
      await tester.tap(find.text('Hinzufügen'));
      await settle(tester);

      expect(find.text('Diese Kategorie existiert bereits.'), findsOneWidget);
    });

    testWidgets('renames in a dialog', (tester) async {
      await show(tester);

      await tester.tap(find.text('Haushalt'));
      await tester.pumpAndSettle();
      expect(find.text('Neuer Name'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Wohnung');
      await tester.tap(find.text('Speichern'));
      await settle(tester);

      expect(find.text('Kategorie umbenannt'), findsOneWidget);
      expect(find.text('Wohnung'), findsOneWidget);
      expect(find.text('Haushalt'), findsNothing);
    });

    testWidgets('a used one stays after asking', (tester) async {
      final id = server.addTask('Fenster');
      server.tasks[id]!['category'] = 'misc';
      await show(tester);

      await tester.tap(find.byTooltip('Kategorie Sonstiges löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Kategorie „Sonstiges“ löschen?'), findsOneWidget);
      await tester.tap(find.text('Löschen'));
      await settle(tester);

      expect(
        find.text('Diese Kategorie wird noch verwendet (1).'),
        findsOneWidget,
      );
      expect(find.text('Sonstiges'), findsOneWidget);
    });

    testWidgets('after a dialog the keyboard stays closed', (tester) async {
      await show(tester);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);

      await tester.tap(find.byTooltip('Kategorie Haushalt löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();

      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.focusNode.hasFocus, isFalse);
      expect(server.taskCategories, hasLength(2));
    });

    testWidgets('a free one is deleted', (tester) async {
      await show(tester);

      await tester.tap(find.byTooltip('Kategorie Haushalt löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen'));
      await settle(tester);

      expect(find.text('Kategorie gelöscht'), findsOneWidget);
      expect(find.text('Haushalt'), findsNothing);
    });

    testWidgets('dragged into a new order', (tester) async {
      await show(tester);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byIcon(Icons.drag_handle).last),
      );
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, -8));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await settle(tester);

      expect(server.bodies['PATCH /tasks/categories/reorder'], {
        'order': ['misc', 'household'],
      });
      final labels = tester
          .widgetList<ListTile>(find.byType(ListTile))
          .map((t) => (t.title! as Text).data)
          .toList();
      expect(labels, ['Sonstiges', 'Haushalt']);
    });

    testWidgets('without a connection', (tester) async {
      server.offline = true;
      await show(tester);

      expect(
        find.text('Die Kategorien konnten nicht geladen werden.'),
        findsOneWidget,
      );
      expect(
        find.text('Das geht nur mit Verbindung zum Server.'),
        findsOneWidget,
      );
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await settle(tester);
      expect(find.text('Haushalt'), findsOneWidget);
    });
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pumpAndSettle();
}
