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
import 'package:yuvomi_mobile/features/budget/budget_loan_form_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_loans_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// Loans filed and changed in the app: the form checks as the web app
/// does, asks the server for the interest and shows a refusal at its
/// field.
void main() {
  setUpAll(initializeDateFormatting);

  group('Entwurf', () {
    const base = 'EUR';
    BudgetLoanDraft draft({
      String borrower = 'Onkel Paul',
      String mode = 'none',
      String amount = '1200',
      String installments = '12',
      String paid = '0',
      String currency = 'EUR',
      String exchangeRate = '',
      String dueDay = '',
    }) => BudgetLoanDraft(
      startMonth: '2026-09',
      currency: currency,
      borrower: borrower,
      mode: mode,
      amount: amount,
      installments: installments,
      paid: paid,
      exchangeRate: exchangeRate,
      dueDay: dueDay,
      principal: '200000',
      rate: '3,5',
      repayment: '2',
    );

    test('the checks come in the order of the web app, with the limit', () {
      expect(
        draft(borrower: ' ').fault(baseCurrency: base)?.reason,
        'loan_borrower_invalid',
      );
      expect(
        draft(currency: 'CHF').fault(baseCurrency: base)?.reason,
        'loan_exchange_rate_invalid',
      );
      expect(
        draft(currency: 'CHF', exchangeRate: '1,06').fault(baseCurrency: base),
        isNull,
      );
      expect(
        draft(amount: '0').fault(baseCurrency: base)?.reason,
        'loan_amount_invalid',
      );
      expect(draft(installments: '0').fault(baseCurrency: base), (
        reason: 'loan_installments_invalid',
        max: null,
      ));
      expect(draft(installments: '361').fault(baseCurrency: base), (
        reason: 'loan_installments_invalid',
        max: 360,
      ));
      expect(draft(paid: '13').fault(baseCurrency: base), (
        reason: 'loan_paid_installments_exceed',
        max: 12,
      ));
      // Changing a loan has no paid installments to check.
      expect(
        draft(paid: '13').fault(baseCurrency: base, filing: false),
        isNull,
      );
      expect(
        draft(paid: 'x').fault(baseCurrency: base)?.reason,
        'loan_paid_installments_invalid',
      );
      expect(
        draft(dueDay: '32').fault(baseCurrency: base)?.reason,
        'loan_due_day_invalid',
      );
      final interest = draft(mode: 'fixed_then_variable');
      expect(
        interest.fault(baseCurrency: base)?.reason,
        'loan_fixed_period_invalid',
      );
      expect(
        interest
            .copyWith(period: '120', followup: '101')
            .fault(baseCurrency: base)
            ?.reason,
        'loan_followup_rate_invalid',
      );
      expect(
        draft(mode: 'fixed')
            .copyWith(repayment: '0')
            .fault(baseCurrency: base)
            ?.reason,
        'loan_repayment_invalid',
      );
    });

    test('the body: the title is the other party where none is typed, the '
        'account only where there are accounts', () {
      final filed = draft(
        paid: '3',
        dueDay: '15',
      ).copyWith(borrowed: true, accountId: () => 1);
      expect(filed.body(baseCurrency: base, filing: true, withAccount: true), {
        'borrower': 'Onkel Paul',
        'title': 'Onkel Paul',
        'start_month': '2026-09',
        'notes': '',
        'interest_mode': 'none',
        'total_amount': 1200,
        'installment_count': 12,
        'paid_installments': 3,
        'due_day': 15,
        'currency': 'EUR',
        'exchange_rate': 1,
        'direction': 'borrowed',
        'account_id': 1,
      });
      final changed = draft(
        mode: 'fixed',
        currency: 'CHF',
        exchangeRate: '1,06',
      ).copyWith(title: 'Wohnung');
      expect(
        changed.body(baseCurrency: base, filing: false, withAccount: false),
        {
          'borrower': 'Onkel Paul',
          'title': 'Wohnung',
          'start_month': '2026-09',
          'notes': '',
          'interest_mode': 'fixed',
          'principal': 200000,
          'fixed_rate': 3.5,
          'initial_repayment_rate': 2,
          'due_day': null,
          'currency': 'CHF',
          'exchange_rate': 1.06,
          'direction': 'lent',
        },
      );
    });

    test('a loan read fills the form; the more fields open where one holds '
        'something', () {
      const loan = BudgetLoan(
        id: 2,
        title: 'Wohnung',
        borrower: 'Bank Zürich',
        borrowed: true,
        currency: 'CHF',
        foreign: true,
        exchangeRate: 1.06,
        startMonth: '2026-12',
        interest: BudgetLoanInterest(
          mode: 'fixed_then_variable',
          monthlyPayment: 41667,
          principal: 10000000,
          fixedRate: 2,
          initialRepaymentRate: 3,
          followupRate: 4,
          fixedPeriodMonths: 60,
        ),
      );
      final filled = BudgetLoanDraft.of(loan);
      expect(filled.borrowed, isTrue);
      expect(filled.mode, 'fixed_then_variable');
      expect(filled.principal, '100000');
      expect(filled.rate, '2');
      expect(filled.period, '60');
      expect(filled.followup, '4');
      expect(filled.exchangeRate, '1,06');
      expect(filled.title, 'Wohnung');
      expect(filled.hasMore(base), isTrue);
      const plain = BudgetLoan(
        id: 1,
        title: 'Onkel Paul',
        borrower: 'Onkel Paul',
        currency: 'EUR',
        total: 120050,
        installmentCount: 12,
        dueDay: 15,
      );
      final simple = BudgetLoanDraft.of(plain);
      expect(simple.amount, '1200,5');
      expect(simple.installments, '12');
      expect(simple.dueDay, '15');
      expect(simple.title, '');
      expect(simple.hasMore(base), isFalse);
    });

    test('the paid installments suggested: months since the start, at most '
        'the installments', () {
      expect(draft().suggestedPaid(_now), 3);
      expect(draft(installments: '2').suggestedPaid(_now), 2);
      expect(draft(mode: 'fixed').suggestedPaid(_now), 0);
      expect(draft(mode: 'fixed').suggestedPaid(_now, term: 1), 1);
      expect(draft(mode: 'fixed').suggestedPaid(_now, term: 348), 3);
    });

    test('a refusal belongs to its field; too few installments to the one '
        'that sets the term', () {
      expect(
        budgetLoanRefusalField('loan_term_below_paid', mode: 'none'),
        BudgetLoanField.installments,
      );
      expect(
        budgetLoanRefusalField('loan_term_below_paid', mode: 'fixed'),
        BudgetLoanField.repayment,
      );
      expect(
        budgetLoanRefusalField('loan_term_too_long', mode: 'fixed'),
        BudgetLoanField.repayment,
      );
      expect(
        budgetLoanRefusalField('loan_direction_invalid', mode: 'none'),
        isNull,
      );
    });
  });

  group('Formular', () {
    late FakeServer server;
    late AppDatabase db;
    late ApiClient api;
    late SyncEngine engine;
    late int onkel;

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
      onkel = server.addBudgetLoan(
        'Onkel Paul',
        borrower: 'Onkel Paul',
        borrowed: true,
        startMonth: '2026-09',
        dueDay: 15,
      );
      for (var n = 1; n <= 4; n++) {
        server.addBudgetLoanPayment(onkel, n, 100, '2026-0${8 + n}-15');
      }
      await engine.run();
    });

    tearDown(() {
      chosenAppLanguage = null;
      return db.close();
    });

    Future<GoRouter> pump(
      WidgetTester tester, {
      String at = '/more/budget/loans',
      bool mayWrite = true,
    }) async {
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
        initialLocation: at,
        routes: [
          GoRoute(
            path: '/more/budget/loans',
            builder: (context, state) => const BudgetLoansScreen(),
          ),
          GoRoute(
            path: '/more/budget/loans/new',
            builder: (context, state) => const BudgetLoanFormScreen(),
          ),
          GoRoute(
            path: '/more/budget/loans/:loanId',
            builder: (context, state) => BudgetLoanScreen(
              loanId: int.parse(state.pathParameters['loanId']!),
            ),
          ),
          GoRoute(
            path: '/more/budget/loans/:loanId/edit',
            builder: (context, state) => BudgetLoanFormScreen(
              loanId: int.parse(state.pathParameters['loanId']!),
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

    Finder field(String label) => find.widgetWithText(TextField, label);

    Future<void> type(WidgetTester tester, String label, String text) async {
      await tester.scrollUntilVisible(
        field(label),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.enterText(field(label), text);
      await tester.pump();
    }

    Future<void> choose(WidgetTester tester, String shown, String pick) async {
      await tester.scrollUntilVisible(
        find.text(shown),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(shown).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(pick).last);
      await tester.pumpAndSettle();
    }

    String paidField(WidgetTester tester) => tester
        .widget<TextField>(field('Bereits gezahlte Raten'))
        .controller!
        .text;

    testWidgets('a loan without interest is filed from the list, with the '
        'installments paid before suggested', (tester) async {
      final router = await pump(tester);
      await tester.tap(find.byTooltip('Neues Darlehen'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/more/budget/loans/new');
      // As in the web app a new one starts as borrowed.
      expect(find.text('Aufgenommen (wird abbezahlt)'), findsOne);
      expect(field('Kreditgeber'), findsOne);
      await type(tester, 'Kreditgeber', 'Tante Grete');
      await type(tester, 'Gesamtbetrag', '1200');
      await type(tester, 'Raten', '12');
      expect(paidField(tester), '0');
      // The first installment in September: three months are past.
      await tester.ensureVisible(find.text('Dezember 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dezember 2026'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byTooltip('Vorheriger Monat'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('15'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('September 2026'), findsOne);
      expect(paidField(tester), '3');
      await type(tester, 'Fälligkeitstag', '15');
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      expect(server.budgetLoanSaves.last, {
        'borrower': 'Tante Grete',
        'title': 'Tante Grete',
        'start_month': '2026-09',
        'notes': '',
        'interest_mode': 'none',
        'total_amount': 1200,
        'installment_count': 12,
        'paid_installments': 3,
        'due_day': 15,
        'currency': 'EUR',
        'exchange_rate': 1,
        'direction': 'borrowed',
      });
      expect(router.state.uri.path, '/more/budget/loans');
      expect(find.text('Darlehen hinzugefügt'), findsOne);
      expect(find.text('Tante Grete'), findsOne);
    });

    testWidgets('typed by hand, the paid installments stay', (tester) async {
      await pump(tester, at: '/more/budget/loans/new');
      await type(tester, 'Raten', '12');
      await type(tester, 'Bereits gezahlte Raten', '5');
      await type(tester, 'Raten', '2');
      expect(paidField(tester), '5');
      await type(tester, 'Kreditgeber', 'Lais');
      await type(tester, 'Gesamtbetrag', '100');
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      expect(
        find.text('Höchstens 2, mehr Raten hat das Darlehen nicht'),
        findsOne,
      );
      expect(server.budgetLoanSaves, isEmpty);
    });

    testWidgets('a missing name stays at its field, nothing is sent', (
      tester,
    ) async {
      await pump(tester, at: '/more/budget/loans/new');
      await type(tester, 'Gesamtbetrag', '100');
      await type(tester, 'Raten', '5');
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      expect(find.text('Person ist erforderlich'), findsOne);
      expect(server.budgetLoanSaves, isEmpty);
      // Typing takes the message away.
      await type(tester, 'Kreditgeber', 'Lais');
      expect(find.text('Person ist erforderlich'), findsNothing);
    });

    testWidgets('with interest the server reckons rate, term and interest, '
        'asked once after typing', (tester) async {
      await pump(tester, at: '/more/budget/loans/new');
      await choose(tester, 'Ohne Zinsen', 'Fester Zins');
      expect(field('Gesamtbetrag'), findsNothing);
      await type(tester, 'Kreditsumme', '200000');
      await type(tester, 'Sollzins % p. a.', '3,5');
      await type(tester, 'Anfangstilgung % p. a.', '2');
      await tester.pump(const Duration(milliseconds: 100));
      expect(server.budgetLoanPreviews, isEmpty);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(server.budgetLoanPreviews, [
        {
          'interest_mode': 'fixed',
          'principal': 200000,
          'fixed_rate': 3.5,
          'initial_repayment_rate': 2,
        },
      ]);
      expect(
        find.text(
          'Rate 916,67 €/Monat · Laufzeit 29 J. 0 Mon. · '
          'Zinsen gesamt 118.394,59 €',
        ),
        findsOne,
      );
      await choose(tester, 'Fester Zins', 'Variabler Zins');
      expect(field('Aktueller Zins % p. a.'), findsOne);
      expect(
        find.text(
          'Ohne Zinsbindung: Rate und Laufzeit gelten für den aktuellen Zins '
          'und ändern sich mit ihm.',
        ),
        findsOne,
      );
    });

    testWidgets('values that do not pay off say so under the fields', (
      tester,
    ) async {
      server.budgetLoanPreview = (_) => {
        'ok': false,
        'reason': 'loan_term_too_long',
        'max': 600,
      };
      await pump(tester, at: '/more/budget/loans/new');
      await choose(tester, 'Ohne Zinsen', 'Fester Zins');
      await type(tester, 'Kreditsumme', '200000');
      await type(tester, 'Sollzins % p. a.', '10');
      await type(tester, 'Anfangstilgung % p. a.', '0,01');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Mit diesen Werten liefe das Darlehen länger als 600 Monate.',
        ),
        findsOne,
      );
    });

    testWidgets('a loan is changed from its page; the paid installments are '
        'not asked again', (tester) async {
      final router = await pump(tester, at: '/more/budget/loans/$onkel');
      await tester.tap(find.byTooltip('Darlehen bearbeiten'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/more/budget/loans/$onkel/edit');
      expect(find.text('Aufgenommen (wird abbezahlt)'), findsOne);
      expect(find.widgetWithText(TextField, 'Onkel Paul'), findsOne);
      expect(find.widgetWithText(TextField, '1200'), findsOne);
      expect(find.text('September 2026'), findsOne);
      expect(field('Bereits gezahlte Raten'), findsNothing);
      await type(tester, 'Kreditgeber', 'Onkel Peter');
      await type(tester, 'Raten', '15');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      final sent = server.budgetLoanSaves.last;
      expect(sent['borrower'], 'Onkel Peter');
      expect(sent['title'], 'Onkel Peter');
      expect(sent['installment_count'], 15);
      expect(sent.containsKey('paid_installments'), isFalse);
      expect(router.state.uri.path, '/more/budget/loans/$onkel');
      expect(find.text('Darlehen gespeichert'), findsOne);
      expect(find.text('Onkel Peter'), findsWidgets);
    });

    testWidgets('a refusal of the server stands at its field and the form '
        'stays', (tester) async {
      final router = await pump(tester, at: '/more/budget/loans/$onkel/edit');
      await type(tester, 'Raten', '2');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Das Darlehen hätte dann weniger Raten, als schon gezahlt sind',
        ),
        findsOne,
      );
      expect(router.state.uri.path, '/more/budget/loans/$onkel/edit');
    });

    testWidgets('a refusal behind "Weitere Angaben" opens them', (
      tester,
    ) async {
      await pump(tester, at: '/more/budget/loans/$onkel/edit');
      expect(field('Darlehenstitel'), findsNothing);
      server.budgetLoanRefusal = {'reason': 'loan_title_invalid'};
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(field('Darlehenstitel'), findsOne);
      expect(find.text('Der Titel fehlt oder ist zu lang'), findsOne);
    });

    testWidgets('another currency needs its rate', (tester) async {
      await pump(tester, at: '/more/budget/loans/new');
      await type(tester, 'Kreditgeber', 'Lais');
      await type(tester, 'Gesamtbetrag', '100');
      await type(tester, 'Raten', '5');
      await tester.scrollUntilVisible(
        find.text('Weitere Angaben'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Weitere Angaben'));
      await tester.pumpAndSettle();
      await choose(tester, 'EUR €', 'CHF');
      expect(
        find.text(
          '1 CHF entspricht diesem Betrag in EUR. Der Kurs bleibt fest und '
          'gilt für neu gebuchte Raten.',
        ),
        findsOne,
      );
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      expect(
        find.text('Bitte einen Umrechnungskurs größer als 0 angeben.'),
        findsOne,
      );
      await type(tester, 'Umrechnungskurs', '1,06');
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      expect(server.budgetLoanSaves.last['currency'], 'CHF');
      expect(server.budgetLoanSaves.last['exchange_rate'], 1.06);
    });

    testWidgets('without a connection the form says so and keeps the inputs', (
      tester,
    ) async {
      await pump(tester, at: '/more/budget/loans/new');
      await type(tester, 'Kreditgeber', 'Lais');
      await type(tester, 'Gesamtbetrag', '100');
      await type(tester, 'Raten', '5');
      server.offline = true;
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Ohne Verbindung zum Server geht das nicht. Deine Eingaben bleiben '
          'stehen.',
        ),
        findsOne,
      );
      expect(find.widgetWithText(TextField, 'Lais'), findsOne);
    });

    testWidgets('reading only: no new loan, no pencil', (tester) async {
      await pump(tester, mayWrite: false);
      expect(find.byTooltip('Neues Darlehen'), findsNothing);
      await tester.tap(find.text('Onkel Paul'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Darlehen bearbeiten'), findsNothing);
    });
  });
}
