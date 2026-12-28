import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/area_order.dart';
import 'package:yuvomi_mobile/core/account/own_account.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_origins.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/more/own_settings_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import 'support/fake_jobs.dart';
import 'support/fake_notifier.dart';
import 'support/fake_server.dart';
import 'support/memory_session_store.dart';

/// The own order of the areas, as the web app keeps it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  List<String> names(Iterable<WebArea> areas) => [
    for (final area in areas) areaName(area),
  ];

  group('sorting', () {
    test('without an own order follows the web app', () {
      expect(names(sortAreas(WebArea.values, const [], areaName)), [
        'dashboard',
        'calendar', 'tasks', 'rewards', 'notes', 'schedule', //
        'meals', 'recipes', 'shopping', 'pantry', 'housekeeping', 'waste',
        'documents', 'inventory', //
        'contacts', 'birthdays', 'health', //
        'budget', 'settings',
      ]);
    });

    test('moves within a section only', () {
      final sorted = names(
        sortAreas(
          [WebArea.waste, WebArea.notes, WebArea.contacts, WebArea.calendar],
          const ['contacts', 'waste', 'notes'],
          areaName,
        ),
      );
      expect(sorted, ['notes', 'calendar', 'waste', 'contacts']);
    });

    test('the kitchen stands where the first of its areas stands', () {
      final sorted = names(
        sortAreas(
          [WebArea.documents, WebArea.pantry, WebArea.waste, WebArea.meals],
          const ['waste', 'pantry', 'documents'],
          areaName,
        ),
      );
      // The kitchen's own order stays among its areas.
      expect(sorted, ['waste', 'meals', 'pantry', 'documents']);
    });

    test('the kitchen as one, and back as the server takes it', () {
      expect(collapseKitchen(['recipes', 'waste', 'meals', 'waste']), [
        kitchen,
        'waste',
      ]);
      expect(expandKitchen(['waste', kitchen, 'notes']), [
        'waste',
        'meals',
        'recipes',
        'shopping',
        'pantry',
        'notes',
      ]);
    });
  });

  late FakeServer server;
  late AppDatabase db;
  late MemorySessionStore store;

  setUpAll(initializeDateFormatting);

  setUp(() {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
    store = MemorySessionStore(
      Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        account: const Account(
          user: SessionUser(
            id: 1,
            username: 'ada',
            displayName: 'Ada',
            avatarColor: '#FF2D55',
          ),
          modules: {
            'tasks': 'write',
            'calendar': 'write',
            'notes': 'write',
            'shopping': 'write',
            'meals': 'write',
            'waste': 'read',
            'contacts': 'read',
          },
        ),
      ),
    );
  });

  tearDown(() => db.close());

  List<Override> overrides() => [
    sessionStoreProvider.overrideWithValue(store),
    databaseProvider.overrideWithValue(db),
    httpClientFactoryProvider.overrideWithValue(() => server.client),
    reminderNotifierProvider.overrideWithValue(FakeNotifier()),
    backgroundJobsProvider.overrideWithValue(FakeJobs()),
  ];

  test('the sync keeps the order as the server lists it', () async {
    server.moduleOrder = ['waste', 'notes'];
    final engine = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
    )..readableModules = const {'tasks'};

    await engine.run();

    expect(await readAreaOrder(db), ['waste', 'notes']);
  });

  group('saving', () {
    late ProviderContainer c;

    setUp(() async {
      c = ProviderContainer(overrides: overrides());
      addTearDown(c.dispose);
      await c.read(authProvider.future);
    });

    test(
      'sends the kitchen as its areas and keeps what was not shown',
      () async {
        await db.writeMeta(areaOrderKey, '["third-party-wetter","notes"]');

        final kept = await c.read(areaOrderSaverProvider).save([
          'notes',
          'calendar',
          kitchen,
          'waste',
        ]);

        expect(server.bodies['PUT /preferences'], {
          'module_order': [
            'notes',
            'calendar',
            'meals',
            'recipes',
            'shopping',
            'pantry',
            'waste',
            'third-party-wetter',
          ],
        });
        expect(kept, server.moduleOrder);
        expect(await readAreaOrder(db), server.moduleOrder);
      },
    );

    test('without a connection nothing changes', () async {
      await db.writeMeta(areaOrderKey, '["notes"]');
      server.offline = true;

      await expectLater(
        c.read(areaOrderSaverProvider).save(['calendar', 'notes']),
        throwsA(
          isA<AccountException>().having(
            (e) => e.failure,
            'failure',
            AccountFailure.offline,
          ),
        ),
      );
      expect(await readAreaOrder(db), ['notes']);
    });
  });

  group('the page', () {
    Future<void> show(WidgetTester tester) async {
      tester.view
        // Tall enough for the whole page: a list builds only what is in view.
        ..physicalSize = const Size(800, 5000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(),
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const OwnSettingsScreen(),
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      await tester.pumpAndSettle();
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pumpAndSettle();
    }

    ReorderableListView list(WidgetTester tester, int index) => tester
        .widgetList<ReorderableListView>(find.byType(ReorderableListView))
        .elementAt(index);

    testWidgets('offers each section with the kitchen as one', (tester) async {
      await show(tester);

      expect(find.text('Reihenfolge der Bereiche'), findsOneWidget);
      expect(find.text('Planen'), findsOneWidget);
      expect(find.text('Haushalt'), findsOneWidget);
      // Contacts and birthdays are the people's section.
      expect(find.text('Menschen'), findsOneWidget);
      // The kitchen as one entry of the order; the bar below names it too.
      expect(
        find.descendant(
          of: find.byType(ReorderableListView),
          matching: find.text('Küche'),
        ),
        findsOneWidget,
      );
      expect(find.text('Mahlzeiten, Rezepte, Einkauf'), findsOneWidget);
      expect(find.text('Finanzen'), findsNothing);
      expect(find.byType(ReorderableListView), findsNWidgets(3));
    });

    testWidgets('moves an area and saves at once', (tester) async {
      await show(tester);

      // "Notizen" before "Kalender".
      list(tester, 0).onReorderItem!(2, 0);
      await settle(tester);

      expect(server.moduleOrder.take(3), ['notes', 'calendar', 'tasks']);
      expect(await readAreaOrder(db), server.moduleOrder);
      final titles = tester
          .widgetList<ListTile>(
            find.descendant(
              of: find.byWidget(list(tester, 0)),
              matching: find.byType(ListTile),
            ),
          )
          .map((tile) => (tile.title! as Text).data)
          .toList();
      expect(titles, ['Notizen', 'Kalender', 'Aufgaben']);
    });

    testWidgets('without a connection the order stays and says why', (
      tester,
    ) async {
      await show(tester);
      server.offline = true;

      list(tester, 0).onReorderItem!(2, 0);
      await settle(tester);

      expect(server.moduleOrder, isEmpty);
      expect(
        find.text('Das geht nur mit Verbindung zum Server.'),
        findsOneWidget,
      );
    });
  });
}
