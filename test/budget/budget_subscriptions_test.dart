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
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/features/budget/budget_subscriptions_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// A PNG of one pixel.
const _png =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlE'
    'QVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

/// The subscriptions of the budget: read with a connection, filtered by
/// status, searched, each with all it holds.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;
  final l = lookupAppLocalizations(const Locale('de'));

  setUp(() {
    chosenAppLanguage = 'de';
    server = FakeServer()..clock = () => _now;
    db = AppDatabase(NativeDatabase.memory());
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    server
      ..addBudgetSubscription(
        'Netflix',
        13.99,
        '2026-12-20',
        extra: {
          'notes': 'Familien-Abo',
          'category_name': 'Entertainment',
          'category_label_key': 'budget.subcatSubscriptionEntertainment',
          'payment_method_name': 'Credit Card',
          'payment_method_label_key': 'subscriptions.paymentMethodCreditCard',
          'account_name': 'Giro',
          'brand_color': '#E50914',
          'logo_data': _png,
          'website_url': 'https://netflix.com',
        },
      )
      ..addBudgetSubscription('Zeitung', 24.9, '2026-12-28', status: 'paused')
      ..addBudgetSubscription(
        'Cloud US',
        9.99,
        '2027-01-05',
        currency: 'USD',
        interval: 3,
        noRate: true,
      )
      ..addBudgetSubscription(
        'Spotify',
        119.88,
        '2027-03-01',
        cycle: 'yearly',
        extra: {
          'end_type': 'after_count',
          'occurrence_count': 3,
          'occurrences_remaining': 3,
          'reminder_days': 7,
          'category_name': 'Entertainment',
          'category_label_key': 'budget.subcatSubscriptionEntertainment',
          'payment_method_name': 'PayPal',
          'payment_method_label_key': 'subscriptions.paymentMethodPaypal',
          'account_username': 'ben@example.org',
        },
      );
  });

  tearDown(() {
    chosenAppLanguage = null;
    return db.close();
  });

  group('Lesen', () {
    test('the list reads amounts, rates and what belongs to each', () async {
      final read = await BudgetReader(api).subscriptions();
      expect(read.subscriptions.map((s) => s.name), [
        'Netflix',
        'Zeitung',
        'Cloud US',
        'Spotify',
      ]);
      final netflix = read.subscriptions.first;
      expect(netflix.cents, 1399);
      expect(netflix.monthlyBase, 1399);
      expect(netflix.logo, isNotNull);
      expect(netflix.color, 0xFFE50914);
      expect(read.subscriptions[1].status, BudgetSubscriptionStatus.paused);
      expect(read.subscriptions[2].monthlyBase, isNull);
      expect(read.missingRates, isTrue);
      expect(read.monthlyTotal, 1399 + 999);
      expect(read.subscriptions[3].occurrencesRemaining, 3);
    });

    test('an SVG or broken picture is no logo; search looks into name, '
        'description and notes', () {
      const svg = BudgetSubscription(
        id: 1,
        name: 'X',
        cents: 100,
        currency: 'EUR',
        nextPayment: '2026-12-20',
        logoData: 'data:image/svg+xml;base64,PHN2Zy8+',
        notes: 'Familien-Abo',
      );
      expect(svg.logo, isNull);
      expect(svg.color, 0xFF0F766E);
      expect(svg.matches('familie'), isTrue);
      expect(svg.matches('  '), isTrue);
      expect(svg.matches('netflix'), isFalse);
    });

    test('due, cycle and month are said as the web app says them', () {
      BudgetSubscription due(
        String day, {
        String cycle = 'monthly',
        int n = 1,
      }) => BudgetSubscription(
        id: 1,
        name: 'X',
        cents: 100,
        currency: 'EUR',
        nextPayment: day,
        cycle: cycle,
        interval: n,
      );
      expect(budgetSubscriptionDue(l, due('2026-12-13'), _now), 'Heute fällig');
      expect(
        budgetSubscriptionDue(l, due('2026-12-14'), _now),
        'Morgen fällig',
      );
      expect(
        budgetSubscriptionDue(l, due('2026-12-20'), _now),
        'Fällig in 7 Tagen',
      );
      expect(
        budgetSubscriptionDue(l, due('2026-12-11'), _now),
        '2 Tage überfällig',
      );
      expect(budgetSubscriptionCycle(l, due('2026-12-13')), 'Jeden Monat');
      expect(
        budgetSubscriptionCycle(l, due('2026-12-13', n: 3)),
        'Alle 3 Monate',
      );
      expect(
        budgetSubscriptionCycle(l, due('2026-12-13', cycle: 'daily', n: 5)),
        'Alle 5 Tage',
      );
    });
  });

  group('Oberfläche', () {
    Future<void> pump(WidgetTester tester, {bool mayWrite = true}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: '/more/budget/subscriptions',
        routes: [
          GoRoute(
            path: '/more/budget/subscriptions',
            builder: (context, state) => const BudgetSubscriptionsScreen(),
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
            budgetMayWriteProvider.overrideWithValue(mayWrite),
            budgetMeProvider.overrideWithValue(1),
            budgetWriterProvider.overrideWithValue(
              BudgetWriter(
                api: api,
                refresh: () async {},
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

    testWidgets('the list says what they cost a month and when each is due', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Monatliche Kosten'), findsOne);
      expect(find.text('23,98 €'), findsOne);
      expect(find.text('Wechselkurse nicht verfügbar'), findsOne);
      expect(find.text('Verbleibendes Budget'), findsNothing);
      expect(find.text('Netflix'), findsOne);
      expect(
        find.text('20.12.2026 · Fällig in 7 Tagen · Jeden Monat'),
        findsOne,
      );
      expect(find.text('13,99 €'), findsOne);
      expect(find.textContaining('Deaktiviert'), findsWidgets);
      expect(find.text('Umrechnung nicht verfügbar'), findsOne);
      await tester.scrollUntilVisible(
        find.text('119,88 €'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('119,88 €'), findsOne);
      expect(find.text('9,99 € pro Monat'), findsOne);
      // Nothing has ended: no filter for it.
      expect(find.text('Abgeschlossen'), findsNothing);
    });

    testWidgets('with a budget, what is left of it and when it is passed', (
      tester,
    ) async {
      server.budgetSubscriptionBudget = 20;
      await pump(tester);
      expect(find.text('Verbleibendes Budget'), findsOne);
      expect(find.text('−3,98 €'), findsOne);
      expect(find.text('Über Budget'), findsOne);
    });

    testWidgets('the filter by status and the search narrow the list', (
      tester,
    ) async {
      server.addBudgetSubscription(
        'Alt-Abo',
        5,
        '2026-11-01',
        status: 'completed',
      );
      await pump(tester);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Deaktiviert'));
      await tester.pumpAndSettle();
      expect(find.text('Zeitung'), findsOne);
      expect(find.text('Netflix'), findsNothing);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Abgeschlossen'));
      await tester.pumpAndSettle();
      expect(find.text('Alt-Abo'), findsOne);
      expect(find.text('Jeden Monat · Abgeschlossen'), findsOne);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Alle'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'familie');
      await tester.pumpAndSettle();
      expect(find.text('Netflix'), findsOne);
      expect(find.text('Zeitung'), findsNothing);
      await tester.enterText(find.byType(TextField), 'gibtsnicht');
      await tester.pumpAndSettle();
      expect(find.text('Kein Abo passt zum Filter.'), findsOne);
    });

    testWidgets('a subscription shows all it holds', (tester) async {
      await pump(tester);
      await tester.scrollUntilVisible(
        find.text('Spotify'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Spotify'));
      await tester.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      Finder inSheet(String text) =>
          find.descendant(of: sheet, matching: find.text(text));
      expect(inSheet('119,88 € · Jedes Jahr\n9,99 € pro Monat'), findsOne);
      expect(inSheet('01.03.2027 · Fällig in 78 Tagen'), findsOne);
      expect(inSheet('Noch 3 Zahlungen'), findsOne);
      expect(inSheet('7 Tage vorher'), findsOne);
      expect(inSheet('Unterhaltung'), findsOne);
      expect(inSheet('PayPal'), findsOne);
      expect(inSheet('ben@example.org'), findsOne);
      expect(inSheet('Bearbeiten'), findsOne);
    });

    testWidgets('reading only, the sheet does not point to changing', (
      tester,
    ) async {
      await pump(tester, mayWrite: false);
      await tester.tap(find.text('Netflix'));
      await tester.pumpAndSettle();
      expect(find.text('Kreditkarte'), findsOne);
      expect(find.text('Giro'), findsOne);
      expect(find.text('https://netflix.com'), findsOne);
      expect(find.text('Läuft unbegrenzt'), findsOne);
      expect(find.text('Bearbeiten'), findsNothing);
      expect(find.text('Als verlängert markieren'), findsNothing);
    });

    /// Scrolls the list to [text]: sorted by the next payment, a renewed
    /// one moves down, and in tests "Cloud US" is a long tile.
    Future<void> reach(WidgetTester tester, String text, {double by = 300}) =>
        tester.scrollUntilVisible(
          find.text(text),
          by,
          scrollable: find.byType(Scrollable).first,
        );

    testWidgets('a payment is marked from the sheet and taken back', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.text('Netflix'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Als verlängert markieren'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        find.text('„Netflix“ bezahlt - nächste Zahlung am Mi., 20.01.2027.'),
        findsOne,
      );
      await reach(tester, '20.01.2027 · Fällig in 38 Tagen · Jeden Monat');
      expect(
        find.text('20.01.2027 · Fällig in 38 Tagen · Jeden Monat'),
        findsOne,
      );
      expect(server.budgetSubscriptions.first['occurrences_done'], 1);
      await tester.tap(find.text('Rückgängig'));
      await tester.pumpAndSettle();
      expect(
        server.budgetSubscriptions.first['next_payment_date'],
        '2026-12-20',
      );
      expect(server.budgetSubscriptions.first['occurrences_done'], 0);
      await reach(
        tester,
        '20.12.2026 · Fällig in 7 Tagen · Jeden Monat',
        by: -300,
      );
      expect(
        find.text('20.12.2026 · Fällig in 7 Tagen · Jeden Monat'),
        findsOne,
      );
    });

    testWidgets('the last payment completes it; no button is left', (
      tester,
    ) async {
      server.addBudgetSubscription(
        'Kurs',
        50,
        '2026-12-14',
        extra: {
          'end_type': 'after_count',
          'occurrence_count': 1,
          'occurrences_remaining': 1,
        },
      );
      // First in the list, as the server sorts by the next payment.
      server.budgetSubscriptions.insert(
        0,
        server.budgetSubscriptions.removeLast(),
      );
      await pump(tester);
      await tester.tap(find.text('Kurs'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Als verlängert markieren'));
      await tester.pumpAndSettle();
      expect(find.text('„Kurs“ bezahlt und abgeschlossen.'), findsOne);
      expect(server.budgetSubscriptions.first['status'], 'completed');
      await reach(tester, 'Kurs');
      await tester.tap(find.text('Kurs'));
      await tester.pumpAndSettle();
      expect(find.text('Als verlängert markieren'), findsNothing);
      expect(find.text('Bearbeiten'), findsOne);
    });

    testWidgets('a payment taken back too late, and one completed '
        'meanwhile, are said', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Netflix'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Als verlängert markieren'));
      await tester.pumpAndSettle();
      // Someone else pays meanwhile: the mark of this payment is gone.
      await BudgetWriter(
        api: api,
        refresh: () async {},
        refreshRights: () async {},
        sessionEnded: () async {},
      ).renewSubscription(1, key: 'other');
      await tester.tap(find.text('Rückgängig'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Die Zahlung lässt sich nicht mehr zurücknehmen: das Abo wurde '
          'inzwischen geändert.',
        ),
        findsOne,
      );
      expect(server.budgetSubscriptions.first['occurrences_done'], 2);
      server.budgetSubscriptions.first['status'] = 'completed';
      // The message would cover the line at the bottom.
      ScaffoldMessenger.of(tester.element(find.byType(Scaffold)))
          .clearSnackBars();
      await tester.pumpAndSettle();
      await reach(tester, 'Netflix');
      await tester.tap(find.text('Netflix'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Als verlängert markieren'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Dieses Abonnement ist abgeschlossen.'),
        findsOne,
      );
      expect(server.budgetSubscriptionRenewals, 2);
    });

    testWidgets('without a connection the page says so and tries again', (
      tester,
    ) async {
      server.offline = true;
      await pump(tester);
      expect(find.text('Die Abos brauchen Verbindung zum Server.'), findsOne);
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await tester.pumpAndSettle();
      expect(find.text('Netflix'), findsOne);
    });

    /// Netflix and Spotify in "Unterhaltung", paid by card and by PayPal.
    void sorted() {
      server.budgetSubscriptions[0]
        ..['category_id'] = 1
        ..['payment_method_id'] = 1;
      server.budgetSubscriptions[3]
        ..['category_id'] = 1
        ..['payment_method_id'] = 3;
    }

    testWidgets('the year, the next six months and the shares by category '
        'and way of paying', (tester) async {
      sorted();
      await pump(tester);
      expect(find.text('Jahresprognose'), findsOne);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('subscriptions yearly')))
            .data,
        '287,76 €',
      );
      expect(
        find.byKey(const ValueKey('subscriptions refresh rates')),
        findsNothing,
      );
      final list = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('subscriptions by payment')),
        300,
        scrollable: list,
      );
      await tester.pumpAndSettle();
      // Spotify falls due in March, once a year; Cloud US has no rate.
      expect(find.text('Höchster Monat: März'), findsOne);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('subscriptions forecast 2027-3')),
          matching: find.text('133,87 €'),
        ),
        findsOne,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('subscriptions forecast 2027-1')),
          matching: find.text('13,99 €'),
        ),
        findsOne,
      );
      final category = find.byKey(const ValueKey('subscriptions category 1'));
      expect(
        find.descendant(of: category, matching: find.text('Unterhaltung')),
        findsOne,
      );
      expect(
        find.descendant(of: category, matching: find.text('23,98 €')),
        findsOne,
      );
      final card = find.byKey(const ValueKey('subscriptions payment 1'));
      final paypal = find.byKey(const ValueKey('subscriptions payment 3'));
      expect(
        find.descendant(of: card, matching: find.text('Kreditkarte')),
        findsOne,
      );
      expect(
        find.descendant(of: card, matching: find.textContaining('58')),
        findsOne,
      );
      expect(
        find.descendant(of: paypal, matching: find.textContaining('42')),
        findsOne,
      );
      // The largest first.
      expect(
        tester.getTopLeft(card).dy,
        lessThan(tester.getTopLeft(paypal).dy),
      );
      // Read out as one line each.
      expect(
        tester.getSemantics(
          find.descendant(of: card, matching: find.text('Kreditkarte')),
        ),
        isSemantics(label: 'Kreditkarte\n13,99 €\n58 %'),
      );
    });

    testWidgets('a filter by way of paying narrows list and sums; a chip '
        'takes it back; the order is chosen', (tester) async {
      sorted();
      // With a rate its tile is short enough for all four to be built.
      server.budgetSubscriptions[2]['monthly_base'] = 9.25;
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('subscriptions filter')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('subscriptions filter payment')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('PayPal').last);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.text('Zahlungsart: PayPal'), findsOne);
      expect(find.byTooltip('Filter (1 aktiv)'), findsOne);
      // Named by its tooltip, not by the number on it.
      expect(
        tester.getSemantics(find.byKey(const ValueKey('subscriptions filter'))),
        isSemantics(label: '', tooltip: 'Filter (1 aktiv)', isButton: true),
      );
      expect(find.text('Netflix'), findsNothing);
      expect(find.text('Spotify'), findsOne);
      expect(find.text('9,99 €'), findsWidgets);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('subscriptions yearly')))
            .data,
        '119,88 €',
      );
      await tester.tap(find.byTooltip('Filter PayPal entfernen'));
      await tester.pumpAndSettle();
      expect(find.text('Netflix'), findsOne);
      expect(find.byTooltip('Filter'), findsOne);

      await tester.tap(find.byKey(const ValueKey('subscriptions sort')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('subscriptions sort name')));
      await tester.pumpAndSettle();
      double y(String name) => tester.getTopLeft(find.text(name)).dy;
      expect(y('Cloud US'), lessThan(y('Netflix')));
      expect(y('Netflix'), lessThan(y('Spotify')));
      expect(y('Spotify'), lessThan(y('Zeitung')));
    });

    testWidgets('over the budget: how much of it, and the most expensive '
        'first', (tester) async {
      server.budgetSubscriptionBudget = 20;
      await pump(tester);
      expect(find.text('120 % des Budgets genutzt'), findsOne);
      double y(String name) => tester.getTopLeft(find.text(name)).dy;
      expect(y('Netflix'), lessThan(y('Zeitung')));
      await tester.tap(
        find.byKey(const ValueKey('subscriptions most expensive')),
      );
      await tester.pumpAndSettle();
      // By what each comes to a month, the paused one too, as the web app.
      expect(y('Zeitung'), lessThan(y('Netflix')));
    });

    testWidgets('with rates on the server, they are fetched anew', (
      tester,
    ) async {
      server.budgetSubscriptionRatesSource = 'stale-cache';
      await pump(tester);
      expect(server.budgetSubscriptionReads, [isEmpty]);
      await tester.tap(
        find.byKey(const ValueKey('subscriptions refresh rates')),
      );
      await tester.pumpAndSettle();
      expect(server.budgetSubscriptionReads, [
        isEmpty,
        {'refresh_rates': 'true'},
        isEmpty,
      ]);
      expect(find.text('Netflix'), findsOne);
      // Without a connection the list stays and the message says why.
      server.offline = true;
      await tester.tap(
        find.byKey(const ValueKey('subscriptions refresh rates')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Die Abos brauchen Verbindung zum Server.'), findsOne);
      expect(find.text('Netflix'), findsOne);
      server.offline = false;
      // Only for a subscription in another currency.
      await tester.enterText(find.byType(TextField), 'netflix');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('subscriptions refresh rates')),
        findsNothing,
      );
    });
  });
}
