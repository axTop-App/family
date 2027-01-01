import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/areas/day_keys.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/health/health.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/recipes/plain_number.dart';
import 'package:yuvomi_mobile/core/recipes/recipes.dart';
import 'package:yuvomi_mobile/core/time/household_time.dart';
import 'package:yuvomi_mobile/features/recipes/recipe_form_screen.dart';
import 'package:yuvomi_mobile/features/recipes/recipe_screen.dart';
import 'package:yuvomi_mobile/features/recipes/recipes_providers.dart';
import 'package:yuvomi_mobile/features/recipes/recipes_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/l10n/app_localizations_de.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg==';
const _page = 'https://kochen.test/pfannkuchen';

void main() {
  setUpAll(() => initializeDateFormatting('de'));

  group('numbers', () {
    test('point and comma both part the decimals; what may group is none', () {
      expect(plainNumber('1,5', 'de'), 1.5);
      expect(plainNumber(' 1.5 ', 'de'), 1.5);
      expect(plainNumber('0', 'de'), 0);
      expect(plainNumber('1.200', 'de'), isNull);
      expect(plainNumber('1,234', 'de'), 1.234);
      expect(plainNumber('1,200', 'en'), isNull);
      expect(plainNumber('1.234', 'en'), 1.234);
      for (final none in ['', '-1', '1,', ',5', 'viel', '1.2.3', '1e3']) {
        expect(plainNumber(none, 'de'), isNull, reason: none);
      }
    });

    test('a value is read again as it is shown', () {
      for (final locale in ['de', 'en']) {
        for (final num value in [0, 12, 1234.5, 12.345, 0.03]) {
          expect(
            plainNumber(plainNumberText(value, locale), locale),
            value,
            reason: '$value $locale',
          );
        }
      }
      expect(plainNumberText(null, 'de'), '');
      expect(plainNumberText(1234.5, 'de'), '1234,5');
    });
  });

  test('a recipe with values, groups and what the pantry has', () {
    final recipe = Recipe.of({
      'id': 1,
      'title': 'Ramen',
      'nutrition_energy_kcal': 512.5,
      'nutrition_salt_g': 0,
      'nutrition_fat_g': null,
      'cookability': {
        'status': 'missing',
        'in_stock_count': 1,
        'out_of_stock_count': 1,
        'unknown_count': 2,
      },
      'ingredients': [
        {
          'id': 5,
          'name': 'Nudeln',
          'group_title': 'Suppe',
          'pantry_product_id': 3,
          'pantry_stock_status': 'out_of_stock',
        },
        {'id': 6, 'name': 'Ei', 'pantry_stock_status': 'in_stock'},
        {'id': 7, 'name': 'Salz', 'pantry_stock_status': 'unknown'},
      ],
    })!;
    // 0 is a statement, null is none.
    expect(recipe.nutrition, {'energy_kcal': 512.5, 'salt_g': 0});
    expect(recipe.cookability!.ready, isFalse);
    expect(recipe.cookability!.confirmed, isTrue);
    expect(recipe.cookability!.unknown, 2);
    expect(recipe.ingredients.map((i) => i.groupTitle), ['Suppe', null, null]);
    expect(recipe.ingredients.map((i) => i.stock), [
      IngredientStock.outOfStock,
      IngredientStock.inStock,
      null,
    ]);
    // An older server says nothing of it.
    final old = Recipe.of({'id': 1, 'title': 'Ramen'})!;
    expect(old.cookability, isNull);
    expect(old.nutrition, isEmpty);
  });

  test('what the row says of the pantry', () {
    final l = AppLocalizationsDe();
    Recipe with_(String status, int there, int gone, int unknown) => Recipe(
      id: 1,
      title: 'R',
      cookability: Cookability(
        status: status,
        inStock: there,
        outOfStock: gone,
        unknown: unknown,
      ),
    );
    expect(recipeStockText(l, with_('ready', 2, 0, 0)), 'Kochbar');
    expect(recipeStockText(l, with_('missing', 1, 2, 3)), 'Aufgebraucht: 2');
    expect(
      recipeStockText(l, with_('unknown', 1, 0, 3)),
      'Bestand unbekannt: 3',
    );
    // Nothing linked: nothing to say, above all not "out of stock".
    expect(recipeStockText(l, with_('unknown', 0, 0, 3)), isNull);
    expect(recipeStockText(l, const Recipe(id: 1, title: 'R')), isNull);
  });

  test('why a page gave no recipe', () {
    final l = AppLocalizationsDe();
    String text(ApiErrorKind kind, {String? reason, int? code}) =>
        recipeImportFailureText(
          l,
          RecipeImportException(
            recipeImportFailureOf(
              ApiException(kind, reason: reason, statusCode: code),
            ),
            status: 404,
          ),
        );
    // Also where the server answers 5xx, as it stands for the page.
    expect(
      text(
        ApiErrorKind.server,
        reason: 'recipes_import_http_status',
        code: 502,
      ),
      'Die Webseite hat mit HTTP 404 geantwortet.',
    );
    expect(
      text(ApiErrorKind.server, reason: 'recipes_import_timeout', code: 504),
      'Die Webseite hat zu lange nicht geantwortet.',
    );
    expect(
      text(
        ApiErrorKind.server,
        reason: 'recipes_import_unreachable',
        code: 502,
      ),
      'Die Webseite konnte nicht erreicht werden.',
    );
    expect(
      text(ApiErrorKind.rejected, reason: 'recipes_import_blocked', code: 400),
      contains('privates oder gesperrtes Netzwerk'),
    );
    expect(
      text(ApiErrorKind.rejected, reason: 'recipes_import_not_html', code: 422),
      'Diese Seite ist kein HTML-Dokument.',
    );
    expect(
      text(
        ApiErrorKind.rejected,
        reason: 'recipes_import_too_large',
        code: 422,
      ),
      'Diese Seite ist zum Importieren zu groß.',
    );
    expect(
      text(ApiErrorKind.rateLimited, code: 429),
      'Zu viele Importe hintereinander. Warte ein paar Minuten.',
    );
    expect(
      text(ApiErrorKind.network),
      'Keine Verbindung zum Server. Ohne Netz lässt sich kein Rezept laden.',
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

    Future<void> show(
      WidgetTester tester, {
      Map<String, String> modules = const {
        'meals': 'write',
        'pantry': 'write',
        'health': 'write',
      },
      Map<int, String> members = const {2: 'Ben'},
      List<int>? cares = const [],
      Map<String, String> atServer = const {},
      http.Client? client,
      List overrides = const [],
    }) async {
      tester.view
        ..physicalSize = const Size(800, 3200)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      server.areaAccess
        ..addAll(modules)
        ..addAll(atServer);
      await tester.runAsync(() async {
        final api = ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        );
        final store = AreaStore(db);
        final now = DateTime.now().toUtc().toIso8601String();
        await store.replace(
          recipesArea,
          await readRecipeRows(api),
          idOf: recipeRowId,
        );
        await db.writeMeta(AreaStore.readAtKey(recipesArea), now);
        if (cares != null) {
          await store.replace(healthArea, [
            {'care': cares},
          ], idOf: healthRowId);
          await db.writeMeta(AreaStore.readAtKey(healthArea), now);
        }
        for (final MapEntry(:key, :value) in members.entries) {
          await db
              .into(db.members)
              .insert(
                MembersCompanion.insert(
                  id: Value(key),
                  displayName: value,
                  avatarColor: '#34C759',
                ),
              );
        }
      });
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const RecipesScreen()),
          GoRoute(
            path: '/more/recipes/new',
            builder: (_, _) => const RecipeFormScreen(),
          ),
          GoRoute(
            path: '/more/recipes/:id',
            builder: (_, state) =>
                RecipeScreen(recipeId: int.parse(state.pathParameters['id']!)),
          ),
          GoRoute(
            path: '/more/recipes/:id/edit',
            builder: (_, state) => RecipeFormScreen(
              recipeId: int.parse(state.pathParameters['id']!),
            ),
          ),
        ],
      );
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
                    modules: modules,
                  ),
                ),
              ),
            ),
            databaseProvider.overrideWithValue(db),
            httpClientFactoryProvider.overrideWithValue(
              () => client ?? server.client,
            ),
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

    Future<void> import(WidgetTester tester, [String url = _page]) async {
      await tester.enterText(byKey('recipe import url'), url);
      await tap(tester, byKey('recipe import'));
    }

    String field(WidgetTester tester, String key) =>
        tester.widget<TextField>(byKey(key)).controller!.text;

    Map<String, dynamic> recipe(int id) =>
        server.recipes.firstWhere((r) => r['id'] == id);

    Map<String, Object?> sent(String request) => {...server.bodies[request]!};

    group('importing', () {
      testWidgets('a page fills the form, which saves it', (tester) async {
        server.recipePages[_page] = {
          'title': 'Pfannkuchen',
          'preparation': 'Teig rühren.\nBacken.',
          'ingredients': ['250 g Mehl', '3 Eier'],
          'image_data': 'data:image/png;base64,$_png',
        };
        await show(tester);
        await tap(tester, byKey('recipe add'));
        await import(tester);
        expect(sent('POST /recipes/from-url'), {'url': _page});
        expect(
          find.text('Rezept geladen. Bitte Angaben vor dem Speichern prüfen.'),
          findsOneWidget,
        );
        expect(byKey('recipe import truncated'), findsNothing);
        expect(byKey('recipe import duplicate'), findsNothing);
        expect(server.recipes, isEmpty);
        expect(field(tester, 'recipe title'), 'Pfannkuchen');
        expect(field(tester, 'recipe ingredient name 1'), '3 Eier');
        expect(byKey('recipe ingredient name 2'), findsNothing);
        expect(byKey('recipe image remove'), findsOneWidget);

        await tap(tester, byKey('recipe save'));
        final made = server.recipes.single;
        expect(made['preparation'], 'Teig rühren.\nBacken.');
        expect(made['recipe_url'], _page);
        expect(
          [for (final i in made['ingredients'] as List) i['name']],
          ['250 g Mehl', '3 Eier'],
        );
        expect(server.recipeImages[made['id']], base64Decode(_png));
      });

      testWidgets('it says what was left out and that the link is known', (
        tester,
      ) async {
        server
          ..addRecipe('Omas Pfannkuchen', url: _page)
          ..recipePages[_page] = {
            'title': 'Pfannkuchen',
            'truncated': ['preparation'],
          };
        await show(tester);
        await tap(tester, byKey('recipe add'));
        await import(tester);
        expect(byKey('recipe import truncated'), findsOneWidget);
        expect(
          find.text(
            'Ein Rezept mit diesem Link existiert bereits: '
            '„Omas Pfannkuchen“.',
          ),
          findsOneWidget,
        );
      });

      testWidgets('what was typed is replaced only after asking', (
        tester,
      ) async {
        server.recipePages[_page] = {
          'title': 'Pfannkuchen',
          'ingredients': ['250 g Mehl'],
        };
        await show(tester);
        await tap(tester, byKey('recipe add'));
        await tester.enterText(byKey('recipe title'), 'Meine');
        await tester.enterText(byKey('recipe preparation'), 'Selbst getippt.');
        await import(tester);
        expect(find.text('Eingaben ersetzen?'), findsOneWidget);
        await tap(tester, find.text('Abbrechen'));
        expect(field(tester, 'recipe title'), 'Meine');
        expect(byKey('recipe import done'), findsNothing);

        await tap(tester, byKey('recipe import'));
        await tap(tester, find.text('Ersetzen'));
        expect(field(tester, 'recipe title'), 'Pfannkuchen');
        // The page says nothing of it: what was typed stays.
        expect(field(tester, 'recipe preparation'), 'Selbst getippt.');
      });

      testWidgets('what the page says nothing of is nothing to ask about, '
          'and no image is none to send', (tester) async {
        server.recipePages[_page] = {
          'title': 'Pfannkuchen',
          'ingredients': ['250 g Mehl'],
        };
        await show(tester);
        await tap(tester, byKey('recipe add'));
        await tester.enterText(byKey('recipe preparation'), 'Selbst getippt.');
        await import(tester);
        expect(find.text('Eingaben ersetzen?'), findsNothing);
        expect(field(tester, 'recipe title'), 'Pfannkuchen');
        expect(field(tester, 'recipe preparation'), 'Selbst getippt.');
        await tap(tester, byKey('recipe save'));
        expect(sent('POST /recipes'), isNot(contains('image_data')));
      });

      testWidgets('what an earlier import wrote goes without asking', (
        tester,
      ) async {
        server.recipePages[_page] = {
          'title': 'Pfannkuchen',
          'preparation': 'Backen.',
          'ingredients': ['250 g Mehl'],
          'image_data': 'data:image/png;base64,$_png',
        };
        server.recipePages['https://kochen.test/suppe'] = {'title': 'Suppe'};
        await show(tester);
        await tap(tester, byKey('recipe add'));
        await import(tester);
        await import(tester, 'https://kochen.test/suppe');
        expect(find.text('Eingaben ersetzen?'), findsNothing);
        expect(field(tester, 'recipe title'), 'Suppe');
        expect(field(tester, 'recipe preparation'), '');
        expect(field(tester, 'recipe ingredient name 0'), '');
        expect(byKey('recipe image remove'), findsNothing);
        // Typed over, the title is the person's own.
        await tester.enterText(byKey('recipe title'), 'Kürbissuppe');
        await import(tester);
        expect(find.text('Eingaben ersetzen?'), findsOneWidget);
      });

      testWidgets('an address that is none is not sent; a page without a '
          'recipe is named', (tester) async {
        server.recipePages[_page] = (404, null);
        await show(tester);
        await tap(tester, byKey('recipe add'));
        for (final none in ['', 'pfannkuchen', 'ftp://kochen.test/x']) {
          await import(tester, none);
          expect(
            find.text(
              'Bitte eine gültige http://- oder https://-Adresse eingeben.',
            ),
            findsOneWidget,
            reason: none,
          );
        }
        expect(server.bodies, isNot(contains('POST /recipes/from-url')));
        await import(tester);
        expect(
          find.text('Die Webseite hat mit HTTP 404 geantwortet.'),
          findsOneWidget,
        );
        server.recipePages[_page] = (
          422,
          'recipes_import_no_recipe',
          'No recipe was found on this page.',
        );
        await tap(tester, byKey('recipe import'));
        expect(
          find.text('Auf dieser Seite wurde kein Rezept gefunden.'),
          findsOneWidget,
        );
      });

      testWidgets('while a page loads the form is not saved', (tester) async {
        final gate = Completer<void>();
        server.recipePages[_page] = {'title': 'Pfannkuchen'};
        await show(tester, client: _Held(server.client, gate));
        await tap(tester, byKey('recipe add'));
        await tester.enterText(byKey('recipe title'), 'Pfann');
        await tester.enterText(byKey('recipe import url'), _page);
        await tester.tap(byKey('recipe import'));
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Rezept wird geladen…'), findsOneWidget);
        expect(
          tester.widget<TextButton>(byKey('recipe save')).onPressed,
          isNull,
        );
        expect(
          tester.widget<ButtonStyleButton>(byKey('recipe import')).onPressed,
          isNull,
        );
        gate.complete();
        await settle(tester);
        expect(
          tester.widget<TextButton>(byKey('recipe save')).onPressed,
          isNotNull,
        );
      });

      testWidgets('not when changing a recipe', (tester) async {
        server.addRecipe('Pfannkuchen');
        await show(tester);
        await tap(tester, find.text('Pfannkuchen'));
        await tap(tester, byKey('recipe edit'));
        expect(byKey('recipe preparation'), findsOneWidget);
        expect(byKey('recipe import'), findsNothing);
      });
    });

    group('preparation and values', () {
      testWidgets('are entered, changed and emptied', (tester) async {
        final id = server.addRecipe(
          'Pfannkuchen',
          servings: 4,
          preparation: 'Rühren.',
          nutrition: {'energy_kcal': 250, 'fat_g': 7.5},
        );
        await show(tester);
        await tap(tester, find.text('Pfannkuchen'));
        expect(find.text('Nährwerte je Portion'), findsOneWidget);
        expect(
          find.descendant(
            of: byKey('recipe nutrient fat_g'),
            matching: find.text('7,5 g'),
          ),
          findsOneWidget,
        );
        expect(byKey('recipe nutrient salt_g'), findsNothing);

        await tap(tester, byKey('recipe edit'));
        // Open from the start: there are values.
        expect(field(tester, 'recipe nutrition fat_g'), '7,5');
        await tester.enterText(byKey('recipe nutrition fat_g'), '');
        await tester.enterText(byKey('recipe nutrition salt_g'), '0');
        await tester.enterText(byKey('recipe nutrition sugar_g'), 'viel');
        await tester.enterText(byKey('recipe preparation'), ' ');
        await tap(tester, byKey('recipe save'));
        expect(
          find.text(
            'Gib eine Zahl von 0 bis 100000 ein oder lass das Feld leer.',
          ),
          findsOneWidget,
        );
        await tester.enterText(byKey('recipe nutrition sugar_g'), '100001');
        await tap(tester, byKey('recipe save'));
        expect(server.bodies, isNot(contains('PUT /recipes/$id')));
        await tester.enterText(byKey('recipe nutrition sugar_g'), '1,25');
        await tap(tester, byKey('recipe save'));
        final body = sent('PUT /recipes/$id');
        expect(body['preparation'], isNull);
        expect(body, contains('preparation'));
        expect(body['nutrition_fat_g'], isNull);
        expect(body, contains('nutrition_fat_g'));
        // What was not touched is not sent.
        expect(body, isNot(contains('nutrition_energy_kcal')));
        expect(recipe(id)['nutrition_energy_kcal'], 250);
        expect(recipe(id)['nutrition_salt_g'], 0);
        expect(recipe(id)['nutrition_sugar_g'], 1.25);
        expect(recipe(id)['preparation'], isNull);
        expect(
          find.descendant(
            of: byKey('recipe nutrient salt_g'),
            matching: find.text('0 g'),
          ),
          findsOneWidget,
        );
      });

      testWidgets('a fault in a closed part opens it', (tester) async {
        await show(tester);
        await tap(tester, byKey('recipe add'));
        expect(byKey('recipe nutrition fat_g'), findsNothing);
        await tap(tester, byKey('recipe nutrition'));
        await tester.enterText(byKey('recipe nutrition fat_g'), '1.200');
        await tap(tester, byKey('recipe nutrition'));
        await tester.enterText(byKey('recipe title'), 'Suppe');
        await tap(tester, byKey('recipe save'));
        expect(byKey('recipe nutrition fat_g'), findsOneWidget);
        expect(server.recipes, isEmpty);
      });

      testWidgets('leaving asks where only they were entered', (tester) async {
        await show(tester);
        await tap(tester, byKey('recipe add'));
        await tap(tester, byKey('recipe nutrition'));
        await tester.enterText(byKey('recipe nutrition fat_g'), '1');
        await settle(tester);
        await tap(tester, find.byType(BackButton));
        expect(find.byType(AlertDialog), findsOneWidget);
      });

      testWidgets('a copy takes them along', (tester) async {
        server.addRecipe(
          'Pfannkuchen',
          preparation: 'Rühren.',
          nutrition: {'energy_kcal': 250},
        );
        await show(tester);
        await tap(tester, find.text('Pfannkuchen'));
        await tap(tester, byKey('recipe menu'));
        await tap(tester, find.text('Duplizieren'));
        final copy = server.recipes.last;
        expect(copy['nutrition_energy_kcal'], 250);
        expect(copy['preparation'], 'Rühren.');
      });

      testWidgets('an older server is asked for none of it', (tester) async {
        server.version = '2.95.0';
        server.addRecipe('Ramen', nutrition: {'energy_kcal': 250});
        await show(tester);
        expect(byKey('recipes cookable'), findsNothing);
        await tap(tester, find.text('Ramen'));
        expect(byKey('recipe ate'), findsNothing);
        await tap(tester, find.byType(BackButton));
        await tap(tester, byKey('recipe add'));
        expect(byKey('recipe import'), findsNothing);
        expect(byKey('recipe preparation'), findsNothing);
        expect(byKey('recipe nutrition'), findsNothing);
        await tester.enterText(byKey('recipe title'), 'Suppe');
        await tap(tester, byKey('recipe save'));
        expect(
          sent('POST /recipes').keys.where(
            (key) => key == 'preparation' || key.startsWith('nutrition_'),
          ),
          isEmpty,
        );
      });

      testWidgets('2.101 knows the preparation, not the values', (
        tester,
      ) async {
        server.version = '2.101.1';
        await show(tester);
        await tap(tester, byKey('recipe add'));
        expect(byKey('recipe preparation'), findsOneWidget);
        expect(byKey('recipe nutrition'), findsNothing);
        expect(byKey('recipe import'), findsNothing);
      });
    });

    group('what can be cooked', () {
      late int soup;

      setUp(() {
        server.addPantryItem('Mehl', unit: 'kg');
        server
          ..householdLinks['mehl'] =
              server.pantryItems.single['product_id'] as int
          ..householdLinks['salz'] = server.addPantryProduct('Salz')
          ..addRecipe('Fladen', ingredients: [('Mehl', '250 g')])
          ..addRecipe('Obstsalat', ingredients: [('Apfel', '2')]);
        soup = server.addRecipe(
          'Suppe',
          source: 'mealie',
          ingredients: [('Mehl', '1 EL'), ('Salz', '1 TL'), ('Wasser', '1 l')],
          groups: {0: 'Brühe', 2: 'Dazu'},
        );
      });

      testWidgets('the chip filters, the rows say how it stands', (
        tester,
      ) async {
        await show(tester);
        expect(find.text('Kochbar (1)'), findsOneWidget);
        expect(find.text('1 Zutat · Kochbar'), findsOneWidget);
        expect(
          find.text('3 Zutaten · Mealie · Aufgebraucht: 1'),
          findsOneWidget,
        );
        expect(find.text('1 Zutat'), findsOneWidget);
        await tap(tester, byKey('recipes cookable'));
        expect(find.text('Fladen'), findsOneWidget);
        expect(find.text('Suppe'), findsNothing);
        expect(find.text('Obstsalat'), findsNothing);
        // With a source that has none, the switch stays to be turned off.
        await tap(tester, byKey('recipes source mealie'));
        expect(find.text('Keine Treffer'), findsOneWidget);
        expect(byKey('recipes cookable'), findsOneWidget);
        await tap(tester, find.text('Suche zurücksetzen'));
        expect(find.text('Obstsalat'), findsOneWidget);
      });

      testWidgets('the recipe says it in full, by group', (tester) async {
        await show(tester);
        await tap(tester, byKey('recipe $soup'));
        expect(
          find.text('Vorrätig: 1 · Aufgebraucht: 1 · Bestand unbekannt: 1'),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: byKey('recipe pantry 0'),
            matching: find.text('Vorrätig'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: byKey('recipe pantry 1'),
            matching: find.text('Aufgebraucht'),
          ),
          findsOneWidget,
        );
        double top(String key) => tester.getTopLeft(byKey(key)).dy;
        expect(byKey('recipe group 1'), findsNothing);
        expect(
          [
            top('recipe group 0'),
            top('recipe ingredient 0'),
            top('recipe ingredient 1'),
            top('recipe group 2'),
            top('recipe ingredient 2'),
          ],
          orderedEquals(
            [
              top('recipe group 0'),
              top('recipe ingredient 0'),
              top('recipe ingredient 1'),
              top('recipe group 2'),
              top('recipe ingredient 2'),
            ]..sort(),
          ),
        );
        expect(find.text('Dazu'), findsOneWidget);
      });

      testWidgets('taken out of the pantry, it is no longer to be cooked', (
        tester,
      ) async {
        server.recipes.first['ingredients'][0]['quantity'] = '1 kg';
        await show(tester);
        await tap(tester, find.text('Fladen'));
        expect(find.text('Vorrätig: 1'), findsOneWidget);
        await tap(tester, byKey('recipe take pantry'));
        expect(find.text('Aufgebraucht: 1'), findsOneWidget);
        await tap(tester, find.text('Rückgängig'));
        expect(find.text('Vorrätig: 1'), findsOneWidget);
      });

      testWidgets('without the pantry nothing of it shows', (tester) async {
        await show(
          tester,
          modules: {'meals': 'write', 'pantry': 'none', 'health': 'write'},
        );
        expect(byKey('recipes cookable'), findsNothing);
        expect(find.text('3 Zutaten · Mealie'), findsOneWidget);
        await tap(tester, byKey('recipe $soup'));
        expect(byKey('recipe stock'), findsNothing);
      });

      testWidgets('nor what the recipes still say of it', (tester) async {
        await show(
          tester,
          modules: {'meals': 'write', 'pantry': 'none', 'health': 'write'},
          atServer: {'pantry': 'read'},
        );
        expect(byKey('recipes cookable'), findsNothing);
        expect(find.text('3 Zutaten · Mealie'), findsOneWidget);
        await tap(tester, byKey('recipe $soup'));
        expect(byKey('recipe stock'), findsNothing);
        expect(find.textContaining('Aufgebraucht'), findsNothing);
      });

      testWidgets('with nothing linked any more the switch stays while it '
          'filters', (tester) async {
        await show(tester);
        await tap(tester, byKey('recipes cookable'));
        server.householdLinks.clear();
        await tester.runAsync(() async {
          final api = ApiClient(
            server: Uri.parse('https://yuvomi.test'),
            credential: server.credential,
            httpClient: server.client,
          );
          await AreaStore(
            db,
          ).replace(recipesArea, await readRecipeRows(api), idOf: recipeRowId);
        });
        await settle(tester);
        expect(find.text('Keine Treffer'), findsOneWidget);
        expect(byKey('recipes cookable'), findsOneWidget);
        await tap(tester, byKey('recipes cookable'));
        expect(find.text('Fladen'), findsOneWidget);
        expect(byKey('recipes cookable'), findsNothing);
      });
    });

    group('eaten', () {
      late int id;

      setUp(() {
        id = server.addRecipe(
          'Ramen',
          servings: 2,
          mealTypes: ['lunch', 'snack'],
          nutrition: {'energy_kcal': 500, 'salt_g': 0},
        );
      });

      Map<String, Object?> logged() =>
          sent('POST /health/nutrition/entries/from-recipe');

      testWidgets('now, with the portions and the meal', (tester) async {
        await show(tester);
        await tap(tester, find.text('Ramen'));
        await tap(tester, byKey('recipe ate'));
        expect(find.text('Ramen als gegessen erfassen'), findsOneWidget);
        // Nobody else to choose.
        expect(byKey('recipe ate person'), findsNothing);
        expect(byKey('recipe ate people unknown'), findsNothing);
        for (final none in ['0', '0,001', '100', 'x', '']) {
          await tester.enterText(byKey('recipe ate portions'), none);
          await tap(tester, byKey('recipe ate save'));
          expect(
            find.text('Gib 0,01 bis 99 Portionen ein.'),
            findsOneWidget,
            reason: none,
          );
        }
        expect(server.nutritionEntries, isEmpty);
        await tester.enterText(byKey('recipe ate portions'), '1,5');
        final before = householdToday('Europe/Berlin');
        await tap(tester, byKey('recipe ate save'));
        expect(find.text('Ramen als gegessen erfasst'), findsOneWidget);
        expect(logged()..remove('consumed_at'), {
          'recipe_id': id,
          'portions': 1.5,
          // Not for dinner: the first of its meals.
          'meal_type': 'lunch',
        });
        final entry = server.nutritionEntries.single;
        expect(entry['energy_kcal'], 750);
        expect(entry['salt_g'], 0);
        expect(entry['fat_g'], isNull);
        final at = parseWallTime(entry['consumed_at'])!;
        expect(at.difference(before).inMinutes.abs(), lessThan(3));
      });

      testWidgets('another day at noon, for somebody cared for', (
        tester,
      ) async {
        server.caregivers[3] = [2];
        await show(
          tester,
          members: {2: 'Ben', 3: 'Cleo', 4: 'Dana'},
          cares: [3],
        );
        await tap(tester, find.text('Ramen'));
        await tap(tester, byKey('recipe ate'));
        await tap(tester, byKey('recipe ate person'));
        expect(find.text('Dana'), findsNothing);
        await tap(tester, find.text('Cleo').last);
        await tap(tester, byKey('recipe ate meal dinner'));
        final today = householdToday('Europe/Berlin');
        final other = today.day == 15 ? 16 : 15;
        await tap(tester, byKey('recipe ate date'));
        await tap(tester, find.text('$other'));
        await tap(tester, find.text('OK'));
        await tap(tester, byKey('recipe ate save'));
        final day = dayKey(DateTime(today.year, today.month, other));
        expect(logged(), {
          'recipe_id': id,
          'portions': 1,
          'consumed_at': '${day}T12:00',
          'meal_type': 'dinner',
          'user_id': 3,
        });
      });

      testWidgets('where the device does not know whom one cares for, it says '
          'so', (tester) async {
        await show(tester, cares: null);
        await tap(tester, find.text('Ramen'));
        await tap(tester, byKey('recipe ate'));
        expect(byKey('recipe ate people unknown'), findsOneWidget);
      });

      testWidgets('without servings the recipe is asked for them', (
        tester,
      ) async {
        recipe(id)['servings'] = null;
        server.addRecipe('Curry', source: 'tandoor', nutrition: {'fat_g': 1});
        await show(tester);
        await tap(tester, find.text('Ramen'));
        await tap(tester, byKey('recipe ate'));
        expect(byKey('recipe ate save'), findsNothing);
        expect(
          find.text(
            'Bearbeite zuerst das Rezept und trage ein, wie viele Portionen '
            'es ergibt.',
          ),
          findsOneWidget,
        );
        await tap(tester, find.byType(BackButton));
        await tap(tester, find.text('Curry'));
        await tap(tester, byKey('recipe ate'));
        expect(
          find.text(
            'Trage zuerst in Tandoor ein, wie viele Portionen das Rezept '
            'ergibt.',
          ),
          findsOneWidget,
        );
      });

      testWidgets('what the server refuses keeps the dialog open', (
        tester,
      ) async {
        await show(tester);
        await tap(tester, find.text('Ramen'));
        await tap(tester, byKey('recipe ate'));
        recipe(id)['servings'] = null;
        await tap(tester, byKey('recipe ate save'));
        expect(
          find.textContaining('Bearbeite zuerst das Rezept'),
          findsOneWidget,
        );
        server.recipes.clear();
        await tap(tester, byKey('recipe ate save'));
        expect(find.text(AppLocalizationsDe().recipeFailGone), findsOneWidget);
        expect(byKey('recipe ate save'), findsOneWidget);
      });

      testWidgets('only with values and the right to write health', (
        tester,
      ) async {
        server.addRecipe('Brot', servings: 2);
        await show(
          tester,
          modules: {'meals': 'read', 'pantry': 'none', 'health': 'write'},
        );
        // The kitchen may only be read: the diary is one's own.
        await tap(tester, find.text('Ramen'));
        expect(byKey('recipe ate'), findsOneWidget);
        await tap(tester, find.byType(BackButton));
        await tap(tester, find.text('Brot'));
        expect(byKey('recipe ate'), findsNothing);
      });

      testWidgets('not for who may only read health', (tester) async {
        await show(
          tester,
          modules: {'meals': 'write', 'pantry': 'none', 'health': 'read'},
        );
        await tap(tester, find.text('Ramen'));
        expect(byKey('recipe nutrient energy_kcal'), findsOneWidget);
        expect(byKey('recipe ate'), findsNothing);
      });
    });
  });
}

/// Holds back the answer to an import until [gate] opens.
class _Held extends http.BaseClient {
  _Held(this.inner, this.gate);

  final http.Client inner;
  final Completer<void> gate;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.url.path.endsWith('/from-url')) await gate.future;
    return inner.send(request);
  }
}
