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
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/pantry/pantry.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/widgets/common.dart' show dayKey;
import 'package:yuvomi_mobile/features/pantry/pantry_locations_screen.dart';
import 'package:yuvomi_mobile/features/pantry/pantry_screen.dart';
import 'package:yuvomi_mobile/features/today/today_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/held_client.dart';
import '../support/memory_session_store.dart';

Session _session(FakeServer server, String pantry, String shopping) => Session(
  server: Uri.parse('https://yuvomi.test'),
  credential: server.credential,
  account: Account(
    user: const SessionUser(
      id: 2,
      username: 'ben',
      displayName: 'Ben',
      avatarColor: '#34C759',
    ),
    modules: {'pantry': pantry, 'shopping': shopping},
  ),
);

void main() {
  setUpAll(() => initializeDateFormatting('de'));

  final now = DateTime.now();
  String day(int offset) =>
      dayKey(DateTime(now.year, now.month, now.day + offset));

  test('products with their batches, their stock and their dates', () {
    final stock = PantryStock.of(
      pantryRows({
        'data': [
          {
            'id': 1,
            'name': 'Mehl',
            'quantity': 2,
            'unit': 'kg',
            'location_id': 1,
            'location_name': 'Vorratsschrank',
            'category': 'Backwaren',
            'expires_on': '2026-12-18',
            'min_quantity': 3,
            'product_id': 1,
          },
          {
            'id': 3,
            'name': 'Mehl',
            'quantity': 0.5,
            'unit': 'kg',
            'location_id': 4,
            'location_name': 'Keller',
            'product_id': 1,
          },
          {
            'id': 2,
            'name': 'Tomaten',
            'quantity': 3,
            'unit': 'can',
            'location_id': 1,
            'expires_on': '2026-12-10',
            'product_id': 2,
          },
          {'id': 9, 'name': 'Lose', 'quantity': 1, 'unit': 'quatsch'},
        ],
        'products': [
          {
            'id': 1,
            'name': 'Mehl',
            'unit': 'kg',
            'category': 'Backwaren',
            'min_quantity': 3,
          },
          {'id': 2, 'name': 'Tomaten', 'unit': 'can'},
          {'id': 5, 'name': 'Milch', 'unit': 'l', 'min_quantity': 1},
          {'id': 6, 'name': 'Salz', 'unit': 'pcs'},
        ],
        'locations': [
          {'id': 4, 'name': 'Keller', 'icon': 'warehouse', 'sort_order': 3},
          {
            'id': 1,
            'name': 'Vorratsschrank',
            'icon': 'archive',
            'sort_order': 0,
          },
        ],
        'categories': [
          {'id': 2, 'name': 'Backwaren', 'sort_order': 1},
          {'id': 1, 'name': 'Obst & Gemüse', 'sort_order': 0},
        ],
      }),
    );
    expect([for (final l in stock.locations) l.id], [1, 4]);
    expect(stock.categories, ['Obst & Gemüse', 'Backwaren']);
    expect(
      [for (final p in stock.products) p.name],
      ['Lose', 'Mehl', 'Milch', 'Salz', 'Tomaten'],
    );
    final flour = stock.products[1];
    expect(flour.total, 2.5);
    expect((flour.low, flour.out, flour.missing), (true, false, 0.5));
    expect([for (final b in flour.batches) b.id], [1, 3]);
    final milk = stock.products[2];
    expect(milk.batches, isEmpty);
    expect((milk.out, milk.missing), (true, 1));
    final salt = stock.products[3];
    expect((salt.out, salt.low, salt.missing), (false, false, null));
    // A unit the app does not know stays what the server calls it; only a
    // row without one counts in pieces.
    expect(stock.products.first.unit, 'quatsch');
    expect(pantryUnitOf(null), 'pcs');
    expect(pantryUnitOf(''), 'pcs');

    final today = DateTime(2026, 12, 14);
    final tomatoes = stock.item(2)!;
    expect(pantryDaysLeft(tomatoes, today), -4);
    expect(
      (pantryExpired(tomatoes, today), pantrySoon(tomatoes, today)),
      (true, false),
    );
    expect(pantrySoon(stock.item(1)!, today), isTrue);
    expect(
      pantrySoon(PantryItem(id: 7, name: 'X', expiresOn: '2026-12-21'), today),
      isTrue,
    );
    expect(
      pantrySoon(PantryItem(id: 7, name: 'X', expiresOn: '2026-12-22'), today),
      isFalse,
    );
    expect(pantryDaysLeft(stock.item(3)!, today), isNull);
    expect(
      [
        pantryStep('g'),
        pantryStep('kg'),
        pantryStep('can'),
        pantryStep('tube'),
        pantryStep('quatsch'),
      ],
      [100, 0.5, 1, 1, 1],
    );
  });

  test('a sync keeps the pantry; without the right it forgets it', () async {
    final server = FakeServer()..userId = 2;
    server.addPantryItem('Mehl', quantity: 2, unit: 'kg', location: 1);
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
    )..readableModules = const {'pantry'};
    await engine.run(fresh: true);
    final stock = PantryStock.of(await AreaStore(db).read(pantryArea));
    expect(stock.items.single.locationName, 'Vorratsschrank');
    expect(stock.locations, hasLength(5));
    expect(stock.categories, hasLength(9));

    engine.readableModules = const {};
    await engine.run(fresh: true);
    expect(await AreaStore(db).read(pantryArea), isEmpty);
  });

  group('the pages', () {
    late FakeServer server;
    late AppDatabase db;

    late HeldClient held;

    setUp(() {
      server = FakeServer()..userId = 2;
      held = HeldClient(server.client);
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
      String pantry = 'write',
      String shopping = 'write',
      Widget page = const PantryScreen(),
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
        await AreaStore(db)
            .replace(pantryArea, await readPantryRows(api), idOf: pantryRowId);
        await db.writeMeta(
          AreaStore.readAtKey(pantryArea),
          DateTime.now().toUtc().toIso8601String(),
        );
      });
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (context, state) => page),
          GoRoute(
            path: '/more/pantry',
            builder: (context, state) => const PantryScreen(),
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
              MemorySessionStore(_session(server, pantry, shopping)),
            ),
            databaseProvider.overrideWithValue(db),
            httpClientFactoryProvider.overrideWithValue(() => held),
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
      await tester.ensureVisible(finder.first);
      await tester.tap(finder.first);
      await settle(tester);
    }

    Future<void> type(WidgetTester tester, String key, String text) async {
      await tester.ensureVisible(byKey(key));
      await tester.enterText(byKey(key), text);
      await settle(tester);
    }

    Future<void> choose(WidgetTester tester, String key, String text) async {
      await tap(tester, byKey(key));
      await tap(tester, find.text(text).last);
    }

    testWidgets('products by category, one with several batches as a whole; '
        'the filters and the search', (tester) async {
      final flour = server.addPantryItem(
        'Mehl',
        quantity: 2,
        unit: 'kg',
        location: 1,
        category: 'Backwaren',
        expiresOn: day(3),
        minQuantity: 3,
      );
      final cellar = server.addPantryItem(
        'Mehl',
        quantity: 0.5,
        unit: 'kg',
        location: 4,
        category: 'Backwaren',
      );
      final tomatoes = server.addPantryItem(
        'Tomaten',
        quantity: 3,
        unit: 'can',
        location: 1,
        expiresOn: day(-4),
      );
      final milk = server.addPantryItem(
        'Milch',
        unit: 'l',
        location: 2,
        category: 'Milchprodukte',
        notes: 'angebrochen',
        expiresOn: day(0),
      );
      await show(tester);
      for (final header in [
        'Backwaren (1)',
        'Milchprodukte (1)',
        'Sonstiges (1)',
      ]) {
        expect(find.text(header), findsOneWidget);
      }
      final product = server.pantryProducts.first['id'];
      expect(
        inside('pantry product $product', find.text('2,5 kg insgesamt')),
        findsOneWidget,
      );
      expect(
        inside('pantry product $product', find.text('2 Orte')),
        findsOneWidget,
      );
      expect(
        inside('pantry product $product', find.text('Fast leer')),
        findsOneWidget,
      );
      expect(
        inside('pantry item $tomatoes', find.text('Vor 4 Tagen abgelaufen')),
        findsOneWidget,
      );
      expect(
        inside('pantry item $tomatoes', find.text('3 Dosen')),
        findsOneWidget,
      );
      expect(
        inside('pantry item $milk', find.text('Läuft heute ab')),
        findsOneWidget,
      );
      for (final chip in [
        'Abgelaufen 1',
        'Läuft bald ab 2',
        'Fast leer 1',
        'Vorratsschrank 2',
        'Kühlschrank 1',
        'Keller 1',
      ]) {
        expect(find.text(chip), findsOneWidget, reason: chip);
      }

      // The batches inside a product show where they are.
      await tap(tester, byKey('pantry product $product'));
      expect(
        inside('pantry item $cellar', find.text('Keller')),
        findsOneWidget,
      );

      await tap(tester, byKey('pantry filter soon'));
      expect(byKey('pantry item $tomatoes'), findsNothing);
      expect(
        tester.getTopLeft(byKey('pantry item $milk')).dy,
        lessThan(tester.getTopLeft(byKey('pantry item $flour')).dy),
      );
      await tap(tester, byKey('pantry filter expired'));
      expect(byKey('pantry item $tomatoes'), findsOneWidget);
      expect(byKey('pantry item $milk'), findsNothing);
      await tap(tester, byKey('pantry filter location 4'));
      expect(byKey('pantry item $cellar'), findsOneWidget);
      expect(byKey('pantry item $flour'), findsNothing);

      await tap(tester, byKey('pantry filter all'));
      await type(tester, 'pantry search', 'angebr');
      expect(byKey('pantry item $milk'), findsOneWidget);
      expect(byKey('pantry item $tomatoes'), findsNothing);
      await type(tester, 'pantry search', 'keller');
      expect(byKey('pantry item $cellar'), findsOneWidget);
      expect(byKey('pantry item $milk'), findsNothing);
      await type(tester, 'pantry search', 'Quark');
      expect(find.text('Kein Artikel gefunden.'), findsOneWidget);
    });

    testWidgets('"−" and "+" send the amount once, after the pause; '
        'offline it goes back', (tester) async {
      final flour = server.addPantryItem('Mehl', quantity: 2, unit: 'kg');
      await show(tester);
      await tester.tap(byKey('pantry increase $flour'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(byKey('pantry increase $flour'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(server.requests.where((r) => r.startsWith('PATCH')), isEmpty);
      expect(inside('pantry item $flour', find.text('3 kg')), findsOneWidget);
      await settle(tester);
      expect(server.requests.where((r) => r.startsWith('PATCH')), [
        'PATCH /pantry/$flour',
      ]);
      expect(server.bodies['PATCH /pantry/$flour'], {
        'quantity': 3,
        'expected_version': 1,
      });
      expect(server.pantryItems.single['quantity'], 3);

      server.offline = true;
      await tap(tester, byKey('pantry decrease $flour'));
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(inside('pantry item $flour', find.text('3 kg')), findsOneWidget);
    });

    testWidgets('an amount somebody else changed meanwhile stays, and the '
        'page says so; the next tap counts from there', (tester) async {
      final flour = server.addPantryItem('Mehl', quantity: 5, unit: 'kg');
      await show(tester);
      server.pantryItems.single
        ..['quantity'] = 1
        ..['version'] = 2;
      await tap(tester, byKey('pantry decrease $flour'));
      expect(server.pantryItems.single['quantity'], 1);
      expect(
        find.text(
          'Der Artikel wurde inzwischen geändert. Du siehst jetzt den neuen '
          'Stand.',
        ),
        findsOneWidget,
      );
      expect(inside('pantry item $flour', find.text('1 kg')), findsOneWidget);
      await tap(tester, byKey('pantry increase $flour'));
      expect(server.pantryItems.single['quantity'], 1.5);
      // Its own change moves the version on: no refusal the next time.
      await tap(tester, byKey('pantry increase $flour'));
      expect(server.pantryItems.single['quantity'], 2);
    });

    testWidgets('under "Fast leer" a product keeps its place while its '
        'amount is changed, also once there is enough', (tester) async {
      server.addPantryItem('Eier', quantity: 1, minQuantity: 10);
      final flour = server.addPantryItem(
        'Mehl',
        quantity: 2,
        unit: 'kg',
        minQuantity: 3,
      );
      server.addPantryItem('Salz', quantity: 9, minQuantity: 10);
      await show(tester);
      await tap(tester, byKey('pantry filter low'));
      List<String> rows() =>
          [
            for (final name in ['Eier', 'Mehl', 'Salz'])
              if (find.text(name).evaluate().isNotEmpty) name,
          ]..sort(
            (a, b) => tester
                .getTopLeft(find.text(a))
                .dy
                .compareTo(tester.getTopLeft(find.text(b)).dy),
          );
      expect(rows(), ['Eier', 'Mehl', 'Salz']);
      // 2.5 of 3 is more than 9 of 10 lacks; 3 of 3 is enough.
      for (var i = 0; i < 4; i++) {
        await tap(tester, byKey('pantry increase $flour'));
        expect(rows(), ['Eier', 'Mehl', 'Salz']);
      }
      expect(find.text('2 Artikel fast leer'), findsOneWidget);
      // Chosen anew, the filter shows what runs short now.
      await tap(tester, byKey('pantry filter low'));
      expect(rows(), ['Eier', 'Salz']);
    });

    testWidgets('the last one under "Fast leer" stays there as well', (
      tester,
    ) async {
      final flour = server.addPantryItem(
        'Mehl',
        quantity: 2.5,
        unit: 'kg',
        minQuantity: 3,
      );
      await show(tester);
      await tap(tester, byKey('pantry filter low'));
      await tap(tester, byKey('pantry increase $flour'));
      await tap(tester, byKey('pantry increase $flour'));
      expect(byKey('pantry filter low'), findsOneWidget);
      expect(byKey('pantry item $flour'), findsOneWidget);
      await type(tester, 'pantry search', 'Me');
      expect(byKey('pantry filter low'), findsNothing);
    });

    for (final (status, text) in [
      (
        503,
        'Es ist unklar, ob deine Änderung an „Mehl“ übernommen wurde. Bitte '
            'prüfe den Bestand.',
      ),
      (
        409,
        'Deine Änderung an „Mehl“ wurde nicht bestätigt. Bitte prüfe den '
            'Bestand.',
      ),
    ]) {
      testWidgets('a step that failed with $status as its row went away '
          'is said afterwards', (tester) async {
        final flour = server.addPantryItem('Mehl', quantity: 2, unit: 'kg');
        await show(tester);
        server.failures.add((
          method: 'PATCH',
          path: '/pantry/$flour',
          status: status,
        ));
        await tester.tap(byKey('pantry increase $flour'));
        await tester.pump();
        await type(tester, 'pantry search', 'Quark');
        expect(byKey('pantry item $flour'), findsNothing);
        expect(find.text(text), findsOneWidget);
      });
    }

    testWidgets('a step already on its way as its row goes is answered '
        'afterwards', (tester) async {
      final flour = server.addPantryItem('Mehl', quantity: 2, unit: 'kg');
      await show(tester);
      final gate = held.hold('PATCH', '/pantry/$flour');
      server.failures.add((
        method: 'PATCH',
        path: '/pantry/$flour',
        status: 409,
      ));
      await tester.tap(byKey('pantry increase $flour'));
      await tester.pump(const Duration(seconds: 2));
      await type(tester, 'pantry search', 'Quark');
      expect(byKey('pantry item $flour'), findsNothing);
      expect(find.textContaining('nicht bestätigt'), findsNothing);
      gate.complete();
      await settle(tester);
      expect(find.textContaining('nicht bestätigt'), findsOneWidget);
    });

    testWidgets('a server that counts no versions gets the amount alone', (
      tester,
    ) async {
      final flour = server.addPantryItem('Mehl', quantity: 2, unit: 'kg');
      server.pantryVersions = false;
      await show(tester);
      await tap(tester, byKey('pantry increase $flour'));
      expect(server.bodies['PATCH /pantry/$flour'], {'quantity': 2.5});
    });

    testWidgets('an amount taken out: the server subtracts, more than is '
        'there leaves 0 and says so, "Rückgängig" puts it back', (
      tester,
    ) async {
      final flour = server.addPantryItem('Mehl', quantity: 250, unit: 'g');
      await show(tester);
      await tap(tester, find.text('Mehl'));
      await tap(tester, byKey('pantry take'));
      expect(find.text('Aus „Mehl“ entnehmen'), findsOneWidget);
      expect(find.text('Vorrätig: 250 g'), findsOneWidget);
      await type(tester, 'pantry take amount', '30');
      await tap(tester, byKey('pantry take submit'));
      expect(server.bodies['POST /pantry/$flour/take'], {'amount': 30});
      expect(server.pantryItems.single['quantity'], 220);
      expect(find.text('30 g aus „Mehl“ entnommen.'), findsOneWidget);
      expect(inside('pantry item $flour', find.text('220 g')), findsOneWidget);

      await tap(tester, find.text('Rückgängig'));
      expect(server.bodies['POST /pantry/$flour/take/undo'], {'amount': 30});
      expect(server.pantryItems.single['quantity'], 250);

      await tap(tester, find.text('Mehl'));
      await tap(tester, byKey('pantry take'));
      await type(tester, 'pantry take amount', '0');
      await tap(tester, byKey('pantry take submit'));
      expect(find.text('Aus „Mehl“ entnehmen'), findsOneWidget);
      await type(tester, 'pantry take amount', '300');
      expect(
        find.text('Mehr als vorrätig: der Bestand geht auf 0.'),
        findsOneWidget,
      );
      await tap(tester, byKey('pantry take submit'));
      expect(server.pantryItems.single['quantity'], 0);
      expect(
        find.text('„Mehl“ ist aufgebraucht: 250 g entnommen.'),
        findsOneWidget,
      );
    });

    testWidgets('a server that has no taking out says so in the dialog', (
      tester,
    ) async {
      final flour = server.addPantryItem('Mehl', quantity: 250, unit: 'g');
      await show(tester);
      await tap(tester, find.text('Mehl'));
      await tap(tester, byKey('pantry take'));
      await type(tester, 'pantry take amount', '30');
      // Before v2.99 the web server answers for the route: no sentence.
      server.answers.add((
        method: 'POST',
        path: RegExp('/pantry/$flour/take\$'),
        status: 404,
        body: null,
      ));
      await tap(tester, byKey('pantry take submit'));
      expect(find.text('Aus „Mehl“ entnehmen'), findsOneWidget);
      expect(
        find.textContaining('Dieser Server kann das Entnehmen noch nicht.'),
        findsOneWidget,
      );
      expect(server.pantryItems.single['quantity'], 250);
    });

    testWidgets('a new batch: a name first, then all the form holds', (
      tester,
    ) async {
      await show(tester);
      expect(find.text('Der Vorrat ist noch leer'), findsOneWidget);
      await tap(tester, byKey('pantry add'));
      await tap(tester, byKey('pantry save'));
      expect(find.text('Name ist erforderlich'), findsOneWidget);
      expect(server.requests.where((r) => r == 'POST /pantry'), isEmpty);

      await type(tester, 'pantry name', 'Reis');
      await type(tester, 'pantry quantity', '1,5');
      await choose(tester, 'pantry unit', 'kg');
      await choose(tester, 'pantry location', 'Keller');
      await choose(tester, 'pantry category', 'Backwaren');
      await tap(tester, byKey('pantry expires'));
      await tap(tester, find.text('OK'));
      await tap(tester, byKey('pantry more'));
      await type(tester, 'pantry min', '2');
      await type(tester, 'pantry notes', 'Beutel offen');
      await tap(tester, byKey('pantry save'));
      expect(server.bodies['POST /pantry'], {
        'name': 'Reis',
        'quantity': 1.5,
        'unit': 'kg',
        'location_id': 4,
        'category': 'Backwaren',
        'expires_on': day(0),
        'notes': 'Beutel offen',
        'min_quantity': 2,
      });
      expect(find.text('Artikel hinzugefügt.'), findsOneWidget);
      final rice = server.pantryItems.single['id'];
      expect(inside('pantry item $rice', find.text('1,5 kg')), findsOneWidget);
    });

    testWidgets('a change sends the batch as a whole, the minimum only '
        'where it changed; offline the form says so', (tester) async {
      final tomatoes = server.addPantryItem(
        'Tomaten',
        quantity: 3,
        unit: 'can',
        location: 1,
        minQuantity: 1,
      );
      await show(tester);
      await tap(tester, find.text('Tomaten'));
      expect(find.text('Artikel bearbeiten'), findsOneWidget);
      await type(tester, 'pantry quantity', '2');
      await tap(tester, byKey('pantry save'));
      final body = server.bodies['PUT /pantry/$tomatoes']!;
      expect(body['quantity'], 2);
      expect(body['location_id'], 1);
      expect(body.containsKey('min_quantity'), isFalse);
      expect(find.text('Artikel aktualisiert.'), findsOneWidget);

      server.offline = true;
      await tap(tester, find.text('Tomaten'));
      await type(tester, 'pantry quantity', '1');
      await tap(tester, byKey('pantry save'));
      expect(byKey('pantry failure'), findsOneWidget);
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
    });

    testWidgets('a tube from the web app stays a tube: the row names it, a '
        'change sends it back', (tester) async {
      final paste = server.addPantryItem(
        'Zahnpasta',
        quantity: 2,
        unit: 'tube',
      );
      await show(tester);
      expect(
        inside('pantry item $paste', find.text('2 Tuben')),
        findsOneWidget,
      );

      await tap(tester, find.text('Zahnpasta'));
      await type(tester, 'pantry quantity', '1');
      await tap(tester, byKey('pantry save'));
      expect(server.bodies['PUT /pantry/$paste']!['unit'], 'tube');
      expect(inside('pantry item $paste', find.text('1 Tube')), findsOneWidget);
    });

    testWidgets('a unit the app does not know keeps its word and goes back as '
        'it came', (tester) async {
      server.pantryUnitsKnown.add('crate');
      // A server newer than the documented schemas.
      server.schema = null;
      final water = server.addPantryItem('Wasser', quantity: 2, unit: 'crate');
      await show(tester);
      expect(
        inside('pantry item $water', find.text('2 crate')),
        findsOneWidget,
      );

      await tap(tester, find.text('Wasser'));
      expect(inside('pantry unit', find.text('crate')), findsOneWidget);
      await type(tester, 'pantry quantity', '3');
      await tap(tester, byKey('pantry save'));
      expect(server.bodies['PUT /pantry/$water']!['unit'], 'crate');
      expect(find.text('Artikel aktualisiert.'), findsOneWidget);
    });

    testWidgets('a server that does not know the unit yet: the form says so '
        'and keeps what was entered', (tester) async {
      server.pantryUnitsKnown.removeAll(['tube', 'roll', 'box', 'portion']);
      await show(tester);
      await tap(tester, byKey('pantry add'));
      await type(tester, 'pantry name', 'Zahnpasta');
      await choose(tester, 'pantry unit', 'Tube');
      await tap(tester, byKey('pantry save'));

      expect(
        tester.widget<Text>(byKey('pantry failure')).data,
        'Der Server kennt diese Einheit noch nicht. Wähle eine andere, '
        'oder aktualisiere Yuvomi auf dem Server.',
      );
      expect(server.pantryItems, isEmpty);
      expect(find.text('Zahnpasta'), findsOneWidget);
    });

    testWidgets('deleting waits for "Rückgängig"; an empty product goes from '
        'its menu', (tester) async {
      final tomatoes = server.addPantryItem('Tomaten', unit: 'can');
      final milk = server.addPantryProduct('Milch', unit: 'l', min: 1);
      await show(tester);
      expect(inside('pantry product $milk', find.text('0 l')), findsOneWidget);
      expect(
        inside('pantry product $milk', find.text('mind. 1 l')),
        findsOneWidget,
      );
      expect(inside('pantry product $milk', find.text('Leer')), findsOneWidget);

      await tap(tester, find.text('Tomaten'));
      await tap(tester, byKey('pantry delete'));
      expect(byKey('pantry item $tomatoes'), findsNothing);
      expect(find.text('Artikel gelöscht.'), findsOneWidget);
      await tap(tester, find.text('Rückgängig'));
      expect(byKey('pantry item $tomatoes'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      expect(server.requests, isNot(contains('DELETE /pantry/$tomatoes')));

      await tap(tester, find.text('Tomaten'));
      await tap(tester, byKey('pantry delete'));
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(server.requests, contains('DELETE /pantry/$tomatoes'));
      expect(server.pantryItems, isEmpty);

      await tap(tester, byKey('pantry product menu $milk'));
      await tap(tester, byKey('pantry product delete $milk'));
      // No links that the server names: the sentence as before.
      expect(find.text('Artikel gelöscht.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(server.requests, contains('DELETE /pantry/products/$milk'));
      expect(byKey('pantry product $milk'), findsNothing);
      // Without the recipes, they are not asked for.
      expect(server.requests, isNot(contains('GET /recipes')));
    });

    testWidgets('what runs short goes on a list with what is missing, '
        'and can be taken back', (tester) async {
      final weekly = await list(tester, 'Wocheneinkauf');
      await list(tester, 'Drogerie');
      final flour = server.addPantryItem('Mehl', unit: 'kg', minQuantity: 3);
      final milk = server.addPantryProduct('Milch', unit: 'l', min: 1);
      final product = server.pantryProducts.first['id'];
      await show(tester);
      await tap(tester, byKey('pantry cart $product'));
      await tap(tester, byKey('pantry list $weekly'));
      expect(server.bodies['POST /shopping/$weekly/import-pantry'], {
        'items': [
          {'pantry_item_id': flour, 'quantity': '2 kg'},
        ],
      });
      expect(
        find.text('1 Artikel auf Wocheneinkauf übernommen.'),
        findsOneWidget,
      );
      await tap(tester, find.text('Rückgängig'));
      expect(server.requests, contains('POST /shopping/items/undo-transfer'));
      expect(find.text('Von der Einkaufsliste entfernt.'), findsOneWidget);
      expect(server.items.values.where((i) => i['list_id'] == weekly), isEmpty);

      // Everything that runs short at once; what is open there already
      // stays once.
      server.addItem(weekly, 'Mehl');
      await tap(tester, byKey('pantry filter low'));
      expect(find.text('2 Artikel fast leer'), findsOneWidget);
      await tap(tester, byKey('pantry all to shopping'));
      await tap(tester, byKey('pantry list $weekly'));
      expect(server.bodies['POST /shopping/$weekly/import-pantry']!['items'], [
        {'pantry_product_id': milk, 'quantity': '1 l'},
        {'pantry_item_id': flour, 'quantity': '2 kg'},
      ]);
      expect(
        find.text(
          '1 Artikel auf Wocheneinkauf übernommen. 1 stand schon darauf.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('the places: add, a name twice, rename, delete', (
      tester,
    ) async {
      await show(tester, page: const PantryLocationsScreen());
      await type(tester, 'pantry location new', 'Balkon');
      await tap(tester, byKey('pantry location add'));
      expect(server.bodies['POST /pantry/locations'], {'name': 'Balkon'});
      final balcony = server.pantryLocations.last['id'];
      expect(byKey('pantry location $balcony'), findsOneWidget);

      await type(tester, 'pantry location new', 'keller');
      await tap(tester, byKey('pantry location add'));
      expect(
        find.text('Diesen Lagerort gibt es schon. Wähle einen anderen Namen.'),
        findsOneWidget,
      );

      await tap(tester, byKey('pantry location $balcony'));
      await type(tester, 'pantry location name', 'Balkonkiste');
      await tap(tester, byKey('pantry location rename save'));
      expect(
        server.bodies['PUT /pantry/locations/$balcony']!['name'],
        'Balkonkiste',
      );
      expect(
        inside('pantry location $balcony', find.text('Balkonkiste')),
        findsOneWidget,
      );

      await tap(tester, byKey('pantry location delete $balcony'));
      expect(find.text('Lagerort „Balkonkiste“ löschen?'), findsOneWidget);
      await tap(tester, find.text('Löschen').last);
      expect(server.requests, contains('DELETE /pantry/locations/$balcony'));
      expect(byKey('pantry location $balcony'), findsNothing);
    });

    testWidgets('only to look at: no "+", no amounts to change, the row shows '
        'what it holds; without the shopping list no cart', (tester) async {
      server.addPantryItem(
        'Mehl',
        unit: 'kg',
        minQuantity: 3,
        notes: 'Type 405',
      );
      final product = server.pantryProducts.first['id'];
      await show(tester, pantry: 'read', shopping: 'read');
      expect(byKey('pantry add'), findsNothing);
      expect(find.byIcon(Icons.add), findsNothing);
      expect(byKey('pantry cart $product'), findsNothing);
      await tap(tester, find.text('Mehl'));
      expect(inside('pantry details', find.text('Type 405')), findsOneWidget);
      expect(inside('pantry details', find.text('3 kg')), findsOneWidget);
    });

    testWidgets('"Today" names what expires today; "More" has the pantry', (
      tester,
    ) async {
      server
        ..addPantryItem('Milch', unit: 'l', expiresOn: day(0))
        ..addPantryItem('Joghurt', expiresOn: day(0))
        ..addPantryItem('Käse', expiresOn: day(1));
      await show(tester, page: const TodayScreen());
      expect(
        inside('today pantry', find.text('Joghurt, Milch')),
        findsOneWidget,
      );
      expect(
        inside('today pantry', find.text('Läuft heute ab')),
        findsOneWidget,
      );
      await tap(tester, byKey('today pantry'));
      expect(byKey('pantry search'), findsOneWidget);
    });

    testWidgets('the kitchen has the pantry of the app', (tester) async {
      await show(tester, page: const PantryScreen(kitchen: true));
      expect(find.text('Der Vorrat ist noch leer'), findsOneWidget);
      expect(find.byKey(const ValueKey('kitchen part pantry')), findsOneWidget);
    });
  });
}
