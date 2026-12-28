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
import 'package:yuvomi_mobile/features/budget/budget_entry_sheet.dart';
import 'package:yuvomi_mobile/features/budget/budget_form_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_loans_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/leave_page.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// A booked payment of a loan is changed in the app: from the page of the
/// loan and from the details of its entry, in the form of an entry.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;
  late SyncEngine engine;
  late int oma;
  late int seeded;
  late int booked;

  setUp(() async {
    chosenAppLanguage = 'de';
    server = FakeServer()..clock = () => _now;
    // What the server books the payment of a loan taken out under.
    server.budgetCategories.add({
      'key': 'financial_other',
      'type': 'expense',
      'labels': {
        'de': 'Finanzdienstleistungen und Sonstiges',
        'en': 'Financial services and other',
      },
      'subcategories': [
        {
          'key': 'loans_interest',
          'labels': {'de': 'Kredite / Zinsen', 'en': 'Loans / Interest'},
        },
      ],
    });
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
    // 600 taken out in six installments: the first added afterwards, the
    // second booked in the budget.
    oma = server.addBudgetLoan(
      'Oma',
      borrower: 'Oma',
      borrowed: true,
      total: 600,
      installments: 6,
      startMonth: '2026-11',
    );
    seeded = server.addBudgetLoanPayment(
      oma,
      1,
      100,
      '2026-11-10',
      booked: false,
    );
    booked = server.addBudgetLoanPayment(oma, 2, 100, '2026-12-10');
    await engine.run();
  });

  tearDown(() {
    chosenAppLanguage = null;
    return db.close();
  });

  Map<String, dynamic> payment(int id) =>
      server.budgetLoanPayments.firstWhere((p) => p['id'] == id);

  Map<String, dynamic> row() => server.budgetEntries.firstWhere(
    (e) => e['id'] == payment(booked)['budget_entry_id'],
  );

  BudgetWriter writer() => BudgetWriter(
    api: api,
    refresh: () async {},
    refreshRights: () async {},
    sessionEnded: () async {},
  );

  group('Server', () {
    test('the entries of a loan read whatever the month', () async {
      final entries = await BudgetReader(api).loanEntries(oma);
      expect(entries, hasLength(1));
      expect(entries.single.id, row()['id']);
      expect(entries.single.loanId, oma);
      expect(entries.single.cents, -10000);
      expect(entries.single.date, '2026-12-10');
      expect(await BudgetReader(api).loanEntries(oma + 7), isEmpty);
    });

    test('the payment of a loan may be changed', () async {
      final entry = (await BudgetReader(api).loanEntries(oma)).single;
      expect(
        budgetEditingOf(entry, mayWrite: true, personal: false, me: 1),
        BudgetEditing.change,
      );
      expect(
        budgetEditingOf(entry, mayWrite: false, personal: false, me: 1),
        BudgetEditing.none,
      );
      expect(
        budgetEditingOf(entry, mayWrite: true, personal: true, me: 2),
        BudgetEditing.none,
      );
    });

    test('amount and day follow at the loan, the direction is the loan\'s, '
        'and no rhythm goes along', () async {
      final entry = (await BudgetReader(api).loanEntries(oma)).single;
      final draft = BudgetDraft.of(entry)
          .copyWith(amount: '150', date: '2026-12-12');
      final body = budgetEntryBody(entry, draft, personal: false);
      expect(body.containsKey('is_recurring'), isFalse);
      expect(body.containsKey('recurrence_interval'), isFalse);
      expect(await writer().update(entry.id!, body), isNull);
      expect(payment(booked)['amount'], 150);
      expect(payment(booked)['paid_date'], '2026-12-12');
      expect(row()['amount'], -150);
      final loan = (await BudgetReader(api).loans()).byId(oma)!;
      expect(loan.open, 35000);

      // The wrong sign is the loan's to put right, as measured.
      expect(await writer().update(entry.id!, {'amount': 120}), isNull);
      expect(row()['amount'], -120);
      expect(payment(booked)['amount'], 120);
    });

    test('more than what is left of the loan has its own failure', () async {
      final id = row()['id'] as int;
      expect(
        await writer().update(id, {'amount': -700}),
        BudgetWriteFailure.exceedsLoan,
      );
      expect(
        await writer().update(id, {'amount': 0}),
        BudgetWriteFailure.amount,
      );
      expect(payment(booked)['amount'], 100);
      // All that is left is fine: 600 less the 100 added afterwards.
      expect(await writer().update(id, {'amount': -500}), isNull);
    });

    test('deleting the entry takes the payment along', () async {
      expect(await writer().delete(row()['id'] as int, series: false), isNull);
      expect(server.budgetLoanPayments.map((p) => p['id']), [seeded]);
    });
  });

  group('Oberfläche', () {
    Future<GoRouter> pump(
      WidgetTester tester, {
      bool mayWrite = true,
      String at = '/more/budget/loans',
      Object? extra,
    }) async {
      tester.view.physicalSize = const Size(1080, 3200);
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
          GoRoute(
            path: '/more/budget/edit',
            builder: (context, state) =>
                BudgetFormScreen(entry: state.extra! as BudgetEntry),
          ),
          GoRoute(
            path: '/sheet',
            builder: (context, state) => Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showBudgetEntrySheet(
                    context,
                    state.extra! as BudgetEntry,
                  ),
                  child: const Text('Blatt'),
                ),
              ),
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
            budgetWriterProvider.overrideWith(
              (ref) => BudgetWriter(
                api: api,
                // As the app does: the loans are read again.
                refresh: () async {
                  ref.invalidate(budgetLoansProvider);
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
        // The database lets go of what the page watched on the next turn.
        await tester.pump(const Duration(seconds: 1));
      });
      await tester.pumpAndSettle();
      return router;
    }

    Future<void> openLoan(WidgetTester tester, GoRouter router) async {
      router.push('/more/budget/loans/$oma');
      await tester.pumpAndSettle();
    }

    Finder pencil(int id) => find.byKey(ValueKey('loan payment edit $id'));

    testWidgets('only a payment booked in the budget has the pencil', (
      tester,
    ) async {
      final router = await pump(tester);
      await openLoan(tester, router);
      expect(find.text('Rate 1 von 6'), findsOne);
      expect(find.text('Rate 2 von 6'), findsOne);
      expect(pencil(booked), findsOne);
      expect(pencil(seeded), findsNothing);
      expect(find.byTooltip('Zahlung löschen'), findsNWidgets(2));
    });

    testWidgets('reading only, there is no pencil', (tester) async {
      final router = await pump(tester, mayWrite: false);
      await openLoan(tester, router);
      expect(find.text('Rate 2 von 6'), findsOne);
      expect(pencil(booked), findsNothing);
    });

    testWidgets('the pencil opens the entry: the kind is locked, nothing '
        'repeats, and what is saved shows at the loan', (tester) async {
      final router = await pump(tester);
      await openLoan(tester, router);
      await tester.tap(pencil(booked));
      await tester.pumpAndSettle();

      final amount = find.widgetWithText(TextField, 'Betrag');
      expect(tester.widget<TextField>(amount).controller!.text, '100');
      expect(
        find.text(
          'Einnahme oder Ausgabe folgt der Art des Darlehens und wird dort '
          'geändert.',
        ),
        findsOne,
      );
      final kinds = tester.widget<SegmentedButton<Object?>>(
        find.byWidgetPredicate((w) => w is SegmentedButton),
      );
      expect(kinds.segments.every((s) => !s.enabled), isTrue);
      // A series made of a payment would pay nothing off.
      expect(find.text('Wiederkehrend'), findsNothing);

      await tester.enterText(amount, '150');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      final body = server.bodies['PUT /budget/${row()['id']}']!;
      expect(body['amount'], -150);
      expect(body.containsKey('is_recurring'), isFalse);
      expect(payment(booked)['amount'], 150);
      // Back at the loan, read anew: 600 less 100 and 150.
      expect(find.text('Rate 2 von 6'), findsOne);
      expect(find.text('150,00\u00a0€'), findsOne);
      expect(find.text('350,00\u00a0€'), findsWidgets);
    });

    testWidgets('more than what is left says so, and the form keeps what '
        'was typed', (tester) async {
      final router = await pump(tester);
      await openLoan(tester, router);
      await tester.tap(pencil(booked));
      await tester.pumpAndSettle();
      final amount = find.widgetWithText(TextField, 'Betrag');
      await tester.enterText(amount, '700');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.text('Der Betrag ist höher als der offene Rest des Darlehens'),
        findsOne,
      );
      expect(tester.widget<TextField>(amount).controller!.text, '700');
      expect(payment(booked)['amount'], 100);
    });

    testWidgets('without a connection the pencil says only that', (
      tester,
    ) async {
      final router = await pump(tester);
      await openLoan(tester, router);
      server.offline = true;
      await tester.tap(pencil(booked));
      await tester.pumpAndSettle();
      expect(find.text('Ohne Verbindung zum Server geht das nicht.'), findsOne);
      expect(find.widgetWithText(TextField, 'Betrag'), findsNothing);
      server.offline = false;
    });

    testWidgets('whoever leaves meanwhile does not get the form over another '
        'page', (tester) async {
      final router = await pump(tester);
      await openLoan(tester, router);
      await leaveDuring(
        tester,
        server,
        'GET /budget',
        () => tester.tap(pencil(booked)),
        leave: router.pop,
      );
      expect(pencil(booked), findsNothing);
      expect(find.widgetWithText(TextField, 'Betrag'), findsNothing);
    });

    testWidgets('a payment somebody deleted meanwhile says so, and the loan '
        'is read anew', (tester) async {
      final router = await pump(tester);
      await openLoan(tester, router);
      final id = row()['id'];
      server.budgetEntries.removeWhere((e) => e['id'] == id);
      server.budgetLoanPayments.removeWhere((p) => p['id'] == booked);
      await tester.tap(pencil(booked));
      await tester.pumpAndSettle();
      expect(find.text('Die Buchung gibt es nicht mehr.'), findsOne);
      expect(find.text('Rate 2 von 6'), findsNothing);
    });

    testWidgets('the details of the entry lead to the loan, change and '
        'delete; deleting asks for the payment', (tester) async {
      final entry = (await BudgetReader(api).loanEntries(oma)).single;
      final router = await pump(tester);
      router.push('/sheet', extra: entry);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Blatt'));
      await tester.pumpAndSettle();
      expect(find.text('Darlehen öffnen'), findsOne);
      expect(find.text('Bearbeiten'), findsOne);
      expect(
        find.text('Diese Buchung änderst du in der Web-App.'),
        findsNothing,
      );

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Diese Darlehenszahlung löschen?'), findsOne);
      expect(find.text('Buchung löschen?'), findsNothing);
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();
      expect(server.budgetLoanPayments.map((p) => p['id']), [seeded]);
      expect(server.budgetEntries.where((e) => e['loan_id'] == oma), isEmpty);
    });
  });
}
