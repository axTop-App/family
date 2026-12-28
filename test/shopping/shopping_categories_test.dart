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
import 'package:yuvomi_mobile/core/categories/category_admin.dart';
import 'package:yuvomi_mobile/core/shopping/shopping_category_admin.dart';
import 'package:yuvomi_mobile/core/shopping/shopping_ordering.dart';
import 'package:yuvomi_mobile/core/sync/sync_controller.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_categories_screen.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_list_screen.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_repository.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// The categories of shopping managed, items following them on the device
/// and in the queue, and the items of a category put in order.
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
    )..readableModules = const {'shopping'};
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
            modules: {'shopping': access},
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

  late int week;
  late int apples;
  late int pears;
  late int bread;
  late int milk;

  setUp(() async {
    // Obst & Gemüse (1), Backwaren (2), Sonstiges (3).
    week = server.addList('Wocheneinkauf');
    apples = server.addItem(week, 'Äpfel');
    pears = server.addItem(week, 'Birnen');
    bread = server.addItem(week, 'Brot');
    milk = server.addItem(week, 'Milch', checked: true);
    server.items[apples]!['category'] = 'Obst & Gemüse';
    server.items[pears]!['category'] = 'Obst & Gemüse';
    server.items[milk]!['category'] = 'Obst & Gemüse';
    server.items[bread]!['category'] = 'Backwaren';
    await engine.run();
  });

  ShoppingRepository repository() =>
      ShoppingRepository(db: db, queue: queue, onChanged: () {});

  Future<ShoppingListRow> list() => (db.select(
    db.shoppingLists,
  )..where((l) => l.serverId.equals(week))).getSingle();

  Future<Map<String, String>> localCategories() async => {
    for (final i in await db.select(db.shoppingItems).get()) i.name: i.category,
  };

  Future<List<String>> storedCategories() async => [
    for (final c in await (db.select(
      db.shoppingCategories,
    )..orderBy([(c) => OrderingTerm.asc(c.sortOrder)])).get())
      c.name,
  ];

  Matcher fails(CategoryFailure failure) => throwsA(
    isA<CategoryException>().having((e) => e.failure, 'failure', failure),
  );

  group('the categories of shopping', () {
    test('a new one goes at the end, a name in use is refused', () async {
      final c = await container();
      final admin = c.read(shoppingCategoryAdminProvider);

      await admin.add('Garten');

      expect(await storedCategories(), [
        'Obst & Gemüse',
        'Backwaren',
        'Sonstiges',
        'Garten',
      ]);
      await expectLater(admin.add('garten'), fails(CategoryFailure.exists));
    });

    test('renamed, the items follow, also one that waits to be sent', () async {
      final c = await container();
      final local = await list();
      await repository().addItem(
        local.id,
        name: 'Brötchen',
        category: 'Backwaren',
      );

      await c.read(shoppingCategoryAdminProvider).rename('2', 'Bäcker');

      final named = await localCategories();
      expect(named['Brot'], 'Bäcker');
      expect(named['Brötchen'], 'Bäcker');
      await c.read(syncProvider.notifier).syncNow();
      await pumpEventQueue(times: 50);
      final sent = server.items.values.singleWhere(
        (i) => i['name'] == 'Brötchen',
      );
      expect(sent['category'], 'Bäcker');
      expect(await queue.watchCount().first, 0);
    });

    test('deleted, the items go to the first one left', () async {
      final c = await container();
      final local = await list();
      await repository().addItem(
        local.id,
        name: 'Kiwi',
        category: 'Obst & Gemüse',
      );

      await c.read(shoppingCategoryAdminProvider).remove('1');

      expect(await storedCategories(), ['Backwaren', 'Sonstiges']);
      final named = await localCategories();
      expect(named['Äpfel'], 'Backwaren');
      expect(named['Kiwi'], 'Backwaren');
      await c.read(syncProvider.notifier).syncNow();
      await pumpEventQueue(times: 50);
      expect(
        server.items.values.singleWhere((i) => i['name'] == 'Kiwi')['category'],
        'Backwaren',
      );
    });

    test('the last one stays', () async {
      server.categories.removeRange(1, 3);
      server.categoryIds.removeRange(1, 3);
      final c = await container();

      await expectLater(
        c.read(shoppingCategoryAdminProvider).remove('1'),
        fails(CategoryFailure.last),
      );
    });

    test('ordered for the household', () async {
      final c = await container();

      await c.read(shoppingCategoryAdminProvider).reorder(['3', '1']);

      expect(server.bodies['PATCH /shopping/categories/reorder'], {
        'order': [3, 1],
      });
      expect(await storedCategories(), [
        'Sonstiges',
        'Obst & Gemüse',
        'Backwaren',
      ]);
    });

    test('without a connection nothing changes', () async {
      final c = await container();
      server.offline = true;

      await expectLater(
        c.read(shoppingCategoryAdminProvider).rename('2', 'Bäcker'),
        fails(CategoryFailure.offline),
      );
      expect((await localCategories())['Brot'], 'Backwaren');
    });
  });

  group('the waiting changes', () {
    test('take a renamed value in one field', () async {
      await queue.add(OutboxEntity.shoppingItem, 1, 'create', {
        'name': 'Brötchen',
        'category': 'Backwaren',
      });
      await queue.add(OutboxEntity.shoppingItem, 2, 'update', {
        'name': 'Backwaren',
      });

      final changed = await queue.rewriteField(
        OutboxEntity.shoppingItem,
        'category',
        'Backwaren',
        'Bäcker',
      );

      expect(changed, 1);
      final ops = await db.select(db.outbox).get();
      expect(OutboxQueue.decodePayload(ops.first)['category'], 'Bäcker');
      expect(OutboxQueue.decodePayload(ops.last)['name'], 'Backwaren');
    });
  });

  group('an item added without a category', () {
    test('takes the one the server chose', () async {
      final local = await list();
      await repository().addItem(local.id, name: 'Kerzen');
      expect((await localCategories())['Kerzen'], 'Sonstiges');
      // Renamed elsewhere while the item waited.
      server.categories[2] = 'Diverses';

      await engine.run();

      expect((await localCategories())['Kerzen'], 'Diverses');
    });

    test('keeps one named by a later change', () async {
      final local = await list();
      final id = await repository().addItem(local.id, name: 'Kerzen');
      final row = await (db.select(
        db.shoppingItems,
      )..where((i) => i.id.equals(id))).getSingle();
      await repository().updateItem(row, name: 'Kerzen', category: 'Backwaren');
      server.categories[2] = 'Diverses';

      await engine.run();

      expect((await localCategories())['Kerzen'], 'Backwaren');
      expect(
        server.items.values.singleWhere(
          (i) => i['name'] == 'Kerzen',
        )['category'],
        'Backwaren',
      );
    });
  });

  group('the order of the items', () {
    test('puts the open ones first and the rest behind', () {
      final order = shoppingOrderFor(
        [
          {'id': 1, 'category': 'Obst', 'sort_order': 1},
          {'id': 2, 'category': 'Obst', 'sort_order': 2},
          {'id': 3, 'category': 'Brot', 'sort_order': 1},
          {'id': 4, 'category': 'Obst', 'sort_order': 3},
          {'id': 5, 'category': 'Obst', 'sort_order': 0},
        ],
        'Obst',
        [2, 1, 99],
      );

      expect(order, [2, 1, 5, 4]);
    });

    test('is sent whole, the checked ones behind, and kept', () async {
      final c = await container();

      await c.read(shoppingOrderingProvider).reorder(
        await list(),
        'Obst & Gemüse',
        [pears, apples],
      );

      expect(server.bodies['PATCH /shopping/$week/items/reorder'], {
        'category': 'Obst & Gemüse',
        'order': [pears, apples, milk],
      });
      final ranks = {
        for (final i in await db.select(db.shoppingItems).get())
          i.name: i.sortOrder,
      };
      expect(ranks['Birnen'], 1);
      expect(ranks['Äpfel'], 2);
      expect(ranks['Milch'], 3);
    });

    test('without a connection', () async {
      final c = await container();
      server.offline = true;

      await expectLater(
        c.read(shoppingOrderingProvider).reorder(
          await list(),
          'Obst & Gemüse',
          [pears, apples],
        ),
        throwsA(
          isA<ShoppingOrderException>().having(
            (e) => e.failure,
            'failure',
            ShoppingOrderFailure.offline,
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
    }) async {
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(access: access),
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

    testWidgets('categories: deleting says where the items go', (tester) async {
      await show(tester, const ShoppingCategoriesScreen());

      expect(find.text('Kategorien verwalten'), findsOneWidget);
      expect(find.text('Obst & Gemüse'), findsOneWidget);

      await tester.tap(find.byTooltip('Kategorie Obst & Gemüse löschen'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('sie wandern in die erste verbleibende Kategorie'),
        findsOneWidget,
      );
      await tester.tap(find.text('Löschen'));
      await settle(tester);

      expect(find.text('Kategorie gelöscht'), findsOneWidget);
      expect(find.text('Obst & Gemüse'), findsNothing);
    });

    testWidgets('list: the items of a category are put in order', (
      tester,
    ) async {
      final local = await list();
      await show(tester, ShoppingListScreen(listId: local.id));

      await tester.tap(find.byTooltip('Mehr'));
      await tester.pumpAndSettle();
      expect(find.text('Kategorien verwalten'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Reihenfolge ändern'), findsOneWidget);
      await tester.tap(find.byTooltip('Reihenfolge ändern'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('abgehakte Artikel bleiben dahinter'),
        findsOneWidget,
      );

      final handle = find.descendant(
        of: find.ancestor(
          of: find.text('Birnen').last,
          matching: find.byType(ListTile),
        ),
        matching: find.byIcon(Icons.drag_handle),
      );
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, -8));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Übernehmen'));
      await settle(tester);

      expect(server.bodies['PATCH /shopping/$week/items/reorder'], {
        'category': 'Obst & Gemüse',
        'order': [pears, apples, milk],
      });
      expect(find.text('Übernehmen'), findsNothing);
    });

    testWidgets('list: only reading, nothing to put in order', (tester) async {
      final local = await list();
      await show(tester, ShoppingListScreen(listId: local.id), access: 'read');

      expect(find.text('Äpfel'), findsOneWidget);
      expect(find.byTooltip('Reihenfolge ändern'), findsNothing);
      expect(find.byTooltip('Mehr'), findsNothing);
    });
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pumpAndSettle();
}
