import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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
import 'package:yuvomi_mobile/features/budget/budget_subscription_form_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_subscription_history_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_subscriptions_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);
const _today = '2026-12-13';

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

BudgetSubscription _stored({
  String next = '2026-10-20',
  bool autoRenew = false,
  bool bookExpense = true,
  bool neverStarted = false,
  bool enabled = true,
  BudgetSubscriptionStatus status = BudgetSubscriptionStatus.active,
  List<String> paid = const [],
  List<String> counted = const [],
  String endType = 'never',
  String? endDate,
  int? count,
  int done = 0,
}) => BudgetSubscription(
  id: 1,
  name: 'Netflix',
  cents: 1399,
  currency: 'EUR',
  nextPayment: next,
  autoRenew: autoRenew,
  bookExpense: bookExpense,
  neverStarted: neverStarted,
  enabled: enabled,
  status: status,
  paidDays: paid,
  countedDays: counted,
  endType: endType,
  endDate: endDate,
  occurrenceCount: count,
  occurrencesDone: done,
);

/// Subscriptions that renew by themselves, that are not booked, and the
/// payments from before they were added.
void main() {
  setUpAll(initializeDateFormatting);

  group('Termine', () {
    test('a payment later is clamped to the end of the month, also for years '
        'and backwards', () {
      expect(subscriptionAddCycle('2026-12-31', 'daily', 1), '2027-01-01');
      expect(subscriptionAddCycle('2026-12-13', 'weekly', 2), '2026-12-27');
      expect(subscriptionAddCycle('2026-01-31', 'monthly', 1), '2026-02-28');
      expect(subscriptionAddCycle('2026-11-30', 'monthly', 3), '2027-02-28');
      expect(subscriptionAddCycle('2028-02-29', 'yearly', 1), '2029-02-28');
      expect(subscriptionAddCycle('2027-01-31', 'monthly', -2), '2026-11-30');
    });

    test('the first payment from today on, and how many lie before it', () {
      expect(subscriptionNextNotBefore('2026-10-20', 'monthly', 1, _today), (
        date: '2026-12-20',
        skipped: 2,
      ));
      // Due today is not missed.
      expect(subscriptionNextNotBefore('2026-11-13', 'monthly', 1, _today), (
        date: _today,
        skipped: 1,
      ));
      expect(
        subscriptionNextNotBefore(
          '2026-10-20',
          'monthly',
          1,
          _today,
          lastDay: '2026-10-31',
        ),
        (date: '2026-12-20', skipped: 1),
      );
    });

    test('what the server books of the missed ones: without the paid, up to '
        'the end and to the payments left', () {
      int count({
        String? lastDay,
        int? left,
        List<String> paid = const [],
        List<String> counted = const [],
      }) => subscriptionMissedToBook(
        '2026-08-20',
        'monthly',
        1,
        _today,
        lastDay: lastDay,
        left: left,
        paid: paid,
        counted: counted,
      );
      expect(count(), 4);
      expect(count(paid: ['2026-09-20', '2026-09-21']), 3);
      expect(count(lastDay: '2026-09-30'), 2);
      expect(count(left: 1), 1);
      // One counted before is booked too, but takes none of those left.
      expect(count(left: 1, counted: ['2026-08-20']), 2);
    });

    test('the forecast keeps a yearly payment of February 29 in February', () {
      final months = budgetSubscriptionForecast(
        [
          BudgetSubscription.fromJson({
            'id': 1,
            'name': 'Schaltjahr',
            'amount': 12,
            'currency': 'EUR',
            'billing_cycle': 'yearly',
            'next_payment_date': '2024-02-29',
            'monthly_base': 1,
          })!,
        ],
        DateTime(2027),
        base: 'EUR',
      );
      expect(
        [
          for (final m in months)
            if (m.cents > 0) m.month,
        ],
        [DateTime(2027, 2)],
      );
    });
  });

  test('a paused one opens the further fields only where its switch is among '
      'them', () {
    const paused = BudgetSubscriptionDraft(
      currency: 'EUR',
      nextPayment: '2026-10-20',
      enabled: false,
    );
    expect(paused.hasMore(personal: false), isTrue);
    expect(paused.hasMore(personal: false, withEnabled: false), isFalse);
  });

  test('what was never started and what is counted is read', () {
    BudgetSubscription read(Map<String, Object?> more) =>
        BudgetSubscription.fromJson({
          'id': 1,
          'name': 'Netflix',
          'amount': 13.99,
          'currency': 'EUR',
          'next_payment_date': '2026-10-20',
          ...more,
        })!;
    final one = read({
      'never_started': 1,
      'counted_days': ['2026-08-20', '2026-09-20'],
    });
    expect(one.neverStarted, isTrue);
    expect(one.countedDays, ['2026-08-20', '2026-09-20']);
    expect(read({'never_started': true}).neverStarted, isTrue);
    expect(read({'never_started': 0}).neverStarted, isFalse);
    expect(read({}).neverStarted, isFalse);
    expect(read({}).countedDays, isEmpty);
  });

  test('a preview reads nothing again; what is booked goes on the account '
      'shown, under the name of the try', () async {
    final asked = <http.Request>[];
    var refreshed = 0;
    final writer = BudgetWriter(
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: FakeServer().credential,
        httpClient: MockClient((request) async {
          asked.add(request);
          return http.Response(
            jsonEncode({
              'data': request.url.path.endsWith('/preview')
                  ? {
                      'rows': [
                        {'date': '2026-09-20', 'status': 'new'},
                      ],
                      'amount': 9.99,
                      'currency': 'USD',
                      'booking_currency': 'EUR',
                      'account_id': 3,
                      'completed': false,
                      'next_payment_date': '2026-10-20',
                    }
                  : {'created': 1},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
      refresh: () async => refreshed++,
      refreshRights: () async {},
      sessionEnded: () async {},
    );
    final (:history, failure: _, reason: _) = await writer
        .previewSubscriptionHistory(
          1,
          from: '2026-09-01',
          to: '2026-10-19',
          amount: 9.99,
          currency: 'USD',
        );
    expect(refreshed, 0);
    final booked = await writer.addSubscriptionHistory(
      1,
      from: '2026-09-01',
      to: '2026-10-19',
      amount: 9.99,
      history: history!,
      choices: history.defaults,
      key: 'versuch-1',
    );
    expect(booked.created, 1);
    expect(refreshed, 1);
    expect((jsonDecode(asked.last.body) as Map)['account_id'], 3);
    // The same try sent again keeps its name; what was corrected since gets
    // another: the server refuses a used name for something else.
    final name = asked.last.headers['Idempotency-Key'];
    Future<String?> again(double amount) async {
      await writer.addSubscriptionHistory(
        1,
        from: '2026-09-01',
        to: '2026-10-19',
        amount: amount,
        history: history,
        choices: history.defaults,
        key: 'versuch-1',
      );
      return asked.last.headers['Idempotency-Key'];
    }

    expect(await again(9.99), name);
    expect(await again(8.99), isNot(name));
  });

  group('Rückfrage', () {
    BudgetSubscriptionDraft draft({
      bool autoRenew = true,
      bool bookExpense = true,
      bool enabled = true,
      String next = '2026-10-20',
      String endType = 'never',
      String endDate = '',
      String endCount = '',
    }) => BudgetSubscriptionDraft(
      currency: 'EUR',
      nextPayment: next,
      autoRenew: autoRenew,
      bookExpense: bookExpense,
      enabled: enabled,
      endType: endType,
      endDate: endDate,
      endCount: endCount,
    );

    test('only where the server starts to book by itself', () {
      const asked = (count: 2, next: '2026-12-20', over: false);
      expect(draft().missedPayments(null, _today), asked);
      expect(draft(autoRenew: false).missedPayments(null, _today), isNull);
      expect(draft(bookExpense: false).missedPayments(null, _today), isNull);
      expect(draft(enabled: false).missedPayments(null, _today), isNull);
      expect(draft(next: _today).missedPayments(null, _today), isNull);

      expect(draft().missedPayments(_stored(), _today), asked);
      // One that renews already is caught up by the server.
      final running = _stored(autoRenew: true);
      expect(draft().missedPayments(running, _today), isNull);
      expect(draft(next: '2026-11-20').missedPayments(running, _today), (
        count: 1,
        next: '2026-12-20',
        over: false,
      ));
      for (final other in [
        _stored(autoRenew: true, bookExpense: false),
        _stored(autoRenew: true, neverStarted: true, enabled: false),
        _stored(
          autoRenew: true,
          enabled: false,
          status: BudgetSubscriptionStatus.completed,
        ),
      ]) {
        expect(draft().missedPayments(other, _today), asked);
      }
    });

    test('the count leaves out what is paid and what no longer fits', () {
      expect(
        draft().missedPayments(_stored(paid: ['2026-10-20']), _today)?.count,
        1,
      );
      expect(
        draft(
          endType: 'after_count',
          endCount: '4',
        ).missedPayments(_stored(done: 3), _today)?.count,
        1,
      );
      expect(
        draft(
          endType: 'after_count',
          endCount: '4',
        ).missedPayments(_stored(done: 3, counted: ['2026-10-20']), _today),
        (count: 2, next: '2026-12-20', over: false),
      );
      expect(
        draft(
          endType: 'on_date',
          endDate: '2026-11-30',
        ).missedPayments(null, _today),
        (count: 2, next: '2026-12-20', over: true),
      );
    });
  });

  group('Frühere Zahlungen', () {
    BudgetSubscriptionHistory history({
      int? remaining,
      bool completed = false,
    }) => BudgetSubscriptionHistory.fromJson({
      'rows': [
        {'date': '2026-08-20', 'status': 'existing'},
        {'date': '2026-09-20', 'status': 'counted', 'counted': true},
        {'date': '2026-10-20', 'status': 'new'},
        {'date': '2026-11-20', 'status': 'similar'},
        {'date': '2026-11-27', 'status': 'new'},
      ],
      'amount': 9.99,
      'currency': 'USD',
      'booking_currency': 'EUR',
      'account_id': 3,
      'account_archived': false,
      'remaining': remaining,
      'completed': completed,
      'next_payment_date': '2026-12-20',
    })!;

    test('what each date starts with', () {
      expect(history().defaults, {
        '2026-09-20': BudgetHistoryChoice.skip,
        '2026-10-20': BudgetHistoryChoice.paid,
        '2026-11-20': BudgetHistoryChoice.skip,
        '2026-11-27': BudgetHistoryChoice.paid,
      });
      // Nothing beyond the payments left.
      expect(
        history(remaining: 1).defaults['2026-11-27'],
        BudgetHistoryChoice.skip,
      );
    });

    test('one counted before takes none of those left', () {
      final one = history(remaining: 1);
      final choices = {
        ...one.defaults,
        '2026-09-20': BudgetHistoryChoice.pending,
      };
      expect(one.usedUp(choices), 1);
      expect(one.tooMany(choices), isFalse);
      expect(one.completes(choices), isTrue);
      expect(
        history(remaining: 1, completed: true).completes(choices),
        isFalse,
      );
      expect(history(remaining: 2).completes(choices), isFalse);
      expect(history().tooMany(history().defaults), isFalse);
      expect(
        one.tooMany({...choices, '2026-11-27': BudgetHistoryChoice.paid}),
        isTrue,
      );
    });

    test('sent is what was shown, without what is booked', () {
      final shown = history();
      expect(shown.cents, 999);
      expect(
        shown.body({
          ...shown.defaults,
          '2026-11-27': BudgetHistoryChoice.pending,
        }),
        [
          {
            'date': '2026-09-20',
            'status': 'skip',
            'shown': 'counted',
            'counted': true,
          },
          {
            'date': '2026-10-20',
            'status': 'paid',
            'shown': 'new',
            'counted': false,
          },
          {
            'date': '2026-11-20',
            'status': 'skip',
            'shown': 'similar',
            'counted': false,
          },
          {
            'date': '2026-11-27',
            'status': 'pending',
            'shown': 'new',
            'counted': false,
          },
        ],
      );
    });

    test('they end before today and before the next payment', () {
      expect(
        budgetHistoryLatest(_stored(next: '2026-12-20'), _today),
        '2026-12-12',
      );
      expect(
        budgetHistoryLatest(_stored(next: '2026-12-01'), _today),
        '2026-11-30',
      );
    });
  });

  group('Oberfläche', () {
    late FakeServer server;
    late AppDatabase db;
    late ApiClient api;

    setUp(() {
      chosenAppLanguage = 'de';
      server = FakeServer()..clock = () => _now;
      db = AppDatabase(NativeDatabase.memory());
      api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      );
    });

    tearDown(() {
      chosenAppLanguage = null;
      return db.close();
    });

    Future<GoRouter> pump(
      WidgetTester tester, {
      String at = '/more/budget/subscriptions',
    }) async {
      tester.view.physicalSize = const Size(1080, 5200);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      Future<void> refresh() async {}
      final router = GoRouter(
        initialLocation: '/more/budget/subscriptions',
        routes: [
          GoRoute(
            path: '/more/budget/subscriptions',
            builder: (context, state) => const BudgetSubscriptionsScreen(),
          ),
          GoRoute(
            path: '/more/budget/subscriptions/new',
            builder: (context, state) => const BudgetSubscriptionFormScreen(),
          ),
          GoRoute(
            path: '/more/budget/subscriptions/:id/edit',
            builder: (context, state) => BudgetSubscriptionFormScreen(
              subscriptionId: int.parse(state.pathParameters['id']!),
            ),
          ),
          GoRoute(
            path: '/more/budget/subscriptions/:id/history',
            builder: (context, state) => BudgetSubscriptionHistoryScreen(
              subscriptionId: int.parse(state.pathParameters['id']!),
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
            apiClientProvider.overrideWithValue(api),
            budgetReaderProvider.overrideWithValue(BudgetReader(api)),
            clockProvider.overrideWith(_FixedClock.new),
            budgetRefreshProvider.overrideWithValue(refresh),
            budgetMayWriteProvider.overrideWithValue(true),
            budgetMeProvider.overrideWithValue(1),
            budgetWriterProvider.overrideWithValue(
              BudgetWriter(
                api: api,
                refresh: refresh,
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
      if (at != '/more/budget/subscriptions') {
        router.push<void>(at).ignore();
        await tester.pumpAndSettle();
      }
      return router;
    }

    Future<void> tap(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.text(text).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    /// Types [day] in the calendar that [open] opens.
    Future<void> day(WidgetTester tester, Finder open, String day) async {
      await tester.tap(open);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(DatePickerDialog),
          matching: find.byIcon(Icons.edit_outlined),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(DatePickerDialog),
          matching: find.byType(TextField),
        ),
        day,
      );
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    Future<void> fresh(WidgetTester tester, {String? next}) async {
      await pump(tester, at: '/more/budget/subscriptions/new');
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Strom');
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '80');
      if (next != null) {
        await day(tester, find.text('Nächste Zahlung'), next);
      }
    }

    const question = 'Das Datum liegt in der Vergangenheit';
    Map<String, dynamic> row() => server.budgetSubscriptions.single;

    testWidgets('wanting to add earlier payments alone is a change too', (
      tester,
    ) async {
      await pump(tester, at: '/more/budget/subscriptions/new');
      await tap(tester, 'Frühere Zahlungen nachtragen');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Eingaben verwerfen?'), findsOne);
    });

    testWidgets('one that renews by itself starts with the next payment, and '
        'nothing is booked for the past', (tester) async {
      await fresh(tester, next: '20.10.2026');
      await tap(tester, 'Verlängert sich automatisch');
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      expect(find.text(question), findsOne);
      expect(
        find.text('Seit dem 20.10.2026 wären 2 Termine fällig gewesen.'),
        findsOne,
      );
      await tap(tester, 'Ab 20.12.2026 beginnen');
      expect(
        server.budgetSubscriptionSaves.single,
        allOf(
          containsPair('auto_renew', true),
          containsPair('book_expense', true),
          containsPair('enabled', true),
          containsPair('missed', 'skip'),
          containsPair('next_payment_date', '2026-10-20'),
        ),
      );
      expect(row()['next_payment_date'], '2026-12-20');
      expect(find.textContaining('Verlängert sich automatisch'), findsOne);
    });

    testWidgets('the missed payments are booked when asked to; going back '
        'keeps the form', (tester) async {
      await fresh(tester, next: '20.10.2026');
      await tap(tester, 'Verlängert sich automatisch');
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      await tap(tester, 'Abbrechen');
      expect(server.budgetSubscriptionSaves, isEmpty);
      expect(find.text('Neues Abonnement'), findsOne);
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      await tap(tester, 'Ab 20.10.2026 nachbuchen');
      expect(server.budgetSubscriptionSaves.single['missed'], 'book');
      expect(row()['next_payment_date'], '2026-10-20');
    });

    testWidgets('without anything missed nothing is asked nor said', (
      tester,
    ) async {
      await fresh(tester);
      await tap(tester, 'Verlängert sich automatisch');
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      expect(find.text(question), findsNothing);
      expect(server.budgetSubscriptionSaves.single, isNot(contains('missed')));
    });

    testWidgets('what was paid since the form was opened is not counted', (
      tester,
    ) async {
      final id = server.addBudgetSubscription('Strom', 80, '2026-10-20');
      await pump(tester, at: '/more/budget/subscriptions/$id/edit');
      await tap(tester, 'Verlängert sich automatisch');
      void paid(String day) => server.budgetSubscriptionPayments.add((
        subscription: id,
        due: day,
        entry: server.addBudgetEntry('Strom', -80, day)!,
      ));
      paid('2026-10-20');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.text('Seit dem 20.10.2026 wäre 1 Termin fällig gewesen.'),
        findsOne,
      );
      await tap(tester, 'Abbrechen');
      paid('2026-11-20');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.text(question), findsNothing);
      expect(server.budgetSubscriptionSaves.single, isNot(contains('missed')));
      expect(row()['next_payment_date'], '2026-12-20');
    });

    testWidgets('where what is paid cannot be read nothing is saved', (
      tester,
    ) async {
      final id = server.addBudgetSubscription('Strom', 80, '2026-10-20');
      final sent = <String>[];
      api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: MockClient((request) async {
          sent.add(request.method);
          return http.Response.fromStream(
            await server.client.send(
              http.Request(request.method, request.url)
                ..headers.addAll(request.headers)
                ..bodyBytes = request.bodyBytes,
            ),
          );
        }),
      );
      await pump(tester, at: '/more/budget/subscriptions/$id/edit');
      await tap(tester, 'Verlängert sich automatisch');
      server.offline = true;
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.text(question), findsNothing);
      expect(find.text('Abonnement bearbeiten'), findsOne);
      expect(sent, isNot(contains('PUT')), reason: 'not even tried');
      server.offline = false;
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.text(question), findsOne);
    });

    testWidgets('past its end only booking is offered, and all of it paid '
        'goes without a question', (tester) async {
      final id = server.addBudgetSubscription(
        'Kurs',
        50,
        '2026-10-20',
        extra: {'end_type': 'on_date', 'end_date': '2026-11-30'},
      );
      await pump(tester, at: '/more/budget/subscriptions/$id/edit');
      await tap(tester, 'Verlängert sich automatisch');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.text(question), findsOne);
      expect(find.textContaining('beginnen'), findsNothing);
      await tap(tester, 'Abbrechen');
      for (final day in ['2026-10-20', '2026-11-20']) {
        server.budgetSubscriptionPayments.add((
          subscription: id,
          due: day,
          entry: server.addBudgetEntry('Kurs', -50, day)!,
        ));
      }
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.text(question), findsNothing);
      expect(server.budgetSubscriptionSaves.single['missed'], 'book');
    });

    testWidgets('one that renews already is saved without a question', (
      tester,
    ) async {
      final id = server.addBudgetSubscription(
        'Strom',
        80,
        '2026-10-20',
        extra: {'auto_renew': true},
      );
      await pump(tester, at: '/more/budget/subscriptions/$id/edit');
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Strom 2');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(row()['name'], 'Strom 2');
      // The server's backlog, which it catches up.
      expect(row()['next_payment_date'], '2026-10-20');
    });

    testWidgets('running and booked are two decisions; account and earlier '
        'payments belong to the booking', (tester) async {
      server.addBudgetAccount('Giro');
      await fresh(tester);
      // The one switch of older servers is nowhere, nor behind the rest.
      await tap(tester, 'Weitere Angaben');
      final page = find.byType(ListView).first;
      await tester.drag(page, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(find.text('Notizen'), findsOne);
      expect(find.text('Ins Budget aufnehmen'), findsNothing);
      await tester.drag(page, const Offset(0, 2000));
      await tester.pumpAndSettle();
      expect(find.text('Kein Konto'), findsOne);
      expect(find.text('Frühere Zahlungen nachtragen'), findsOne);
      expect(
        find.text('Jede Zahlung wird an ihrem Fälligkeitstag gebucht.'),
        findsOne,
      );
      await tap(tester, 'Frühere Zahlungen nachtragen');
      await tap(tester, 'Als Ausgabe buchen');
      expect(find.text('Kein Konto'), findsNothing);
      expect(find.text('Frühere Zahlungen nachtragen'), findsNothing);
      expect(
        find.text(
          'Am Fälligkeitstag rückt das Zahlungsdatum von selbst weiter.',
        ),
        findsOne,
      );
      await tap(tester, 'Verlängert sich automatisch');
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      // Nothing is booked, so there is nothing to add afterwards either.
      expect(find.text('Frühere Zahlungen'), findsNothing);
      expect(server.budgetEntries, isEmpty);
      expect(row()['book_expense'], false);
      expect(row()['enabled'], true);
      expect(find.textContaining('Nicht als Ausgabe gebucht'), findsOne);
      await tester.tap(find.text('Strom'));
      await tester.pumpAndSettle();
      expect(find.text('Nicht als Ausgabe gebucht'), findsOne);
      expect(
        find.text(
          'Am Fälligkeitstag rückt das Zahlungsdatum von selbst weiter.',
        ),
        findsOne,
      );
    });

    testWidgets('the account is named only where something is booked on it', (
      tester,
    ) async {
      server.addBudgetSubscription(
        'Strom',
        80,
        '2026-12-20',
        extra: {
          'account_id': server.addBudgetAccount('Giro'),
          'account_name': 'Giro',
        },
      );
      await pump(tester, at: '/more/budget/subscriptions');
      await tap(tester, 'Strom');
      expect(find.text('Giro'), findsOne);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      row()['book_expense'] = false;
      await tester.pumpWidget(const SizedBox());
      await pump(tester, at: '/more/budget/subscriptions');
      await tap(tester, 'Strom');
      expect(find.text('Nicht als Ausgabe gebucht'), findsOne);
      expect(find.text('Giro'), findsNothing);
    });

    testWidgets('paused it is still a subscription that is booked', (
      tester,
    ) async {
      final id = server.addBudgetSubscription(
        'Strom',
        80,
        '2026-12-20',
        extra: {'account_id': server.addBudgetAccount('Giro')},
      );
      await pump(tester, at: '/more/budget/subscriptions/$id/edit');
      await tap(tester, 'Aktiv');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(row()['enabled'], false);
      expect(row()['book_expense'], true);
      expect(find.textContaining('Deaktiviert'), findsWidgets);
      expect(find.textContaining('Nicht als Ausgabe'), findsNothing);
    });

    testWidgets('a server before 2.104.0 is neither offered nor sent any of '
        'it', (tester) async {
      server.version = '2.95.0';
      final id = server.addBudgetSubscription(
        'Strom',
        80,
        '2026-10-20',
        status: 'paused',
      );
      await pump(tester, at: '/more/budget/subscriptions/$id/edit');
      expect(find.text('Verlängert sich automatisch'), findsNothing);
      expect(find.text('Als Ausgabe buchen'), findsNothing);
      expect(find.text('Frühere Zahlungen nachtragen'), findsNothing);
      // Paused stands behind "Weitere Angaben" there, which opens for it.
      await tap(tester, 'Ins Budget aufnehmen');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(row()['enabled'], true);
      for (final key in ['auto_renew', 'book_expense', 'missed']) {
        expect(server.budgetSubscriptionSaves.single, isNot(contains(key)));
      }
      await tester.tap(find.text('Strom'));
      await tester.pumpAndSettle();
      await tap(tester, 'Als verlängert markieren');
      expect(server.bodies['POST /budget/subscriptions/$id/renew'], isEmpty);
      expect(row()['next_payment_date'], '2026-11-20');
    });

    testWidgets('the account takes no other currency without a rate, and the '
        'form says so there', (tester) async {
      final euro = server.addBudgetAccount('Giro');
      server.addBudgetAccount('Dollar', currency: 'USD');
      final id = server.addBudgetSubscription(
        'Strom',
        80,
        '2026-12-20',
        extra: {
          'account_id': euro,
          'budget_entry_id': server.addBudgetEntry(
            'Strom',
            -80,
            '2026-12-20',
            accountId: euro,
          ),
        },
      );
      await pump(tester, at: '/more/budget/subscriptions/$id/edit');
      await tap(tester, 'Giro');
      await tap(tester, 'Dollar');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.textContaining('ist kein Wechselkurs bekannt'), findsOne);
      // At the account, so another choice takes it away.
      expect(
        budgetSubscriptionRefusalField('subscriptions_no_exchange_rate'),
        BudgetSubscriptionField.account,
      );
      await tap(tester, 'Dollar');
      await tap(tester, 'Giro');
      expect(find.textContaining('ist kein Wechselkurs bekannt'), findsNothing);
      expect(row()['account_id'], euro);
    });

    testWidgets('a payment the server booked meanwhile is not booked again', (
      tester,
    ) async {
      final id = server.addBudgetSubscription('Strom', 80, '2026-12-13');
      await pump(tester);
      await tester.tap(find.text('Strom'));
      await tester.pumpAndSettle();
      row()['next_payment_date'] = '2027-01-13';
      await tap(tester, 'Als verlängert markieren');
      expect(server.bodies['POST /budget/subscriptions/$id/renew'], {
        'due_date': '2026-12-13',
      });
      expect(server.budgetSubscriptionRenewals, 0);
      expect(row()['next_payment_date'], '2027-01-13');
      expect(
        find.textContaining('nächste Zahlung am Mi., 13.01.2027'),
        findsOne,
      );
      expect(find.text('Rückgängig'), findsNothing);
    });

    group('Frühere Zahlungen', () {
      late int id;

      Future<void> open(WidgetTester tester) =>
          pump(tester, at: '/more/budget/subscriptions/$id/history');

      Future<void> from(WidgetTester tester, String text) =>
          day(tester, find.byKey(const ValueKey('history from')), text);

      Future<void> show(WidgetTester tester, String since) async {
        await from(tester, since);
        await tap(tester, 'Zahlungen anzeigen');
      }

      Finder line(String day) => find.byKey(ValueKey('history row $day'));

      Future<void> pick(WidgetTester tester, String day, String choice) async {
        await tester.tap(
          find.descendant(
            of: line(day),
            matching: find.byType(DropdownButton<BudgetHistoryChoice>),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(choice).last);
        await tester.pumpAndSettle();
      }

      List<(Object?, Object?, Object?)> booked() => [
        for (final e in server.budgetEntries)
          (e['date'], e['amount'], e['is_pending']),
      ];

      setUp(() {
        id = server.addBudgetSubscription('Netflix', 13.99, '2026-12-20');
      });

      testWidgets('from the form on: each date as chosen, then the next '
          'period with its own price', (tester) async {
        server.budgetSubscriptions.clear();
        await fresh(tester, next: '20.12.2026');
        await tap(tester, 'Frühere Zahlungen nachtragen');
        await tester.tap(find.text('Hinzufügen'));
        await tester.pumpAndSettle();
        expect(find.text('Frühere Zahlungen'), findsOne);
        expect(find.textContaining('Zahlungen von Strom,'), findsOne);
        expect(find.text('12.12.2026'), findsOne);
        await from(tester, '01.08.2026');
        await day(
          tester,
          find.byKey(const ValueKey('history to')),
          '31.10.2026',
        );
        await tester.enterText(
          find.byKey(const ValueKey('history price')),
          '70,50',
        );
        await tap(tester, 'Zahlungen anzeigen');
        expect(find.text('70,50\u00a0€'), findsNWidgets(3));
        await pick(tester, '2026-09-20', 'Noch offen');
        await pick(tester, '2026-10-20', 'Auslassen');
        await tap(tester, '2 Zahlungen eintragen');
        expect(find.text('2 Zahlungen eingetragen.'), findsOne);
        expect(booked(), [
          ('2026-12-20', -80, 0),
          ('2026-08-20', -70.5, 0),
          ('2026-09-20', -70.5, 1),
        ]);
        // On with what follows, at the price of now.
        expect(line('2026-08-20'), findsNothing);
        expect(find.text('01.11.2026'), findsOne);
        expect(find.text('12.12.2026'), findsOne);
        expect(find.text('80,00'), findsOne);
        await tap(tester, 'Zahlungen anzeigen');
        await tap(tester, '1 Zahlung eintragen');
        // Up to the last possible day: nothing is left to add.
        expect(find.text('Frühere Zahlungen'), findsNothing);
        expect(find.byType(BudgetSubscriptionsScreen), findsOne);
        expect(server.budgetEntries.last['date'], '2026-11-20');
      });

      testWidgets('what stands there already is said and left out', (
        tester,
      ) async {
        server
          ..budgetSubscriptionPayments.add((
            subscription: id,
            due: '2026-09-20',
            entry: server.addBudgetEntry(
              'Netflix',
              -9.99,
              '2026-09-20',
              category: 'subscriptions',
            )!,
          ))
          ..addBudgetEntry(
            'Netflix',
            -13.99,
            '2026-10-20',
            category: 'subscriptions',
          )
          ..budgetSubscriptionUnbooked.add((
            subscription: id,
            due: '2026-11-20',
          ));
        await open(tester);
        await show(tester, '01.08.2026');
        Finder inLine(String day, String text) =>
            find.descendant(of: line(day), matching: find.textContaining(text));
        expect(inLine('2026-09-20', 'Bereits erfasst'), findsOne);
        expect(inLine('2026-09-20', '€'), findsNothing);
        expect(
          find.descendant(
            of: line('2026-09-20'),
            matching: find.byType(DropdownButton<BudgetHistoryChoice>),
          ),
          findsNothing,
        );
        expect(inLine('2026-10-20', 'schon ein passender Eintrag'), findsOne);
        expect(inLine('2026-10-20', 'Auslassen'), findsOne);
        expect(inLine('2026-11-20', 'Schon gezählt'), findsOne);
        expect(inLine('2026-08-20', 'Bezahlt'), findsOne);
        await tap(tester, '1 Zahlung eintragen');
        expect(server.budgetEntries.last['date'], '2026-08-20');
        expect(row()['occurrences_done'], 1);
      });

      testWidgets('with an end by number: the payments left, too many, and '
          'the last one', (tester) async {
        row().addAll({'end_type': 'after_count', 'occurrence_count': 2});
        await open(tester);
        await show(tester, '01.09.2026');
        expect(find.text('Noch 2 Zahlungen, bis das Abo endet.'), findsOne);
        const ends =
            'Damit ist das Abo abgeschlossen: Die Zahlung am 20.12.2026 wird '
            'nicht mehr erwartet.';
        expect(find.text(ends), findsOne);
        await pick(tester, '2026-11-20', 'Bezahlt');
        expect(
          find.text('Das sind mehr Zahlungen, als dem Abo noch bleiben.'),
          findsOne,
        );
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, '3 Zahlungen eintragen'),
              )
              .onPressed,
          isNull,
        );
        await pick(tester, '2026-09-20', 'Auslassen');
        await tap(tester, '2 Zahlungen eintragen');
        expect(row()['status'], 'completed');
        // Ended: no other period is asked for.
        expect(find.byType(BudgetSubscriptionsScreen), findsOne);
      });

      testWidgets('the last payment ends it, whatever else lies behind', (
        tester,
      ) async {
        row().addAll({'end_type': 'after_count', 'occurrence_count': 1});
        await open(tester);
        await day(
          tester,
          find.byKey(const ValueKey('history to')),
          '30.09.2026',
        );
        await show(tester, '01.09.2026');
        await tap(tester, '1 Zahlung eintragen');
        expect(row()['status'], 'completed');
        expect(find.byType(BudgetSubscriptionsScreen), findsOne);
      });

      testWidgets('nothing chosen is nothing to add', (tester) async {
        await open(tester);
        await show(tester, '01.11.2026');
        await pick(tester, '2026-11-20', 'Auslassen');
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, '0 Zahlungen eintragen'),
              )
              .onPressed,
          isNull,
        );
      });

      testWidgets('a range without a payment says from when on', (
        tester,
      ) async {
        await open(tester);
        await show(tester, '21.11.2026');
        expect(
          find.text(
            'In diesem Zeitraum ist keine Zahlung fällig. Zahlungen ab dem '
            '20.12.2026 werden als verlängert markiert.',
          ),
          findsOne,
        );
        expect(find.textContaining('eintragen'), findsNothing);
      });

      testWidgets('account and currency are said before anything is booked', (
        tester,
      ) async {
        final account = server.addBudgetAccount('Dollar', currency: 'USD');
        row()['account_id'] = account;
        await open(tester);
        await show(tester, '01.11.2026');
        expect(find.textContaining('ist kein Wechselkurs bekannt'), findsOne);
        server.budgetSubscriptionRates['EUR>USD'] = 2;
        await tap(tester, 'Zahlungen anzeigen');
        expect(
          find.textContaining('ist kein Wechselkurs bekannt'),
          findsNothing,
        );
        expect(find.textContaining('Von EUR in USD'), findsOne);
        expect(find.textContaining('senken den Kontostand'), findsOne);
        expect(find.textContaining('27,98'), findsOne);
        server.budgetAccounts.single['archived'] = 1;
        await tap(tester, 'Zahlungen anzeigen');
        expect(find.textContaining('Das Konto ist archiviert'), findsOne);
        expect(find.textContaining('senken den Kontostand'), findsNothing);
      });

      testWidgets('a date and a price are needed; a change of either takes '
          'the old answer away', (tester) async {
        await open(tester);
        await tester.enterText(find.byKey(const ValueKey('history price')), '');
        await tap(tester, 'Zahlungen anzeigen');
        expect(find.text('Wähle ein Datum bis 12.12.2026.'), findsOne);
        expect(find.text('Gib den Preis ein.'), findsOne);
        expect(server.requests.where((r) => r.contains('/history')), isEmpty);
        await tester.enterText(
          find.byKey(const ValueKey('history price')),
          '9,999',
        );
        await tap(tester, 'Zahlungen anzeigen');
        expect(find.text('Gib den Preis ein.'), findsNothing);
        await tester.enterText(
          find.byKey(const ValueKey('history price')),
          '9,99',
        );
        await show(tester, '01.11.2026');
        expect(line('2026-11-20'), findsOne);
        await tester.enterText(
          find.byKey(const ValueKey('history price')),
          '8,99',
        );
        await tester.pump();
        expect(line('2026-11-20'), findsNothing);
        await tap(tester, 'Zahlungen anzeigen');
        expect(line('2026-11-20'), findsOne);
        await from(tester, '01.10.2026');
        expect(line('2026-11-20'), findsNothing);
      });

      testWidgets('what the server refuses is said', (tester) async {
        row()
          ..['billing_cycle'] = 'daily'
          ..['next_payment_date'] = '2026-12-13';
        await open(tester);
        await show(tester, '01.01.2024');
        expect(
          find.text(
            'Dieser Zeitraum enthält zu viele Zahlungen. Wähle einen '
            'kürzeren.',
          ),
          findsOne,
        );
        row()['book_expense'] = false;
        await tap(tester, 'Zahlungen anzeigen');
        expect(
          find.text('Dieses Abo wird nicht als Ausgabe gebucht.'),
          findsOne,
        );
        server.budgetSubscriptions.clear();
        await tap(tester, 'Zahlungen anzeigen');
        expect(find.textContaining('gibt es nicht mehr'), findsOne);
      });

      testWidgets('an entry that came in between is shown before anything is '
          'booked, the price typed stays', (tester) async {
        await open(tester);
        await tester.enterText(
          find.byKey(const ValueKey('history price')),
          '9,99',
        );
        await show(tester, '01.10.2026');
        server.addBudgetEntry(
          'Netflix',
          -9.99,
          '2026-10-20',
          category: 'subscriptions',
        );
        await tap(tester, '2 Zahlungen eintragen');
        expect(
          find.textContaining('Das Abo hat sich inzwischen geändert.'),
          findsOne,
        );
        expect(server.budgetEntries, hasLength(1));
        expect(find.text('9,99'), findsOne);
        expect(
          find.descendant(
            of: line('2026-10-20'),
            matching: find.textContaining('schon ein passender Eintrag'),
          ),
          findsOne,
        );
        await tap(tester, '1 Zahlung eintragen');
        expect(server.budgetEntries, hasLength(2));
      });

      testWidgets('another currency of the subscription asks for the price '
          'in it', (tester) async {
        await open(tester);
        row()
          ..['currency'] = 'USD'
          ..['amount'] = 15;
        await show(tester, '01.11.2026');
        expect(
          find.textContaining('Das Abo hat sich inzwischen geändert.'),
          findsOne,
        );
        expect(find.text('Preis je Zahlung (USD)'), findsOne);
        expect(find.text('15,00'), findsOne);
        expect(find.text('01.11.2026'), findsOne);
      });
    });
  });
}
