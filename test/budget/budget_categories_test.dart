import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/budget/budget_writer.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/app_look.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/budget/budget_categories_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_form_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// The categories of the budget: read from the device, filed, renamed,
/// ordered and deleted with a connection, as the household's.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;
  late SyncEngine engine;

  setUp(() async {
    chosenAppLanguage = 'de';
    server = FakeServer()..clock = () => _now;
    db = AppDatabase(NativeDatabase.memory());
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    engine = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: api,
      clock: () => _now,
    )..readableModules = const {'shopping', 'tasks', 'budget'};
    server.budgetCategories.add({
      'key': 'haustiere',
      'name': 'Haustiere',
      'type': 'expense',
      'subcategories': <Map<String, dynamic>>[
        {'key': 'haustiere_futter', 'name': 'Futter'},
      ],
    });
    server.addBudgetEntry(
      'Miete',
      -900,
      '2026-12-03',
      category: 'housing',
      subcategory: 'rent_mortgage',
    );
    await engine.run();
  });

  tearDown(() {
    chosenAppLanguage = null;
    return db.close();
  });

  BudgetWriter writer() => BudgetWriter(
    api: api,
    refresh: () async {},
    refreshRights: () async {},
    sessionEnded: () async {},
  );

  List<String> keysOf(String type) => [
    for (final c in server.budgetCategories)
      if (c['type'] == type) c['key'] as String,
  ];

  group('Server', () {
    test('a category is filed for its kind; a name taken is said', () async {
      final w = writer();
      expect(await w.addCategory('Nebenjob', income: true, key: 'k1'), isNull);
      expect(server.bodies['POST /budget/categories'], {
        'name': 'Nebenjob',
        'type': 'income',
      });
      expect(keysOf('income').last, 'nebenjob');
      expect(
        await w.addCategory('haustiere', income: false, key: 'k2'),
        BudgetWriteFailure.nameTaken,
      );
    });

    test('a delete names what stands in the way, with the count', () async {
      final w = writer();
      expect(await w.deleteCategory('housing'), (
        failure: BudgetWriteFailure.inUse,
        count: 1,
      ));
      expect(await w.deleteSubcategory('haustiere', 'haustiere_futter'), (
        failure: BudgetWriteFailure.last,
        count: 0,
      ));
      expect(await w.deleteCategory('Erwerbseinkommen'), (
        failure: BudgetWriteFailure.last,
        count: 0,
      ));
      // One that is gone already is what the person wanted.
      expect(await w.deleteCategory('gibtsnicht'), (failure: null, count: 0));
      expect(await w.deleteCategory('haustiere'), (failure: null, count: 0));
      expect(keysOf('expense'), ['housing', 'food']);
    });

    test('the order goes for all categories of a kind', () async {
      expect(
        await writer().reorderCategories([
          'haustiere',
          'housing',
          'food',
        ], income: false),
        isNull,
      );
      expect(server.bodies['PATCH /budget/categories/reorder'], {
        'type': 'expense',
        'order': ['haustiere', 'housing', 'food'],
      });
      expect(keysOf('expense'), ['haustiere', 'housing', 'food']);
    });

    test('the built-in ones are known by their keys', () {
      const built = BudgetCategory(
        key: 'housing',
        label: 'Wohnen',
        income: false,
      );
      const own = BudgetCategory(
        key: 'haustiere',
        label: 'Haustiere',
        income: false,
      );
      expect(built.builtIn, isTrue);
      expect(own.builtIn, isFalse);
      expect(budgetTranslatedCategories, hasLength(14));
      expect(budgetTranslatedSubcategories, hasLength(41));
    });
  });

  group('Oberfläche', () {
    Future<GoRouter> pump(WidgetTester tester, {bool mayWrite = true}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      Future<void> sync() async {
        try {
          await engine.run(fresh: true);
        } on Exception {
          return;
        }
      }

      final router = GoRouter(
        initialLocation: '/more/budget/categories',
        routes: [
          GoRoute(
            path: '/more/budget/categories',
            builder: (context, state) => const BudgetCategoriesScreen(),
          ),
          GoRoute(
            path: '/more/budget/categories/:categoryKey',
            builder: (context, state) => BudgetCategoryScreen(
              categoryKey: state.pathParameters['categoryKey']!,
            ),
          ),
          GoRoute(
            path: '/more/budget/new',
            builder: (context, state) => const BudgetFormScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            sessionStoreProvider.overrideWithValue(MemorySessionStore(null)),
            budgetReaderProvider.overrideWithValue(BudgetReader(api)),
            clockProvider.overrideWith(_FixedClock.new),
            budgetRefreshProvider.overrideWithValue(sync),
            budgetMayWriteProvider.overrideWithValue(mayWrite),
            budgetMeProvider.overrideWithValue(1),
            budgetWriterProvider.overrideWithValue(
              BudgetWriter(
                api: api,
                refresh: sync,
                refreshRights: () async {},
                sessionEnded: () async {},
              ),
            ),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      await tester.pumpAndSettle();
      return router;
    }

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
    }

    testWidgets('the categories show by kind from the device, also '
        'offline', (tester) async {
      server.offline = true;
      await pump(tester);
      expect(find.text('Wohnen / Zuhause'), findsOneWidget);
      expect(find.text('Miete / Kreditrate'), findsOneWidget);
      expect(find.text('Lebensmittel'), findsOneWidget);
      expect(find.text('Keine Unterkategorien'), findsOneWidget);
      expect(find.text('Erwerbseinkommen'), findsNothing);
      await tester.tap(find.text('Einnahmen'));
      await tester.pumpAndSettle();
      expect(find.text('Erwerbseinkommen'), findsOneWidget);
      expect(find.text('Wohnen / Zuhause'), findsNothing);
      server.offline = false;
    });

    testWidgets('a new category is filed for the kind shown and offered in '
        'the form', (tester) async {
      final router = await pump(tester);
      await tester.tap(find.text('Einnahmen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Neue Kategorie'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Erwerbseinkommen');
      await save(tester);
      expect(find.text('Diese Kategorie existiert bereits.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Nebenjob');
      await save(tester);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Nebenjob'), findsOneWidget);
      expect(keysOf('income'), ['Erwerbseinkommen', 'nebenjob']);

      router.push('/more/budget/new');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Einnahme'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kategorie'));
      await tester.pumpAndSettle();
      expect(find.text('Nebenjob'), findsWidgets);
    });

    testWidgets('a built-in category keeps its name and says why; a delete '
        'in use is refused in the sheet', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Wohnen / Zuhause'));
      await tester.pumpAndSettle();
      expect(find.text('Unterkategorien'), findsOneWidget);
      await tester.tap(find.byTooltip('Kategorie ändern'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(
        find.textContaining('deshalb lässt sie sich nicht umbenennen'),
        findsOneWidget,
      );
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(
        find.text('Kategorie „Wohnen / Zuhause“ löschen?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Diese Kategorie wird noch verwendet (1).'),
        ),
        findsOneWidget,
      );
      expect(keysOf('expense'), contains('housing'));
    });

    testWidgets('a category of the household is renamed, and deleted with '
        'its subcategories', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Haustiere'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Kategorie ändern'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Tiere');
      await save(tester);
      expect(server.bodies['PUT /budget/categories/haustiere'], {
        'name': 'Tiere',
      });
      expect(find.widgetWithText(AppBar, 'Tiere'), findsOneWidget);

      await tester.tap(find.byTooltip('Kategorie ändern'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();
      expect(find.text('Kategorie gelöscht'), findsOneWidget);
      expect(find.text('Neue Kategorie'), findsOneWidget);
      expect(keysOf('expense'), ['housing', 'food']);
    });

    testWidgets('subcategories are filed, renamed, and the last one stays', (
      tester,
    ) async {
      final router = await pump(tester);
      router.push('/more/budget/categories/haustiere');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Neue Unterkategorie'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'futter');
      await save(tester);
      expect(
        find.text('Diese Unterkategorie existiert bereits.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'Tierarzt');
      await save(tester);
      expect(find.text('Tierarzt'), findsOneWidget);

      await tester.tap(find.text('Tierarzt'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Tierärztin');
      await save(tester);
      expect(find.text('Tierärztin'), findsOneWidget);

      await tester.tap(find.text('Tierärztin'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Unterkategorie „Tierärztin“ löschen?'), findsOne);
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();
      expect(find.text('Tierärztin'), findsNothing);

      await tester.tap(find.text('Futter'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Die letzte Unterkategorie kann nicht gelöscht werden.'),
        findsOneWidget,
      );
    });

    testWidgets('a built-in subcategory offers no new name', (tester) async {
      final router = await pump(tester);
      router.push('/more/budget/categories/housing');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Miete / Kreditrate'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Speichern'), findsNothing);
      expect(find.textContaining('eingebaute Unterkategorie'), findsOneWidget);
    });

    /// Drags the last line by its handle up over the first.
    Future<void> dragLastUp(WidgetTester tester) async {
      final from = tester.getCenter(find.byIcon(Icons.drag_handle).last);
      final to = tester.getCenter(find.byIcon(Icons.drag_handle).first);
      final gesture = await tester.startGesture(from);
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 1; i <= 10; i++) {
        await gesture.moveTo(
          Offset(from.dx, from.dy + (to.dy - from.dy - 20) * i / 10),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await gesture.up();
      await tester.pumpAndSettle();
    }

    double top(WidgetTester tester, String name) =>
        tester.getTopLeft(find.text(name)).dy;

    testWidgets('dragging orders the categories; offline the order springs '
        'back with the reason', (tester) async {
      await pump(tester);
      await dragLastUp(tester);
      expect(server.bodies['PATCH /budget/categories/reorder'], {
        'type': 'expense',
        'order': ['haustiere', 'housing', 'food'],
      });
      expect(
        top(tester, 'Haustiere'),
        lessThan(top(tester, 'Wohnen / Zuhause')),
      );

      server.offline = true;
      await dragLastUp(tester);
      expect(
        find.text(
          'Ohne Verbindung zum Server geht das nicht. Deine Eingaben '
          'bleiben stehen.',
        ),
        findsOneWidget,
      );
      expect(top(tester, 'Haustiere'), lessThan(top(tester, 'Lebensmittel')));
      expect(keysOf('expense'), ['haustiere', 'housing', 'food']);
      server.offline = false;
    });

    testWidgets('reading only, nothing offers to change', (tester) async {
      await pump(tester, mayWrite: false);
      expect(find.text('Neue Kategorie'), findsNothing);
      expect(find.byIcon(Icons.drag_handle), findsNothing);
      await tester.tap(find.text('Haustiere'));
      await tester.pumpAndSettle();
      expect(find.text('Futter'), findsOneWidget);
      expect(find.byTooltip('Kategorie ändern'), findsNothing);
      expect(find.text('Neue Unterkategorie'), findsNothing);
      await tester.tap(find.text('Futter'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
    });
  });
}
