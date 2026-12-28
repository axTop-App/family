import 'dart:convert';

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
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/meals/meals_screen.dart';
import 'package:yuvomi_mobile/features/recipes/recipe_screen.dart';
import 'package:yuvomi_mobile/features/recipes/recipes_screen.dart';
import 'package:yuvomi_mobile/features/today/today_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

Session _session(FakeServer server, {String meals = 'read'}) => Session(
  server: Uri.parse('https://yuvomi.test'),
  credential: server.credential,
  account: Account(
    user: const SessionUser(
      id: 2,
      username: 'ben',
      displayName: 'Ben',
      avatarColor: '#34C759',
    ),
    modules: {'meals': meals, 'shopping': 'write'},
  ),
);

/// Monday of the week with [day] in it.
DateTime _monday(DateTime day) =>
    DateTime(day.year, day.month, day.day - (day.weekday - 1));

void main() {
  setUpAll(() => initializeDateFormatting('de'));

  final now = DateTime.now();
  final monday = _monday(now);
  String day(int offset) =>
      dayKey(DateTime(monday.year, monday.month, monday.day + offset));
  final today = dayKey(now);

  group('the rows', () {
    test('a week as the server describes it', () {
      final week = mealWeekOf(
        mealRows({
          'weekStart': '2026-12-14',
          'weekEnd': '2026-12-20',
          'data': [
            {
              'id': 3,
              'date': '2026-12-15',
              'meal_type': 'dinner',
              'title': 'Suppe',
              'recurrence_template_id': 1,
              'recurrence_end_date': '2027-01-31',
              'ingredients': [],
            },
            {
              'id': 2,
              'date': '2026-12-15',
              'meal_type': 'breakfast',
              'title': 'Pfannkuchen',
              'recipe_id': 7,
              'recipe_has_own_image': 1,
              'recipe_ingredient_count': 5,
              'ingredients': [],
            },
            {
              'id': 1,
              'date': '2026-12-14',
              'meal_type': 'lunch',
              'title': 'Spaghetti',
              'cook_user_id': 2,
              'cook_name': 'Ben',
              'ingredients': [
                {'id': 1, 'name': 'Nudeln', 'on_shopping_list': 1},
                {'id': 2, 'name': ' '},
              ],
            },
          ],
        }),
      )!;
      expect(week.start, '2026-12-14');
      expect(week.days.first, DateTime.utc(2026, 12, 14));
      expect(week.days.last, DateTime.utc(2026, 12, 20));
      expect([for (final m in week.meals) m.id], [1, 2, 3]);
      final spaghetti = week.at('2026-12-14', 'lunch').single;
      expect(spaghetti.cookName, 'Ben');
      expect(spaghetti.ingredientCount, 1);
      expect(spaghetti.ingredients.single.onList, isTrue);
      final pancakes = week.at('2026-12-15', 'breakfast').single;
      expect(pancakes.ingredientCount, 5);
      expect(pancakes.recipeOwnImage, isTrue);
      final soup = week.at('2026-12-15', 'dinner').single;
      expect(soup.recurring, isTrue);
      expect(soup.repeatUntil, '2027-01-31');
      expect(week.recipes, {7});
      expect(mealWeekOf(const []), isNull);
    });

    test('the meals the household shows, and its names', () {
      expect(mealTypesShown(null), mealTypes);
      expect(mealTypesShown('["snack","breakfast","brunch"]'), [
        'breakfast',
        'snack',
      ]);
      expect(mealTypesShown('kaputt'), mealTypes);
      expect(mealTypeNames('{"breakfast":" Zmorge ","lunch":""}'), {
        'breakfast': 'Zmorge',
      });
    });
  });

  test('a sync keeps the current week and the meals the household shows; '
      'without the kitchen it forgets them', () async {
    final server = FakeServer()..userId = 2;
    server
      ..addMeal(today, 'dinner', 'Spaghetti')
      ..visibleMealTypes = ['lunch', 'dinner']
      ..mealTypeNames = {'dinner': 'Znacht'};
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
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
    final week = mealWeekOf(await AreaStore(db).read(mealsArea))!;
    expect(week.start, day(0));
    expect(week.meals.single.title, 'Spaghetti');
    expect(mealTypesShown(await db.readMeta(mealTypesShownKey)), [
      'lunch',
      'dinner',
    ]);
    expect(mealTypeNames(await db.readMeta(mealTypeNamesKey)), {
      'dinner': 'Znacht',
    });

    engine.readableModules = const {};
    await engine.run(fresh: true);
    expect(await AreaStore(db).read(mealsArea), isEmpty);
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

    Future<void> show(
      WidgetTester tester, {
      Widget page = const MealsScreen(),
      String meals = 'read',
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
        await db.writeMeta(
          mealTypesShownKey,
          jsonEncode(server.visibleMealTypes),
        );
        await db.writeMeta(mealTypeNamesKey, jsonEncode(server.mealTypeNames));
      });
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (context, state) => page),
          GoRoute(
            path: '/more/meals',
            builder: (context, state) => const MealsScreen(),
          ),
          GoRoute(
            path: '/more/recipes/:id',
            builder: (context, state) =>
                RecipeScreen(recipeId: int.parse(state.pathParameters['id']!)),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(_session(server, meals: meals)),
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
    Finder inside(String key, Finder matching) =>
        find.descendant(of: byKey(key), matching: matching);
    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await settle(tester);
    }

    testWidgets('the week by day, with the household\'s meals and names; '
        'a meal opens to read', (tester) async {
      final recipe = server.addRecipe(
        'Pfannkuchen',
        ingredients: [('Mehl', '250 g'), ('Eier', '3')],
      );
      final spaghetti = server.addMeal(
        today,
        'dinner',
        'Spaghetti',
        cook: 2,
        cookName: 'Ben',
        notes: 'Mit Parmesan',
        ingredients: [('Spaghetti', '500 g'), ('Tomaten', null)],
        onList: true,
      );
      final pancakes = server.addMeal(
        day(1),
        'breakfast',
        'Pfannkuchen',
        recipe: recipe,
      );
      server.addMeal(day(2), 'snack', 'Apfel');
      server
        ..visibleMealTypes = ['breakfast', 'lunch', 'dinner']
        ..mealTypeNames = {'dinner': 'Znacht'};
      await show(tester);

      final days = [
        for (var i = 0; i < 7; i++)
          DateTime(monday.year, monday.month, monday.day + i),
      ];
      expect(
        tester.widget<Text>(byKey('meals range')).data,
        '${numericDayMonth(days.first)} - ${numericDayMonth(days.last)}',
      );
      expect(inside('meals day $today', find.text('Heute')), findsOneWidget);
      // Snacks are not shown by the household.
      expect(find.text('Apfel'), findsNothing);
      expect(find.text('Snack'), findsNothing);
      expect(inside('meals day $today', find.text('Znacht')), findsOneWidget);
      // On a Tuesday the pancakes are today's.
      expect(
        inside('meals day $today', find.text('–')),
        findsNWidgets(today == day(1) ? 1 : 2),
      );
      expect(
        inside('meal $spaghetti', find.text('2 Zutaten ✓')),
        findsOneWidget,
      );
      expect(inside('meal $spaghetti', find.text('Ben')), findsOneWidget);
      expect(inside('meal $pancakes', find.text('2 Zutaten')), findsOneWidget);

      await tap(tester, byKey('meal $spaghetti'));
      expect(find.text('Kocht'), findsOneWidget);
      expect(find.text('Mit Parmesan'), findsOneWidget);
      expect(find.text('500 g · Spaghetti'), findsOneWidget);
      expect(find.text('Tomaten'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);

      await tap(tester, byKey('meal $pancakes'));
      expect(find.text('250 g · Mehl'), findsOneWidget);
      // As wide as a sheet gets on this screen, not as its text.
      expect(tester.getSize(find.byType(MealDetails)).width, 640);
      expect(find.text('Gespeichertes Rezept'), findsOneWidget);
      await tap(tester, byKey('meal recipe'));
      expect(byKey('recipe quantity 0'), findsOneWidget);
    });

    testWidgets('another week is read when shown and not kept; offline it '
        'says so', (tester) async {
      server.addMeal(day(7), 'lunch', 'Suppe', recurring: true);
      await show(tester);
      expect(
        find.text('Für diese Woche ist noch nichts geplant'),
        findsOneWidget,
      );
      expect(byKey('meals today'), findsNothing);

      final before = server.requests.where((r) => r == 'GET /meals').length;
      await tap(tester, byKey('meals next'));
      expect(
        server.requests.where((r) => r == 'GET /meals').length,
        before + 1,
      );
      expect(byKey('meals day ${day(7)}'), findsOneWidget);
      expect(find.text('Suppe'), findsOneWidget);
      expect(
        inside('meals day ${day(7)}', find.text('Mittagessen')),
        findsOneWidget,
      );
      final held = mealWeekOf(
        await tester.runAsync(() => AreaStore(db).read(mealsArea)) ?? const [],
      )!;
      expect(held.start, day(0));
      expect(held.meals, isEmpty);

      await tap(tester, byKey('meals today'));
      expect(find.text('Suppe'), findsNothing);
      expect(byKey('meals day ${day(0)}'), findsOneWidget);

      server.offline = true;
      await tap(tester, byKey('meals previous'));
      expect(
        find.text('Essensplan konnte nicht geladen werden.'),
        findsOneWidget,
      );
      String at(int offset) => numericDayMonth(
        DateTime(monday.year, monday.month, monday.day + offset),
      );
      expect(
        tester.widget<Text>(byKey('meals range')).data,
        '${at(-7)} - ${at(-1)}',
      );
      server.offline = false;
      await tap(tester, byKey('meals retry'));
      expect(byKey('meals day ${day(-7)}'), findsOneWidget);
    });

    testWidgets('"Today" shows what is eaten today and opens the plan', (
      tester,
    ) async {
      final meal = server.addMeal(
        today,
        'dinner',
        'Spaghetti',
        cook: 2,
        cookName: 'Ben',
      );
      server.addMeal(day(0) == today ? day(1) : day(0), 'lunch', 'Morgen');
      await show(tester, page: const TodayScreen());
      expect(byKey('today meal $meal'), findsOneWidget);
      expect(find.text('Abendessen · Kocht: Ben'), findsOneWidget);
      expect(find.text('Morgen'), findsNothing);
      await tap(tester, byKey('today meal $meal'));
      expect(byKey('meals day $today'), findsOneWidget);
    });

    testWidgets('a recipe planned this week says so, unless every one is', (
      tester,
    ) async {
      final planned = server.addRecipe('Pfannkuchen');
      final other = server.addRecipe('Brot');
      server.addMeal(today, 'breakfast', 'Pfannkuchen', recipe: planned);
      await show(tester, page: const RecipesScreen());
      expect(
        inside('recipe $planned', find.text('0 Zutaten · Diese Woche geplant')),
        findsOneWidget,
      );
      expect(inside('recipe $other', find.text('0 Zutaten')), findsOneWidget);
    });

    testWidgets('the kitchen has the meal plan of the app, with its parts '
        'to choose', (tester) async {
      await show(tester, page: const MealsScreen(kitchen: true));
      expect(byKey('meals range'), findsOneWidget);
      for (final part in ['meals', 'recipes', 'shopping']) {
        expect(byKey('kitchen part $part'), findsOneWidget);
      }
      expect(byKey('kitchen part pantry'), findsNothing);
    });

    testWidgets('outside the kitchen, no parts to choose', (tester) async {
      await show(tester);
      expect(byKey('meals range'), findsOneWidget);
      expect(byKey('kitchen part meals'), findsNothing);
    });

    group('the meals of the household', () {
      Future<void> open(WidgetTester tester) async {
        await show(tester);
        await tap(tester, find.byTooltip('Mehr'));
        await tap(tester, find.text('Mahlzeiten anpassen'));
        expect(find.text('Sichtbare Mahlzeiten'), findsOneWidget);
      }

      bool on(WidgetTester tester, String type) =>
          tester.widget<SwitchListTile>(byKey('meal shown $type')).value;

      Future<String?> meta(WidgetTester tester, String key) =>
          tester.runAsync<String?>(() => db.readMeta(key));

      testWidgets('a meal is hidden at once, also by a reader of the plan, '
          'and the plan follows', (tester) async {
        server.addMeal(today, 'snack', 'Apfel');
        await open(tester);
        expect(on(tester, 'snack'), isTrue);

        await tap(tester, byKey('meal shown snack'));

        expect(server.visibleMealTypes, ['breakfast', 'lunch', 'dinner']);
        expect(find.text('Essensplan-Einstellungen gespeichert.'), findsOne);
        expect(on(tester, 'snack'), isFalse);
        expect(mealTypesShown(await meta(tester, mealTypesShownKey)), [
          'breakfast',
          'lunch',
          'dinner',
        ]);
        await tester.binding.handlePopRoute();
        await settle(tester);
        expect(find.text('Apfel'), findsNothing);
      });

      testWidgets('the last meal stays on', (tester) async {
        server.visibleMealTypes = ['dinner'];
        await open(tester);

        await tap(tester, byKey('meal shown dinner'));

        expect(
          find.text('Mindestens ein Mahlzeit-Typ muss aktiv sein.'),
          findsOneWidget,
        );
        expect(on(tester, 'dinner'), isTrue);
        expect(server.visibleMealTypes, ['dinner']);
      });

      testWidgets('own names are saved all four at once, and the plan uses '
          'them', (tester) async {
        server.mealTypeNames = {'breakfast': 'Zmorge'};
        await open(tester);
        expect(
          tester
              .widget<TextField>(byKey('meal name breakfast'))
              .controller!
              .text,
          'Zmorge',
        );
        expect(
          tester.widget<FilledButton>(byKey('meal names save')).onPressed,
          isNull,
        );

        await tester.enterText(byKey('meal name breakfast'), '');
        await tester.enterText(byKey('meal name dinner'), '  Abendbrot ');
        await tester.pump();
        await tap(tester, byKey('meal names save'));

        expect(server.mealTypeNames, {'dinner': 'Abendbrot'});
        expect(find.text('Namen gespeichert.'), findsOneWidget);
        expect(mealTypeNames(await meta(tester, mealTypeNamesKey)), {
          'dinner': 'Abendbrot',
        });
        expect(
          tester.widget<TextField>(byKey('meal name dinner')).controller!.text,
          'Abendbrot',
        );
        await tester.binding.handlePopRoute();
        await settle(tester);
        expect(
          inside('meals day $today', find.text('Abendbrot')),
          findsOneWidget,
        );
      });

      testWidgets('without a connection the switch goes back and says why', (
        tester,
      ) async {
        await open(tester);
        server.offline = true;

        await tap(tester, byKey('meal shown lunch'));

        expect(
          find.text('Das geht nur mit Verbindung zum Server.'),
          findsOneWidget,
        );
        expect(on(tester, 'lunch'), isTrue);
        expect(server.visibleMealTypes, contains('lunch'));
      });

      testWidgets('names not saved are asked about on leaving', (tester) async {
        await open(tester);
        await tester.enterText(byKey('meal name lunch'), 'Zmittag');
        await tester.pump();

        await tester.binding.handlePopRoute();
        await settle(tester);
        expect(find.text('Eingaben verwerfen?'), findsOneWidget);
        await tap(tester, find.text('Verwerfen'));

        expect(find.text('Sichtbare Mahlzeiten'), findsNothing);
        expect(server.mealTypeNames, isEmpty);
      });
    });
  });
}
