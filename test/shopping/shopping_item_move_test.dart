import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_list_screen.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_repository.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// A shopping item moves to another list with everything it carries, as
/// in the web app's "Artikel bearbeiten", with and without a connection.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late OutboxQueue queue;
  late SyncEngine engine;
  late int week;
  late int drugstore;
  late int toothpaste;

  setUp(() async {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
    queue = OutboxQueue(db);
    engine = SyncEngine(
      db: db,
      queue: queue,
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
    )..readableModules = const {'shopping'};
    week = server.addList('Wocheneinkauf');
    drugstore = server.addList('Drogerie');
    toothpaste = server.addItem(week, 'Zahnpasta');
    server.items[toothpaste]!['notes'] = 'die blaue';
    server.addItem(drugstore, 'Seife');
    await engine.run();
  });

  tearDown(() => db.close());

  ShoppingRepository repository() =>
      ShoppingRepository(db: db, queue: queue, onChanged: () {});

  Future<ShoppingItemRow> local(String name) => (db.select(
    db.shoppingItems,
  )..where((i) => i.name.equals(name))).getSingle();

  Future<int> localList(int serverId) async => (await (db.select(
    db.shoppingLists,
  )..where((l) => l.serverId.equals(serverId))).getSingle()).id;

  Future<void> move(ShoppingItemRow item, int listId) =>
      repository().updateItem(
        item,
        name: item.name,
        quantity: item.quantity,
        category: item.category,
        notes: item.notes,
        url: item.url,
        listId: listId,
      );

  group('the repository', () {
    test('moves the item at once and the server follows', () async {
      final target = await localList(drugstore);
      await move(await local('Zahnpasta'), target);

      final moved = await local('Zahnpasta');
      expect(moved.listId, target);
      expect(moved.sortOrder, (await local('Seife')).sortOrder + 1);
      expect(moved.notes, 'die blaue');

      await engine.run();
      expect(server.itemPatches.single, {
        'id': toothpaste,
        'list_id': drugstore,
      });
      expect(server.items[toothpaste]!['list_id'], drugstore);
      expect(server.items[toothpaste]!['notes'], 'die blaue');
      expect(await db.select(db.outbox).get(), isEmpty);
      final after = await local('Zahnpasta');
      expect(after.listId, target);
      expect(after.serverId, toothpaste);
    });

    test('moves without a connection, and sends when there is one', () async {
      final target = await localList(drugstore);
      server.offline = true;
      await move(await local('Zahnpasta'), target);
      await expectLater(engine.run(), throwsA(anything));
      expect((await local('Zahnpasta')).listId, target);
      expect(server.items[toothpaste]!['list_id'], week);

      server.offline = false;
      await engine.run();
      expect(server.items[toothpaste]!['list_id'], drugstore);
      expect((await local('Zahnpasta')).listId, target);
    });

    test('a list filed offline is sent first and then named', () async {
      server.offline = true;
      final repo = repository();
      final fresh = await repo.createList('Baumarkt');
      await move(await local('Zahnpasta'), fresh);

      server.offline = false;
      await engine.run();
      final made = server.lists.values.singleWhere(
        (l) => l['name'] == 'Baumarkt',
      );
      expect(server.items[toothpaste]!['list_id'], made['id']);
    });

    test('a move the server refuses puts the item back where it is', () async {
      final target = await localList(drugstore);
      await move(await local('Zahnpasta'), target);
      // Somebody deleted the list on the server meanwhile.
      server.lists.remove(drugstore);
      server.versions.remove(drugstore);

      await engine.run();
      await engine.run();

      final back = await local('Zahnpasta');
      expect(back.listId, await localList(week));
      expect(server.items[toothpaste]!['list_id'], week);
      final issue = (await db.select(db.syncIssues).get()).single;
      expect(issue.subject, 'Zahnpasta');
    });

    test('the same list is no move', () async {
      final item = await local('Zahnpasta');
      await move(item, item.listId);
      expect(await db.select(db.outbox).get(), isEmpty);
    });
  });

  group('the sheet', () {
    setUpAll(initializeDateFormatting);

    List<Override> overrides() => [
      sessionStoreProvider.overrideWithValue(
        MemorySessionStore(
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
              modules: {'shopping': 'write'},
            ),
          ),
        ),
      ),
      databaseProvider.overrideWithValue(db),
      httpClientFactoryProvider.overrideWithValue(() => server.client),
      reminderNotifierProvider.overrideWithValue(FakeNotifier()),
      backgroundJobsProvider.overrideWithValue(FakeJobs()),
    ];

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pumpAndSettle();
    }

    Future<void> show(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final list = await localList(week);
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
            home: ShoppingListScreen(listId: list),
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      await settle(tester);
    }

    testWidgets('"Liste" moves the item and says where it went', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.text('Zahnpasta'));
      await settle(tester);

      expect(find.text('Liste'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('item list')));
      await settle(tester);
      await tester.tap(find.text('Drogerie').last);
      await settle(tester);
      await tester.tap(find.text('Speichern'));
      await settle(tester);

      expect(find.text('„Zahnpasta“ steht jetzt auf „Drogerie“.'), findsOne);
      expect(find.text('Zahnpasta'), findsNothing);
      expect((await local('Zahnpasta')).listId, await localList(drugstore));
    });

    testWidgets('a list that takes no new items is not offered', (
      tester,
    ) async {
      server.lists[drugstore]!['accepts_new_items'] = 0;
      await tester.runAsync(engine.run);
      await show(tester);
      await tester.tap(find.text('Zahnpasta'));
      await settle(tester);

      expect(find.text('Liste'), findsNothing);
    });
  });
}
