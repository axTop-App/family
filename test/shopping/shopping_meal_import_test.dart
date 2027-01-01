import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/meals/meal_writer.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/meals/meals_providers.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_list_screen.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_meal_import.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/l10n/app_localizations_de.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 19, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// The meal plan of some days taken onto a shopping list from its menu.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late SyncEngine engine;
  late int week;
  final l = AppLocalizationsDe();

  setUp(() async {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
    engine = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
    )..readableModules = const {'shopping'};
    week = server.addList('Wocheneinkauf');
    server.addItem(week, 'Milch');
    server
      ..addMeal(
        '2026-12-20',
        'lunch',
        'Nudeln',
        ingredients: [('Nudeln', '500 g'), ('Milch', null)],
      )
      ..addMeal(
        '2026-12-22',
        'dinner',
        'Pfannkuchen',
        ingredients: [('Mehl', '250 g'), ('Milch', null)],
      )
      ..addMeal(
        '2026-12-30',
        'dinner',
        'Raclette',
        ingredients: [('Käse', '800 g')],
      );
    await engine.run();
  });

  tearDown(() => db.close());

  /// The meals without amounts: nothing on the list goes up.
  void withoutAmounts() {
    for (final meal in server.meals) {
      for (final i in (meal['ingredients'] as List).cast<Map>()) {
        i['quantity'] = null;
      }
    }
  }

  List<Override> overrides({String meals = 'write'}) => [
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
              avatarColor: '#FF2D55',
            ),
            modules: {'shopping': 'write', 'meals': meals},
          ),
        ),
      ),
    ),
    databaseProvider.overrideWithValue(db),
    httpClientFactoryProvider.overrideWithValue(() => server.client),
    reminderNotifierProvider.overrideWithValue(FakeNotifier()),
    backgroundJobsProvider.overrideWithValue(FakeJobs()),
    clockProvider.overrideWith(_FixedClock.new),
  ];

  List<String> namesOn(int list) => [
    for (final i in server.items.values)
      if (i['list_id'] == list) i['name'] as String,
  ];

  group('Schreiber', () {
    Future<MealWriter> writer() async => MealWriter(
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
      store: AreaStore(db),
      sessionEnded: () async {},
      refreshRights: () async {},
    );

    test('counts first, then puts on what is new, and takes it back', () async {
      final meals = await writer();
      final preview = await meals.previewMealPlan(
        week,
        '2026-12-19',
        '2026-12-25',
      );
      expect(preview.failure, isNull);
      expect(
        (
          preview.transferred,
          preview.added,
          preview.raised,
          preview.skipped,
          preview.usual,
          preview.meals,
        ),
        (4, 2, 0, 1, 0, 2),
      );
      expect(preview.items, [
        (name: 'Nudeln', quantity: '500 g', listed: false, usual: false),
        (name: 'Milch', quantity: null, listed: true, usual: false),
        (name: 'Mehl', quantity: '250 g', listed: false, usual: false),
      ]);
      expect(
        mealPlanPreviewText(l, preview),
        '2 Zutaten aus 2 Mahlzeiten werden übernommen. '
        '1 steht schon auf der Liste.',
      );
      expect(server.mealImports.last, {
        'list': week,
        'from': '2026-12-19',
        'to': '2026-12-25',
        'preview': true,
      });
      expect(namesOn(week), ['Milch']);

      final done = await meals.importMealPlan(week, '2026-12-19', '2026-12-25');
      expect(done.failure, isNull);
      expect(done.added, hasLength(2));
      expect(done.ingredients, hasLength(4));
      expect(done.skipped, 1);
      expect(namesOn(week), ['Milch', 'Nudeln', 'Mehl']);
      // Marked now: the same days have nothing more.
      final again = await meals.previewMealPlan(
        week,
        '2026-12-19',
        '2026-12-25',
      );
      expect(mealPlanPreviewText(l, again), l.shoppingImportMealsEmpty);

      expect(await meals.undoTransfer(done), isNull);
      expect(namesOn(week), ['Milch']);
      expect(
        (await meals.previewMealPlan(week, '2026-12-19', '2026-12-25')).added,
        2,
      );
    });

    test('says which amounts go up, and sets back only what nobody changed '
        'since', () async {
      final noodles = server.addItem(week, 'Nudeln');
      final flour = server.addItem(week, 'Mehl');
      for (final meal in server.meals) {
        for (final i in (meal['ingredients'] as List).cast<Map>()) {
          i['quantity'] = i['name'] == 'Milch' ? null : '200 g';
        }
      }
      server.items[noodles]!['quantity'] = '300 g';
      server.items[flour]!['quantity'] = '1 Tüte';
      final meals = await writer();
      final preview = await meals.previewMealPlan(
        week,
        '2026-12-19',
        '2026-12-25',
      );
      expect(
        mealPlanPreviewText(l, preview),
        'Schon auf der Liste, Menge wird erhöht: 2. '
        '1 steht schon auf der Liste.',
      );
      final done = await meals.importMealPlan(week, '2026-12-19', '2026-12-25');
      expect(done.added, isEmpty);
      expect(done.raised, hasLength(2));
      expect(server.items[noodles]!['quantity'], '500 g');
      expect(server.items[flour]!['quantity'], '1 Tüte + 200 g');

      // Somebody wrote another amount before the way back.
      server.items[flour]!['quantity'] = '3 Tüten';
      expect(await meals.undoTransfer(done), isNull);
      expect(server.items[noodles]!['quantity'], '300 g');
      expect(server.items[flour]!['quantity'], '3 Tüten');
    });

    test('leaves out what is usually at home and what was put off', () async {
      server.addUsual('MEHL');
      final meals = await writer();
      final preview = await meals.previewMealPlan(
        week,
        '2026-12-19',
        '2026-12-25',
      );
      expect((preview.added, preview.usual), (1, 1));
      expect(
        [
          for (final i in preview.items)
            if (i.usual) i.name,
        ],
        ['Mehl'],
      );

      final other = await meals.previewMealPlan(
        week,
        '2026-12-19',
        '2026-12-25',
        exclude: ['Nudeln'],
        include: ['Mehl'],
      );
      expect((other.added, other.usual), (1, 0));
      expect(server.mealImports.last['exclude'], ['Nudeln']);
      expect(server.mealImports.last['include'], ['Mehl']);

      final none = await meals.previewMealPlan(
        week,
        '2026-12-19',
        '2026-12-25',
        exclude: ['Nudeln'],
      );
      expect(mealPlanNoneChosen(none), isTrue);
      expect(mealPlanPreviewText(l, none), 'Keine Zutat ausgewählt.');

      final done = await meals.importMealPlan(
        week,
        '2026-12-19',
        '2026-12-25',
        exclude: ['Nudeln'],
        include: ['Mehl'],
      );
      expect(namesOn(week), ['Milch', 'Mehl']);
      expect(done.usual, 0);
    });

    test('says when what is left is usually at home', () async {
      server
        ..meals.clear()
        ..addUsual('Reis')
        ..addMeal('2026-12-20', 'lunch', 'Reis', ingredients: [('Reis', null)]);
      final meals = await writer();
      final done = await meals.importMealPlan(week, '2026-12-19', '2026-12-25');
      expect((done.transferred, done.usual), (0, 1));
    });

    test('an older server is told of no choice and names no items', () async {
      server.raisesAmounts = false;
      final preview = await (await writer()).previewMealPlan(
        week,
        '2026-12-19',
        '2026-12-25',
      );
      expect(preview.items, isEmpty);
      expect(server.mealImports.last.keys, isNot(contains('exclude')));
      expect(server.mealImports.last.keys, isNot(contains('include')));
      expect(mealPlanNoneChosen(preview), isFalse);
    });

    test('says when all are there already', () async {
      withoutAmounts();
      server.addItem(week, 'Nudeln');
      server.addItem(week, 'Mehl');
      final preview = await (await writer()).previewMealPlan(
        week,
        '2026-12-19',
        '2026-12-25',
      );
      expect(
        mealPlanPreviewText(l, preview),
        'Alle Zutaten stehen schon auf der Liste.',
      );
    });

    test('reads the refusals of this way round', () async {
      final meals = await writer();
      Future<MealFailure?> failure() async => (await meals.previewMealPlan(
        week,
        '2026-12-19',
        '2026-12-25',
      )).failure;
      server.areaAccess['meals'] = 'read';
      expect(await failure(), MealFailure.readOnly);
      server.areaAccess
        ..remove('meals')
        ..['shopping'] = 'read';
      expect(await failure(), MealFailure.noShopping);
      server.areaAccess.remove('shopping');
      server.mealImportLimit = 3;
      expect(await failure(), MealFailure.tooLarge);
      expect(
        mealFailureText(l, MealFailure.tooLarge),
        'Das sind zu viele Zutaten auf einmal. Höchstens 1000 lassen sich '
        'zusammen übernehmen und wieder rückgängig machen.',
      );
      server.mealImportLimit = 1000;
      expect(
        (await meals.importMealPlan(99, '2026-12-19', '2026-12-25')).failure,
        MealFailure.listGone,
      );
      server.offline = true;
      expect(await failure(), MealFailure.offline);
    });
  });

  group('Seite', () {
    setUpAll(initializeDateFormatting);

    Future<void> show(WidgetTester tester, {String meals = 'write'}) async {
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final local = await (db.select(
        db.shoppingLists,
      )..where((l) => l.serverId.equals(week))).getSingle();
      final router = GoRouter(
        initialLocation: '/shopping/${local.id}',
        routes: [
          GoRoute(
            path: '/shopping/:listId',
            builder: (context, state) => ShoppingListScreen(
              listId: int.parse(state.pathParameters['listId']!),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(meals: meals),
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
      });
      await settle(tester);
    }

    Future<void> open(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Mehr').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aus dem Essensplan'));
      await settle(tester);
    }

    Finder preview() => find.byKey(const ValueKey('meal import preview'));

    testWidgets('a week by default, the preview, then a word with undo', (
      tester,
    ) async {
      await show(tester);
      await open(tester);
      expect(find.text('Aus dem Essensplan übernehmen'), findsOneWidget);
      expect(find.text('19.12.2026'), findsOneWidget);
      expect(find.text('25.12.2026'), findsOneWidget);
      expect(
        tester.widget<Text>(preview()).data,
        '2 Zutaten aus 2 Mahlzeiten werden übernommen. '
        '1 steht schon auf der Liste.',
      );

      await tester.tap(find.byKey(const ValueKey('meal import apply')));
      await settle(tester);
      expect(find.text('Aus dem Essensplan übernehmen'), findsNothing);
      expect(
        find.text(
          '2 Zutaten auf Wocheneinkauf übernommen. 1 stand schon darauf.',
        ),
        findsOneWidget,
      );
      expect(namesOn(week), ['Milch', 'Nudeln', 'Mehl']);

      await tester.tap(find.text('Rückgängig'));
      await settle(tester);
      expect(find.text('Von der Einkaufsliste entfernt.'), findsOneWidget);
      expect(namesOn(week), ['Milch']);
    });

    testWidgets('days without meals keep the dialog open and say so', (
      tester,
    ) async {
      server.meals.clear();
      await show(tester);
      await open(tester);
      expect(
        tester.widget<Text>(preview()).data,
        'Im gewählten Zeitraum wurden keine Essensplan-Zutaten gefunden.',
      );
      await tester.tap(find.byKey(const ValueKey('meal import apply')));
      await settle(tester);
      expect(find.text('Aus dem Essensplan übernehmen'), findsOneWidget);
      expect(server.mealImports.last.containsKey('preview'), isFalse);
    });

    testWidgets('all there already: closes and says so', (tester) async {
      withoutAmounts();
      server.addItem(week, 'Nudeln');
      server.addItem(week, 'Mehl');
      await show(tester);
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('meal import apply')));
      await settle(tester);
      expect(find.text('Aus dem Essensplan übernehmen'), findsNothing);
      expect(
        find.text('Alle Zutaten stehen schon auf der Liste.'),
        findsOneWidget,
      );
    });

    testWidgets('marked as usually at home since the preview: both reasons '
        'are said', (tester) async {
      withoutAmounts();
      server
        ..addItem(week, 'Nudeln')
        ..addItem(week, 'Mehl');
      await show(tester);
      await open(tester);
      server.addUsual('Mehl');
      await tester.tap(find.byKey(const ValueKey('meal import apply')));
      await settle(tester);
      expect(find.text('Aus dem Essensplan übernehmen'), findsNothing);
      expect(
        find.text('2 standen schon darauf. 1 weggelassen (meist zu Hause).'),
        findsOneWidget,
      );
    });

    testWidgets('"Von" after "Bis" takes "Bis" along', (tester) async {
      await show(tester);
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('meal import from')));
      await tester.pumpAndSettle();
      // The calendar of December 2026: the 30th.
      await tester.tap(find.text('30'));
      await tester.tap(find.text('OK'));
      await settle(tester);
      expect(find.text('30.12.2026'), findsNWidgets(2));
      expect(server.mealImports.last['from'], '2026-12-30');
      expect(server.mealImports.last['to'], '2026-12-30');
      expect(
        tester.widget<Text>(preview()).data,
        '1 Zutat aus 1 Mahlzeit wird übernommen.',
      );
    });

    testWidgets('each ingredient can be left out or taken', (tester) async {
      server.addUsual('mehl');
      await show(tester);
      await open(tester);
      Finder item(String key) => find.byKey(ValueKey('meal import item $key'));
      bool? on(String key) => tester.widget<CheckboxListTile>(item(key)).value;
      Future<void> tap(Finder at) async {
        await tester.tap(at);
        await settle(tester);
      }

      expect(find.text('Zu Hause'), findsOneWidget);
      expect((on('nudeln'), on('mehl')), (true, false));
      // On the list already, and it stays as it is there.
      expect(item('milch'), findsNothing);

      await tap(item('nudeln'));
      expect((on('nudeln'), on('mehl')), (false, false));
      expect(tester.widget<Text>(preview()).data, 'Keine Zutat ausgewählt.');
      final asked = server.mealImports.length;
      await tap(find.byKey(const ValueKey('meal import apply')));
      expect(server.mealImports, hasLength(asked));

      // The choice stays without a connection.
      server.offline = true;
      await tap(item('mehl'));
      expect(on('mehl'), isTrue);
      expect(tester.widget<Text>(preview()).data, l.noteFailOffline);
      server.offline = false;
      await tap(find.byKey(const ValueKey('meal import apply')));
      expect(namesOn(week), ['Milch', 'Mehl']);
      expect(server.mealImports.last['exclude'], ['Nudeln']);
      expect(server.mealImports.last['include'], ['Mehl']);
    });

    testWidgets('an ingredient taken back goes on as before', (tester) async {
      await show(tester);
      await open(tester);
      final noodles = find.byKey(const ValueKey('meal import item nudeln'));
      await tester.tap(noodles);
      await settle(tester);
      await tester.tap(noodles);
      await settle(tester);
      expect(server.mealImports.last.keys, isNot(contains('exclude')));
      await tester.tap(find.byKey(const ValueKey('meal import apply')));
      await settle(tester);
      expect(namesOn(week), ['Milch', 'Nudeln', 'Mehl']);
    });

    testWidgets('only what is usually at home: says so and stays open', (
      tester,
    ) async {
      server
        ..meals.clear()
        ..addUsual('Reis')
        ..addMeal('2026-12-20', 'lunch', 'Reis', ingredients: [('Reis', null)]);
      await show(tester);
      await open(tester);
      server.addUsual('Reis');
      expect(find.text('Zu Hause'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('meal import apply')));
      await settle(tester);
      expect(find.text('Aus dem Essensplan übernehmen'), findsOneWidget);
      expect(namesOn(week), ['Milch']);
    });

    testWidgets('all marked as usually at home since the preview: says so and '
        'stays open', (tester) async {
      server
        ..meals.clear()
        ..addMeal('2026-12-20', 'lunch', 'Reis', ingredients: [('Reis', null)]);
      await show(tester);
      await open(tester);
      server.addUsual('Reis');
      await tester.tap(find.byKey(const ValueKey('meal import apply')));
      await settle(tester);
      expect(find.text('Aus dem Essensplan übernehmen'), findsOneWidget);
      expect(
        find.text(
          'Nichts zu übernehmen: Was noch offen ist, ist meist zu Hause.',
        ),
        findsOneWidget,
      );
      expect(namesOn(week), ['Milch']);
    });

    testWidgets('the menu has what is usually at home, on newer servers', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.byTooltip('Mehr').last);
      await tester.pumpAndSettle();
      expect(find.text('Meist zu Hause'), findsOneWidget);
    });

    testWidgets('an older server has no such entry and no choice', (
      tester,
    ) async {
      server
        ..version = '2.95.0'
        ..raisesAmounts = false;
      await show(tester);
      await open(tester);
      expect(find.byType(CheckboxListTile), findsNothing);
      await tester.tap(find.byKey(const ValueKey('meal import apply')));
      await settle(tester);
      expect(namesOn(week), ['Milch', 'Nudeln', 'Mehl']);
      await tester.tap(find.byTooltip('Mehr').last);
      await tester.pumpAndSettle();
      expect(find.text('Meist zu Hause'), findsNothing);
    });

    testWidgets('no entry with the meal plan only to read', (tester) async {
      await show(tester, meals: 'read');
      await tester.tap(find.byTooltip('Mehr').last);
      await tester.pumpAndSettle();
      expect(find.text('Liste duplizieren'), findsOneWidget);
      expect(find.text('Aus dem Essensplan'), findsNothing);
    });

    testWidgets('without a connection the line says so', (tester) async {
      await show(tester);
      server.offline = true;
      await open(tester);
      expect(tester.widget<Text>(preview()).data, l.noteFailOffline);
      await tester.tap(find.byKey(const ValueKey('meal import apply')));
      await settle(tester);
      expect(find.text('Aus dem Essensplan übernehmen'), findsOneWidget);
      expect(tester.widget<Text>(preview()).data, l.noteFailOffline);
    });
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 200; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pumpAndSettle();
}
