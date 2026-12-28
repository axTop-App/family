import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/bar_order.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/pantry/pantry.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/widgets/common.dart' show dayKey;
import 'package:yuvomi_mobile/features/kitchen/kitchen_parts.dart';
import 'package:yuvomi_mobile/features/more/more_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/router.dart' show HomeShell;

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

Session _session(FakeServer server, {String pantry = 'write'}) => Session(
  server: Uri.parse('https://yuvomi.test'),
  credential: server.credential,
  account: Account(
    user: const SessionUser(
      id: 2,
      username: 'ben',
      displayName: 'Ben',
      avatarColor: '#34C759',
    ),
    // Notes, contacts and the budget can take the bar, so that the kitchen
    // can stand on "More".
    modules: {
      'pantry': pantry,
      'shopping': 'write',
      'notes': 'read',
      'contacts': 'read',
      'budget': 'read',
    },
  ),
);

void main() {
  setUpAll(() => initializeDateFormatting('de'));

  final now = DateTime.now();
  String day(int offset) =>
      dayKey(DateTime(now.year, now.month, now.day + offset));

  test('what needs somebody counts each product once, as the server does', () {
    final today = DateTime(2026, 12, 14);
    final stock = PantryStock.of(
      pantryRows({
        'data': [
          for (final (id, product, quantity, expires) in [
            (1, 1, 1, '2026-12-12'),
            (2, 1, 1, '2026-12-11'),
            (3, 2, 1, null),
            (4, 3, 5, '2026-12-14'),
          ])
            {
              'id': id,
              'name': 'P$product',
              'quantity': quantity,
              'expires_on': expires,
              'product_id': product,
            },
        ],
        'products': [
          {'id': 1, 'name': 'P1'},
          {'id': 2, 'name': 'P2', 'min_quantity': 2},
          {'id': 3, 'name': 'P3', 'min_quantity': 1},
          {'id': 4, 'name': 'P4', 'min_quantity': 1},
          {'id': 5, 'name': 'P5'},
        ],
      }),
    );
    // Two batches past their date are one product; low is one; out (no
    // batches, a minimum) is one; today's date is not past yet; a product
    // without batches and without minimum needs nobody.
    expect(stock.attention(today), 3);
    expect(stock.attention(DateTime(2026, 12, 10)), 2);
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
      WidgetTester tester,
      RouterConfig<Object> router, {
      String pantry = 'write',
    }) async {
      tester.view
        ..physicalSize = const Size(800, 3200)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        final api = ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        );
        await AreaStore(db)
            .replace(pantryArea, await readPantryRows(api), idOf: pantryRowId);
        await db.writeMeta(
          AreaStore.readAtKey(pantryArea),
          DateTime.now().toUtc().toIso8601String(),
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(_session(server, pantry: pantry)),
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

    testWidgets('"More" shows at the kitchen how many products need somebody', (
      tester,
    ) async {
      // As the web app keeps it; the sync brings it along.
      server.mobileNavOrder = ['notes', 'contacts', 'budget'];
      await tester.runAsync(
        () => db.writeMeta(barOrderKey, '["notes","contacts","budget"]'),
      );
      server
        ..addPantryItem('Quark', expiresOn: day(-2))
        ..addPantryItem('Quark', expiresOn: day(-3), location: 2)
        ..addPantryItem('Mehl', unit: 'kg', minQuantity: 2)
        ..addPantryItem('Reis', expiresOn: day(5));
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (context, state) => const MoreScreen()),
        ],
      );
      await show(tester, router);
      final badge = find.byKey(const ValueKey('more badge Küche'));
      expect(badge, findsOneWidget);
      expect(
        find.descendant(of: badge, matching: find.text('2')),
        findsOneWidget,
      );
      final semantics = tester.ensureSemantics();
      expect(
        find.bySemanticsLabel(
          RegExp('Vorrat: 2 Artikel brauchen Aufmerksamkeit'),
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('nothing that needs somebody, no number', (tester) async {
      // As the web app keeps it; the sync brings it along.
      server.mobileNavOrder = ['notes', 'contacts', 'budget'];
      await tester.runAsync(
        () => db.writeMeta(barOrderKey, '["notes","contacts","budget"]'),
      );
      server.addPantryItem('Reis', expiresOn: day(5));
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (context, state) => const MoreScreen()),
        ],
      );
      await show(tester, router);
      expect(find.text('Küche'), findsOneWidget);
      expect(find.byKey(const ValueKey('more badge Küche')), findsNothing);
    });

    testWidgets('the kitchen shows the number at the pantry', (tester) async {
      server
        ..addPantryItem('Quark', expiresOn: day(-2))
        ..addPantryItem('Mehl', unit: 'kg', minQuantity: 2);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Consumer(
              builder: (context, ref, _) => Scaffold(
                appBar: AppBar(bottom: kitchenPartsBar(ref, 'shopping')),
              ),
            ),
          ),
        ],
      );
      await show(tester, router);
      expect(find.text('Einkauf'), findsOneWidget);
      final badge = find.byKey(const ValueKey('kitchen part pantry badge'));
      expect(
        find.descendant(of: badge, matching: find.text('2')),
        findsOneWidget,
      );
      final semantics = tester.ensureSemantics();
      expect(
        find.bySemanticsLabel(
          RegExp('Vorrat: 2 Artikel brauchen Aufmerksamkeit'),
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('the kitchen tab counts what is open on all lists, '
        'not while one stands on it', (tester) async {
      await tester.runAsync(() async {
        for (final (name, items) in [
          ('Wocheneinkauf', [('Milch', false), ('Brot', true)]),
          ('Drogerie', [('Seife', false), ('Zahnpasta', false)]),
        ]) {
          final list = await db
              .into(db.shoppingLists)
              .insert(ShoppingListsCompanion.insert(name: name));
          for (final (item, checked) in items) {
            await db
                .into(db.shoppingItems)
                .insert(
                  ShoppingItemsCompanion.insert(
                    listId: list,
                    name: item,
                    category: 'Sonstiges',
                    isChecked: Value(checked),
                  ),
                );
          }
        }
      });
      Widget page(String name) => Text('Seite $name');
      final router = GoRouter(
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, shell) => HomeShell(shell: shell),
            branches: [
              for (final path in [
                '/',
                '/calendar',
                '/tasks',
                '/shopping',
                '/more',
              ])
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: path,
                      builder: (context, state) => page(path),
                    ),
                  ],
                ),
            ],
          ),
        ],
      );
      await show(tester, router);
      final badge = find.byKey(const ValueKey('tab kitchen badge'));
      expect(tester.widget<Badge>(badge).isLabelVisible, isTrue);
      expect(
        find.descendant(of: badge, matching: find.text('3')),
        findsOneWidget,
      );
      final semantics = tester.ensureSemantics();
      expect(
        find.bySemanticsLabel(RegExp('Küche: 3 offene Artikel')),
        findsOneWidget,
      );
      semantics.dispose();
      await tester.tap(find.text('Küche'));
      await settle(tester);
      expect(find.text('Seite /shopping'), findsOneWidget);
      expect(badge, findsNothing);
      expect(find.text('3'), findsNothing);
    });
  });
}
