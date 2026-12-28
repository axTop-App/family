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
import 'package:yuvomi_mobile/features/budget/budget_account_form_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_accounts_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 12, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// The accounts of the budget: what they hold, their statement, and
/// filing, changing, archiving and deleting them.
void main() {
  group('Modell', () {
    test('an account is read as the server lists it', () {
      final card = BudgetAccount.fromJson({
        'id': 2,
        'name': 'Visa',
        'type': 'credit',
        'starting_balance': 0,
        'current_balance': -60,
        'credit_bank': 'DKB',
        'credit_limit': 500,
        'available_limit': 440,
        'entry_count': 1,
        'archived': 0,
      })!;
      expect(card.credit, isTrue);
      expect(card.balance, -6000);
      expect(card.availableLimit, 44000);
      // A card owes as a rule; red only beyond its limit.
      expect(card.alarming, isFalse);
      expect(
        BudgetAccount.fromJson({
          'id': 3,
          'name': 'Bar',
          'type': 'piggy',
          'current_balance': -1,
        })!,
        isA<BudgetAccount>()
            .having((a) => a.type, 'type', 'other')
            .having((a) => a.alarming, 'alarming', isTrue),
      );
      expect(BudgetAccount.fromJson({'name': 'ohne Nummer'}), isNull);
    });

    test('the net worth is a sum, an approximation or one per currency', () {
      expect(BudgetWorth.fromJson({'net_worth': 935.8}).total, 93580);
      final approx = BudgetWorth.fromJson({
        'net_worth': 1200,
        'net_worth_approx': true,
        'net_worth_rates_at': '2026-12-10T08:00:00Z',
      });
      expect(approx.approx, isTrue);
      final apart = BudgetWorth.fromJson({
        'net_worth': null,
        'net_worth_by_currency': [
          {'currency': 'EUR', 'amount': 100},
          {'currency': 'USD', 'amount': 50.5},
        ],
      });
      expect(apart.total, isNull);
      expect(apart.byCurrency.last, (currency: 'USD', amount: 5050));
    });

    test('a starting balance is typed with its sign', () {
      expect(budgetSignedCentsOf(''), 0);
      expect(budgetSignedCentsOf('-80'), -8000);
      expect(budgetSignedCentsOf('−12,50'), -1250);
      expect(budgetSignedCentsOf('+1.250,00'), 125000);
      expect(budgetSignedCentsOf('--3'), isNull);
    });

    test('the form of an account names what it lacks and sends bank and '
        'limit only for a credit card', () {
      const draft = BudgetAccountDraft();
      expect(draft.fault, BudgetAccountFault.name);
      final giro = draft.copyWith(name: ' Giro ', balance: '1000');
      expect(giro.fault, isNull);
      expect(giro.copyWith(balance: '1,2,3').fault, BudgetAccountFault.balance);
      final card = giro.copyWith(type: 'credit', bank: 'DKB', limit: '-5');
      expect(card.fault, BudgetAccountFault.limit);
      expect(budgetAccountBody(card.copyWith(limit: '500')), {
        'name': 'Giro',
        'type': 'credit',
        'starting_balance': 1000,
        'credit_bank': 'DKB',
        'credit_limit': 500,
        // Since Nr. 106 the colour goes along: none of its own.
        'color': null,
      });
      // A card that becomes another account loses bank and limit.
      expect(
        budgetAccountBody(card.copyWith(type: 'savings', limit: '500')),
        containsPair('credit_limit', null),
      );
      final again = BudgetAccountDraft.of(
        BudgetAccount.fromJson({
          'id': 1,
          'name': 'Dispo',
          'starting_balance': -80.5,
          'credit_limit': 300,
        })!,
      );
      expect(again.balance, '-80,50');
      expect(again.limit, '300');
    });
  });

  group('Seiten', () {
    late FakeServer server;
    late AppDatabase db;
    late SyncEngine engine;
    late ApiClient api;
    late int giro;
    late int visa;
    late int old;

    setUpAll(initializeDateFormatting);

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
      visa = server.addBudgetAccount(
        'Visa',
        type: 'credit',
        bank: 'DKB',
        limit: 500,
      );
      old = server.addBudgetAccount(
        'Altes Sparbuch',
        type: 'savings',
        starting: 20,
        archived: true,
      );
      server
        ..addBudgetEntry('Semmeln', -4.2, '2026-12-12', accountId: giro)
        ..addBudgetEntry('Gehalt', 2500, '2026-12-28', accountId: giro)
        ..addBudgetEntry('Tanken', -60, '2026-12-11', accountId: visa)
        ..addBudgetEntry('Brot', -3.5, '2026-12-10')
        ..addBudgetEntry('Kaffee', -7, '2026-11-20', accountId: giro);
      await engine.run();
    });

    tearDown(() {
      chosenAppLanguage = null;
      return db.close();
    });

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
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const BudgetAccountsScreen(),
          ),
          GoRoute(
            path: '/more/budget/accounts/new',
            builder: (context, state) => const BudgetAccountFormScreen(),
          ),
          GoRoute(
            path: '/more/budget/accounts/:id',
            builder: (context, state) => BudgetStatementScreen(
              accountId: int.parse(state.pathParameters['id']!),
            ),
          ),
          GoRoute(
            path: '/more/budget/accounts/:id/edit',
            builder: (context, state) => BudgetAccountFormScreen(
              accountId: int.parse(state.pathParameters['id']!),
            ),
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

    Finder money(String text) => find.text(text.replaceAll(' €', ' €'));

    Map<String, dynamic> account(int id) =>
        server.budgetAccounts.firstWhere((a) => a['id'] == id);

    testWidgets('the accounts show what they hold and together, archived '
        'ones on request', (tester) async {
      await pump(tester);
      expect(find.text('Nettovermögen'), findsOne);
      // Giro 1000 − 7 − 4,20 (the salary is still to come), Visa −60.
      expect(money('928,80 €'), findsOne);
      expect(money('988,80 €'), findsOne);
      expect(money('−60,00 €'), findsOne);
      expect(find.text('Girokonto'), findsOne);
      expect(find.text('Kreditkarte · DKB · Verfügbar 440,00 €'), findsOne);
      expect(find.text('Altes Sparbuch'), findsNothing);

      await tester.tap(find.byTooltip('Archivierte anzeigen'));
      await tester.pumpAndSettle();
      expect(find.text('Sparkonto · Archiviert'), findsOne);
      expect(find.text('Altes Sparbuch'), findsOne);
    });

    testWidgets('an account opens with its figures and leads to its '
        'statement', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Visa'));
      await tester.pumpAndSettle();
      expect(find.text('Kreditrahmen'), findsOne);
      expect(money('500,00 €'), findsOne);
      expect(find.text('Bearbeiten'), findsOne);

      await tester.tap(find.text('Buchungen anzeigen'));
      await tester.pumpAndSettle();
      expect(find.text('Tanken'), findsOne);
      expect(find.text('Semmeln'), findsNothing);
      expect(find.text('Brot'), findsNothing);
    });

    testWidgets('a statement is read month by month', (tester) async {
      final router = await pump(tester);
      router.push('/more/budget/accounts/$giro');
      await tester.pumpAndSettle();
      expect(find.text('Giro'), findsOne);
      expect(find.text('Semmeln'), findsOne);
      expect(find.text('Gehalt'), findsOne);
      expect(find.text('Tanken'), findsNothing);
      await tester.tap(find.byTooltip('Vorheriger Monat'));
      await tester.pumpAndSettle();
      expect(find.text('Kaffee'), findsOne);
    });

    testWidgets('without network the statement says it needs one', (
      tester,
    ) async {
      final router = await pump(tester);
      server.offline = true;
      router.push('/more/budget/accounts/$giro');
      await tester.pumpAndSettle();
      expect(
        find.text('Der Kontoauszug braucht Verbindung zum Server.'),
        findsOne,
      );
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await tester.pumpAndSettle();
      expect(find.text('Semmeln'), findsOne);
    });

    testWidgets('a credit card is filed with bank and limit', (tester) async {
      final router = await pump(tester);
      router.push('/more/budget/accounts/new');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.text('Gib dem Konto einen Namen mit höchstens 100 Zeichen.'),
        findsOne,
      );
      await tester.enterText(find.byType(TextFormField).first, 'Amex');
      await tester.tap(find.text('Girokonto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kreditkarte').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(2), 'Amex Bank');
      await tester.enterText(find.byType(TextFormField).at(3), '1000');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      final filed = server.budgetAccounts.last;
      expect(filed['name'], 'Amex');
      expect(filed['type'], 'credit');
      expect(filed['credit_bank'], 'Amex Bank');
      expect(filed['credit_limit'], 1000);
      expect(find.text('Amex'), findsOne);
    });

    testWidgets('an account is changed, archived and restored', (tester) async {
      final router = await pump(tester);
      router.push('/more/budget/accounts/$visa/edit');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kreditkarte'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Girokonto').last);
      await tester.pumpAndSettle();
      expect(find.text('Kreditrahmen'), findsNothing);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(account(visa)['type'], 'checking');
      expect(account(visa)['credit_limit'], isNull);
      expect(account(visa)['credit_bank'], isNull);

      router.push('/more/budget/accounts/$visa/edit');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Archivieren'));
      await tester.pumpAndSettle();
      expect(account(visa)['archived'], 1);
      expect(find.text('Konto archiviert'), findsOne);
      expect(find.text('Visa'), findsNothing);

      router.push('/more/budget/accounts/$old/edit');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wiederherstellen'));
      await tester.pumpAndSettle();
      expect(account(old)['archived'], 0);
      expect(find.text('Altes Sparbuch'), findsOne);
    });

    testWidgets('deleting asks and says what happens to the entries; an '
        'account with transfers is only archived', (tester) async {
      final router = await pump(tester);
      router.push('/more/budget/accounts/$giro/edit');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Konto „Giro“ löschen?'), findsOne);
      expect(find.textContaining('Die 3 Buchungen bleiben'), findsOne);
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();
      expect(server.budgetAccounts.any((a) => a['id'] == giro), isFalse);
      expect(
        server.budgetEntries.where((e) => e['title'] == 'Semmeln').single,
        containsPair('account_id', null),
      );
      expect(find.text('Konto „Giro“ gelöscht'), findsOne);

      server.addBudgetEntry(
        'Umbuchung',
        -100,
        '2026-12-02',
        transfer: true,
        accountId: visa,
      );
      router.push('/more/budget/accounts/$visa/edit');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Das Konto hat Umbuchungen und lässt sich nicht löschen. '
          'Archiviere es stattdessen.',
        ),
        findsOne,
      );
      expect(server.budgetAccounts.any((a) => a['id'] == visa), isTrue);
    });

    testWidgets('reading only, nothing offers to change', (tester) async {
      await pump(tester, mayWrite: false);
      expect(find.byTooltip('Neues Konto'), findsNothing);
      await tester.tap(find.text('Giro'));
      await tester.pumpAndSettle();
      expect(find.text('Buchungen anzeigen'), findsOne);
      expect(find.text('Bearbeiten'), findsNothing);
    });

    testWidgets('without network the form says so and keeps what was typed', (
      tester,
    ) async {
      final router = await pump(tester);
      router.push('/more/budget/accounts/new');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Bar');
      server.offline = true;
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Ohne Verbindung'), findsOne);
      expect(find.text('Bar'), findsOne);
      expect(server.budgetAccounts, hasLength(3));
    });

    test('the writer passes on what the server refuses', () async {
      final writer = BudgetWriter(
        api: api,
        refresh: () async {},
        refreshRights: () async {},
        sessionEnded: () async {},
      );
      expect(
        await writer.createAccount({'name': ' '}, key: 'k1'),
        BudgetWriteFailure.name,
      );
      expect(
        await writer.updateAccount(visa, {'credit_limit': -1}),
        BudgetWriteFailure.creditLimit,
      );
      expect(
        await writer.updateAccount(99, {'name': 'x'}),
        {BudgetWriteFailure.gone}.single,
      );
      // Gone already is what the person wanted.
      expect(await writer.deleteAccount(99), isNull);
    });
  });
}
