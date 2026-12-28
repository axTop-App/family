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
import 'package:yuvomi_mobile/features/budget/budget_subscription_form_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_subscriptions_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// Subscriptions added, changed and deleted in the app: the form checks
/// as the web app does and shows a refusal at its field.
void main() {
  setUpAll(initializeDateFormatting);

  group('Entwurf', () {
    const netflix = BudgetSubscription(
      id: 4,
      name: 'Netflix',
      cents: 1399,
      currency: 'EUR',
      nextPayment: '2026-12-20',
      categoryId: 1,
      accountId: 2,
      brandColor: '#EF4444',
      websiteUrl: 'https://netflix.com',
      logoData: 'data:image/png;base64,AA==',
      endType: 'after_count',
      occurrenceCount: 6,
      occurrencesDone: 2,
      reminder: false,
      reminderDays: 7,
    );

    test('a subscription fills the form; the body sends every field as the '
        'web app does, logo and website unchanged', () {
      final draft = BudgetSubscriptionDraft.of(netflix);
      expect(draft.amount, '13,99');
      expect(draft.endCount, '6');
      expect(draft.hasMore(personal: false), isTrue);
      expect(draft.fault(), isNull);
      final body = draft
          .copyWith(name: ' Netflix Premium ', amount: '17,99', notes: '  ')
          .body(withAccount: true, personal: false);
      expect(body, {
        'name': 'Netflix Premium',
        'description': null,
        'amount': 17.99,
        'currency': 'EUR',
        'billing_cycle': 'monthly',
        'cycle_interval': 1,
        'next_payment_date': '2026-12-20',
        'reminder_days': 7,
        'reminder_enabled': false,
        'category_id': 1,
        'payment_method_id': null,
        'website_url': 'https://netflix.com',
        'brand_color': '#EF4444',
        'logo_data': 'data:image/png;base64,AA==',
        'notes': null,
        'account_username': null,
        'enabled': true,
        'end_type': 'after_count',
        'end_date': null,
        'occurrence_count': 6,
        'account_id': 2,
      });
      expect(
        draft.body(withAccount: false, personal: true),
        allOf(
          isNot(contains('account_id')),
          containsPair('visibility', 'shared'),
        ),
      );
    });

    test('the checks follow the web app: free is allowed, the places '
        'follow the currency, the end leaves room for a payment', () {
      const fresh = BudgetSubscriptionDraft(
        currency: 'EUR',
        nextPayment: '2026-12-20',
        name: 'Gratis',
        amount: '0',
      );
      expect(fresh.fault(), isNull);
      expect(fresh.hasMore(personal: true), isFalse);
      expect(fresh.copyWith(name: '  ').fault(), 'subscription_name_invalid');
      expect(
        fresh.copyWith(amount: '1,234').fault(),
        'subscription_amount_invalid',
      );
      expect(
        fresh
            .copyWith(amount: '1200', currency: 'JPY')
            .body(withAccount: false, personal: false)['amount'],
        1200,
      );
      expect(
        fresh.copyWith(amount: '12,5', currency: 'JPY').fault(),
        'subscription_amount_invalid',
      );
      expect(
        fresh.copyWith(interval: '366').fault(),
        'subscription_interval_invalid',
      );
      // Switched off, the reminder days are not checked.
      expect(
        fresh.copyWith(reminder: false, reminderDays: 'x').fault(),
        isNull,
      );
      expect(
        fresh.copyWith(endType: 'on_date').fault(),
        'subscription_end_date_invalid',
      );
      expect(
        fresh.copyWith(endType: 'on_date', endDate: '2026-12-19').fault(),
        'subscriptions_end_before_next_payment',
      );
      final made = BudgetSubscriptionDraft.of(netflix);
      expect(
        made.copyWith(endCount: '2').fault(),
        'subscriptions_occurrence_count_too_low',
      );
      expect(
        made.copyWith(endCount: '1201').fault(),
        'subscription_end_count_invalid',
      );
      expect(
        budgetSubscriptionRefusalField('subscriptions_account_not_found'),
        BudgetSubscriptionField.account,
      );
      expect(
        budgetSubscriptionRefusalField('subscriptions_logo_content_mismatch'),
        BudgetSubscriptionField.logo,
      );
    });

    test('a completed one that stays so may keep an end behind it', () {
      final done = BudgetSubscriptionDraft.of(
        const BudgetSubscription(
          id: 1,
          name: 'Kurs',
          cents: 5000,
          currency: 'EUR',
          nextPayment: '2027-01-01',
          status: BudgetSubscriptionStatus.completed,
          enabled: false,
          endType: 'on_date',
          endDate: '2026-11-30',
        ),
      );
      expect(done.fault(), isNull);
      expect(
        done.copyWith(enabled: true).fault(),
        'subscriptions_end_before_next_payment',
      );
    });
  });

  group('Formular', () {
    late FakeServer server;
    late AppDatabase db;
    late ApiClient api;
    late int netflix;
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
        ..addBudgetAccount('Giro')
        ..addBudgetAccount('Sparbuch');
      netflix = server.addBudgetSubscription(
        'Netflix',
        13.99,
        '2026-12-20',
        extra: {
          'category_id': 1,
          'category_name': 'Entertainment',
          'category_label_key': 'budget.subcatSubscriptionEntertainment',
          'brand_color': '#EF4444',
          'website_url': 'https://netflix.com',
        },
      );
    });

    tearDown(() {
      chosenAppLanguage = null;
      return db.close();
    });

    Future<GoRouter> pump(
      WidgetTester tester, {
      String at = '/more/budget/subscriptions',
      bool mayWrite = true,
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      Future<void> refresh() async {}
      final router = GoRouter(
        initialLocation: at,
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
            budgetRefreshProvider.overrideWithValue(refresh),
            budgetMayWriteProvider.overrideWithValue(mayWrite),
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
      return router;
    }

    Finder field(String label) => find.widgetWithText(TextField, label);

    Future<void> seek(WidgetTester tester, Finder finder) async {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    }

    Future<void> type(WidgetTester tester, String label, String text) async {
      await seek(tester, field(label));
      await tester.enterText(field(label), text);
      await tester.pump();
    }

    Future<void> choose(WidgetTester tester, String shown, String pick) async {
      await seek(tester, find.text(shown));
      await tester.tap(find.text(shown).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(pick).last);
      await tester.pumpAndSettle();
    }

    Future<void> more(WidgetTester tester) async {
      await seek(tester, find.text(l.budgetLoanMoreDetails));
      await tester.tap(find.text(l.budgetLoanMoreDetails));
      await tester.pumpAndSettle();
    }

    testWidgets('a subscription is added from the list with the fields of '
        'the web app', (tester) async {
      final router = await pump(tester);
      await tester.tap(find.byTooltip('Abonnement hinzufügen'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/more/budget/subscriptions/new');
      expect(find.text('Neues Abonnement'), findsOne);
      await type(tester, 'Name', 'Spotify');
      await type(tester, 'Betrag', '10,99');
      await type(tester, 'Alle', '3');
      await choose(tester, 'Monate', 'Wochen');
      await choose(tester, 'Kein Konto', 'Giro');
      await more(tester);
      await choose(tester, 'Nicht kategorisiert', 'Unterhaltung');
      await choose(tester, 'Nicht angegeben', 'PayPal');
      await type(tester, 'Registriert unter', 'ben@example.org');
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      expect(server.budgetSubscriptionSaves.single, {
        'name': 'Spotify',
        'description': null,
        'amount': 10.99,
        'currency': 'EUR',
        'billing_cycle': 'weekly',
        'cycle_interval': 3,
        'next_payment_date': '2026-12-13',
        'reminder_days': 3,
        'reminder_enabled': true,
        'category_id': 1,
        'payment_method_id': 3,
        'website_url': null,
        'brand_color': '#0F766E',
        'logo_data': null,
        'notes': null,
        'account_username': 'ben@example.org',
        'enabled': true,
        'end_type': 'never',
        'end_date': null,
        'occurrence_count': null,
        'account_id': 1,
      });
      expect(router.state.uri.path, '/more/budget/subscriptions');
      expect(find.text('Abonnement hinzugefügt.'), findsOne);
      expect(find.text('Spotify'), findsOne);
    });

    testWidgets('a wrong field is named there before anything is sent', (
      tester,
    ) async {
      await pump(tester, at: '/more/budget/subscriptions/new');
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      expect(find.text(l.budgetSubscriptionFaultName), findsOne);
      await type(tester, 'Name', 'Kurs');
      await type(tester, 'Betrag', '1.200');
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      expect(find.text(l.budgetSubscriptionFaultAmount(2)), findsOne);
      await type(tester, 'Betrag', '50');
      await choose(tester, 'Läuft unbegrenzt', 'Nach Anzahl Zahlungen');
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      expect(find.text(l.budgetSubscriptionFaultRange(1, 1200)), findsOne);
      expect(server.budgetSubscriptionSaves, isEmpty);
    });

    testWidgets('the sheet opens the subscription to change; it is sent '
        'with what it had', (tester) async {
      final router = await pump(tester);
      await tester.tap(find.text('Netflix'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bearbeiten'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/more/budget/subscriptions/$netflix/edit');
      expect(find.text('Abonnement bearbeiten'), findsOne);
      await type(tester, 'Betrag', '17,99');
      // A category and a colour of its own: "Weitere Angaben" is open.
      await seek(tester, find.text('Unterhaltung'));
      expect(find.text('Unterhaltung'), findsOne);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      final sent = server.budgetSubscriptionSaves.single;
      expect(sent['amount'], 17.99);
      expect(sent['category_id'], 1);
      expect(sent['brand_color'], '#EF4444');
      expect(sent['website_url'], 'https://netflix.com');
      expect(find.text('Abonnement gespeichert.'), findsOne);
      expect(router.state.uri.path, '/more/budget/subscriptions');
    });

    testWidgets('a category deleted meanwhile is named at its field and the '
        'choice stands on none', (tester) async {
      await pump(tester, at: '/more/budget/subscriptions/$netflix/edit');
      server.budgetSubscriptionCategories.removeAt(0);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.text(l.budgetSubscriptionCategoryGone), findsOne);
      expect(find.text('Nicht kategorisiert'), findsOne);
      expect(find.text('Unterhaltung'), findsNothing);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.budgetSubscriptionSaves.last['category_id'], isNull);
      expect(find.text('Abonnement gespeichert.'), findsOne);
    });

    testWidgets('a refusal of the server stands at its field', (tester) async {
      await pump(tester, at: '/more/budget/subscriptions/$netflix/edit');
      server.budgetSubscriptionRefusal =
          'subscriptions_occurrence_count_too_low';
      await choose(tester, 'Läuft unbegrenzt', 'Nach Anzahl Zahlungen');
      await type(tester, 'Anzahl Zahlungen', '2');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.text(l.budgetSubscriptionOccurrenceCountTooLow), findsOne);
      expect(find.text('Abonnement bearbeiten'), findsOne);
    });

    testWidgets('a subscription is deleted after asking', (tester) async {
      final router = await pump(tester);
      await tester.tap(find.text('Netflix'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bearbeiten'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Abonnement löschen'));
      await tester.pumpAndSettle();
      expect(find.text(l.budgetSubscriptionDeleteConfirm('Netflix')), findsOne);
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(server.budgetSubscriptions, isEmpty);
      expect(router.state.uri.path, '/more/budget/subscriptions');
      expect(find.text('„Netflix“ gelöscht.'), findsOne);
      expect(find.text(l.budgetSubscriptionsEmpty), findsOne);
    });

    testWidgets('changes are kept from a slip of the back key', (tester) async {
      await pump(tester, at: '/more/budget/subscriptions/$netflix/edit');
      await type(tester, 'Name', 'Netflix Familie');
      final pop = tester.state<NavigatorState>(find.byType(Navigator).last);
      await pop.maybePop();
      await tester.pumpAndSettle();
      expect(find.text(l.eventDiscardTitle), findsOne);
    });

    testWidgets('who may only read sees no button and no "Bearbeiten"', (
      tester,
    ) async {
      await pump(tester, mayWrite: false);
      expect(find.byTooltip('Abonnement hinzufügen'), findsNothing);
      await tester.tap(find.text('Netflix'));
      await tester.pumpAndSettle();
      expect(find.text('Bearbeiten'), findsNothing);
    });

    testWidgets('opened without a connection the form says so, in the '
        'middle, and tries again', (tester) async {
      server.offline = true;
      await pump(tester, at: '/more/budget/subscriptions/new');
      // Wide enough that the sentence does not fill a line.
      tester.view.physicalSize = const Size(3000, 2400);
      await tester.pumpAndSettle();
      final offline = find.text(l.budgetSubscriptionsOffline);
      expect(offline, findsOne);
      final width =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;
      expect(tester.getCenter(offline).dx, closeTo(width / 2, 1));
      expect(
        tester.getCenter(find.text('Erneut versuchen')).dx,
        closeTo(width / 2, 1),
      );
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await tester.pumpAndSettle();
      expect(field('Name'), findsOne);
    });

    testWidgets('without a connection the input stays', (tester) async {
      await pump(tester, at: '/more/budget/subscriptions/new');
      await type(tester, 'Name', 'Zeitung');
      await type(tester, 'Betrag', '24,90');
      server.offline = true;
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      expect(
        find.text(budgetWriteFailureText(l, BudgetWriteFailure.offline)),
        findsOne,
      );
      expect(find.text('Zeitung'), findsOne);
    });
  });
}
