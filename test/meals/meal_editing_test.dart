import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/areas/day_keys.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/clock.dart';
import 'package:yuvomi_mobile/core/meals/meals.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/recipes/recipes.dart';
import 'package:yuvomi_mobile/features/meals/meal_form_screen.dart';
import 'package:yuvomi_mobile/features/meals/meals_screen.dart';
import 'package:yuvomi_mobile/features/recipes/recipe_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

Session _session(FakeServer server, String meals, String shopping) => Session(
  server: Uri.parse('https://yuvomi.test'),
  credential: server.credential,
  account: Account(
    user: const SessionUser(
      id: 2,
      username: 'ben',
      displayName: 'Ben',
      avatarColor: '#34C759',
    ),
    modules: {'meals': meals, 'shopping': shopping},
  ),
);

void main() {
  setUpAll(() => initializeDateFormatting('de'));

  final now = DateTime.now();
  final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
  String day(int offset) =>
      dayKey(DateTime(monday.year, monday.month, monday.day + offset));

  test('the suggestions: recipes first, those that begin with it first, '
      'then earlier titles; eight at most', () {
    final recipes = [
      for (final (id, title) in [
        (1, 'Apfelpfannkuchen'),
        (2, 'Pfannkuchen'),
        (3, 'Brot'),
      ])
        Recipe(id: id, title: title),
    ];
    final found = mealSuggestions('pfann', recipes, [
      'Pfannkuchen',
      'Pfannengemüse',
    ]);
    expect(
      [for (final s in found) (s.title, s.recipe?.id)],
      [('Pfannkuchen', 2), ('Apfelpfannkuchen', 1), ('Pfannengemüse', null)],
    );
    expect(mealSuggestions(' ', recipes, const ['X']), isEmpty);
    expect(
      mealSuggestions('a', const [], [for (var i = 0; i < 12; i++) 'a$i']),
      hasLength(8),
    );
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
      String meals = 'write',
      String shopping = 'write',
      Widget? page,
    }) async {
      tester.view
        ..physicalSize = const Size(800, 3200)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // What the last sync read.
      await tester.runAsync(() async {
        final api = ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        );
        final store = AreaStore(db);
        await store.replace(
          mealsArea,
          await readMealRows(api),
          idOf: mealRowId,
        );
        await store.replace(
          recipesArea,
          await readRecipeRows(api),
          idOf: recipeRowId,
        );
        for (final area in [mealsArea, recipesArea]) {
          await db.writeMeta(
            AreaStore.readAtKey(area),
            DateTime.now().toUtc().toIso8601String(),
          );
        }
        await db.writeMeta(mealTypesShownKey, jsonEncode(mealTypes));
        await db.batch((b) {
          b.insertAll(db.members, [
            for (final m in server.members)
              MembersCompanion.insert(
                id: Value(m['id'] as int),
                displayName: m['display_name'] as String,
                avatarColor: m['avatar_color'] as String,
              ),
          ]);
        });
      });
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => page ?? const MealsScreen(),
          ),
          GoRoute(
            path: '/more/recipes/:id',
            builder: (context, state) =>
                RecipeScreen(recipeId: int.parse(state.pathParameters['id']!)),
          ),
          GoRoute(
            path: '/shopping',
            builder: (context, state) => const Text('Einkauf'),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(_session(server, meals, shopping)),
            ),
            databaseProvider.overrideWithValue(db),
            httpClientFactoryProvider.overrideWithValue(() => server.client),
            reminderNotifierProvider.overrideWithValue(FakeNotifier()),
            backgroundJobsProvider.overrideWithValue(FakeJobs()),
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
      await tester.tap(finder.first);
      await settle(tester);
    }

    Future<void> type(WidgetTester tester, String key, String text) async {
      await tester.ensureVisible(byKey(key));
      await tester.enterText(byKey(key), text);
      await settle(tester);
    }

    Map<String, dynamic> meal(int id) =>
        server.meals.firstWhere((m) => m['id'] == id);
    List<Map> ingredientsOf(int id) => (meal(id)['ingredients'] as List).cast();

    testWidgets('an empty meal plans one there, with ingredients and cook', (
      tester,
    ) async {
      await show(tester);
      await tap(tester, byKey('meals slot ${day(2)} lunch'));
      expect(find.text('Mahlzeit hinzufügen'), findsOneWidget);
      await tap(tester, byKey('meal save'));
      expect(find.text('Name ist erforderlich'), findsOneWidget);
      expect(server.meals, isEmpty);

      await type(tester, 'meal title', 'Curry');
      await type(tester, 'meal ingredient name 0', 'Reis');
      await type(tester, 'meal ingredient quantity 0', '200 g');
      await tap(tester, byKey('meal add ingredient'));
      await type(tester, 'meal ingredient name 1', 'Kokosmilch');
      await tap(tester, byKey('meal cook'));
      await tap(tester, find.text('Ada').last);
      await tap(tester, byKey('meal save'));

      expect(find.text('Mahlzeit gespeichert.'), findsOneWidget);
      final saved = server.meals.single;
      expect(saved['date'], day(2));
      expect(saved['meal_type'], 'lunch');
      expect(saved['cook_name'], 'Ada');
      expect(
        [
          for (final i in saved['ingredients'] as List)
            (i['name'], i['quantity']),
        ],
        [('Reis', '200 g'), ('Kokosmilch', null)],
      );
      expect(byKey('meal ${saved['id']}'), findsOneWidget);
    });

    testWidgets('changing one date saves changed ingredients one by one', (
      tester,
    ) async {
      final id = server.addMeal(
        day(1),
        'dinner',
        'Spaghetti',
        ingredients: [
          ('Spaghetti', '500 g'),
          ('Tomaten', null),
          ('Salz', null),
        ],
      );
      final [pasta, tomatoes, salt] = [
        for (final i in ingredientsOf(id)) i['id'] as int,
      ];
      await show(tester);
      await tap(tester, byKey('meal $id'));
      await tap(tester, byKey('meal edit'));
      expect(find.text('Mahlzeit bearbeiten'), findsOneWidget);
      await type(tester, 'meal ingredient quantity 0', '400 g');
      await tap(tester, byKey('meal ingredient remove 1'));
      await tap(tester, byKey('meal add ingredient'));
      await type(tester, 'meal ingredient name 2', 'Basilikum');
      await type(tester, 'meal title', 'Spaghetti Napoli');
      await tap(tester, byKey('meal save'));

      expect(find.text('Mahlzeit aktualisiert.'), findsOneWidget);
      expect(server.queries['PUT /meals/$id'], {'scope': 'single'});
      expect(server.requests, contains('PATCH /meals/ingredients/$pasta'));
      expect(server.requests, contains('DELETE /meals/ingredients/$tomatoes'));
      expect(server.requests, contains('POST /meals/$id/ingredients'));
      // What stayed as it was is not sent.
      expect(
        server.requests,
        isNot(contains('PATCH /meals/ingredients/$salt')),
      );
      expect(meal(id)['title'], 'Spaghetti Napoli');
      expect(
        [for (final i in ingredientsOf(id)) (i['name'], i['quantity'])],
        [('Spaghetti', '400 g'), ('Salz', null), ('Basilikum', null)],
      );
      expect(find.text('Spaghetti Napoli'), findsOneWidget);
    });

    testWidgets('a meal from a recipe keeps reading the recipe\'s ingredients '
        'where they were not touched', (tester) async {
      final recipe = server.addRecipe(
        'Pfannkuchen',
        ingredients: [('Mehl', '250 g'), ('Eier', '3')],
      );
      final id = server.addMeal(
        day(1),
        'breakfast',
        'Pfannkuchen',
        recipe: recipe,
      );
      await show(tester);
      await tap(tester, byKey('meal $id'));
      await tap(tester, byKey('meal edit'));
      expect(
        tester
            .widget<TextField>(byKey('meal ingredient name 0'))
            .controller!
            .text,
        'Mehl',
      );
      await type(tester, 'meal notes', 'Mit Apfelmus');
      await tap(tester, byKey('meal save'));
      expect(meal(id)['notes'], 'Mit Apfelmus');
      expect(ingredientsOf(id), isEmpty);
      expect(server.requests.where((r) => r.contains('/ingredients')), isEmpty);
    });

    testWidgets('a series is changed for every week, with its end', (
      tester,
    ) async {
      final first = server.addMeal(
        day(2),
        'lunch',
        'Suppe',
        recurring: true,
        series: 7,
      );
      final next = server.addMeal(
        day(9),
        'lunch',
        'Suppe',
        recurring: true,
        series: 7,
      );
      await show(tester);
      await tap(tester, byKey('meal $first'));
      await tap(tester, byKey('meal edit'));
      expect(
        find.textContaining('Diese Mahlzeit wiederholt sich wöchentlich'),
        findsOneWidget,
      );
      await tap(tester, byKey('meal scope series'));
      await type(tester, 'meal title', 'Linsensuppe');
      await type(tester, 'meal ingredient name 0', 'Linsen');
      await tap(tester, byKey('meal save'));
      expect(server.queries['PUT /meals/$first'], {'scope': 'series'});
      for (final id in [first, next]) {
        expect(meal(id)['title'], 'Linsensuppe');
        expect([for (final i in ingredientsOf(id)) i['name']], ['Linsen']);
      }
    });

    testWidgets('one meal is deleted after "Undo" had its time', (
      tester,
    ) async {
      final id = server.addMeal(day(1), 'dinner', 'Spaghetti');
      await show(tester);
      await tap(tester, byKey('meal $id'));
      await tap(tester, byKey('meal edit'));
      await tap(tester, byKey('meal delete'));
      expect(find.text('Mahlzeit gelöscht.'), findsOneWidget);
      expect(byKey('meal $id'), findsNothing);
      await tap(tester, find.text('Rückgängig'));
      expect(byKey('meal $id'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(server.meals, hasLength(1));

      await tap(tester, byKey('meal $id'));
      await tap(tester, byKey('meal edit'));
      await tap(tester, byKey('meal delete'));
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(server.meals, isEmpty);
      expect(server.queries['DELETE /meals/$id'], {'scope': 'single'});
      expect(byKey('meal $id'), findsNothing);
    });

    testWidgets('a series asks what to delete; "this and all following" '
        'ends it', (tester) async {
      final first = server.addMeal(day(2), 'lunch', 'Suppe', recurring: true);
      server.addMeal(day(9), 'lunch', 'Suppe', recurring: true);
      await show(tester);
      await tap(tester, byKey('meal $first'));
      await tap(tester, byKey('meal edit'));
      await tap(tester, byKey('meal delete'));
      expect(find.text('Wiederkehrende Mahlzeit löschen'), findsOneWidget);
      await tap(tester, byKey('meal delete future'));
      expect(find.text('Serie ab diesem Datum beendet.'), findsOneWidget);
      expect(server.queries['DELETE /meals/$first'], {'scope': 'future'});
      expect(server.meals, isEmpty);
      expect(byKey('meal $first'), findsNothing);
    });

    testWidgets('a meal goes on the list chosen and comes off with "Undo"', (
      tester,
    ) async {
      await list(tester, 'Markt');
      final shop = await list(tester, 'Wocheneinkauf');
      final id = server.addMeal(
        day(1),
        'dinner',
        'Spaghetti',
        ingredients: [('Spaghetti', '500 g'), ('Tomaten', null)],
      );
      server.addItem(shop, 'Tomaten');
      await show(tester);
      await tap(tester, byKey('meal $id'));
      await tap(tester, byKey('meal to shopping'));
      await tap(tester, byKey('meals list $shop'));
      expect(
        find.text(
          '1 Zutat auf Wocheneinkauf übernommen. 1 stand schon darauf.',
        ),
        findsOneWidget,
      );
      expect(
        server.items.values.where((i) => i['name'] == 'Spaghetti'),
        hasLength(1),
      );
      expect(find.text('2 Zutaten ✓'), findsOneWidget);
      await tap(tester, find.text('Rückgängig'));
      expect(find.text('Von der Einkaufsliste entfernt.'), findsOneWidget);
      expect(
        server.items.values.where((i) => i['name'] == 'Spaghetti'),
        isEmpty,
      );
      expect(find.text('2 Zutaten'), findsOneWidget);
    });

    testWidgets('a meal of nothing but the usual puts nothing on the list', (
      tester,
    ) async {
      server.addUsual('Salz');
      await list(tester, 'Wocheneinkauf');
      final id = server.addMeal(
        day(1),
        'dinner',
        'Ei',
        ingredients: [('Salz', null)],
      );
      await show(tester);
      await tap(tester, byKey('meal $id'));
      await tap(tester, byKey('meal to shopping'));
      expect(
        find.text(
          'Nichts zu übernehmen: Was noch offen ist, ist meist zu Hause.',
        ),
        findsOneWidget,
      );
      expect(server.items, isEmpty);
    });

    testWidgets('an amount on the list goes up and back with "Undo"', (
      tester,
    ) async {
      final shop = await list(tester, 'Wocheneinkauf');
      final id = server.addMeal(
        day(1),
        'dinner',
        'Pfannkuchen',
        ingredients: [('Mehl', '250 g')],
      );
      final flour = server.addItem(shop, 'Mehl');
      server.items[flour]!['quantity'] = '500 g';
      await show(tester);
      await tap(tester, byKey('meal $id'));
      await tap(tester, byKey('meal to shopping'));
      expect(
        find.text('Schon auf der Liste, Menge erhöht: 1.'),
        findsOneWidget,
      );
      expect(server.items[flour]!['quantity'], '750 g');
      await tap(tester, find.text('Rückgängig'));
      expect(
        find.text('Mengen auf der Einkaufsliste zurückgesetzt.'),
        findsOneWidget,
      );
      expect(server.items[flour]!['quantity'], '500 g');
    });

    testWidgets('an older server leaves the amount on the list', (
      tester,
    ) async {
      server.raisesAmounts = false;
      final shop = await list(tester, 'Wocheneinkauf');
      final id = server.addMeal(
        day(1),
        'dinner',
        'Pfannkuchen',
        ingredients: [('Mehl', '250 g')],
      );
      server.addItem(shop, 'Mehl');
      await show(tester);
      await tap(tester, byKey('meal $id'));
      await tap(tester, byKey('meal to shopping'));
      expect(
        find.text('Alle Zutaten stehen schon auf der Liste.'),
        findsOneWidget,
      );
    });

    testWidgets('the week shown goes on the list from the menu', (
      tester,
    ) async {
      final shop = await list(tester, 'Wocheneinkauf');
      server
        ..addMeal(
          day(1),
          'dinner',
          'Spaghetti',
          ingredients: [('Nudeln', null)],
        )
        ..addMeal(day(8), 'dinner', 'Curry', ingredients: [('Reis', null)]);
      await show(tester);
      await tap(tester, byKey('meals next'));
      await tap(tester, find.byTooltip('Mehr'));
      await tap(tester, find.text('Woche auf die Einkaufsliste'));
      expect(
        find.text('1 Zutat auf Wocheneinkauf übernommen.'),
        findsOneWidget,
      );
      expect([for (final i in server.items.values) i['name']], ['Reis']);
      expect(server.items.values.single['list_id'], shop);
    });

    testWidgets('a recipe is planned with the servings chosen', (tester) async {
      final recipe = server.addRecipe(
        'Pfannkuchen',
        ingredients: [('Mehl', '250 g'), ('Eier', '3')],
        servings: 4,
        mealTypes: ['breakfast'],
      );
      await show(tester, page: RecipeScreen(recipeId: recipe));
      await tap(tester, byKey('recipe servings more'));
      await tap(tester, byKey('recipe servings more'));
      await tap(tester, byKey('recipe menu'));
      await tap(tester, byKey('recipe plan'));
      expect(find.text('Pfannkuchen einplanen'), findsOneWidget);
      // The one meal the recipe is for.
      expect(
        tester.widget<ChoiceChip>(byKey('recipe plan type breakfast')).selected,
        isTrue,
      );
      await tap(tester, byKey('recipe plan save'));
      final planned = server.meals.single;
      expect(planned['date'], dayKey(now));
      expect(planned['meal_type'], 'breakfast');
      expect(planned['recipe_id'], recipe);
      expect(
        [
          for (final i in planned['ingredients'] as List)
            (i['name'], i['quantity']),
        ],
        [('Mehl', '375 g'), ('Eier', '4,5')],
      );
      expect(
        find.text('Pfannkuchen für ${numericDate(now)} eingeplant.'),
        findsOneWidget,
      );
    });

    testWidgets('typing offers recipes and earlier titles; a recipe fills '
        'the form', (tester) async {
      server
        ..addRecipe('Pfannkuchen', ingredients: [('Mehl', '250 g')])
        ..addMeal(day(-7), 'lunch', 'Pflaumenkuchen');
      await show(tester);
      await tap(tester, byKey('meals add'));
      await type(tester, 'meal title', 'Pf');
      await tester.pump(const Duration(milliseconds: 300));
      await settle(tester);
      expect(
        find.descendant(
          of: byKey('meal suggestion 0'),
          matching: find.text('Rezept'),
        ),
        findsOneWidget,
      );
      expect(find.text('Pflaumenkuchen'), findsOneWidget);
      await tap(tester, byKey('meal suggestion 0'));
      expect(
        tester
            .widget<TextField>(byKey('meal ingredient name 0'))
            .controller!
            .text,
        'Mehl',
      );
      await tap(tester, byKey('meal save'));
      expect(server.meals.last['recipe_id'], isNotNull);
      expect(server.meals.last['title'], 'Pfannkuchen');
    });

    testWidgets('offline the form stays and says so', (tester) async {
      await show(tester);
      server.offline = true;
      await tap(tester, byKey('meals add'));
      await type(tester, 'meal title', 'Curry');
      await tap(tester, byKey('meal save'));
      expect(
        tester.widget<Text>(byKey('meal failure')).data,
        'Das geht nur mit Verbindung.',
      );
      expect(find.text('Mahlzeit hinzufügen'), findsOneWidget);
    });

    testWidgets('reading only: nothing to plan, change or put on a list', (
      tester,
    ) async {
      await list(tester, 'Wocheneinkauf');
      final id = server.addMeal(
        day(1),
        'dinner',
        'Spaghetti',
        ingredients: [('Nudeln', null)],
      );
      await show(tester, meals: 'read');
      expect(byKey('meals add'), findsNothing);
      await tap(tester, byKey('meals slot ${day(2)} lunch'));
      expect(find.text('Mahlzeit hinzufügen'), findsNothing);
      await tap(tester, byKey('meal $id'));
      expect(byKey('meal edit'), findsNothing);
      expect(byKey('meal to shopping'), findsNothing);
    });

    testWidgets('without the shopping list a meal is changed but not put '
        'on one', (tester) async {
      await list(tester, 'Wocheneinkauf');
      final id = server.addMeal(
        day(1),
        'dinner',
        'Spaghetti',
        ingredients: [('Nudeln', null)],
      );
      await show(tester, shopping: 'read');
      await tap(tester, byKey('meal $id'));
      expect(byKey('meal edit'), findsOneWidget);
      expect(byKey('meal to shopping'), findsNothing);
    });

    group('random plan', () {
      Future<void> openDialog(WidgetTester tester) async {
        await tap(tester, find.byTooltip('Mehr'));
        await tap(tester, find.text('Plan zufällig füllen'));
      }

      String preview(WidgetTester tester) =>
          tester.widget<Text>(byKey('meals random preview')).data!;

      testWidgets('fills the free meals of the week with fitting recipes', (
        tester,
      ) async {
        server
          ..addRecipe('Pfannkuchen', mealTypes: ['breakfast'])
          ..addRecipe(
            'Curry',
            mealTypes: ['lunch', 'dinner'],
            ingredients: [('Reis', '200 g')],
          );
        final kept = server.addMeal(day(1), 'lunch', 'Reste');
        await show(tester);
        await openDialog(tester);
        expect(find.text('Essensplan zufällig füllen'), findsOneWidget);
        // Seven breakfasts, six lunches, seven dinners; no snack fits.
        expect(preview(tester), 'Füllt 20 freie Mahlzeiten.');
        await tap(tester, byKey('meals random run'));

        expect(find.text('20 Mahlzeiten geplant.'), findsOneWidget);
        final sent = server.applyPlanBodies.single;
        expect(sent['replace_existing'], false);
        final curry = (sent['assignments'] as List).cast<Map>().firstWhere(
          (a) => a['title'] == 'Curry',
        );
        expect(curry['ingredients'], [
          {'name': 'Reis', 'quantity': '200 g', 'category': 'Sonstiges'},
        ]);
        expect(meal(kept)['title'], 'Reste');
        expect(
          server.meals.where(
            (m) => m['date'] == day(1) && m['meal_type'] == 'lunch',
          ),
          hasLength(1),
        );
        expect(server.meals, hasLength(21));
      });

      testWidgets('replacing says how many go; they are gone after', (
        tester,
      ) async {
        server.addRecipe('Curry', mealTypes: ['dinner']);
        final old = server.addMeal(day(2), 'dinner', 'Reste');
        await show(tester);
        await openDialog(tester);
        expect(preview(tester), 'Füllt 6 freie Mahlzeiten.');
        await tap(tester, byKey('meals random replace'));
        expect(
          preview(tester),
          'Füllt 7 freie Mahlzeiten. Überschreibt 1 bestehende.',
        );
        await tap(tester, byKey('meals random run'));
        expect(find.text('7 Mahlzeiten geplant.'), findsOneWidget);
        expect(server.meals.where((m) => m['id'] == old), isEmpty);
        expect(server.applyPlanBodies.single['replace_existing'], true);
      });

      testWidgets('without fitting recipes nothing can be filled', (
        tester,
      ) async {
        await show(tester);
        await openDialog(tester);
        expect(
          preview(tester),
          'Für die aktuelle Woche sind keine passenden Rezepte verfügbar.',
        );
        expect(
          tester.widget<FilledButton>(byKey('meals random run')).onPressed,
          isNull,
        );
      });

      testWidgets('offline it says so and plans nothing', (tester) async {
        server.addRecipe('Curry', mealTypes: ['dinner']);
        await show(tester);
        server.offline = true;
        await openDialog(tester);
        await tap(tester, byKey('meals random run'));
        expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
        expect(server.meals, isEmpty);
      });

      testWidgets('reading only, the menu has no random plan', (tester) async {
        await show(tester, meals: 'read');
        await tap(tester, find.byTooltip('Mehr'));
        expect(find.text('Plan zufällig füllen'), findsNothing);
      });
    });

    group('save as recipe', () {
      Future<int> openRisotto(
        WidgetTester tester, {
        String meals = 'write',
      }) async {
        final id = server.addMeal(
          day(1),
          'dinner',
          'Kürbisrisotto',
          ingredients: [('Hokkaido', '1'), ('Risottoreis', '300 g')],
        );
        await show(tester, meals: meals);
        await tap(tester, byKey('meal $id'));
        await tap(tester, byKey('meal edit'));
        await tap(tester, byKey('meal more'));
        return id;
      }

      testWidgets('makes a recipe of the meal and chooses it', (tester) async {
        final id = await openRisotto(tester);
        await type(tester, 'meal notes', 'Parmesan zum Schluss');
        await tap(tester, byKey('meal save as recipe'));

        expect(find.text('Rezept gespeichert.'), findsOneWidget);
        final recipe = server.recipes.single;
        expect(recipe['title'], 'Kürbisrisotto');
        expect(recipe['notes'], 'Parmesan zum Schluss');
        expect(recipe['meal_types'], mealTypes);
        expect(
          [
            for (final i in recipe['ingredients'] as List)
              (i['name'], i['quantity']),
          ],
          [('Hokkaido', '1'), ('Risottoreis', '300 g')],
        );
        expect(
          find.descendant(
            of: byKey('meal recipe'),
            matching: find.text('Kürbisrisotto'),
          ),
          findsOneWidget,
        );
        // The meal is not changed before it is saved.
        expect(meal(id)['recipe_id'], isNull);

        await tap(tester, byKey('meal save'));
        expect(meal(id)['recipe_id'], recipe['id']);
      });

      testWidgets('asks for a title and needs a connection', (tester) async {
        await openRisotto(tester);
        await type(tester, 'meal title', '');
        await tap(tester, byKey('meal save as recipe'));
        expect(find.text('Name ist erforderlich'), findsOneWidget);
        expect(server.recipes, isEmpty);

        await type(tester, 'meal title', 'Kürbisrisotto');
        server.offline = true;
        await tap(tester, byKey('meal save as recipe'));
        expect(server.recipes, isEmpty);
        expect(byKey('meal recipe'), findsNothing);
        expect(find.textContaining('Verbindung'), findsWidgets);
      });

      testWidgets('is not offered to whoever only reads recipes', (
        tester,
      ) async {
        final id = server.addMeal(day(1), 'dinner', 'Kürbisrisotto');
        await show(tester, meals: 'read');
        await tap(tester, byKey('meal $id'));
        expect(byKey('meal edit'), findsNothing);
        expect(byKey('meal save as recipe'), findsNothing);
      });
    });
  });
}
