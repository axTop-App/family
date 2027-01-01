import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/recipes/recipes.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/more/more_screen.dart';
import 'package:yuvomi_mobile/features/recipes/recipe_form_screen.dart';
import 'package:yuvomi_mobile/features/recipes/recipe_screen.dart';
import 'package:yuvomi_mobile/features/recipes/recipes_providers.dart';
import 'package:yuvomi_mobile/features/recipes/recipes_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// A 1×1 PNG, as the web app's crop would send a JPEG.
const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg==';

Session _session(
  FakeServer server,
  String access, {
  String shopping = 'write',
  Set<String> off = const {},
}) => Session(
  server: Uri.parse('https://yuvomi.test'),
  credential: server.credential,
  account: Account(
    user: const SessionUser(
      id: 2,
      username: 'ben',
      displayName: 'Ben',
      avatarColor: '#34C759',
    ),
    modules: {'meals': access, 'shopping': shopping},
  ),
  disabledModules: off,
);

void main() {
  setUpAll(() => initializeDateFormatting('de'));

  group('the rows', () {
    test('a recipe as the server describes it', () {
      final recipes = recipesOf([
        {
          'id': 2,
          'title': 'pfannkuchen',
          'servings': 4,
          'meal_types': ['dinner', 'brunch', 'breakfast'],
          'has_own_image': true,
          'source': 'native',
          'ingredients': [
            {'id': 5, 'name': 'Mehl', 'quantity': '250 g', 'category': null},
            {'id': 6, 'name': ' ', 'quantity': '1'},
          ],
        },
        {
          'id': 1,
          'title': 'Ramen',
          'meal_types': null,
          'source': 'mealie',
          'provider_has_image': 1,
          'provider_account_name': 'Küche',
          'servings': 0,
        },
      ]);
      expect([for (final r in recipes) r.title], ['pfannkuchen', 'Ramen']);
      final own = recipes.first;
      expect(own.mealTypes, ['breakfast', 'dinner']);
      expect(own.servings, 4);
      expect(own.mirrored, isFalse);
      expect(own.hasImage, isTrue);
      expect(own.ingredients.single.category, recipeDefaultCategory);
      final mirrored = recipes.last;
      expect(mirrored.mealTypes, recipeMealTypes);
      expect(mirrored.servings, isNull);
      expect(mirrored.mirrored, isTrue);
      expect(mirrored.hasImage, isTrue);
      expect(mirrored.serviceName, 'Küche');
    });

    test('what the server says when a recipe is not written', () {
      RecipeFailure of(int status, String? reason) => recipeFailureOf(
        ApiException(
          switch (status) {
            403 => ApiErrorKind.forbidden,
            404 => ApiErrorKind.notFound,
            _ => ApiErrorKind.rejected,
          },
          statusCode: status,
          reason: reason,
        ),
      );
      expect(of(403, 'recipe_mirrored'), RecipeFailure.mirrored);
      expect(of(403, 'module_read_only'), RecipeFailure.readOnly);
      expect(of(403, 'cross_module_access'), RecipeFailure.noShopping);
      expect(of(404, 'recipes_recipe_not_found'), RecipeFailure.gone);
      expect(of(404, 'shopping_list_not_found'), RecipeFailure.listGone);
      expect(of(409, 'recipes_ingredients_changed'), RecipeFailure.changed);
      expect(of(400, 'validation'), RecipeFailure.invalid);
    });

    test('the link to the pantry: a product where the server names one, '
        'else the batch', () {
      Recipe recipe(List<Map<String, dynamic>> ingredients) => recipesOf([
        {'id': 1, 'title': 'Curry', 'ingredients': ingredients},
      ]).single;

      // Before v2.100.0: one recipe, one batch.
      final old = recipe([
        {
          'id': 1,
          'name': 'Reis',
          'pantry_item_id': 7,
          'pantry_item_name': 'Basmati',
        },
        {'id': 2, 'name': 'Salz', 'pantry_item_id': null},
        {'id': 3, 'name': 'salz', 'pantry_item_id': null},
      ]);
      expect(old.linksByProduct, isFalse);
      expect(old.ingredients.first.linked, isTrue);
      expect(old.ingredients.first.linkedId, 7);
      expect(old.ingredients.first.linkedName, 'Basmati');
      expect([for (final i in old.unlinked) i.name], ['Salz', 'salz']);

      // After: a wording, a product. The product outlives its last batch,
      // and the batch the server still names is not what counts.
      final now = recipe([
        {
          'id': 1,
          'name': 'Reis',
          'pantry_product_id': 4,
          'pantry_product_name': 'Reis',
          'pantry_item_id': null,
          'pantry_item_name': null,
        },
        {
          'id': 2,
          'name': 'Salz',
          'pantry_product_id': null,
          'pantry_item_id': null,
        },
        {
          'id': 3,
          'name': '  salz ',
          'pantry_product_id': null,
          'pantry_item_id': null,
        },
        {
          'id': 4,
          'name': 'Meer  Salz',
          'pantry_product_id': null,
          'pantry_item_id': null,
        },
      ]);
      expect(now.linksByProduct, isTrue);
      expect(now.ingredients.first.linked, isTrue);
      expect(now.ingredients.first.linkedId, 4);
      expect(now.ingredients.first.linkedName, 'Reis');
      expect([for (final i in now.unlinked) i.name], ['Salz', 'Meer  Salz']);
      expect(ingredientMatchKey('  Meer   Salz '), 'meer salz');
    });

    test('"More" shows the recipes where the kitchen may be read and the '
        'household has not switched them off', () {
      final server = FakeServer();
      expect(recipesInMore(_session(server, 'read')), isTrue);
      expect(recipesInMore(_session(server, 'none')), isFalse);
      expect(
        recipesInMore(_session(server, 'write', off: {'recipes'})),
        isFalse,
      );
    });
  });

  test('a sync reads the recipes without images and forgets them where '
      'the household switched them off or the kitchen is closed', () async {
    final server = FakeServer()..userId = 2;
    server.addRecipe(
      'Pfannkuchen',
      ingredients: [('Mehl', '250 g')],
      image: base64Decode(_png),
    );
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = AreaStore(db);
    final engine = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
    )..readableModules = const {'meals'};
    await engine.run(fresh: true);
    final rows = await store.read(recipesArea);
    expect(rows.single['title'], 'Pfannkuchen');
    expect(rows.single['has_own_image'], isTrue);
    expect(rows.single.containsKey('image_data'), isFalse);

    server.disabledModules = ['recipes'];
    await engine.run(fresh: true);
    expect(await store.read(recipesArea), isEmpty);

    server.disabledModules = [];
    await engine.run(fresh: true);
    expect(await store.read(recipesArea), hasLength(1));
    engine.readableModules = const {};
    await engine.run(fresh: true);
    expect(await store.read(recipesArea), isEmpty);
  });

  group('the pages', () {
    late FakeServer server;
    late AppDatabase db;

    setUp(() {
      server = FakeServer()..userId = 2;
      db = AppDatabase(NativeDatabase.memory());
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pumpAndSettle();
    }

    /// A shopping list on the server and on the device.
    Future<int> list(WidgetTester tester, String name) async {
      final id = server.addList(name);
      await tester.runAsync(
        () => db
            .into(db.shoppingLists)
            .insert(
              ShoppingListsCompanion.insert(name: name, serverId: Value(id)),
            ),
      );
      return id;
    }

    Future<void> show(
      WidgetTester tester, {
      String access = 'write',
      String shopping = 'write',
      List overrides = const [],
    }) async {
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // What the last sync read.
      await tester.runAsync(() async {
        final api = ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        );
        await AreaStore(db)
            .replace(recipesArea, await readRecipeRows(api), idOf: recipeRowId);
        await db.writeMeta(
          AreaStore.readAtKey(recipesArea),
          DateTime.now().toUtc().toIso8601String(),
        );
      });
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const RecipesScreen(),
          ),
          GoRoute(
            path: '/more/recipes/new',
            builder: (context, state) => const RecipeFormScreen(),
          ),
          GoRoute(
            path: '/more/recipes/:id',
            builder: (context, state) =>
                RecipeScreen(recipeId: int.parse(state.pathParameters['id']!)),
          ),
          GoRoute(
            path: '/more/recipes/:id/edit',
            builder: (context, state) => RecipeFormScreen(
              recipeId: int.parse(state.pathParameters['id']!),
            ),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(_session(server, access, shopping: shopping)),
            ),
            databaseProvider.overrideWithValue(db),
            httpClientFactoryProvider.overrideWithValue(() => server.client),
            reminderNotifierProvider.overrideWithValue(FakeNotifier()),
            backgroundJobsProvider.overrideWithValue(FakeJobs()),
            ...overrides,
          ],
          child: MaterialApp.router(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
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
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await settle(tester);
    }

    Map<String, dynamic> recipe(int id) =>
        server.recipes.firstWhere((r) => r['id'] == id);

    testWidgets('without recipes the page says so', (tester) async {
      await show(tester);
      expect(find.text('Noch keine Rezepte'), findsOneWidget);
      expect(
        find.text('Speichere Rezepte mit Zutaten, Notizen und Link.'),
        findsOneWidget,
      );
    });

    testWidgets('a search through titles, notes and ingredients, and the '
        'sources where some are mirrored', (tester) async {
      server
        ..addRecipe('Pfannkuchen', ingredients: [('Mehl', '250 g')])
        ..addRecipe('Linsensuppe', notes: 'Mit Essig abschmecken.')
        ..addRecipe(
          'Ramen',
          source: 'mealie',
          preparation: '1. Brühe aufkochen.',
          ingredients: [('Nudeln', '1')],
        );
      await show(tester);
      expect(find.text('1 Zutat · Mealie'), findsOneWidget);
      expect(find.text('0 Zutaten'), findsOneWidget);

      await tester.enterText(byKey('recipes search'), 'mehl');
      await settle(tester);
      expect(find.text('Pfannkuchen'), findsOneWidget);
      expect(find.text('Ramen'), findsNothing);
      await tester.enterText(byKey('recipes search'), 'essig');
      await settle(tester);
      expect(find.text('Linsensuppe'), findsOneWidget);
      expect(find.text('Pfannkuchen'), findsNothing);
      await tester.enterText(byKey('recipes search'), 'brühe');
      await settle(tester);
      expect(find.text('Ramen'), findsOneWidget);
      expect(find.text('Linsensuppe'), findsNothing);
      await tester.enterText(byKey('recipes search'), 'zimt');
      await settle(tester);
      expect(find.text('Keine Treffer'), findsOneWidget);
      await tap(tester, find.text('Suche zurücksetzen'));
      expect(find.text('Pfannkuchen'), findsOneWidget);

      await tap(tester, byKey('recipes source mealie'));
      expect(find.text('Ramen'), findsOneWidget);
      expect(find.text('Pfannkuchen'), findsNothing);
      await tap(tester, byKey('recipes source native'));
      expect(find.text('Ramen'), findsNothing);
      expect(find.text('Linsensuppe'), findsOneWidget);
    });

    testWidgets('what is usually at home stays off the list, and it says so', (
      tester,
    ) async {
      server
        ..addRecipe('Brühe', ingredients: [('Salz', '1 TL'), ('Möhren', '2')])
        ..addUsual('salz');
      final shop = await list(tester, 'Wocheneinkauf');
      await show(tester);
      await tap(tester, find.text('Brühe'));
      await tap(tester, byKey('recipe to shopping'));
      expect(
        find.text(
          '1 Zutat auf Wocheneinkauf übernommen. '
          '1 weggelassen (meist zu Hause).',
        ),
        findsOneWidget,
      );
      expect(
        [
          for (final item in server.items.values)
            if (item['list_id'] == shop) item['name'],
        ],
        ['Möhren'],
      );
      await tap(tester, byKey('recipe to shopping'));
      expect(
        find.text('1 stand schon darauf. 1 weggelassen (meist zu Hause).'),
        findsOneWidget,
      );
    });

    testWidgets('more servings scale the quantities, and those go on the '
        'list; taking them back takes them off', (tester) async {
      final id = server.addRecipe(
        'Pfannkuchen',
        servings: 4,
        ingredients: [
          ('Mehl', '250 g'),
          ('Eier', '3'),
          ('Zucker', '1 1/2 EL'),
          ('Salz', 'eine Prise'),
          ('Butter', null),
        ],
      );
      final shop = await list(tester, 'Wocheneinkauf');
      server.addItem(shop, 'Butter');
      await show(tester);
      await tap(tester, find.text('Pfannkuchen'));
      expect(tester.widget<Text>(byKey('recipe servings value')).data, '4');
      expect(tester.widget<Text>(byKey('recipe quantity 0')).data, '250 g');

      await tap(tester, byKey('recipe servings more'));
      await tap(tester, byKey('recipe servings more'));
      expect(tester.widget<Text>(byKey('recipe servings value')).data, '6');
      expect(tester.widget<Text>(byKey('recipe quantity 0')).data, '375 g');
      expect(tester.widget<Text>(byKey('recipe quantity 1')).data, '4,5');
      expect(tester.widget<Text>(byKey('recipe quantity 2')).data, '2,25 EL');
      expect(
        tester.widget<Text>(byKey('recipe quantity 3')).data,
        'eine Prise',
      );

      await tap(tester, byKey('recipe to shopping'));
      final sent = server.recipeTransfers.single;
      expect(sent['listId'], shop);
      expect(sent['quantities'], [
        '375 g',
        '4,5',
        '2,25 EL',
        'eine Prise',
        null,
      ]);
      expect(sent['ingredientIds'], [
        for (final i in recipe(id)['ingredients'] as List) i['id'],
      ]);
      expect(
        find.text(
          '4 Zutaten auf Wocheneinkauf übernommen. 1 stand schon darauf.',
        ),
        findsOneWidget,
      );
      expect(
        [
          for (final item in server.items.values)
            if (item['list_id'] == shop) '${item['name']} ${item['quantity']}',
        ],
        [
          'Butter null',
          'Mehl 375 g',
          'Eier 4,5',
          'Zucker 2,25 EL',
          'Salz eine Prise',
        ],
      );

      await tap(tester, find.text('Rückgängig'));
      expect(find.text('Von der Einkaufsliste entfernt.'), findsOneWidget);
      expect(
        [
          for (final item in server.items.values)
            if (item['list_id'] == shop) item['name'],
        ],
        ['Butter'],
      );
    });

    testWidgets('a quantity that starts with a fraction sign is reckoned '
        'like any other, also on its way to the list', (tester) async {
      server.addRecipe(
        'Grießbrei',
        servings: 2,
        ingredients: [
          ('Milch', '½ l'),
          ('Sahne', '1½ Becher'),
          ('Grieß', '¾ Tasse'),
          ('Tomaten', '2 Dosen à ½ l'),
        ],
      );
      final shop = await list(tester, 'Wocheneinkauf');
      await show(tester);
      await tap(tester, find.text('Grießbrei'));
      expect(tester.widget<Text>(byKey('recipe quantity 0')).data, '½ l');

      await tap(tester, byKey('recipe servings more'));
      await tap(tester, byKey('recipe servings more'));
      expect(tester.widget<Text>(byKey('recipe servings value')).data, '4');
      expect(tester.widget<Text>(byKey('recipe quantity 0')).data, '1 l');
      expect(tester.widget<Text>(byKey('recipe quantity 1')).data, '3 Becher');
      expect(tester.widget<Text>(byKey('recipe quantity 2')).data, '1,5 Tasse');
      // Only the number at the start is reckoned.
      expect(
        tester.widget<Text>(byKey('recipe quantity 3')).data,
        '4 Dosen à ½ l',
      );

      await tap(tester, byKey('recipe to shopping'));
      final sent = server.recipeTransfers.single;
      expect(sent['listId'], shop);
      expect(sent['quantities'], [
        '1 l',
        '3 Becher',
        '1,5 Tasse',
        '4 Dosen à ½ l',
      ]);
    });

    testWidgets('as written, the quantities stay the recipe\'s; with two '
        'lists the app asks which, without any there is no button', (
      tester,
    ) async {
      server.addRecipe('Brot', ingredients: [('Mehl', '500 g')]);
      await show(tester);
      await tap(tester, find.text('Brot'));
      // Without servings it is "how many times".
      expect(find.text('Menge'), findsOneWidget);
      expect(tester.widget<Text>(byKey('recipe servings value')).data, '× 1');

      // Without a list there is nothing to put them on.
      expect(byKey('recipe to shopping'), findsNothing);

      await list(tester, 'Wocheneinkauf');
      final market = await list(tester, 'Markt');
      await settle(tester);
      await tap(tester, byKey('recipe to shopping'));
      expect(find.text('Auf welche Liste?'), findsOneWidget);
      await tap(tester, byKey('recipe list $market'));
      final sent = server.recipeTransfers.single;
      expect(sent, {'listId': market});
      expect(find.text('1 Zutat auf Markt übernommen.'), findsOneWidget);

      await tap(tester, byKey('recipe to shopping'));
      await tap(tester, byKey('recipe list $market'));
      expect(
        find.text('Alle Zutaten stehen schon auf der Liste.'),
        findsOneWidget,
      );
    });

    testWidgets('ingredients somebody changed meanwhile: the recipe shows '
        'how it stands', (tester) async {
      final id = server.addRecipe(
        'Brot',
        servings: 1,
        ingredients: [('Mehl', '500 g')],
      );
      await list(tester, 'Wocheneinkauf');
      await show(tester);
      await tap(tester, find.text('Brot'));
      await tap(tester, byKey('recipe servings more'));
      recipe(id)['ingredients'] = [
        {
          'id': 900,
          'recipe_id': id,
          'name': 'Dinkelmehl',
          'quantity': '400 g',
          'category': 'Backwaren',
        },
      ];
      await tap(tester, byKey('recipe to shopping'));
      expect(
        find.text(
          'Das Rezept wurde inzwischen geändert. Prüfe die Zutaten und '
          'übernimm sie noch einmal.',
        ),
        findsOneWidget,
      );
      expect(find.text('Dinkelmehl'), findsOneWidget);
      // The servings chosen stay.
      expect(tester.widget<Text>(byKey('recipe quantity 0')).data, '800 g');
    });

    testWidgets('a recipe set up with meals, ingredients and an image', (
      tester,
    ) async {
      await show(
        tester,
        overrides: [
          recipeImagePickerProvider.overrideWithValue(
            (context, from) async => 'data:image/png;base64,$_png',
          ),
        ],
      );
      await tap(tester, byKey('recipe add'));
      expect(find.text('Rezept hinzufügen'), findsOneWidget);
      await tap(tester, byKey('recipe save'));
      expect(find.text('Name ist erforderlich'), findsOneWidget);
      expect(server.recipes, isEmpty);

      await tester.enterText(byKey('recipe title'), 'Pfannkuchen');
      await tester.enterText(byKey('recipe servings'), '0');
      await tap(tester, byKey('recipe save'));
      expect(find.text('Eine ganze Zahl von 1 bis 99.'), findsOneWidget);
      await tester.enterText(byKey('recipe servings'), '4');

      await tap(tester, byKey('recipe meal snack'));
      await tap(tester, byKey('recipe meal lunch'));
      await tester.enterText(byKey('recipe ingredient name 0'), 'Mehl');
      await tester.enterText(byKey('recipe ingredient quantity 0'), '250 g');
      await tap(tester, byKey('recipe ingredient category 0'));
      await tap(tester, find.text('Backwaren').last);
      await tap(tester, byKey('recipe add ingredient'));
      await tester.enterText(byKey('recipe ingredient name 1'), 'Milch');
      await tap(tester, byKey('recipe add ingredient'));
      await tester.enterText(byKey('recipe notes'), 'Teig ruhen lassen.');
      await tester.enterText(byKey('recipe url'), 'example.org/pfannkuchen');
      await tap(tester, byKey('recipe image gallery'));
      expect(byKey('recipe image remove'), findsOneWidget);
      await tap(tester, byKey('recipe save'));

      final made = server.recipes.single;
      // Without steps the field stays away: an older server does not know it.
      expect(server.bodies['POST /recipes'], isNot(contains('preparation')));
      expect(made['title'], 'Pfannkuchen');
      expect(made['servings'], 4);
      expect(made['meal_types'], ['breakfast', 'dinner']);
      expect(made['notes'], 'Teig ruhen lassen.');
      expect(made['recipe_url'], 'example.org/pfannkuchen');
      expect(
        [
          for (final i in made['ingredients'] as List)
            '${i['name']}|${i['quantity']}|${i['category']}',
        ],
        ['Mehl|250 g|Backwaren', 'Milch|null|Sonstiges'],
      );
      expect(server.recipeImages[made['id']], base64Decode(_png));
      expect(find.text('Rezept gespeichert.'), findsOneWidget);
      // The new recipe opens.
      expect(byKey('recipe edit'), findsOneWidget);
      expect(tester.widget<Text>(byKey('recipe quantity 0')).data, '250 g');
    });

    testWidgets('a change sends what the form holds; the image goes along '
        'only where it changed', (tester) async {
      final id = server.addRecipe(
        'Pfannkuchen',
        servings: 4,
        mealTypes: ['breakfast'],
        notes: 'Alt.',
        preparation: '1. Teig rühren.',
        ingredients: [('Mehl', '250 g'), ('Eier', '3')],
        image: base64Decode(_png),
      );
      await show(tester);
      await tap(tester, find.text('Pfannkuchen'));
      await tap(tester, byKey('recipe edit'));
      expect(find.text('Rezept bearbeiten'), findsOneWidget);
      await tester.enterText(byKey('recipe title'), 'Crêpes');
      // Each field says what it is and, aloud, which line it belongs to.
      expect(find.text('Zutat'), findsNWidgets(2));
      expect(find.text('Menge'), findsNWidgets(2));
      for (final label in ['Zutat 2', 'Menge, Zutat 2', 'Kategorie, Zutat 2']) {
        expect(
          find.bySemanticsLabel(RegExp('^${RegExp.escape(label)}')),
          findsWidgets,
          reason: label,
        );
      }
      expect(find.byTooltip('Eier entfernen'), findsOneWidget);
      await tester.enterText(byKey('recipe ingredient name 1'), '');
      await tester.pump();
      expect(find.byTooltip('Zutat entfernen'), findsOneWidget);
      await tester.enterText(byKey('recipe ingredient name 1'), 'Eier');
      await tap(tester, byKey('recipe ingredient remove 0'));
      await tap(tester, byKey('recipe save'));
      expect(find.text('Rezept aktualisiert.'), findsOneWidget);
      expect(recipe(id)['title'], 'Crêpes');
      expect(recipe(id)['notes'], 'Alt.');
      // The form does not name it, so the server keeps it.
      expect(server.bodies['PUT /recipes/$id'], isNot(contains('preparation')));
      expect(recipe(id)['preparation'], '1. Teig rühren.');
      expect(recipe(id)['servings'], 4);
      expect(recipe(id)['meal_types'], ['breakfast']);
      expect(
        [for (final i in recipe(id)['ingredients'] as List) i['name']],
        ['Eier'],
      );
      expect(server.recipeImages.containsKey(id), isTrue);

      await tap(tester, byKey('recipe edit'));
      await tap(tester, byKey('recipe image remove'));
      await tap(tester, byKey('recipe save'));
      expect(server.recipeImages.containsKey(id), isFalse);
      expect(recipe(id)['has_own_image'], isFalse);
    });

    testWidgets('duplicating, and deleting that can be taken back', (
      tester,
    ) async {
      final id = server.addRecipe(
        'Pfannkuchen',
        mealTypes: ['breakfast'],
        preparation: '1. Teig rühren.',
        ingredients: [('Mehl', '250 g')],
        image: base64Decode(_png),
      );
      await show(tester);
      await tap(tester, find.text('Pfannkuchen'));
      await tap(tester, byKey('recipe menu'));
      await tap(tester, find.text('Duplizieren'));
      expect(find.text('Rezept dupliziert.'), findsOneWidget);
      final copy = server.recipes.last;
      expect(copy['title'], 'Pfannkuchen (Kopie)');
      expect(copy['meal_types'], recipeMealTypes);
      expect((copy['ingredients'] as List).single['name'], 'Mehl');
      expect(copy['preparation'], '1. Teig rühren.');
      expect(server.recipeImages.containsKey(copy['id']), isFalse);

      await tap(tester, byKey('recipe menu'));
      await tap(tester, find.text('Löschen'));
      expect(find.text('Rezept gelöscht.'), findsOneWidget);
      expect(byKey('recipe $id'), findsNothing);
      expect(byKey('recipe ${copy['id']}'), findsOneWidget);
      await tap(tester, find.text('Rückgängig'));
      expect(byKey('recipe $id'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(server.recipes.where((r) => r['id'] == id), hasLength(1));

      await tap(tester, byKey('recipe $id'));
      await tap(tester, byKey('recipe menu'));
      await tap(tester, find.text('Löschen'));
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(server.recipes.where((r) => r['id'] == id), isEmpty);
      expect(byKey('recipe $id'), findsNothing);
    });

    testWidgets('a mirrored recipe is read, not changed here', (tester) async {
      server.addRecipe(
        'Ramen',
        source: 'mealie',
        notes: 'Wärmt im Winter.',
        preparation: '1. Brühe aufkochen.\n2. Nudeln hinein.',
        ingredients: [('Nudeln', '1')],
      );
      await show(tester);
      await tap(tester, find.text('Ramen'));
      expect(find.text('Aus Küche. Geändert wird es dort.'), findsOneWidget);
      // How it is made stands between the ingredients and the notes.
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(top('Nudeln'), lessThan(top('Zubereitung')));
      expect(
        top('Zubereitung'),
        lessThan(top('1. Brühe aufkochen.\n2. Nudeln hinein.')),
      );
      expect(
        top('1. Brühe aufkochen.\n2. Nudeln hinein.'),
        lessThan(top('Wärmt im Winter.')),
      );
      expect(byKey('recipe edit'), findsNothing);
      await tap(tester, byKey('recipe menu'));
      expect(find.text('Duplizieren'), findsOneWidget);
      expect(find.text('Löschen'), findsNothing);
    });

    testWidgets('who may only read the kitchen sees meals and shelves and '
        'puts ingredients on the list only with the shopping list', (
      tester,
    ) async {
      server.addRecipe('Pfannkuchen', ingredients: [('Mehl', '250 g')]);
      server.recipes.single['ingredients'][0]['category'] = 'Backwaren';
      await list(tester, 'Wocheneinkauf');
      await show(tester, access: 'read');
      expect(byKey('recipe add'), findsNothing);
      await tap(tester, find.text('Pfannkuchen'));
      expect(byKey('recipe edit'), findsNothing);
      expect(byKey('recipe menu'), findsNothing);
      expect(find.text('Backwaren'), findsOneWidget);
      expect(find.text('Frühstück'), findsOneWidget);
      expect(byKey('recipe to shopping'), findsOneWidget);
    });

    testWidgets('without the shopping list nothing goes on it', (tester) async {
      server.addRecipe('Pfannkuchen', ingredients: [('Mehl', '250 g')]);
      await list(tester, 'Wocheneinkauf');
      await show(tester, shopping: 'read');
      await tap(tester, find.text('Pfannkuchen'));
      expect(byKey('recipe edit'), findsOneWidget);
      expect(byKey('recipe to shopping'), findsNothing);
    });
  });
}
