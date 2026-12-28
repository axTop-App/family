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

/// The loans of the budget: read with a connection, an installment booked
/// and taken back, a payment and a loan deleted.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;
  late SyncEngine engine;
  late int kredit;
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
    kredit = server.addBudgetLoan(
      'Kredit Küche',
      borrower: 'Sparkasse',
      borrowed: true,
      total: 12189.34,
      installments: 98,
      startMonth: '2026-11',
      dueDay: 15,
      interest: {
        'mode': 'fixed',
        'principal': 10000,
        'fixed_rate': 5,
        'initial_repayment_rate': 10,
        'monthly_payment': 125,
        'total_interest': 2189.34,
        'remaining_after_binding': 0,
      },
    );
    server.addBudgetLoanPayment(kredit, 1, 125, '2026-11-15', booked: false);
    onkel = server.addBudgetLoan('Auto Onkel', notes: 'Für den Golf');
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

  group('Server', () {
    test('the loans read with their figures, interest and payments', () async {
      final loans = await BudgetReader(api).loans();
      expect(loans.loans.map((l) => l.title), ['Auto Onkel', 'Kredit Küche']);
      final k = loans.byId(kredit)!;
      expect(k.borrowed, isTrue);
      expect(k.installment, 12500);
      expect(k.paidInstallments, 1);
      // Of the first 125 €, 41.67 € are the interest of the month.
      expect(k.open, 1000000 - 8333);
      expect(k.openOf, 1000000);
      expect(k.interest!.fixedRate, 5);
      expect(k.nextDueDate, '2026-12-15');
      expect(k.payments.single.entryId, isNull);
      final o = loans.byId(onkel)!;
      expect(o.borrowed, isFalse);
      expect(o.interest, isNull);
      expect(o.open, 120000);
      expect(o.notes, 'Für den Golf');
      expect(loans.borrowed.interest, isTrue);
      expect(loans.borrowed.open, 1000000 - 8333);
      expect(loans.lent.open, 120000);
    });

    test('the next installment is the rate, the last one the rest, on its '
        'due day or today', () async {
      final loans = await BudgetReader(api).loans();
      expect(loans.byId(kredit)!.nextPayment('2026-12-13'), {
        'installment_number': 2,
        'amount': 125.0,
        'paid_date': '2026-12-15',
      });
      // October is past: the first of the month the installment is due.
      expect(loans.byId(onkel)!.nextPayment('2026-12-13'), {
        'installment_number': 1,
        'amount': 100.0,
        'paid_date': '2026-10-01',
      });
      const last = BudgetLoan(
        id: 9,
        title: 'Rest',
        borrower: 'X',
        currency: 'EUR',
        installmentCount: 3,
        installment: 4000,
        remaining: 2500,
        nextNumber: 3,
      );
      expect(last.nextPayment('2026-12-13'), {
        'installment_number': 3,
        'amount': 25.0,
        'paid_date': '2026-12-13',
      });
    });

    test(
      'an installment books an entry, and taking it back deletes both',
      () async {
        final w = writer();
        final paid = await w.payLoan(kredit, {
          'installment_number': 2,
          'amount': 125,
          'paid_date': '2026-12-15',
        }, key: 'k1');
        expect(paid.failure, isNull);
        expect(paid.payment, isNotNull);
        final entry = server.budgetEntries.singleWhere(
          (e) => e['loan_id'] == kredit,
        );
        expect(entry['amount'], -125);
        expect(entry['category'], 'financial_other');
        expect(await w.deleteLoanPayment(kredit, paid.payment!), isNull);
        expect(
          server.budgetEntries.where((e) => e['loan_id'] == kredit),
          isEmpty,
        );
        // One that is gone already is what the person wanted.
        expect(await w.deleteLoanPayment(kredit, paid.payment!), isNull);
      },
    );

    test('an installment paid already or a loan paid off is said', () async {
      final w = writer();
      expect(
        (await w.payLoan(kredit, {
          'installment_number': 1,
          'amount': 125,
          'paid_date': '2026-12-15',
        }, key: 'k2')).failure,
        BudgetWriteFailure.settled,
      );
      expect(
        (await w.payLoan(onkel, {
          'installment_number': 1,
          'amount': 5000,
          'paid_date': '2026-12-13',
        }, key: 'k3')).failure,
        // Since Nr. 104 with a sentence of its own.
        BudgetWriteFailure.exceedsLoan,
      );
    });

    test('deleting a loan takes its booked installments along', () async {
      server.addBudgetLoanPayment(onkel, 1, 100, '2026-12-01');
      expect(
        server.budgetEntries.where((e) => e['loan_id'] == onkel),
        hasLength(1),
      );
      expect(await writer().deleteLoan(onkel), isNull);
      expect(server.budgetLoans.map((l) => l['id']), [kredit]);
      expect(server.budgetEntries.where((e) => e['loan_id'] == onkel), isEmpty);
      expect(await writer().deleteLoan(onkel), isNull);
    });

    test(
      'reading only or somebody else\'s loan in personal is refused',
      () async {
        server.budgetMode = 'personal';
        server.budgetLoans.first['owner_id'] = 2;
        expect(await writer().deleteLoan(kredit), BudgetWriteFailure.notOwner);
        server.budgetMode = 'shared';
        server.areaAccess['budget'] = 'read';
        expect(await writer().deleteLoan(kredit), BudgetWriteFailure.readOnly);
      },
    );
  });

  group('Oberfläche', () {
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
        initialLocation: '/more/budget/loans',
        routes: [
          GoRoute(
            path: '/more/budget/loans',
            builder: (context, state) => const BudgetLoansScreen(),
          ),
          GoRoute(
            path: '/more/budget/loans/:loanId',
            builder: (context, state) => BudgetLoanScreen(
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
                refresh: () async {
                  await sync();
                },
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

    testWidgets('the list shows what is open by direction and each loan', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Aufgenommen'), findsOne);
      expect(find.text('Verliehen'), findsOne);
      expect(find.text('9.916,67\u00a0€'), findsNWidgets(2));
      expect(find.text('1.200,00\u00a0€'), findsNWidgets(2));
      expect(find.text('Steht dir noch zu'), findsOne);
      expect(find.text('Kredit Küche'), findsOne);
      expect(
        find.text('Aufgenommen · Sparkasse · 1 von 98 Raten bezahlt'),
        findsOne,
      );
      expect(find.text('Restschuld · von 10.000,00\u00a0€'), findsOne);
      expect(find.text('125,00\u00a0€/Monat · 5 % fest'), findsOne);
      expect(find.textContaining('Nächste: 15.12.2026'), findsOne);
      expect(find.text('Rate buchen'), findsOne);
      expect(find.text('Rückzahlung erhalten'), findsOne);
      expect(find.text('von 1.200,00\u00a0€'), findsOne);
    });

    testWidgets('booking an installment says the day and can be taken back', (
      tester,
    ) async {
      await pump(tester);
      await tester.scrollUntilVisible(find.text('Rate buchen'), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rate buchen'));
      await tester.pumpAndSettle();
      expect(find.text('Zahlung erfasst zum 15.12.2026'), findsOne);
      expect(
        server.budgetLoanPayments.where((p) => p['loan_id'] == kredit),
        hasLength(2),
      );
      expect(
        find.text('Aufgenommen · Sparkasse · 2 von 98 Raten bezahlt'),
        findsOne,
      );
      await tester.tap(find.text('Rückgängig'));
      await tester.pumpAndSettle();
      expect(
        server.budgetLoanPayments.where((p) => p['loan_id'] == kredit),
        hasLength(1),
      );
      expect(
        server.budgetEntries.where((e) => e['loan_id'] == kredit),
        isEmpty,
      );
      // Not taken back, the message goes after five seconds.
      await tester.tap(find.text('Rate buchen'));
      await tester.pumpAndSettle();
      expect(find.text('Rückgängig'), findsOne);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.text('Rückgängig'), findsNothing);
    });

    testWidgets('booking without a connection says only that', (tester) async {
      await pump(tester);
      server.offline = true;
      await tester.scrollUntilVisible(find.text('Rate buchen'), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rate buchen'));
      await tester.pumpAndSettle();
      expect(find.text('Ohne Verbindung zum Server geht das nicht.'), findsOne);
      server.offline = false;
    });

    testWidgets('without a connection the page says so and tries again', (
      tester,
    ) async {
      server.offline = true;
      await pump(tester);
      expect(
        find.text('Die Darlehen brauchen Verbindung zum Server.'),
        findsOne,
      );
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await tester.pumpAndSettle();
      expect(find.text('Kredit Küche'), findsOne);
    });

    testWidgets('reading only, nothing books or deletes', (tester) async {
      final router = await pump(tester, mayWrite: false);
      expect(find.text('Kredit Küche'), findsOne);
      expect(find.text('Rate buchen'), findsNothing);
      expect(find.text('Rückzahlung erhalten'), findsNothing);
      router.push('/more/budget/loans/$kredit');
      await tester.pumpAndSettle();
      expect(find.text('Rate 1 von 98'), findsOne);
      expect(find.byTooltip('Darlehen löschen'), findsNothing);
      expect(find.byTooltip('Zahlung löschen'), findsNothing);
    });

    testWidgets('a loan shows its figures and payments; a payment is deleted '
        'after asking', (tester) async {
      server.addBudgetLoanPayment(kredit, 2, 125, '2026-12-15');
      await pump(tester);
      await tester.tap(find.text('Kredit Küche'));
      await tester.pumpAndSettle();
      expect(find.text('Kreditsumme'), findsOne);
      expect(find.text('10.000,00\u00a0€'), findsOne);
      expect(find.text('Restschuld'), findsOne);
      expect(find.text('9.832,99\u00a0€'), findsOne);
      expect(find.text('Fälligkeitstag'), findsOne);
      expect(find.text('Rate 2 von 98'), findsOne);
      expect(find.text('15.12.2026'), findsOne);
      expect(
        find.text('15.11.2026 · Nachgetragen, nicht im Budget gebucht'),
        findsOne,
      );
      await tester.tap(find.byTooltip('Zahlung löschen').first);
      await tester.pumpAndSettle();
      expect(find.text('Diese Darlehenszahlung löschen?'), findsOne);
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Zahlung gelöscht'), findsOne);
      expect(find.text('Rate 2 von 98'), findsNothing);
      expect(
        server.budgetEntries.where((e) => e['loan_id'] == kredit),
        isEmpty,
      );
    });

    testWidgets('a loan is deleted after asking, and the list says so', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.text('Auto Onkel'));
      await tester.pumpAndSettle();
      expect(find.text('Für den Golf'), findsOne);
      await tester.tap(find.byTooltip('Darlehen löschen'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Darlehen „Auto Onkel“ löschen? Bereits im Budget verbuchte '
          'Zahlungen werden ebenfalls entfernt.',
        ),
        findsOne,
      );
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Darlehen gelöscht'), findsOne);
      expect(find.text('Auto Onkel'), findsNothing);
      expect(find.text('Kredit Küche'), findsOne);
    });

    testWidgets('a loan paid off says so and offers no booking', (
      tester,
    ) async {
      final paidOff = server.addBudgetLoan(
        'Fahrrad',
        total: 200,
        installments: 2,
      );
      server
        ..addBudgetLoanPayment(paidOff, 1, 100, '2026-10-01')
        ..addBudgetLoanPayment(paidOff, 2, 100, '2026-11-01');
      await pump(tester);
      // The running loans stand first; the paid ones are a choice away.
      await tester.tap(find.text('Alle'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Fahrrad'), 200);
      expect(find.text('Bezahlt'), findsWidgets);
      // Only the open loan of Onkel Mike offers to book.
      expect(find.text('Rückzahlung erhalten', skipOffstage: false), findsOne);
    });
  });
}
