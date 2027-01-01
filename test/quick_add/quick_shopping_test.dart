import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// The amount typed along with the name of an item.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;
  late int list;

  setUp(() async {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
    final week = server.addList('Wocheneinkauf');
    await (SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
    )..readableModules = const {'shopping'}).run();
    list = (await (db.select(
      db.shoppingLists,
    )..where((l) => l.serverId.equals(week))).getSingle()).id;
  });

  tearDown(() => db.close());

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
  }

  Future<void> show(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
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
        ],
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

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await settle(tester);
  }

  final chip = find.byKey(const ValueKey('shopping amount'));
  Future<void> done(WidgetTester tester) async {
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
  }

  Future<List<(String, String?)>> items() async => [
    for (final item in await db.select(db.shoppingItems).get())
      (item.name, item.quantity),
  ];

  testWidgets('is shown before and goes on the list apart', (tester) async {
    await show(tester);
    await type(tester, 'Milch');
    expect(chip, findsNothing);
    await type(tester, '3 l Milch');
    expect(find.text('Milch, 3 l'), findsOne);
    await done(tester);
    expect(await items(), [('Milch', '3 l')]);
    expect(chip, findsNothing);

    await type(tester, '2 Dosen Tomaten');
    await tester.tap(chip);
    await settle(tester);
    expect((await items()).last, ('Tomaten', '2 Dosen'));
  });

  testWidgets('kept as typed on request, until the text changes', (
    tester,
  ) async {
    await show(tester);
    await type(tester, '7 Up');
    expect(find.text('Up, 7'), findsOne);
    await tester.tap(
      find.byTooltip('Nicht trennen, so übernehmen wie getippt'),
    );
    await settle(tester);
    expect(chip, findsNothing);
    // Written on and taken back it is the same text.
    await type(tester, '7 Up Zero');
    expect(chip, findsOne);
    await type(tester, '7 Up');
    expect(chip, findsNothing);
    await done(tester);
    expect(await items(), [('7 Up', null)]);

    // The next one is read again, also with the same text.
    await tester.pump(const Duration(seconds: 2));
    await type(tester, '4 Äpfel');
    expect(chip, findsOne);
  });

  testWidgets('a suggestion is looked for by the name alone and takes the '
      'amount typed', (tester) async {
    server.addItem(server.lists.keys.first, 'Milch');
    server.items.values.last['quantity'] = '1 l';
    await show(tester);
    await type(tester, 'Mil');
    await tester.tap(find.widgetWithText(ActionChip, 'Milch'));
    await settle(tester);
    expect((await items()).last, ('Milch', '1 l'));

    await type(tester, '3 l Mil');
    expect(
      server.queries['GET /shopping/suggestions'],
      containsPair('q', 'Mil'),
    );
    await tester.tap(find.widgetWithText(ActionChip, 'Milch'));
    await settle(tester);
    expect((await items()).last, ('Milch', '3 l'));
  });

  testWidgets('the field stays the same when the amount comes and goes', (
    tester,
  ) async {
    await show(tester);
    await type(tester, 'Milch');
    State field() => tester.state(find.byType(EditableText));
    final before = field();
    await type(tester, '3 l Milch');
    expect(chip, findsOne);
    expect(field(), same(before));
    await type(tester, 'Milch');
    expect(field(), same(before));
  });
}
