import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/shopping/shopping_list_actions.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_list_screen.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_lists_screen.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_repository.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// A shopping list duplicated and sent by email.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late OutboxQueue queue;
  late SyncEngine engine;

  setUp(() {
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
  });

  tearDown(() => db.close());

  List<Override> overrides({String access = 'write'}) => [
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
            modules: {'shopping': access},
          ),
        ),
      ),
    ),
    databaseProvider.overrideWithValue(db),
    httpClientFactoryProvider.overrideWithValue(() => server.client),
    reminderNotifierProvider.overrideWithValue(FakeNotifier()),
    backgroundJobsProvider.overrideWithValue(FakeJobs()),
  ];

  Future<ProviderContainer> container() async {
    final c = ProviderContainer(overrides: overrides());
    addTearDown(c.dispose);
    await c.read(authProvider.future);
    return c;
  }

  late int week;
  late int milk;

  setUp(() async {
    week = server.addList('Wocheneinkauf');
    milk = server.addItem(week, 'Milch');
    server.items[milk]!.addAll({
      'quantity': '2 l',
      'notes': 'fettarm',
      'url': 'https://example.test/milch',
      'price_cents': 119,
    });
    server.addItem(week, 'Brot', checked: true);
    server.sendRecipients[2] = 'Ben';
    await engine.run();
  });

  Future<ShoppingListRow> local(int serverId) => (db.select(
    db.shoppingLists,
  )..where((l) => l.serverId.equals(serverId))).getSingle();

  List<Map<String, dynamic>> itemsOf(int listId) => [
    for (final i in server.items.values)
      if (i['list_id'] == listId) i,
  ];

  Matcher fails(ShoppingListActionFailure failure) => throwsA(
    isA<ShoppingListActionException>().having(
      (e) => e.failure,
      'failure',
      failure,
    ),
  );

  group('duplicating', () {
    test('copies the items and brings the new list to the device', () async {
      final c = await container();
      final id = await c
          .read(shoppingListActionsProvider)
          .duplicate(await local(week), name: 'Wocheneinkauf - Kopie');

      final copy = server.lists.values.last;
      expect(copy['name'], 'Wocheneinkauf - Kopie');
      final items = itemsOf(copy['id'] as int);
      expect(items.map((i) => i['name']), ['Milch', 'Brot']);
      expect(items.map((i) => i['is_checked']), [0, 0]);
      expect(items.first['quantity'], '2 l');
      expect(items.first['notes'], 'fettarm');
      expect(items.first['price_cents'], null);

      final row = await (db.select(
        db.shoppingLists,
      )..where((l) => l.id.equals(id!))).getSingle();
      expect(row.name, 'Wocheneinkauf - Kopie');
      expect(row.serverId, copy['id']);
    });

    test('leaves out what is switched off', () async {
      final c = await container();
      await c
          .read(shoppingListActionsProvider)
          .duplicate(
            await local(week),
            name: 'Ohne',
            resetChecked: false,
            keepQuantities: false,
            keepNotes: false,
          );

      final items = itemsOf(server.lists.values.last['id'] as int);
      expect(items.map((i) => i['is_checked']), [0, 1]);
      expect(items.first['quantity'], null);
      expect(items.first['notes'], null);
      expect(items.first['url'], null);
    });

    test('sends what waits on the device first', () async {
      final c = await container();
      server.offline = true;
      await ShoppingRepository(
        db: db,
        queue: queue,
        onChanged: () {},
      ).addItem((await local(week)).id, name: 'Butter');
      server.offline = false;

      await c
          .read(shoppingListActionsProvider)
          .duplicate(await local(week), name: 'Kopie');

      expect(
        itemsOf(server.lists.values.last['id'] as int).map((i) => i['name']),
        contains('Butter'),
      );
    });

    test('says so without a connection or right', () async {
      final c = await container();
      final list = await local(week);
      server.offline = true;
      await expectLater(
        c.read(shoppingListActionsProvider).duplicate(list, name: 'X'),
        fails(ShoppingListActionFailure.offline),
      );
      server.offline = false;
      server.areaAccess['shopping'] = 'read';
      await expectLater(
        c.read(shoppingListActionsProvider).duplicate(list, name: 'X'),
        fails(ShoppingListActionFailure.notAllowed),
      );
      expect(server.lists, hasLength(1));
    });
  });

  group('sending', () {
    test('mails the open items to the member', () async {
      final c = await container();
      final actions = c.read(shoppingListActionsProvider);
      final recipients = await actions.recipients();
      expect(recipients.map((r) => (r.id, r.name)), [(2, 'Ben')]);

      expect(await actions.send(await local(week), 2), 1);
      expect(server.sentLists, [
        {'list_id': week, 'user_id': 2, 'items': 1},
      ]);
    });

    test('says why the server refuses', () async {
      final c = await container();
      final actions = c.read(shoppingListActionsProvider);
      final list = await local(week);

      server.membersWithoutEmail.add(1);
      await expectLater(
        actions.send(list, 1),
        fails(ShoppingListActionFailure.noEmail),
      );
      server.smtpConfigured = false;
      await expectLater(
        actions.send(list, 2),
        fails(ShoppingListActionFailure.smtpMissing),
      );
      server.smtpConfigured = true;
      server.items[milk]!['is_checked'] = 1;
      await expectLater(
        actions.send(list, 2),
        fails(ShoppingListActionFailure.nothingOpen),
      );
      server.items[milk]!['is_checked'] = 0;
      for (var i = 0; i < 10; i++) {
        server.sentLists.add({'list_id': week, 'user_id': 2, 'items': 1});
      }
      await expectLater(
        actions.send(list, 2),
        fails(ShoppingListActionFailure.tooMany),
      );
      server.sentLists.clear();
      server.lists.remove(week);
      await expectLater(
        actions.send(list, 2),
        fails(ShoppingListActionFailure.gone),
      );
      expect(server.sentLists, isEmpty);
    });
  });

  group('the pages', () {
    setUpAll(initializeDateFormatting);

    late _Actions actions;

    setUp(() => actions = _Actions(db));

    Future<void> show(WidgetTester tester, String start) async {
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: start,
        routes: [
          GoRoute(
            path: '/shopping',
            builder: (context, state) => const ShoppingListsScreen(),
            routes: [
              GoRoute(
                path: ':listId',
                builder: (context, state) => ShoppingListScreen(
                  listId: int.parse(state.pathParameters['listId']!),
                ),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...overrides(),
            shoppingListActionsProvider.overrideWithValue(actions),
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
      });
      await settle(tester);
    }

    Future<String> page() async => '/shopping/${(await local(week)).id}';

    Future<void> menu(WidgetTester tester, String entry) async {
      await tester.tap(find.byTooltip('Mehr').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(entry));
      await settle(tester);
    }

    testWidgets('duplicate: the copy takes the place of the list', (
      tester,
    ) async {
      await show(tester, await page());
      await menu(tester, 'Liste duplizieren');

      expect(find.text('„Wocheneinkauf“ duplizieren'), findsOneWidget);
      final name = find.widgetWithText(TextField, 'Name der neuen Liste');
      expect(
        tester.widget<TextField>(name).controller!.text,
        'Wocheneinkauf - Kopie',
      );
      await tester.enterText(name, '  ');
      await tester.tap(find.text('Duplizieren'));
      await settle(tester);
      expect(find.text('Name ist erforderlich'), findsOneWidget);
      expect(actions.duplicated, isEmpty);

      await tester.enterText(name, 'Nächste Woche');
      await tester.tap(find.text('Mengen übernehmen'));
      await tester.tap(find.text('Duplizieren'));
      await settle(tester);

      expect(actions.duplicated, [('Nächste Woche', true, false, true)]);
      expect(find.text('Nächste Woche'), findsOneWidget);
      expect(find.text('Wocheneinkauf'), findsNothing);
    });

    testWidgets('duplicate: a refusal stays in the sheet', (tester) async {
      actions.failure = ShoppingListActionFailure.offline;
      await show(tester, '/shopping');
      await menu(tester, 'Liste duplizieren');
      await tester.tap(find.text('Duplizieren'));
      await settle(tester);

      expect(
        find.text('Das geht nur mit Verbindung zum Server.'),
        findsOneWidget,
      );
      expect(find.text('Duplizieren'), findsOneWidget);
      expect(find.text('Name der neuen Liste'), findsOneWidget);
    });

    testWidgets('send: to a member, then a word', (tester) async {
      await show(tester, await page());
      await menu(tester, 'Liste senden');

      expect(find.text('Einkaufsliste senden'), findsOneWidget);
      expect(
        find.text('1 offener Artikel geht an das gewählte Mitglied.'),
        findsOneWidget,
      );
      expect(find.textContaining('Gesendet wird der Stand'), findsOneWidget);
      await tester.tap(find.text('Ben'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ada').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Senden'));
      await settle(tester);

      expect(actions.sent, [1]);
      expect(find.text('Einkaufsliste an Ada gesendet.'), findsOneWidget);
      expect(find.text('Einkaufsliste senden'), findsNothing);
    });

    testWidgets('send: a refusal stays in the sheet', (tester) async {
      actions.failure = ShoppingListActionFailure.smtpMissing;
      await show(tester, await page());
      await menu(tester, 'Liste senden');
      await tester.tap(find.text('Senden'));
      await settle(tester);

      expect(find.textContaining('SMTP ist noch nicht'), findsOneWidget);
      expect(find.text('Senden'), findsOneWidget);
    });

    testWidgets('send: recipients not loaded, a second try', (tester) async {
      actions.recipientsFail = true;
      await show(tester, await page());
      await menu(tester, 'Liste senden');
      expect(
        find.text('Die Empfänger konnten nicht geladen werden.'),
        findsOneWidget,
      );
      expect(find.text('Senden'), findsNothing);

      actions.recipientsFail = false;
      await tester.tap(find.text('Erneut versuchen'));
      await settle(tester);
      expect(find.text('Senden'), findsOneWidget);
    });

    testWidgets('send: nobody to send to, or nothing open', (tester) async {
      actions.recipientList = const [];
      await show(tester, await page());
      await menu(tester, 'Liste senden');
      expect(
        find.text('Kein Haushaltsmitglied hat eine E-Mail-Adresse hinterlegt.'),
        findsOneWidget,
      );
      expect(find.text('Senden'), findsNothing);
      await tester.tap(find.text('Abbrechen'));
      await settle(tester);

      final row = await (db.select(
        db.shoppingItems,
      )..where((i) => i.name.equals('Milch'))).getSingle();
      await ShoppingRepository(
        db: db,
        queue: queue,
        onChanged: () {},
      ).setChecked(row.id, true);
      await settle(tester);
      await menu(tester, 'Liste senden');
      expect(
        find.text('Diese Liste hat keine offenen Artikel.'),
        findsOneWidget,
      );
      expect(find.text('Einkaufsliste senden'), findsNothing);
    });

    testWidgets('menu: only for a list on the server', (tester) async {
      server.offline = true;
      await ShoppingRepository(
        db: db,
        queue: queue,
        onChanged: () {},
      ).createList('Nur hier');
      await show(tester, '/shopping');

      await tester.tap(
        find.descendant(
          of: find.ancestor(
            of: find.text('Nur hier'),
            matching: find.byType(Card),
          ),
          matching: find.byTooltip('Mehr'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Umbenennen'), findsOneWidget);
      expect(find.text('Liste duplizieren'), findsNothing);
      expect(find.text('Liste senden'), findsNothing);
    });
  });
}

/// The online part answered on the device: what the pages do with it.
class _Actions implements ShoppingListActions {
  _Actions(this.db);

  final AppDatabase db;
  ShoppingListActionFailure? failure;
  var recipientsFail = false;
  var recipientList = const [
    ShoppingRecipient(id: 2, name: 'Ben'),
    ShoppingRecipient(id: 1, name: 'Ada'),
  ];
  final duplicated = <(String, bool, bool, bool)>[];
  final sent = <int>[];

  @override
  Future<int?> duplicate(
    ShoppingListRow list, {
    required String name,
    bool resetChecked = true,
    bool keepQuantities = true,
    bool keepNotes = true,
  }) async {
    final f = failure;
    if (f != null) throw ShoppingListActionException(f);
    duplicated.add((name, resetChecked, keepQuantities, keepNotes));
    return db
        .into(db.shoppingLists)
        .insert(
          ShoppingListsCompanion.insert(serverId: const Value(99), name: name),
        );
  }

  @override
  Future<List<ShoppingRecipient>> recipients() async {
    if (recipientsFail) {
      throw const ShoppingListActionException(
        ShoppingListActionFailure.offline,
      );
    }
    return recipientList;
  }

  @override
  Future<int> send(ShoppingListRow list, int userId) async {
    final f = failure;
    if (f != null) throw ShoppingListActionException(f);
    sent.add(userId);
    return 1;
  }
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 200; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pumpAndSettle();
}
