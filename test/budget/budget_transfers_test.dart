import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/budget/budget_draft.dart';
import 'package:yuvomi_mobile/core/budget/budget_writer.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/app_look.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/budget/budget_form_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/features/budget/budget_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// Moves between the accounts of the budget: filed, changed and deleted
/// as both their sides, and counted apart from income and expenses.
void main() {
  setUpAll(initializeDateFormatting);

  group('Modell', () {
    final arriving = BudgetEntry.fromJson({
      'id': 8,
      'title': 'Sparen',
      'amount': 100,
      'date': '2026-12-13',
      'category': 'Geschenke & Transfers',
      'account_id': 2,
      'transfer_entry_id': 7,
      'transfer_account_id': 1,
    })!;

    test('a transfer is read into the form from either side', () {
      final draft = BudgetDraft.of(arriving);
      expect(draft.transfer, isTrue);
      expect(draft.income, isFalse);
      expect(draft.accountId, 1);
      expect(draft.toAccountId, 2);
      expect(draft.amount, '100');
      final leaving = BudgetDraft.of(
        BudgetEntry.fromJson({
          'id': 7,
          'title': 'Sparen',
          'amount': -100,
          'date': '2026-12-13',
          'account_id': 1,
          'transfer_entry_id': 8,
          'transfer_account_id': 2,
        })!,
      );
      expect((leaving.accountId, leaving.toAccountId), (1, 2));
    });

    test('a transfer needs two different accounts, not a title', () {
      final draft = BudgetDraft(
        date: '2026-12-13',
        transfer: true,
        amount: '50',
        accountId: 1,
        toAccountId: 1,
      );
      expect(draft.fault, BudgetDraftFault.accounts);
      expect(
        draft.copyWith(toAccountId: () => null).fault,
        BudgetDraftFault.accounts,
      );
      final fine = draft.copyWith(toAccountId: () => 2);
      expect(fine.fault, isNull);
      expect(
        budgetTransferBody(
          fine,
          fallbackTitle: 'Umbuchung A → B',
          personal: false,
        ),
        {
          'title': 'Umbuchung A → B',
          'amount': 50,
          'from_account_id': 1,
          'to_account_id': 2,
          'date': '2026-12-13',
        },
      );
      expect(
        budgetTransferBody(
          fine.copyWith(repeat: true, title: 'Dauerauftrag'),
          fallbackTitle: 'x',
          personal: false,
        ),
        containsPair('recurrence_interval', 'monthly'),
      );
      expect(
        budgetTransferSeriesBody(
          arriving,
          fine,
          fine.copyWith(amount: '60'),
          fallbackTitle: 'x',
          personal: false,
        ),
        {'amount': 60},
      );
    });

    test('the sum names what moved between the accounts', () {
      final sum = BudgetSummary.fromJson({
        'month': '2026-12',
        'income': 0,
        'expenses': 0,
        'transfers': 0,
        'transfers_in': 100,
      })!;
      expect(sum.transfersOut, 0);
      expect(sum.transfersIn, 10000);
    });
  });

  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;
  late SyncEngine engine;
  late int giro;
  late int sparbuch;
  late int sparen;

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
    giro = server.addBudgetAccount('Giro', starting: 1000);
    sparbuch = server.addBudgetAccount('Sparbuch', type: 'savings');
    server
      ..addBudgetAccount('Alt', type: 'savings', archived: true)
      ..addBudgetEntry('Semmeln', -4.2, '2026-12-12', accountId: giro);
    sparen = server.addBudgetTransfer(
      'Sparen',
      100,
      '2026-12-10',
      from: giro,
      to: sparbuch,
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

  Iterable<Map<String, dynamic>> moves() =>
      server.budgetEntries.where((e) => e['transfer_entry_id'] != null);

  group('Server', () {
    test('a transfer is filed and changed as both its sides', () async {
      final w = writer();
      expect(
        await w.createTransfer({
          'title': 'Visa ausgleichen',
          'amount': 50,
          'date': '2026-12-13',
          'from_account_id': giro,
          'to_account_id': sparbuch,
        }, key: 'k1'),
        isNull,
      );
      final filed = moves().where((e) => e['title'] == 'Visa ausgleichen');
      expect(filed.map((e) => e['amount']), unorderedEquals([-50, 50]));

      // Named by the side that arrives.
      final arriving = moves().firstWhere(
        (e) => e['title'] == 'Sparen' && (e['amount'] as num) > 0,
      );
      expect(
        await w.updateTransfer(arriving['id'] as int, {'amount': 120}),
        isNull,
      );
      expect(
        moves().where((e) => e['title'] == 'Sparen').map((e) => e['amount']),
        unorderedEquals([-120, 120]),
      );
    });

    test('an archived account is refused with its own failure', () async {
      final old = server.budgetAccounts.last['id'] as int;
      expect(
        await writer().createTransfer({
          'title': 'X',
          'amount': 5,
          'date': '2026-12-13',
          'from_account_id': giro,
          'to_account_id': old,
        }, key: 'k2'),
        BudgetWriteFailure.transferArchived,
      );
    });

    test('the month counts transfers apart; the statement of an account '
        'names what came in', () async {
      final month = await BudgetReader(api).month('2026-12', null);
      expect(month.summary.expenses, -420);
      expect(month.summary.transfersOut, 10000);
      final statement = await BudgetReader(api)
          .month('2026-12', null, account: sparbuch);
      expect(statement.summary.transfersIn, 10000);
      expect(statement.summary.income, 0);
    });
  });

  group('Oberfläche', () {
    Future<void> pump(WidgetTester tester) async {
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
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              body: const BudgetMonthView(),
              floatingActionButton: Builder(
                builder: (context) => FloatingActionButton(
                  onPressed: () => context.push('/more/budget/new'),
                  child: const Icon(Icons.add),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/more/budget/new',
            builder: (context, state) => const BudgetFormScreen(),
          ),
          GoRoute(
            path: '/more/budget/edit',
            builder: (context, state) => BudgetFormScreen.of(state.extra),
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
            budgetMayWriteProvider.overrideWithValue(true),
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
    }

    Finder text(String value) =>
        find.textContaining(value.replaceAll(' €', ' €'));

    testWidgets('the month names its transfers apart, and the details both '
        'accounts', (tester) async {
      await pump(tester);
      expect(text('Umbuchungen · Ausgang 100,00 €'), findsOneWidget);
      await tester.tap(find.text('Sparen').first);
      await tester.pumpAndSettle();
      expect(find.text('Giro → Sparbuch'), findsOneWidget);
      expect(find.text('Bearbeiten'), findsOneWidget);
    });

    testWidgets('a new transfer moves between two accounts with the title '
        'the form proposes', (tester) async {
      await pump(tester);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Umbuchung'));
      await tester.pumpAndSettle();
      // Since Nr. 105 with the category of the side that leaves.
      expect(find.text('Kategorie'), findsOneWidget);
      expect(find.text('Von Konto'), findsOneWidget);
      expect(find.text('Auf Konto'), findsOneWidget);
      expect(find.text('Ohne Titel: „Umbuchung Giro → Sparbuch“'), findsOne);
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '250');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      final filed = moves().where(
        (e) => e['title'] == 'Umbuchung Giro → Sparbuch',
      );
      expect(filed.map((e) => e['amount']), unorderedEquals([-250, 250]));
      expect(server.bodies['POST /budget/transfers'], {
        'title': 'Umbuchung Giro → Sparbuch',
        'amount': 250,
        'from_account_id': giro,
        'to_account_id': sparbuch,
        // This test server does not list "financial_other": the first
        // category of the expenses stands in, as in the web app.
        'category': 'housing',
        'subcategory': 'rent_mortgage',
        'date': '2026-12-13',
      });
    });

    testWidgets('the same account on both sides is not sent', (tester) async {
      await pump(tester);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Umbuchung'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sparbuch'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Giro').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '5');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.text('Wähle zwei verschiedene Konten.'), findsOneWidget);
      expect(server.bodies.containsKey('POST /budget/transfers'), isFalse);
    });

    testWidgets('with one active account there is no transfer to offer', (
      tester,
    ) async {
      server.budgetAccounts.firstWhere((a) => a['id'] == sparbuch)['archived'] =
          1;
      await engine.run(fresh: true);
      await pump(tester);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('Ausgabe'), findsOneWidget);
      expect(find.text('Umbuchung'), findsNothing);
    });

    testWidgets('a transfer is changed from its side that arrives, and stays '
        'a transfer', (tester) async {
      await pump(tester);
      final arriving = find.text('Sparen').last;
      await tester.tap(arriving);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bearbeiten'));
      await tester.pumpAndSettle();
      expect(find.text('Von Konto'), findsOneWidget);
      expect(find.text('Wiederholen'), findsNothing);
      final expense = tester.widget<SegmentedButton<Object>>(
        find.byWidgetPredicate((w) => w is SegmentedButton),
      );
      expect(expense.segments.where((s) => s.enabled), hasLength(1));
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '120');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        moves().where((e) => e['title'] == 'Sparen').map((e) => e['amount']),
        unorderedEquals([-120, 120]),
      );
    });

    testWidgets('deleting asks for both sides and takes both', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Sparen').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Beide Seiten dieser Umbuchung löschen?'), findsOne);
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();
      expect(moves(), isEmpty);
      expect(server.budgetEntries.map((e) => e['id']), isNot(contains(sparen)));
    });

    testWidgets('in a series a transfer changes for every coming one', (
      tester,
    ) async {
      final start = server.addBudgetTransfer(
        'Dauerauftrag',
        50,
        '2026-11-15',
        from: giro,
        to: sparbuch,
        recurring: true,
      );
      server
        ..addBudgetTransfer(
          'Dauerauftrag',
          50,
          '2026-12-15',
          from: giro,
          to: sparbuch,
          parent: start,
        )
        ..addBudgetTransfer(
          'Dauerauftrag',
          50,
          '2027-01-15',
          from: giro,
          to: sparbuch,
          parent: start,
        );
      await engine.run(fresh: true);
      await pump(tester);
      await tester.tap(find.text('Dauerauftrag').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bearbeiten'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '70');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alle künftigen Buchungen ändern'));
      await tester.pumpAndSettle();
      final sent = server.bodies.entries.where(
        (e) =>
            e.key.startsWith('PUT /budget/transfers/') &&
            e.key.endsWith('/series'),
      );
      expect(sent.single.value, {'amount': 70});
      final amounts = {
        for (final e in moves().where((e) => e['title'] == 'Dauerauftrag'))
          (e['date'], (e['amount'] as num).abs()),
      };
      expect(amounts, {
        ('2026-11-15', 50),
        ('2026-12-15', 70),
        ('2027-01-15', 70),
      });
    });
  });
}
