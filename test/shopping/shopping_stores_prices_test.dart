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
import 'package:yuvomi_mobile/core/categories/category_admin.dart';
import 'package:yuvomi_mobile/core/money/money.dart';
import 'package:yuvomi_mobile/core/shopping/shopping_prices.dart';
import 'package:yuvomi_mobile/core/shopping/shopping_store_admin.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_stores_screen.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_list_screen.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_repository.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// Prices and stores of shopping items, the last purchase, and the
/// household's stores managed.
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
  late int bread;
  late int milk;
  late int aldi;
  late int rewe;

  setUp(() async {
    week = server.addList('Wocheneinkauf');
    bread = server.addItem(week, 'Brot');
    milk = server.addItem(week, 'Milch');
    aldi = server.addStore('Aldi');
    rewe = server.addStore('Rewe');
    server.items[milk]!.addAll({'price_cents': 119, 'store_id': aldi});
    await engine.run();
  });

  ShoppingRepository repository() =>
      ShoppingRepository(db: db, queue: queue, onChanged: () {});

  Future<ShoppingItemRow> local(String name) => (db.select(
    db.shoppingItems,
  )..where((i) => i.name.equals(name))).getSingle();

  Future<List<String>> storedStores() async => [
    for (final s in await db.select(db.shoppingStores).get()) s.name,
  ];

  Matcher fails(CategoryFailure failure) => throwsA(
    isA<CategoryException>().having((e) => e.failure, 'failure', failure),
  );

  group('a price as typed', () {
    test('takes a comma or a point and the places of the currency', () {
      expect(parsePrice('2,49', 2), 249);
      expect(parsePrice(' 2.5 ', 2), 250);
      expect(parsePrice('0', 2), 0);
      expect(parsePrice('3', 2), 300);
      expect(parsePrice('249', 0), 249);
      expect(currencyDigits('EUR'), 2);
      expect(currencyDigits('JPY'), 0);
    });

    test('refuses what is no price', () {
      expect(parsePrice('2,499', 2), null);
      expect(parsePrice('2,5', 0), null);
      expect(parsePrice('-1', 2), null);
      expect(parsePrice('zwei', 2), null);
      expect(parsePrice('1000001', 2), null);
    });
  });

  group('the sync', () {
    test('reads the stores and the store of an item', () async {
      expect(await storedStores(), containsAll(['Aldi', 'Rewe']));
      final row = await local('Milch');
      expect(row.priceCents, 119);
      expect(row.storeId, aldi);
    });

    test('sends a price and a store set without a connection', () async {
      server.offline = true;
      await repository().updateItem(
        await local('Brot'),
        name: 'Brot',
        category: 'Sonstiges',
        priceCents: const Value(249),
        storeId: Value(rewe),
      );
      server.offline = false;

      await engine.run();

      expect(server.items[bread]!['price_cents'], 249);
      expect(server.items[bread]!['store_id'], rewe);
    });

    test(
      'leaves price and store alone when the sheet does not name them',
      () async {
        await repository().updateItem(
          await local('Milch'),
          name: 'Frische Milch',
          category: 'Sonstiges',
        );
        await engine.run();

        expect(server.itemPatches.last, {'id': milk, 'name': 'Frische Milch'});
        expect(server.items[milk]!['price_cents'], 119);
      },
    );

    test(
      'sends the rest of a change whose store was deleted meanwhile',
      () async {
        await repository().updateItem(
          await local('Brot'),
          name: 'Vollkornbrot',
          category: 'Sonstiges',
          storeId: Value(rewe),
        );
        server.stores.removeWhere((s) => s['id'] == rewe);

        await engine.run();

        expect(server.items[bread]!['name'], 'Vollkornbrot');
        expect(server.items[bread]!['store_id'], null);
        expect((await local('Vollkornbrot')).storeId, null);
        expect(await queue.watchCount().first, 0);
      },
    );
  });

  group('the stores', () {
    test('a name the household has gives that store', () async {
      final c = await container();
      final admin = c.read(shoppingStoreAdminProvider);

      expect(await admin.file('aldi'), aldi);
      final edeka = await admin.file('Edeka');

      expect(edeka, isNot(aldi));
      expect(await storedStores(), containsAll(['Aldi', 'Rewe', 'Edeka']));
    });

    test('renaming onto another one is refused', () async {
      final c = await container();
      await expectLater(
        c.read(shoppingStoreAdminProvider).rename('$rewe', 'ALDI'),
        fails(CategoryFailure.exists),
      );
    });

    test('deleted, the items keep their price without a store', () async {
      final c = await container();

      await c.read(shoppingStoreAdminProvider).remove('$aldi');

      expect(await storedStores(), ['Rewe']);
      final row = await local('Milch');
      expect(row.storeId, null);
      expect(row.priceCents, 119);
    });

    test('without a connection nothing changes', () async {
      final c = await container();
      server.offline = true;
      await expectLater(
        c.read(shoppingStoreAdminProvider).file('Edeka'),
        fails(CategoryFailure.offline),
      );
    });
  });

  group('the last purchase', () {
    test('is the newest of the name, not the item itself', () async {
      server.items[milk]!['is_checked'] = 0;
      final c = await container();
      // Bought before on another list, then this one checked.
      server.purchases.add({
        'id': 90,
        'item_name': 'milch',
        'price_cents': 109,
        'store_id': rewe,
        'purchased_at': '2026-12-01T09:00:00Z',
        'shopping_item_id': null,
      });
      final api = c.read(apiClientProvider)!;
      await api.patch('/shopping/items/$milk', body: {'is_checked': true});

      final last = await c.read(
        shoppingLastPurchaseProvider(('Milch', milk)).future,
      );

      expect(last!.priceCents, 109);
      expect(last.storeName, 'Rewe');
      expect(last.at, DateTime.utc(2026, 12, 1, 9).toLocal());
      final any = await c.read(
        shoppingLastPurchaseProvider(('Milch', null)).future,
      );
      expect(any!.priceCents, 119);
    });

    test('is none without a connection', () async {
      final c = await container();
      server.offline = true;
      expect(
        await c.read(shoppingLastPurchaseProvider(('Milch', milk)).future),
        null,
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

    Future<int> listId() async => (await (db.select(
      db.shoppingLists,
    )..where((l) => l.serverId.equals(week))).getSingle()).id;

    testWidgets('sheet: a price and a store are kept for the item', (
      tester,
    ) async {
      await show(tester, ShoppingListScreen(listId: await listId()));

      await tester.tap(find.text('Brot'));
      await settle(tester);
      final price = find.widgetWithText(TextField, 'Preis');
      await tester.enterText(price, '2,4x');
      await tester.tap(find.text('Speichern'));
      await settle(tester);
      expect(find.textContaining('zum Beispiel 2,49'), findsOneWidget);

      await tester.enterText(price, '2,49');
      await tester.tap(find.text('Kein Laden').first);
      await settle(tester);
      await tester.tap(find.text('Rewe').last);
      await settle(tester);
      await tester.tap(find.text('Speichern'));
      await settle(tester);

      final row = await local('Brot');
      expect(row.priceCents, 249);
      expect(row.storeId, rewe);
      final ops = await db.select(db.outbox).get();
      expect(OutboxQueue.decodePayload(ops.single), {
        'price_cents': 249,
        'store_id': rewe,
      });
    });

    testWidgets('sheet: choosing a store leaves the keyboard closed', (
      tester,
    ) async {
      await show(tester, ShoppingListScreen(listId: await listId()));

      await tester.tap(find.text('Brot'));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextField, 'Preis'));
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.context?.widget, isNotNull);
      await tester.tap(find.text('Kein Laden').first);
      await settle(tester);
      await tester.tap(find.text('Rewe').last);
      await settle(tester);

      final focused = FocusManager.instance.primaryFocus;
      expect(
        focused?.context?.findAncestorWidgetOfExactType<EditableText>(),
        isNull,
      );
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('sheet: shows the price and the last purchase', (tester) async {
      server.purchases.add({
        'id': 90,
        'item_name': 'Milch',
        'price_cents': 109,
        'store_id': rewe,
        'purchased_at': '2026-12-01T09:00:00Z',
        'shopping_item_id': null,
      });
      await show(tester, ShoppingListScreen(listId: await listId()));

      await tester.tap(find.text('Milch'));
      await settle(tester);

      expect(find.text('1,19'), findsOneWidget);
      expect(find.text('Aldi'), findsOneWidget);
      // A no-break space keeps the amount with its sign.
      expect(
        find.text('Zuletzt gekauft: 1,09\u00a0€ · Rewe · 01.12.2026'),
        findsOneWidget,
      );
    });

    testWidgets('list: the price in the row, an estimate from the last '
        'purchase with "~", and the sums once something has a price', (
      tester,
    ) async {
      server.purchases.add({
        'id': 91,
        'item_name': 'brot',
        'price_cents': 250,
        'store_id': rewe,
        'purchased_at': '2026-12-01T09:00:00Z',
        'shopping_item_id': null,
      });
      server.editItem(bread, {'quantity': '2'});
      await engine.run();
      await show(tester, ShoppingListScreen(listId: await listId()));

      expect(find.text('1,19\u00a0€'), findsOneWidget);
      expect(find.text('~ 2,50\u00a0€'), findsOneWidget);
      expect(find.text('~ 3,69\u00a0€'), findsNWidgets(2));
      expect(find.text('0,00\u00a0€'), findsOneWidget);
      expect(find.text('Noch zu kaufen '), findsOneWidget);

      // Ticked, the milk is in the cart; the estimate stays in the sum.
      await tester.tap(find.byType(Checkbox).last);
      await settle(tester);
      expect(find.text('1,19\u00a0€'), findsNWidgets(2));
      expect(find.text('~ 2,50\u00a0€'), findsNWidgets(2));
      expect(find.text('~ 3,69\u00a0€'), findsOneWidget);
    });

    testWidgets('list: no sums where nothing has a price', (tester) async {
      server
        ..priceEstimates = false
        ..editItem(milk, {'price_cents': null});
      await engine.run();
      await show(tester, ShoppingListScreen(listId: await listId()));
      expect(find.byKey(const ValueKey('shopping summary')), findsNothing);
    });

    testWidgets('sheet: a new store is filed and chosen', (tester) async {
      await show(tester, ShoppingListScreen(listId: await listId()));

      await tester.tap(find.text('Brot'));
      await settle(tester);
      await tester.tap(find.text('Kein Laden').first);
      await settle(tester);
      await tester.tap(find.text('Neuer Laden …').last);
      await settle(tester);
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Edeka',
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Speichern'),
        ),
      );
      await settle(tester);

      expect(server.stores.map((s) => s['name']), contains('Edeka'));
      expect(find.text('Edeka'), findsOneWidget);
      await tester.tap(find.text('Speichern'));
      await settle(tester);
      final edeka = server.stores.singleWhere((s) => s['name'] == 'Edeka');
      expect((await local('Brot')).storeId, edeka['id']);
    });

    testWidgets('sheet: without a connection the store stays', (tester) async {
      await show(tester, ShoppingListScreen(listId: await listId()));

      await tester.tap(find.text('Milch'));
      await settle(tester);
      server.offline = true;
      await tester.tap(find.text('Aldi'));
      await settle(tester);
      await tester.tap(find.text('Neuer Laden …').last);
      await settle(tester);
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Netto',
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Speichern'),
        ),
      );
      await settle(tester);

      expect(
        find.text('Das geht nur mit Verbindung zum Server.'),
        findsOneWidget,
      );
      expect(find.text('Aldi'), findsOneWidget);
      expect(find.text('Neuer Laden …'), findsNothing);
    });

    testWidgets('stores: no order, deleting keeps the prices', (tester) async {
      await show(tester, const ShoppingStoresScreen());

      expect(find.text('Läden verwalten'), findsOneWidget);
      expect(find.byIcon(Icons.drag_handle), findsNothing);
      expect(find.text('Aldi'), findsOneWidget);

      await tester.tap(find.byTooltip('Laden Aldi löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Laden „Aldi“ löschen?'), findsOneWidget);
      expect(find.textContaining('ihr Preis bleibt stehen'), findsOneWidget);
      await tester.tap(find.text('Löschen'));
      await settle(tester);

      expect(find.text('Laden gelöscht'), findsOneWidget);
      expect(server.stores.map((s) => s['name']), ['Rewe']);
    });

    testWidgets('stores: renaming onto another one says so', (tester) async {
      await show(tester, const ShoppingStoresScreen());

      await tester.tap(find.byTooltip('Laden Rewe umbenennen'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'aldi',
      );
      await tester.tap(find.text('Speichern'));
      await settle(tester);

      expect(
        find.text('Diesen Laden gibt es schon. Wähle einen anderen Namen.'),
        findsOneWidget,
      );
    });

    testWidgets('list: the menu offers the stores', (tester) async {
      await show(tester, ShoppingListScreen(listId: await listId()));

      await tester.tap(find.byTooltip('Mehr'));
      await tester.pumpAndSettle();
      expect(find.text('Läden verwalten'), findsOneWidget);
    });
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pumpAndSettle();
}
