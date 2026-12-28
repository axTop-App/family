import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/own_account.dart' show ownColors;
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/budget/budget_writer.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/app_look.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/features/budget/budget_subscription_meta_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_subscriptions_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/leave_page.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// The categories and ways of paying of subscriptions, their order, and
/// what subscriptions may cost a month.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;
  late BudgetWriter writer;

  setUp(() {
    chosenAppLanguage = 'de';
    server = FakeServer()..clock = () => _now;
    db = AppDatabase(NativeDatabase.memory());
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    writer = BudgetWriter(
      api: api,
      refresh: () async {},
      refreshRights: () async {},
      sessionEnded: () async {},
    );
    for (final name in ['Netflix', 'Disney']) {
      server.addBudgetSubscription(
        name,
        9.99,
        '2026-12-20',
        extra: {
          'category_id': 1,
          'category_name': 'Entertainment',
          'category_label_key': 'budget.subcatSubscriptionEntertainment',
          'payment_method_id': 3,
          'payment_method_name': 'PayPal',
          'payment_method_label_key': 'subscriptions.paymentMethodPaypal',
        },
      );
    }
  });

  tearDown(() {
    chosenAppLanguage = null;
    return db.close();
  });

  group('Writer', () {
    test('files, renames, orders and deletes as the server takes it', () async {
      expect(
        await writer.saveSubscriptionChoice(
          category: true,
          name: 'Streaming',
          color: '#EF4444',
          key: 'k1',
        ),
        isNull,
      );
      expect(
        await writer.saveSubscriptionChoice(
          category: true,
          name: 'streaming',
          color: '#EF4444',
          key: 'k2',
        ),
        BudgetWriteFailure.nameTaken,
      );
      expect(
        await writer.saveSubscriptionChoice(
          category: false,
          id: 99,
          name: 'Bar',
          key: 'k3',
        ),
        BudgetWriteFailure.gone,
      );
      expect(
        await writer.reorderSubscriptionChoices(
          category: true,
          ids: [7, 1, 2, 3, 4, 5, 6],
        ),
        isNull,
      );
      final meta = await BudgetReader(api).subscriptionMeta();
      expect(meta.categories.first.name, 'Streaming');
      expect(meta.categories.first.color, '#EF4444');
      expect(meta.categories[1].usage, 2);
      expect(server.budgetSubscriptionMetaWrites.last.body, {
        'categories': [7, 1, 2, 3, 4, 5, 6],
      });

      // A second delete finds it gone: what the person wanted.
      expect(
        await writer.deleteSubscriptionChoice(category: true, id: 1),
        isNull,
      );
      expect(
        await writer.deleteSubscriptionChoice(category: true, id: 1),
        isNull,
      );
      expect(server.budgetSubscriptions.first['category_id'], isNull);

      expect(
        await writer.saveSubscriptionSettings(budget: 50.5, currency: 'CHF'),
        isNull,
      );
      expect(server.budgetSubscriptionBudget, 50.5);
      expect(server.budgetSubscriptionBase, 'CHF');
    });
  });

  group('Verwalten', () {
    Future<void> pump(
      WidgetTester tester, {
      bool mayWrite = true,
      String at = '/more/budget/subscriptions',
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: at,
        routes: [
          GoRoute(
            path: '/more/budget/subscriptions',
            builder: (context, state) => const BudgetSubscriptionsScreen(),
          ),
          GoRoute(
            path: '/more/budget/subscriptions/meta',
            builder: (context, state) => const BudgetSubscriptionMetaScreen(),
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
            budgetWriterProvider.overrideWithValue(writer),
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

    Future<void> openMeta(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Mehr'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kategorien und Zahlungsarten verwalten'));
      await tester.pumpAndSettle();
    }

    testWidgets('the menu of the page leads to the categories and ways '
        'of paying, each with how many subscriptions carry it', (tester) async {
      await pump(tester);
      await openMeta(tester);
      expect(find.text('Kategorien und Zahlungsarten'), findsOne);
      expect(find.text('Unterhaltung'), findsOne);
      expect(find.text('2 Abos'), findsOne);
      expect(find.text('Kein Abo'), findsWidgets);
      expect(find.byTooltip('Verschieben'), findsNWidgets(6));

      await tester.tap(find.text('Zahlungsarten'));
      await tester.pumpAndSettle();
      expect(find.text('PayPal'), findsOne);
      expect(find.text('Kreditkarte'), findsOne);
      expect(find.text('Neue Zahlungsart'), findsOne);
    });

    testWidgets('without the right to write the page has no menu', (
      tester,
    ) async {
      await pump(tester, mayWrite: false);
      expect(find.byTooltip('Mehr'), findsNothing);
    });

    testWidgets('a new way of paying stands at the end, a name taken stays '
        'at the field', (tester) async {
      await pump(tester, at: '/more/budget/subscriptions/meta');
      await tester.tap(find.text('Zahlungsarten'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Neue Zahlungsart'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'paypal');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.text('Eine Zahlungsart mit diesem Namen gibt es schon.'),
        findsOne,
      );

      await tester.enterText(find.byType(TextField), 'Lastschrift');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(server.budgetSubscriptionMethods.last['name'], 'Lastschrift');
      final tiles = tester.widgetList<ListTile>(find.byType(ListTile));
      expect((tiles.last.title! as Text).data, 'Lastschrift');
      expect((tiles.last.subtitle! as Text).data, 'Kein Abo');
    });

    testWidgets('a built-in category: a new name is asked first, another '
        'colour alone keeps the stored name', (tester) async {
      await pump(tester, at: '/more/budget/subscriptions/meta');
      await tester.tap(find.text('Unterhaltung'));
      await tester.pumpAndSettle();
      expect(find.text('Kategorie bearbeiten'), findsOne);
      await tester.tap(find.bySemanticsLabel('Markenfarbe 2'));
      await tester.pump();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      final colour = server.budgetSubscriptionMetaWrites.last;
      expect(colour.method, 'PUT');
      expect(colour.body, {'name': 'Entertainment', 'color': ownColors.first});
      expect(server.budgetSubscriptionCategories.first['label_key'], isNotNull);

      await tester.tap(find.text('Unterhaltung'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Streaming');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.text('Eingebaute Kategorie umbenennen?'), findsOne);
      await tester.tap(find.text('Umbenennen'));
      await tester.pumpAndSettle();
      expect(server.budgetSubscriptionCategories.first['name'], 'Streaming');
      expect(server.budgetSubscriptionCategories.first['label_key'], isNull);
      expect(find.text('Streaming'), findsOne);
    });

    testWidgets('deleting a category says how many subscriptions lose it', (
      tester,
    ) async {
      await pump(tester, at: '/more/budget/subscriptions/meta');
      await tester.tap(find.text('Unterhaltung'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Kategorie „Unterhaltung“ löschen?'), findsOne);
      expect(
        find.textContaining('2 Abos verlieren dadurch die Zuordnung.'),
        findsOne,
      );
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();
      expect(find.text('Kategorie gelöscht'), findsOne);
      expect(find.text('Unterhaltung'), findsNothing);
      expect(server.budgetSubscriptions.first['category_id'], isNull);
    });

    testWidgets('without a connection the page says so and tries again', (
      tester,
    ) async {
      server.offline = true;
      await pump(tester, at: '/more/budget/subscriptions/meta');
      expect(find.text('Die Abos brauchen Verbindung zum Server.'), findsOne);
      expect(find.text('Neue Kategorie'), findsNothing);
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await tester.pumpAndSettle();
      expect(find.text('Unterhaltung'), findsOne);
    });

    testWidgets('a sheet without a connection keeps what was typed', (
      tester,
    ) async {
      await pump(tester, at: '/more/budget/subscriptions/meta');
      server.offline = true;
      await tester.tap(find.text('Neue Kategorie'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Streaming');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Ohne Verbindung zum Server geht das nicht. Deine Eingaben bleiben stehen.',
        ),
        findsOne,
      );
      expect(find.text('Streaming'), findsOne);
    });
  });

  group('Einstellungen', () {
    final field = find.descendant(
      of: find.byType(BudgetSubscriptionSettingsSheet),
      matching: find.byType(TextField),
    );
    Future<void> pump(WidgetTester tester) async {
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
            budgetMayWriteProvider.overrideWithValue(true),
            budgetMeProvider.overrideWithValue(1),
            budgetWriterProvider.overrideWithValue(writer),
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
      await tester.tap(find.byTooltip('Mehr'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abonnement-Einstellungen'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'the budget counts at once for whoever left before the answer',
      (tester) async {
        await pump(tester);
        await tester.enterText(field, '50');
        await leaveDuring(
          tester,
          server,
          'PUT',
          () => tester.tap(find.text('Speichern')),
          leave: () => Navigator.of(
            tester.element(find.byType(BudgetSubscriptionSettingsSheet)),
          ).pop(),
        );
        expect(server.budgetSubscriptionMetaWrites, hasLength(1));
        expect(find.byType(BudgetSubscriptionSettingsSheet), findsNothing);
        expect(find.text('Verbleibendes Budget'), findsOne);
      },
    );

    testWidgets('the budget is saved and the page shows what is left', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Leer heißt: kein Budget.'), findsOne);
      await tester.enterText(field, '12,345');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Gib einen Betrag ab 0 ein, mit höchstens 2 Stellen nach dem Komma.',
        ),
        findsOne,
      );
      expect(server.budgetSubscriptionMetaWrites, isEmpty);

      await tester.enterText(field, '50');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.text('Abonnement-Einstellungen gespeichert.'), findsOne);
      expect(server.budgetSubscriptionMetaWrites.single.body, {
        'monthly_budget': 50,
        'base_currency': 'EUR',
      });
      expect(find.text('Verbleibendes Budget'), findsOne);
    });

    testWidgets('a currency without places takes no cents; emptied it is '
        'no budget', (tester) async {
      server.budgetSubscriptionBudget = 30;
      await pump(tester);
      expect(find.text('30,00'), findsOne);
      await tester.tap(find.text('EUR').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('CLP').last);
      await tester.pumpAndSettle();
      await tester.enterText(field, '50,5');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.text('Gib einen Betrag ab 0 ohne Nachkommastellen ein.'),
        findsOne,
      );

      await tester.enterText(field, '');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.budgetSubscriptionMetaWrites.single.body, {
        'monthly_budget': 0,
        'base_currency': 'CLP',
      });
    });

    testWidgets('without a connection the sheet keeps what was typed', (
      tester,
    ) async {
      await pump(tester);
      server.offline = true;
      await tester.enterText(field, '75');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Ohne Verbindung zum Server geht das nicht. Deine Eingaben bleiben stehen.',
        ),
        findsOne,
      );
      expect(find.text('75'), findsOne);
      expect(find.text('Abonnement-Einstellungen'), findsOne);
    });
  });
}
