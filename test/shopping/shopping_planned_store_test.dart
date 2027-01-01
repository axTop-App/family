import 'package:drift/drift.dart' show BooleanExpressionOperators, Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/shopping/shopping_shops.dart';
import 'package:yuvomi_mobile/core/shopping/shopping_store_admin.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_list_screen.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_repository.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// Where an item is to be bought: kept, sent, and the list by it.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late OutboxQueue queue;
  late SyncEngine engine;
  late int week;
  late int bread;
  late int milk;
  late int soap;
  late int aldi;
  late int rewe;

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
    )..readableModules = const {'shopping'};
    week = server.addList('Wocheneinkauf');
    aldi = server.addStore('Aldi');
    rewe = server.addStore('Rewe');
    server.addStore('Tegut');
    bread = server.addItem(week, 'Brot');
    milk = server.addItem(week, 'Milch');
    soap = server.addItem(week, 'Seife');
    server.items[milk]!['planned_store_id'] = aldi;
    server.items[bread]!['planned_store_id'] = rewe;
    await engine.run();
  });

  tearDown(() => db.close());

  List<dynamic> overrides({String access = 'write'}) => [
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

  ShoppingRepository repository() =>
      ShoppingRepository(db: db, queue: queue, onChanged: () {});

  Future<ShoppingItemRow> local(String name) => (db.select(
    db.shoppingItems,
  )..where((i) => i.name.equals(name))).getSingle();

  Future<int> listId() async => (await (db.select(
    db.shoppingLists,
  )..where((l) => l.serverId.equals(week))).getSingle()).id;

  group('the list by store', () {
    Future<ShoppingShops> shops([ShopFilter filter = const AllShops()]) async =>
        ShoppingShops(
          await db.select(db.shoppingStores).get(),
          await db.select(db.shoppingItems).get(),
          filter: filter,
        );
    List<String> names(Iterable<ShoppingItemRow> items) => [
      for (final item in items) item.name,
    ];

    test('all, one store, or none', () async {
      expect(names((await shops()).shown), ['Brot', 'Milch', 'Seife']);
      expect(names((await shops(OneShop(aldi))).shown), ['Milch']);
      expect(names((await shops(const NoShop())).shown), ['Seife']);
    });

    test('offers the stores planned for, and the one chosen', () async {
      expect(
        [for (final s in (await shops()).choices) s.name],
        ['Aldi', 'Rewe'],
      );
      final tegut = server.stores.last['id'] as int;
      expect(
        [for (final s in (await shops(OneShop(tegut))).choices) s.name],
        ['Aldi', 'Rewe', 'Tegut'],
      );
    });

    test('a store that is gone hides nothing and plans nothing', () async {
      await (db.delete(
        db.shoppingStores,
      )..where((s) => s.id.equals(aldi))).go();
      final view = await shops(OneShop(aldi));
      expect(view.filter, isA<AllShops>());
      expect(view.storeOf(await local('Milch')), isNull);
      expect(names((await shops(const NoShop())).shown), ['Milch', 'Seife']);
    });

    test('groups by store, those without one last, inside by aisle', () async {
      await db
          .update(db.shoppingItems)
          .write(ShoppingItemsCompanion(plannedStoreId: Value(aldi)));
      await (db.update(db.shoppingItems)..where((i) => i.name.equals('Brot')))
          .write(const ShoppingItemsCompanion(category: Value('Backwaren')));
      await (db.update(
        db.shoppingItems,
      )..where((i) => i.name.equals('Milch'))).write(
        const ShoppingItemsCompanion(
          category: Value('Milchprodukte'),
          plannedStoreId: Value(null),
        ),
      );
      await (db.update(db.shoppingItems)..where((i) => i.name.equals('Seife')))
          .write(const ShoppingItemsCompanion(category: Value('Drogerie')));
      final view = await shops();
      expect(
        [
          for (final (store, items) in view.byShop(view.shown, [
            'Drogerie',
            'Milchprodukte',
          ]))
            '${store?.name}: ${names(items).join(', ')}',
        ],
        // "Backwaren" is no aisle of the household: last.
        ['Aldi: Seife, Brot', 'null: Milch'],
      );
    });

    test('a filter is read as it was written', () {
      for (final filter in const [AllShops(), NoShop(), OneShop(7)]) {
        expect(ShopFilter.of(filter.key).key, filter.key);
      }
      for (final other in [null, '', 'x', '0', '-3']) {
        expect(ShopFilter.of(other), isA<AllShops>(), reason: '$other');
      }
    });
  });

  group('the sync', () {
    test('reads where an item is to be bought', () async {
      expect((await local('Milch')).plannedStoreId, aldi);
      expect((await local('Seife')).plannedStoreId, null);
    });

    test('sends it for a new item and a changed one', () async {
      server.offline = true;
      await repository().addItem(
        await listId(),
        name: 'Tee',
        plannedStoreId: rewe,
      );
      await repository().updateItem(
        await local('Milch'),
        name: 'Milch',
        category: 'Sonstiges',
        plannedStoreId: Value(rewe),
      );
      server.offline = false;
      await engine.run();

      expect(server.itemPatches.last, {'id': milk, 'planned_store_id': rewe});
      expect(server.items[milk]!['planned_store_id'], rewe);
      final tea = server.items.values.singleWhere((i) => i['name'] == 'Tee');
      expect(tea['planned_store_id'], rewe);
      expect((await local('Tee')).plannedStoreId, rewe);
    });

    test('says nothing of a store that was not touched', () async {
      await repository().updateItem(
        await local('Milch'),
        name: 'Frische Milch',
        category: 'Sonstiges',
      );
      await repository().addItem(await listId(), name: 'Tee');
      await engine.run();
      expect(server.itemPatches.last, {'id': milk, 'name': 'Frische Milch'});
      expect(
        server.bodies['POST /shopping/$week/items'],
        isNot(contains('planned_store_id')),
      );
      expect((await local('Frische Milch')).plannedStoreId, aldi);
    });

    test('says nothing of a store that was given as it was', () async {
      await repository().updateItem(
        await local('Milch'),
        name: 'Frische Milch',
        category: 'Sonstiges',
        plannedStoreId: Value(aldi),
      );
      await engine.run();
      expect(server.itemPatches.last, {'id': milk, 'name': 'Frische Milch'});
    });

    Future<void> change({int? planned, int? bought}) async =>
        repository().updateItem(
          await local('Seife'),
          name: 'Kernseife',
          category: 'Sonstiges',
          plannedStoreId: Value(planned),
          storeId: Value(bought),
        );
    void gone(int store) => server.stores.removeWhere((s) => s['id'] == store);

    test('without the planned store gone since, the rest is kept', () async {
      await change(planned: rewe, bought: aldi);
      gone(rewe);
      await engine.run();

      expect(server.items[soap]!['name'], 'Kernseife');
      expect(server.items[soap]!['store_id'], aldi);
      expect(server.items[soap]!['planned_store_id'], null);
      final row = await local('Kernseife');
      expect((row.plannedStoreId, row.storeId), (null, aldi));
      expect(await queue.watchCount().first, 0);
    });

    test('without the store it was bought at gone since, the planned one is '
        'kept', () async {
      await change(planned: rewe, bought: aldi);
      gone(aldi);
      await engine.run();

      expect(server.items[soap]!['name'], 'Kernseife');
      final row = await local('Kernseife');
      expect((row.plannedStoreId, row.storeId), (rewe, null));
    });

    test('with both gone, the name is kept', () async {
      await change(planned: rewe, bought: aldi);
      gone(aldi);
      gone(rewe);
      await engine.run();

      expect(server.items[soap]!['name'], 'Kernseife');
      final row = await local('Kernseife');
      expect((row.plannedStoreId, row.storeId), (null, null));
      expect(await queue.watchCount().first, 0);
    });

    test('a change of nothing but a store that is gone is done', () async {
      await repository().updateItem(
        await local('Seife'),
        name: 'Seife',
        category: 'Sonstiges',
        plannedStoreId: Value(rewe),
      );
      gone(rewe);
      await engine.run();
      expect((await local('Seife')).plannedStoreId, null);
      expect(await queue.watchCount().first, 0);
      // Nothing is left to send after the refusal.
      expect(
        server.requests.where((r) => r.startsWith('PATCH /shopping/items/')),
        hasLength(1),
      );
    });

    test('a new item goes on without a store that is gone', () async {
      await repository().addItem(
        await listId(),
        name: 'Tee',
        plannedStoreId: rewe,
      );
      gone(rewe);
      await engine.run();
      expect(
        server.items.values.where((i) => i['name'] == 'Tee'),
        hasLength(1),
      );
      expect((await local('Tee')).plannedStoreId, null);
      expect(await queue.watchCount().first, 0);
    });

    test('deleting a store clears it from the items at once', () async {
      final c = ProviderContainer(overrides: overrides().cast());
      addTearDown(c.dispose);
      await c.read(authProvider.future);
      await c.read(shoppingStoreAdminProvider).remove('$aldi');
      expect((await local('Milch')).plannedStoreId, null);
      expect((await local('Brot')).plannedStoreId, rewe);
    });
  });

  group('the page', () {
    setUpAll(initializeDateFormatting);

    Future<void> show(WidgetTester tester, {String access = 'write'}) async {
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final id = await listId();
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: overrides(access: access).cast(),
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: ShoppingListScreen(listId: id),
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      await settle(tester);
    }

    ValueKey<(String, int?, int)> planned(int tries) =>
        ValueKey(('planned', null, tries));
    Finder key(String key) => find.byKey(ValueKey(key));
    Future<void> tap(WidgetTester tester, Finder at) async {
      await tester.tap(at);
      await settle(tester);
    }

    void shows(List<String> names) {
      for (final name in ['Brot', 'Milch', 'Seife']) {
        expect(
          find.text(name),
          names.contains(name) ? findsOneWidget : findsNothing,
          reason: name,
        );
      }
    }

    testWidgets('filters by store and keeps it for the list', (tester) async {
      await show(tester);
      shows(['Brot', 'Milch', 'Seife']);
      expect(find.text('Tegut'), findsNothing);
      // The chip and the line under the milk.
      expect(find.text('Aldi'), findsNWidgets(2));

      await tap(tester, key('shop filter $aldi'));
      shows(['Milch']);
      await tap(tester, key('shop filter none'));
      shows(['Seife']);

      await show(tester);
      shows(['Seife']);
      expect(
        tester.widget<FilterChip>(key('shop filter none')).selected,
        isTrue,
      );
      await tap(tester, key('shop filter all'));
      shows(['Brot', 'Milch', 'Seife']);
    });

    testWidgets('groups by store and keeps it for the list', (tester) async {
      await show(tester);
      await tap(tester, find.text('Nach Laden'));
      double top(String text) => tester.getTopLeft(find.text(text).last).dy;
      expect(top('Aldi'), lessThan(top('Milch')));
      expect(top('Milch'), lessThan(top('Rewe')));
      expect(top('Rewe'), lessThan(top('Brot')));
      expect(top('Brot'), lessThan(top('Ohne Laden')));
      expect(top('Ohne Laden'), lessThan(top('Seife')));
      expect(find.text('Sonstiges'), findsNothing);
      // The group names the store already.
      expect(find.text('Aldi'), findsNWidgets(2));

      await show(tester);
      expect(find.text('Sonstiges'), findsNothing);
      await tap(tester, find.text('Nach Gang'));
      expect(find.text('Sonstiges'), findsOneWidget);
    });

    testWidgets('nothing planned: nothing to choose', (tester) async {
      server.items[milk]!['planned_store_id'] = null;
      server.items[bread]!['planned_store_id'] = null;
      await db
          .update(db.shoppingItems)
          .write(const ShoppingItemsCompanion(plannedStoreId: Value(null)));
      await show(tester);
      expect(key('shop filter all'), findsNothing);
      expect(key('shop grouping'), findsNothing);
    });

    testWidgets('a store with nothing on the list leads back to all', (
      tester,
    ) async {
      final tegut = server.stores.last['id'];
      await db.writeMeta(shopFilterKey(await listId()), '$tegut');
      await show(tester);
      shows([]);
      expect(find.text('Keine Artikel für diesen Laden.'), findsOneWidget);
      await tap(tester, find.text('Alle Läden zeigen'));
      shows(['Brot', 'Milch', 'Seife']);
    });

    testWidgets('what is typed in while one store shows is meant for it', (
      tester,
    ) async {
      await show(tester);
      await tap(tester, key('shop filter $rewe'));
      await tester.enterText(find.byType(TextField), 'Tee');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect((await local('Tee')).plannedStoreId, rewe);
      expect(find.text('Tee'), findsOneWidget);

      await tap(tester, key('shop filter all'));
      await tester.enterText(find.byType(TextField), 'Kaffee');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect((await local('Kaffee')).plannedStoreId, null);
    });

    testWidgets('a deleted item comes back with its store', (tester) async {
      await show(tester);
      await tester.drag(find.text('Milch'), const Offset(-700, 0));
      await settle(tester);
      shows(['Brot', 'Seife']);
      await tap(tester, find.text('Rückgängig'));
      final rows = await (db.select(
        db.shoppingItems,
      )..where((i) => i.name.equals('Milch') & i.pendingDelete.not())).get();
      expect(rows.single.plannedStoreId, aldi);
    });

    testWidgets('the order is that of the whole aisle, whatever shows', (
      tester,
    ) async {
      await show(tester);
      await tap(tester, key('shop filter $aldi'));
      await tap(tester, find.byIcon(Icons.swap_vert));
      final sheet = find.byType(BottomSheet);
      for (final name in ['Brot', 'Milch', 'Seife']) {
        expect(
          find.descendant(of: sheet, matching: find.text(name)),
          findsOneWidget,
          reason: name,
        );
      }
    });

    testWidgets('the sheet asks where to buy it', (tester) async {
      await show(tester);
      await tap(tester, find.text('Seife'));
      final field = find.byKey(planned(0));
      expect(field, findsOneWidget);
      await tap(tester, field);
      await tap(tester, find.text('Rewe').last);
      await tap(tester, find.text('Speichern'));
      final row = await local('Seife');
      expect((row.plannedStoreId, row.storeId), (rewe, null));
      final op = (await db.select(db.outbox).get()).single;
      expect(OutboxQueue.decodePayload(op), {'planned_store_id': rewe});
    });

    testWidgets('a store filed from the planned field is planned', (
      tester,
    ) async {
      await show(tester);
      await tap(tester, find.text('Seife'));
      await tap(tester, find.byKey(planned(0)));
      await tap(tester, find.text('Neuer Laden …').last);
      Finder inDialog(Finder at) =>
          find.descendant(of: find.byType(AlertDialog), matching: at);
      await tester.enterText(inDialog(find.byType(TextField)), 'Edeka');
      await tap(tester, inDialog(find.text('Speichern')));
      await tap(tester, find.text('Speichern'));
      final edeka = server.stores.singleWhere((s) => s['name'] == 'Edeka');
      final row = await local('Seife');
      expect((row.plannedStoreId, row.storeId), (edeka['id'], null));
    });

    testWidgets('a store that cannot be filed says so where it was asked', (
      tester,
    ) async {
      await show(tester);
      await tap(tester, find.text('Seife'));
      server.offline = true;
      await tap(tester, find.byKey(planned(0)));
      await tap(tester, find.text('Neuer Laden …').last);
      Finder inDialog(Finder at) =>
          find.descendant(of: find.byType(AlertDialog), matching: at);
      await tester.enterText(inDialog(find.byType(TextField)), 'Edeka');
      await tap(tester, inDialog(find.text('Speichern')));
      expect(
        find.descendant(
          of: find.byKey(planned(1)),
          matching: find.text('Das geht nur mit Verbindung zum Server.'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('an older server is not asked for a planned store', (
      tester,
    ) async {
      server.version = '2.95.0';
      await db
          .update(db.shoppingItems)
          .write(const ShoppingItemsCompanion(plannedStoreId: Value(null)));
      await show(tester);
      await tap(tester, find.text('Seife'));
      expect(find.text('Geplanter Laden'), findsNothing);
      expect(find.text('Kein Laden'), findsOneWidget);
    });

    testWidgets('reading only, the list still goes by store', (tester) async {
      await show(tester, access: 'read');
      await tap(tester, key('shop filter $rewe'));
      shows(['Brot']);
    });
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pumpAndSettle();
}
