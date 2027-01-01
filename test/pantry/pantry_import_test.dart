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
import 'package:yuvomi_mobile/core/areas/day_keys.dart' show dayKey;
import 'package:yuvomi_mobile/core/pantry/pantry.dart';
import 'package:yuvomi_mobile/core/pantry/pantry_import.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/pantry/pantry_import_screen.dart';
import 'package:yuvomi_mobile/features/pantry/pantry_screen.dart';
import 'package:yuvomi_mobile/features/recipes/recipe_screen.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_list_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

PantryStock _stock(List<Map<String, dynamic>> items) => PantryStock.of(
  pantryRows({
    'data': items,
    'locations': [
      {'id': 1, 'name': 'Vorratsschrank', 'icon': 'archive', 'sort_order': 0},
      {'id': 2, 'name': 'Kühlschrank', 'icon': 'refrigerator', 'sort_order': 1},
      {'id': 4, 'name': 'Keller', 'icon': 'warehouse', 'sort_order': 3},
    ],
  }),
);

void main() {
  setUpAll(() => initializeDateFormatting('de'));

  test('amount and unit from the text of a shopping item, as the web app '
      'reads it', () {
    for (final (text, quantity, unit) in [
      ('500 g', 500.0, 'g'),
      ('500g', 500.0, 'g'),
      ('2', 2.0, 'pcs'),
      ('1,5 kg', 1.5, 'kg'),
      ('3 Dosen', 3.0, 'can'),
      ('2 Gläser', 2.0, 'jar'),
      ('4 tins', 4.0, 'can'),
      ('2 Tuben', 2.0, 'tube'),
      ('3 Rollen', 3.0, 'roll'),
      ('1 Karton', 1.0, 'box'),
      ('4 portions', 4.0, 'portion'),
      ('2 x 500 g', 2.0, 'pcs'),
      ('etwas', 1.0, 'pcs'),
      ('', 1.0, 'pcs'),
      (null, 1.0, 'pcs'),
      ('1.000 g', 1.0, 'pcs'),
      ('0 g', 1.0, 'pcs'),
    ]) {
      expect(parseShoppingQuantity(text, ','), (
        quantity: quantity,
        unit: unit,
      ), reason: '$text');
    }
    expect(parseShoppingQuantity('1.5 kg', '.'), (quantity: 1.5, unit: 'kg'));
  });

  test('the place: a row of the same name, else the place of the category, '
      'else the first', () {
    final stock = _stock([
      {
        'id': 10,
        'name': 'Milch',
        'quantity': 1,
        'unit': 'l',
        'location_id': 2,
        'category': 'Kühlregal',
      },
      {
        'id': 11,
        'name': 'Reis',
        'quantity': 1,
        'unit': 'kg',
        'location_id': 4,
        'category': 'Backwaren',
      },
      {
        'id': 12,
        'name': 'Zucker',
        'quantity': 1,
        'unit': 'kg',
        'location_id': 4,
        'category': 'Backwaren',
      },
      {
        'id': 13,
        'name': 'Hefe',
        'quantity': 1,
        'unit': 'pcs',
        'location_id': 1,
        'category': 'Backwaren',
      },
    ]);
    PantryImportPreset preset(String name, String category, String? text) =>
        pantryImportPreset(
          name: name,
          category: category,
          quantity: text,
          decimal: ',',
          stock: stock,
        );
    // The unit of the row where the text says none.
    expect(preset(' milch ', 'Sonstiges', '2'), (
      quantity: 2.0,
      unit: 'l',
      locationId: 2,
    ));
    expect(preset('Mehl', 'Backwaren', '500 g'), (
      quantity: 500.0,
      unit: 'g',
      locationId: 4,
    ));
    expect(preset('Seife', 'Drogerie', null), (
      quantity: 1.0,
      unit: 'pcs',
      locationId: 1,
    ));
  });

  group('the pages', () {
    late FakeServer server;
    late AppDatabase db;
    late SyncEngine engine;
    var synced = 0;

    setUp(() {
      synced = 0;
      server = FakeServer()..userId = 2;
      db = AppDatabase(NativeDatabase.memory());
      engine = SyncEngine(
        db: db,
        queue: OutboxQueue(db),
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
      )..readableModules = const {'shopping', 'pantry', 'meals'};
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pumpAndSettle();
    }

    Future<void> show(
      WidgetTester tester,
      Widget page, {
      String pantry = 'write',
      String shopping = 'write',
    }) async {
      tester.view
        ..physicalSize = const Size(800, 3200)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() => engine.run());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(
                Session(
                  server: Uri.parse('https://yuvomi.test'),
                  credential: server.credential,
                  account: Account(
                    user: const SessionUser(
                      id: 2,
                      username: 'ben',
                      displayName: 'Ben',
                      avatarColor: '#34C759',
                    ),
                    modules: {
                      'pantry': pantry,
                      'shopping': shopping,
                      'meals': 'write',
                    },
                  ),
                ),
              ),
            ),
            databaseProvider.overrideWithValue(db),
            httpClientFactoryProvider.overrideWithValue(() => server.client),
            reminderNotifierProvider.overrideWithValue(FakeNotifier()),
            backgroundJobsProvider.overrideWithValue(FakeJobs()),
            pantryImportSyncProvider.overrideWithValue(() async => synced++),
          ],
          child: MaterialApp.router(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: GoRouter(
              routes: [GoRoute(path: '/', builder: (context, state) => page)],
            ),
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
        await db.close();
      });
      await settle(tester);
    }

    Finder byKey(String key) => find.byKey(ValueKey(key));
    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder.first);
      await tester.tap(finder.first);
      await settle(tester);
    }

    Future<void> choose(WidgetTester tester, String key, String text) async {
      await tap(tester, byKey(key));
      await tap(tester, find.text(text).last);
    }

    Future<int> localList(WidgetTester tester, int server) async {
      await tester.runAsync(() => engine.run());
      return (await tester.runAsync(
        () => (db.select(
          db.shoppingLists,
        )..where((l) => l.serverId.equals(server))).getSingle(),
      ))!.id;
    }

    Future<int> localItem(WidgetTester tester, int server) async =>
        (await tester.runAsync(
          () => (db.select(
            db.shoppingItems,
          )..where((i) => i.serverId.equals(server))).getSingle(),
        ))!.id;

    ({int list, int milk, int flour, int soap}) seed() {
      final list = server.addList('Wocheneinkauf');
      final milk = server.addItem(list, 'Milch', checked: true);
      server.editItem(milk, {'quantity': '1 l'});
      final flour = server.addItem(list, 'Mehl', checked: true);
      server.editItem(flour, {'quantity': '500 g', 'category': 'Backwaren'});
      final soap = server.addItem(list, 'Seife', checked: true);
      server.editItem(soap, {'category': 'Drogerie'});
      server.addItem(list, 'Brot');
      server
        ..addPantryItem('Milch', unit: 'l', location: 2)
        ..addPantryItem(
          'Zucker',
          unit: 'kg',
          location: 4,
          category: 'Backwaren',
        );
      return (list: list, milk: milk, flour: flour, soap: soap);
    }

    testWidgets(
      'the checked items go into the pantry with what the page '
      'proposes; "Rückgängig" takes it back and puts them on the list again',
      (tester) async {
        final ids = seed();
        await show(
          tester,
          ShoppingListScreen(listId: await localList(tester, ids.list)),
        );
        await tap(tester, byKey('shopping to pantry'));
        expect(find.text('In den Vorrat übernehmen'), findsOneWidget);
        expect(
          find.textContaining('3 eingekaufte Artikel werden'),
          findsOneWidget,
        );
        final milk = await localItem(tester, ids.milk);
        final flour = await localItem(tester, ids.flour);
        final soap = await localItem(tester, ids.soap);
        expect(
          tester
              .widget<TextField>(byKey('to pantry quantity $milk'))
              .controller!
              .text,
          '1',
        );
        expect(
          find.descendant(
            of: byKey('to pantry location $milk'),
            matching: find.text('Kühlschrank'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: byKey('to pantry unit $flour'),
            matching: find.text('g'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: byKey('to pantry location $flour'),
            matching: find.text('Keller'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: byKey('to pantry location $soap'),
            matching: find.text('Vorratsschrank'),
          ),
          findsOneWidget,
        );

        await tap(tester, byKey('to pantry apply'));
        expect(synced, 1);
        expect(server.bodies['POST /pantry/import-shopping'], {
          'list_id': ids.list,
          'items': [
            {
              'shopping_item_id': ids.milk,
              'quantity': 1.0,
              'unit': 'l',
              'location_id': 2,
            },
            {
              'shopping_item_id': ids.flour,
              'quantity': 500.0,
              'unit': 'g',
              'location_id': 4,
            },
            {
              'shopping_item_id': ids.soap,
              'quantity': 1.0,
              'unit': 'pcs',
              'location_id': 1,
            },
          ],
        });
        expect(
          find.text('3 Artikel in den Vorrat übernommen.'),
          findsOneWidget,
        );
        expect(find.text('Milch'), findsNothing);
        expect(find.text('Brot'), findsOneWidget);
        expect(
          server.pantryItems.firstWhere(
            (p) => p['name'] == 'Milch',
          )['quantity'],
          2,
        );

        await tester.tap(find.text('Rückgängig'));
        await settle(tester);
        final undo = server.bodies['POST /pantry/import-shopping/undo']!;
        expect((undo['changes'] as List).length, 3);
        expect(
          server.pantryItems.firstWhere(
            (p) => p['name'] == 'Milch',
          )['quantity'],
          1,
        );
        expect(server.pantryItems.where((p) => p['name'] == 'Seife'), isEmpty);
        expect(find.text('Milch'), findsOneWidget);
        expect(find.text('Seife'), findsOneWidget);
        expect(find.text('Abgehakt (3)'), findsOneWidget);
      },
    );

    testWidgets('"Alle nach" sets every place; without the switch the items '
        'stay; an amount of 0 is not sent', (tester) async {
      final ids = seed();
      await show(
        tester,
        ShoppingListScreen(listId: await localList(tester, ids.list)),
      );
      // Filed after the last sync: the page reads the pantry anew.
      server.addPantryItem('Seife', location: 3);
      await tap(tester, byKey('shopping to pantry'));
      final milk = await localItem(tester, ids.milk);
      final soap = await localItem(tester, ids.soap);
      expect(
        find.descendant(
          of: byKey('to pantry location $soap'),
          matching: find.text('Gefrierschrank'),
        ),
        findsOneWidget,
      );
      await choose(tester, 'to pantry all', 'Keller');
      expect(
        find.descendant(
          of: byKey('to pantry location $milk'),
          matching: find.text('Keller'),
        ),
        findsOneWidget,
      );
      await tester.enterText(byKey('to pantry quantity $milk'), '0');
      await tap(tester, byKey('to pantry apply'));
      expect(find.text('Bitte eine Menge über 0 eingeben.'), findsOneWidget);
      expect(server.requests, isNot(contains('POST /pantry/import-shopping')));

      await tester.enterText(byKey('to pantry quantity $milk'), '2,5');
      await tap(tester, byKey('to pantry clear'));
      await tap(tester, byKey('to pantry apply'));
      final items =
          server.bodies['POST /pantry/import-shopping']!['items'] as List;
      expect([for (final i in items) (i as Map)['location_id']], [4, 4, 4]);
      expect((items.first as Map)['quantity'], 2.5);
      expect(find.text('3 Artikel in Keller übernommen.'), findsOneWidget);
      expect(find.text('Milch'), findsOneWidget);
      expect(server.items[ids.milk], isNotNull);
    });

    testWidgets('an item goes into the row the person picks; its place and '
        'date stay those of the row', (tester) async {
      final ids = seed();
      final butter = server.addPantryItem(
        'Buttermilch',
        unit: 'l',
        location: 4,
        expiresOn: '2027-03-01',
      );
      server.addPantryItem('Milchpulver', unit: 'g');
      await show(
        tester,
        ShoppingListScreen(listId: await localList(tester, ids.list)),
      );
      await tap(tester, byKey('shopping to pantry'));
      final milk = await localItem(tester, ids.milk);
      // A date chosen first does not go to a row that has its own.
      await tap(tester, byKey('to pantry expires $milk'));
      await tap(tester, find.text('OK'));
      await tap(tester, byKey('to pantry target $milk'));
      expect(find.textContaining('Andere Einheit'), findsOneWidget);
      expect(byKey('pantry target $butter'), findsOneWidget);
      await tester.enterText(byKey('pantry target search'), 'zuck');
      await settle(tester);
      expect(byKey('pantry target $butter'), findsNothing);
      expect(find.textContaining('Zucker'), findsOneWidget);
      await tester.enterText(byKey('pantry target search'), '');
      await settle(tester);
      await tap(tester, byKey('pantry target $butter'));
      expect(byKey('to pantry location $milk'), findsNothing);
      expect(byKey('to pantry expires $milk'), findsNothing);
      expect(
        find.textContaining('Buttermilch · 1 l · Keller · MHD'),
        findsOneWidget,
      );

      // Opened again, the choice is marked, and only it.
      await tap(tester, byKey('to pantry target $milk'));
      expect(
        find.descendant(
          of: byKey('pantry target $butter'),
          matching: find.byIcon(Icons.check),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: byKey('pantry target auto'),
          matching: find.byIcon(Icons.check),
        ),
        findsNothing,
      );
      await tap(tester, byKey('pantry target $butter'));

      // In another unit it does not add up: nothing goes out.
      await choose(tester, 'to pantry unit $milk', 'ml');
      expect(
        find.text(
          'Die gewählte Zeile nutzt l, nicht ml. Ändere die Einheit oder '
          'lege eine neue Zeile an.',
        ),
        findsOneWidget,
      );
      await tap(tester, byKey('to pantry apply'));
      expect(server.requests, isNot(contains('POST /pantry/import-shopping')));

      await choose(tester, 'to pantry unit $milk', 'l');
      await tap(tester, byKey('to pantry apply'));
      expect(
        (server.bodies['POST /pantry/import-shopping']!['items'] as List).first,
        {
          'shopping_item_id': ids.milk,
          'quantity': 1.0,
          'unit': 'l',
          'location_id': null,
          'target_item_id': butter,
        },
      );
      expect(
        server.pantryItems.firstWhere((p) => p['id'] == butter)['quantity'],
        2,
      );
    });

    testWidgets('an item split: a part with a date of its own, one as a new '
        'row; a part can go again', (tester) async {
      final ids = seed();
      await show(
        tester,
        ShoppingListScreen(listId: await localList(tester, ids.list)),
      );
      await tap(tester, byKey('shopping to pantry'));
      final milk = await localItem(tester, ids.milk);
      await tap(tester, byKey('to pantry split $milk'));
      await tap(tester, byKey('to pantry split $milk'));
      expect(byKey('to pantry row $milk.2'), findsOneWidget);
      await tap(tester, byKey('to pantry unsplit $milk.2'));
      expect(byKey('to pantry row $milk.2'), findsNothing);
      expect(find.textContaining('3 eingekaufte Artikel'), findsOneWidget);

      // The new part waits for its amount.
      await tap(tester, byKey('to pantry apply'));
      expect(find.text('Bitte eine Menge über 0 eingeben.'), findsOneWidget);
      await tester.enterText(byKey('to pantry quantity $milk.1'), '2');
      await choose(tester, 'to pantry location $milk.1', 'Gefrierschrank');
      await tap(tester, byKey('to pantry expires $milk.1'));
      await tap(tester, find.text('OK'));
      await tap(tester, byKey('to pantry target $milk'));
      await tap(tester, byKey('pantry target new'));
      expect(byKey('to pantry location $milk'), findsOneWidget);
      await tap(tester, byKey('to pantry apply'));
      final sent =
          server.bodies['POST /pantry/import-shopping']!['items'] as List;
      expect(sent, hasLength(4));
      expect(sent[0], {
        'shopping_item_id': ids.milk,
        'quantity': 1.0,
        'unit': 'l',
        'location_id': 2,
        'create_new': true,
      });
      final now = DateTime.now();
      expect(sent[1], {
        'shopping_item_id': ids.milk,
        'quantity': 2.0,
        'unit': 'l',
        'location_id': 3,
        'expires_on': dayKey(now),
      });
      expect(server.pantryItems.where((p) => p['name'] == 'Milch').length, 3);
      expect(find.text('Milch'), findsNothing);

      // Back on the list once, not once for each part.
      await tester.tap(find.text('Rückgängig'));
      await settle(tester);
      expect(find.text('Abgehakt (3)'), findsOneWidget);
      expect(server.pantryItems.where((p) => p['name'] == 'Milch').length, 1);
    });

    testWidgets('a picked row that is gone: the page stays and says so', (
      tester,
    ) async {
      final ids = seed();
      await show(
        tester,
        ShoppingListScreen(listId: await localList(tester, ids.list)),
      );
      await tap(tester, byKey('shopping to pantry'));
      final milk = await localItem(tester, ids.milk);
      final row = server.pantryItems.first['id'];
      await tap(tester, byKey('to pantry target $milk'));
      await tap(tester, byKey('pantry target $row'));
      server.pantryItems.removeWhere((p) => p['id'] == row);
      await tap(tester, byKey('to pantry apply'));
      expect(
        find.text(
          'Die gewählte Vorratszeile gibt es nicht mehr. Wähle eine andere.',
        ),
        // At the field, and above the button as the server's answer.
        findsNWidgets(2),
      );
      expect(byKey('to pantry apply'), findsOneWidget);
    });

    testWidgets('an older server finds the row on its own; a date goes along', (
      tester,
    ) async {
      server.version = '2.95.0';
      final ids = seed();
      await show(
        tester,
        ShoppingListScreen(listId: await localList(tester, ids.list)),
      );
      await tap(tester, byKey('shopping to pantry'));
      final milk = await localItem(tester, ids.milk);
      expect(byKey('to pantry target $milk'), findsNothing);
      expect(byKey('to pantry expires $milk'), findsOneWidget);
      expect(byKey('to pantry split $milk'), findsOneWidget);
    });

    testWidgets('offline nothing is taken over', (tester) async {
      final ids = seed();
      await show(
        tester,
        ShoppingListScreen(listId: await localList(tester, ids.list)),
      );
      await tap(tester, byKey('shopping to pantry'));
      server.offline = true;
      await tap(tester, byKey('to pantry apply'));
      expect(byKey('to pantry failure'), findsOneWidget);
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(find.text('Seife'), findsOneWidget);
    });

    testWidgets('only to look at the pantry: no "In den Vorrat"', (
      tester,
    ) async {
      final ids = seed();
      await show(
        tester,
        ShoppingListScreen(listId: await localList(tester, ids.list)),
        pantry: 'read',
      );
      expect(find.text('Abgehakt (3)'), findsOneWidget);
      expect(byKey('shopping to pantry'), findsNothing);
    });

    // A server that links a recipe to a row of the pantry, not yet to a
    // product.
    ({int recipe, int milk, int flour}) seedRecipe() {
      server.productLinks = false;
      final milk = server.addPantryItem('Milch', unit: 'l', location: 2);
      final flour = server.addPantryItem(
        'Mehl',
        unit: 'kg',
        location: 1,
        expiresOn: '2027-03-01',
      );
      final recipe = server.addRecipe(
        'Pfannkuchen',
        ingredients: [('Milch', '500 ml'), ('Mehl', '250 g'), ('Eier', '3')],
      );
      server.recipeLinks[(recipe, 'milch')] = milk;
      return (recipe: recipe, milk: milk, flour: flour);
    }

    testWidgets('a recipe names the pantry row of an ingredient; the free '
        'ones are linked, a link is taken away', (tester) async {
      final ids = seedRecipe();
      await show(tester, RecipeScreen(recipeId: ids.recipe));
      expect(
        find.descendant(
          of: byKey('recipe pantry 0'),
          matching: find.text('Milch'),
        ),
        findsOneWidget,
      );
      expect(byKey('recipe pantry 1'), findsNothing);
      expect(find.text('2 Zutaten mit dem Vorrat verknüpfen'), findsOneWidget);

      await tap(tester, byKey('recipe link pantry'));
      expect(find.text('Zutaten mit dem Vorrat verknüpfen'), findsOneWidget);
      expect(find.text('250 g · Mehl'), findsOneWidget);
      await choose(
        tester,
        'recipe link choice 0',
        'Mehl · Vorratsschrank · 01.03.2027',
      );
      await tap(tester, byKey('recipe link save'));
      expect(server.bodies['PUT /recipes/${ids.recipe}/ingredient-match'], {
        'name': 'Mehl',
        'pantryItemId': ids.flour,
      });
      expect(find.text('Verknüpfung gespeichert.'), findsOneWidget);
      expect(
        find.descendant(
          of: byKey('recipe pantry 1'),
          matching: find.text('Mehl'),
        ),
        findsOneWidget,
      );
      expect(find.text('1 Zutat mit dem Vorrat verknüpfen'), findsOneWidget);

      await tap(tester, byKey('recipe pantry 0'));
      expect(find.text('Milch verknüpfen'), findsOneWidget);
      await choose(tester, 'recipe link choice 0', 'Nicht verknüpft');
      await tap(tester, byKey('recipe link save'));
      expect(server.bodies['PUT /recipes/${ids.recipe}/ingredient-match'], {
        'name': 'Milch',
        'pantryItemId': null,
      });
      expect(find.text('Verknüpfung gelöst.'), findsOneWidget);
      expect(byKey('recipe pantry 0'), findsNothing);
    });

    testWidgets('a pantry row gone meanwhile: the choice stays open and says '
        'so', (tester) async {
      final ids = seedRecipe();
      await show(tester, RecipeScreen(recipeId: ids.recipe));
      await tap(tester, byKey('recipe link pantry'));
      server.pantryItems.removeWhere((p) => p['id'] == ids.flour);
      await choose(
        tester,
        'recipe link choice 0',
        'Mehl · Vorratsschrank · 01.03.2027',
      );
      await tap(tester, byKey('recipe link save'));
      expect(
        find.text('Die gewählte Zeile im Vorrat gibt es nicht mehr.'),
        findsOneWidget,
      );
      expect(byKey('recipe link save'), findsOneWidget);
      // The pantry was read again: the row is no longer to choose.
      await tap(tester, byKey('recipe link choice 0'));
      expect(find.text('Mehl · Vorratsschrank · 01.03.2027'), findsNothing);
    });

    testWidgets('only to look at the pantry: the name, nothing to tap; '
        'without the pantry, no name', (tester) async {
      final ids = seedRecipe();
      await show(tester, RecipeScreen(recipeId: ids.recipe), pantry: 'read');
      expect(
        find.descendant(
          of: byKey('recipe pantry 0'),
          matching: find.text('Milch'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: byKey('recipe pantry 0'),
          matching: find.byType(InkWell),
        ),
        findsNothing,
      );
      expect(byKey('recipe link pantry'), findsNothing);
    });

    testWidgets('without the pantry no name shows', (tester) async {
      final ids = seedRecipe();
      server.areaAccess['pantry'] = 'none';
      await show(tester, RecipeScreen(recipeId: ids.recipe), pantry: 'none');
      expect(find.text('Pfannkuchen'), findsOneWidget);
      expect(byKey('recipe pantry 0'), findsNothing);
      expect(byKey('recipe link pantry'), findsNothing);
    });

    // A server after v2.100.0: a wording means a product, for every recipe.
    ({int recipe, int rice, int paste}) seedProducts() {
      server.productLinks = true;
      server
        ..addPantryItem('Reis', quantity: 1, unit: 'kg', location: 1)
        ..addPantryItem('Reis', quantity: 0.5, unit: 'kg', location: 4)
        ..addPantryItem('Milch', unit: 'l', location: 2);
      final paste = server.addPantryProduct('Zahnpasta');
      final recipe = server.addRecipe(
        'Curry',
        ingredients: [
          ('Reis', '200 g'),
          ('Butter', '20 g'),
          ('butter ', '1 EL'),
          ('Milch', '100 ml'),
        ],
      );
      final rice =
          server.pantryProducts.firstWhere((p) => p['name'] == 'Reis')['id']
              as int;
      return (recipe: recipe, rice: rice, paste: paste);
    }

    testWidgets('cooked: the linked ingredients go out of the pantry for the '
        'servings chosen, and "Rückgängig" puts them back', (tester) async {
      final ids = seedProducts();
      server.householdLinks['reis'] = ids.rice;
      await show(tester, RecipeScreen(recipeId: ids.recipe));
      await tap(tester, byKey('recipe take pantry'));
      expect(server.bodies['POST /recipes/${ids.recipe}/take-from-pantry'], {});
      expect(find.text('Aus dem Vorrat genommen: Reis.'), findsOneWidget);
      expect(
        [for (final p in server.pantryItems.take(2)) p['quantity']],
        [0.8, 0.5],
      );
      await tap(tester, find.text('Rückgängig'));
      expect(find.text('Vorrat wiederhergestellt.'), findsOneWidget);
      expect(
        [for (final p in server.pantryItems.take(2)) p['quantity']],
        [1, 0.5],
      );
    });

    testWidgets('a server that links products: the choice is of products, '
        'each wording once, and the link is sent as a product', (tester) async {
      final ids = seedProducts();
      await show(tester, RecipeScreen(recipeId: ids.recipe));
      // Reis, Butter (twice the same wording) and Milch.
      expect(find.text('3 Zutaten mit dem Vorrat verknüpfen'), findsOneWidget);

      await tap(tester, byKey('recipe link pantry'));
      expect(
        find.textContaining(
          'Die Verknüpfung gilt für jedes Rezept, das diese Zutat genauso '
          'nennt.',
        ),
        findsOneWidget,
      );
      expect(byKey('recipe link choice 2'), findsOneWidget);
      expect(byKey('recipe link choice 3'), findsNothing);
      await tap(tester, byKey('recipe link choice 0'));
      expect(find.text('Reis · 1,5 kg insgesamt · 2 Orte'), findsOneWidget);
      expect(find.text('Milch · 1 l · Kühlschrank'), findsOneWidget);
      expect(find.text('Zahnpasta · 0 Stück'), findsOneWidget);
      await tap(tester, find.text('Reis · 1,5 kg insgesamt · 2 Orte').last);
      await tap(tester, byKey('recipe link save'));
      expect(server.bodies['PUT /recipes/${ids.recipe}/ingredient-match'], {
        'name': 'Reis',
        'pantryProductId': ids.rice,
      });
      expect(server.householdLinks, {'reis': ids.rice});
      expect(find.text('Verknüpfung gespeichert.'), findsOneWidget);
      expect(
        find.descendant(
          of: byKey('recipe pantry 0'),
          matching: find.text('Reis'),
        ),
        findsOneWidget,
      );
      expect(find.text('2 Zutaten mit dem Vorrat verknüpfen'), findsOneWidget);

      // One answer for the wording holds for both ingredients.
      await tap(tester, byKey('recipe link pantry'));
      await choose(tester, 'recipe link choice 0', 'Zahnpasta · 0 Stück');
      await tap(tester, byKey('recipe link save'));
      expect(server.bodies['PUT /recipes/${ids.recipe}/ingredient-match'], {
        'name': 'Butter',
        'pantryProductId': ids.paste,
      });
      expect(byKey('recipe pantry 1'), findsOneWidget);
      expect(byKey('recipe pantry 2'), findsOneWidget);
      expect(find.text('1 Zutat mit dem Vorrat verknüpfen'), findsOneWidget);

      await tap(tester, byKey('recipe pantry 0'));
      expect(find.text('Reis verknüpfen'), findsOneWidget);
      await choose(tester, 'recipe link choice 0', 'Nicht verknüpft');
      await tap(tester, byKey('recipe link save'));
      expect(server.bodies['PUT /recipes/${ids.recipe}/ingredient-match'], {
        'name': 'Reis',
        'pantryProductId': null,
      });
      expect(find.text('Verknüpfung gelöst.'), findsOneWidget);
      expect(byKey('recipe pantry 0'), findsNothing);
    });

    testWidgets('a product without a batch left stays linked', (tester) async {
      final ids = seedProducts();
      server.householdLinks['reis'] = ids.rice;
      server.pantryItems.removeWhere((i) => i['product_id'] == ids.rice);
      await show(tester, RecipeScreen(recipeId: ids.recipe));
      expect(
        find.descendant(
          of: byKey('recipe pantry 0'),
          matching: find.text('Reis'),
        ),
        findsOneWidget,
      );
      expect(find.text('2 Zutaten mit dem Vorrat verknüpfen'), findsOneWidget);
      await tap(tester, byKey('recipe pantry 0'));
      expect(find.text('Reis · 0 kg'), findsOneWidget);
    });

    testWidgets('an empty product with links: deleting says they go along, '
        'and the recipes are read again', (tester) async {
      final ids = seedProducts();
      server.householdLinks['butter'] = ids.paste;
      await show(tester, const PantryScreen());
      await tap(tester, byKey('pantry product menu ${ids.paste}'));
      await tap(tester, byKey('pantry product delete ${ids.paste}'));
      expect(
        find.text(
          'Produkt Zahnpasta gelöscht, samt seiner Verknüpfung in Rezepten.',
        ),
        findsOneWidget,
      );
      expect(find.text('Rückgängig'), findsOneWidget);
      server.requests.clear();
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(
        server.requests.indexOf('GET /recipes'),
        greaterThan(
          server.requests.indexOf('DELETE /pantry/products/${ids.paste}'),
        ),
      );
      expect(server.householdLinks, isEmpty);
    });

    testWidgets('a product gone meanwhile: the choice stays open and says '
        'so', (tester) async {
      final ids = seedProducts();
      await show(tester, RecipeScreen(recipeId: ids.recipe));
      await tap(tester, byKey('recipe link pantry'));
      server.pantryProducts.removeWhere((p) => p['id'] == ids.paste);
      await choose(tester, 'recipe link choice 0', 'Zahnpasta · 0 Stück');
      await tap(tester, byKey('recipe link save'));
      expect(
        find.text('Das gewählte Produkt im Vorrat gibt es nicht mehr.'),
        findsOneWidget,
      );
      expect(byKey('recipe link save'), findsOneWidget);
      await tap(tester, byKey('recipe link choice 0'));
      expect(find.text('Zahnpasta · 0 Stück'), findsNothing);
    });
  });
}
