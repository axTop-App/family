import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/bar_order.dart';
import 'package:yuvomi_mobile/core/account/own_account.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/kitchen/kitchen_parts.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/router.dart' show HomeShell;

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// The bar below as in the web app: Today, three places of the account's
/// own choice, More; the kitchen as one place with its parts.
void main() {
  setUpAll(() => initializeDateFormatting('de'));

  late FakeServer server;
  late AppDatabase db;

  setUp(() {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
  });

  Session ben({Set<String> hidden = const {}}) => Session(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    account: const Account(
      user: SessionUser(
        id: 2,
        username: 'ben',
        displayName: 'Ben',
        avatarColor: '#34C759',
      ),
      modules: {
        'calendar': 'write',
        'tasks': 'write',
        'shopping': 'write',
        'meals': 'write',
        'pantry': 'write',
        'notes': 'write',
        'contacts': 'read',
      },
    ),
    hiddenModules: hidden,
  );

  test('the sync keeps the places as the server lists them', () async {
    server.mobileNavOrder = ['notes', 'kitchen', 'calendar'];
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

    expect(await db.readMeta(barOrderKey), '["notes","kitchen","calendar"]');
    await db.close();
  });

  group('saving', () {
    late ProviderContainer c;

    setUp(() async {
      c = ProviderContainer(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore(ben())),
          databaseProvider.overrideWithValue(db),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
        ],
      );
      addTearDown(() async {
        c.dispose();
        await db.close();
      });
      await c.read(authProvider.future);
    });

    test('sends the three places and keeps what the server answers', () async {
      final kept = await c.read(barOrderSaverProvider).save([
        'notes',
        'kitchen',
        'calendar',
      ]);

      expect(server.bodies['PUT /preferences'], {
        'mobile_nav_order': ['notes', 'kitchen', 'calendar'],
      });
      expect(kept, ['notes', 'kitchen', 'calendar']);
      expect(await db.readMeta(barOrderKey), '["notes","kitchen","calendar"]');
    });

    test('without a connection nothing changes', () async {
      await db.writeMeta(barOrderKey, '["notes"]');
      server.offline = true;

      await expectLater(
        c.read(barOrderSaverProvider).save(['calendar', 'tasks', 'notes']),
        throwsA(
          isA<AccountException>().having(
            (e) => e.failure,
            'failure',
            AccountFailure.offline,
          ),
        ),
      );
      expect(await db.readMeta(barOrderKey), '["notes"]');
    });
  });

  group('the shell', () {
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pumpAndSettle();
    }

    // A page per tab, as the router of the app lays them out; the parts of
    // the kitchen with their choices.
    Widget page(String path) => Consumer(
      builder: (context, ref, _) => Scaffold(
        appBar: AppBar(
          title: Text('Seite $path'),
          bottom: switch (path) {
            '/shopping' => kitchenPartsBar(ref, 'shopping'),
            '/kitchen/meals' => kitchenPartsBar(ref, 'meals'),
            '/kitchen/recipes' => kitchenPartsBar(ref, 'recipes'),
            '/kitchen/pantry' => kitchenPartsBar(ref, 'pantry'),
            _ => null,
          },
        ),
      ),
    );

    GoRoute route(String path) =>
        GoRoute(path: path, builder: (context, state) => page(path));

    Future<GoRouter> show(
      WidgetTester tester, {
      Session? session,
      List<String> chosen = const [],
    }) async {
      server.mobileNavOrder = chosen;
      await tester.runAsync(
        () => db.writeMeta(
          barOrderKey,
          '[${chosen.map((n) => '"$n"').join(',')}]',
        ),
      );
      final router = GoRouter(
        initialLocation: '/today',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, shell) => HomeShell(shell: shell),
            branches: [
              StatefulShellBranch(routes: [route('/today')]),
              StatefulShellBranch(routes: [route('/calendar')]),
              StatefulShellBranch(routes: [route('/tasks')]),
              StatefulShellBranch(
                routes: [
                  route('/shopping'),
                  route('/kitchen/meals'),
                  route('/kitchen/recipes'),
                  route('/kitchen/pantry'),
                ],
              ),
              StatefulShellBranch(routes: [route('/more')]),
              for (final name in areaTabs)
                StatefulShellBranch(routes: [route('/tab/$name')]),
            ],
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(session ?? ben()),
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
      return router;
    }

    NavigationBar bar(WidgetTester tester) =>
        tester.widget<NavigationBar>(find.byType(NavigationBar));

    List<String> labels(WidgetTester tester) => [
      for (final d in bar(tester).destinations)
        (d as NavigationDestination).label,
    ];

    Finder inBar(String label) => find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(label),
    );

    testWidgets('without a choice: Today, calendar, tasks, kitchen, More', (
      tester,
    ) async {
      await show(tester);
      expect(labels(tester), [
        'Heute',
        'Kalender',
        'Aufgaben',
        'Küche',
        'Mehr',
      ]);
    });

    testWidgets('on a narrow phone no label breaks into two lines', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(360, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await show(tester);

      final line = tester.getSize(inBar('Mehr')).height;
      for (final label in labels(tester)) {
        expect(tester.getSize(inBar(label)).height, line, reason: label);
      }
    });

    testWidgets('the choice of the web app; an area as a tab of its own', (
      tester,
    ) async {
      await show(tester, chosen: ['notes', 'kitchen', 'calendar']);
      expect(labels(tester), ['Heute', 'Notizen', 'Küche', 'Kalender', 'Mehr']);

      await tester.tap(inBar('Notizen'));
      await settle(tester);
      expect(find.text('Seite /tab/notes'), findsOneWidget);
      expect(bar(tester).selectedIndex, 1);
    });

    testWidgets('what is hidden gives its place to the next', (tester) async {
      await show(
        tester,
        session: ben(hidden: {'notes'}),
        chosen: ['notes', 'kitchen', 'calendar'],
      );
      expect(labels(tester), [
        'Heute',
        'Küche',
        'Kalender',
        'Aufgaben',
        'Mehr',
      ]);
    });

    testWidgets('what is open without a place marks "More", and back goes '
        'there', (tester) async {
      final router = await show(
        tester,
        chosen: ['notes', 'contacts', 'kitchen'],
      );
      router.go('/tasks');
      await settle(tester);
      expect(find.text('Seite /tasks'), findsOneWidget);
      expect(labels(tester), ['Heute', 'Notizen', 'Kontakte', 'Küche', 'Mehr']);
      expect(bar(tester).selectedIndex, 4);

      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('Seite /more'), findsOneWidget);
    });

    testWidgets('the kitchen offers its parts and keeps the one it shows', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(inBar('Küche'));
      await settle(tester);
      expect(find.text('Seite /shopping'), findsOneWidget);
      for (final part in ['meals', 'shopping', 'pantry']) {
        expect(find.byKey(ValueKey('kitchen part $part')), findsOneWidget);
      }
      // The recipes go with the meals.
      expect(find.byKey(const ValueKey('kitchen part recipes')), findsOne);

      await tester.tap(find.byKey(const ValueKey('kitchen part recipes')));
      await settle(tester);
      expect(find.text('Seite /kitchen/recipes'), findsOneWidget);
      expect(bar(tester).selectedIndex, 3);

      await tester.tap(inBar('Heute'));
      await settle(tester);
      await tester.tap(inBar('Küche'));
      await settle(tester);
      expect(find.text('Seite /kitchen/recipes'), findsOneWidget);
      // Tapped once more, it stays.
      await tester.tap(inBar('Küche'));
      await settle(tester);
      expect(find.text('Seite /kitchen/recipes'), findsOneWidget);
    });

    testWidgets('switched off while its tab is open, the area leaves the bar '
        'and the tab stays', (tester) async {
      final router = await show(tester);
      router.go('/tasks');
      await settle(tester);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      await tester.runAsync(
        () => c.read(authProvider.notifier).updateDisabledModules({'tasks'}),
      );
      await settle(tester);

      expect(find.text('Seite /tasks'), findsOneWidget);
      expect(labels(tester), ['Heute', 'Kalender', 'Küche', 'Notizen', 'Mehr']);
      expect(bar(tester).selectedIndex, 4);
    });
  });

  test('without the shopping list the kitchen opens its first part', () {
    final noShopping = Session(
      server: Uri.parse('https://yuvomi.test'),
      credential: 'x',
      account: const Account(
        user: SessionUser(
          id: 2,
          username: 'ben',
          displayName: 'Ben',
          avatarColor: '#34C759',
        ),
        modules: {'meals': 'write', 'pantry': 'read'},
      ),
    );
    expect(kitchenRedirect(noShopping), '/kitchen/meals');
    expect(kitchenRedirect(ben()), isNull);
  });
}
