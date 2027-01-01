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
import 'package:yuvomi_mobile/features/budget/budget_plan_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// The plan of the budget: the savings goal and the budgets of the
/// categories, read with a connection, set, changed and removed.
void main() {
  setUpAll(initializeDateFormatting);

  test('a plan is read in cents; a month other than the running one is not '
      'judged', () {
    final plan = BudgetPlan.fromJson({
      'month': '2026-11',
      'isCurrentMonth': false,
      'plans': [
        {'category': 'food', 'planned': 50, 'actual': 7, 'over': null},
        {'planned': 3},
      ],
      'savings': {'planned': 500, 'actual': -950.5, 'met': null},
    })!;
    expect(plan.current, isFalse);
    expect(plan.rows.single.category, 'food');
    expect(plan.rows.single.remaining, 4300);
    expect(plan.rows.single.over, isNull);
    expect(plan.savings!.actual, -95050);
    expect(plan.savings!.met, isNull);
    expect(BudgetPlan.fromJson({'month': '2026-11'}), isNull);
  });

  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;
  late SyncEngine engine;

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
    server
      ..addBudgetEntry('Semmeln', -4.2, '2026-12-13', category: 'food')
      ..addBudgetEntry('Supermarkt', -54.37, '2026-12-13', category: 'food')
      ..addBudgetEntry('Miete', -950, '2026-12-03', category: 'housing')
      ..addBudgetEntry('Gehalt', 2500, '2026-12-01')
      ..addBudgetEntry('Kaffee', -7, '2026-11-20', category: 'food')
      ..budgetPlans.addAll({'food': 50, 'housing': 1000});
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
    test(
      'the plan of the running month judges, the most spent first',
      () async {
        final plan = await BudgetReader(api).plan('2026-12', null);
        expect(plan.current, isTrue);
        expect(plan.rows.map((r) => r.category), ['food', 'housing']);
        expect(plan.rows.first.actual, 5857);
        expect(plan.rows.first.remaining, -857);
        expect(plan.rows.first.over, isTrue);
        expect(plan.rows.last.over, isFalse);
        expect(plan.savings, isNull);
      },
    );

    test('a budget is set in euros, changed and removed; an income '
        'category is refused', () async {
      final w = writer();
      expect(await w.setPlan('__savings__', 50000), isNull);
      expect(await w.setPlan('food', 6050), isNull);
      expect(server.budgetPlans, {
        'food': 60.5,
        'housing': 1000,
        '__savings__': 500,
      });
      expect(await w.removePlan('housing'), isNull);
      expect(server.budgetPlans.containsKey('housing'), isFalse);
      expect(
        await w.setPlan('Erwerbseinkommen', 500),
        BudgetWriteFailure.refused,
      );
    });
  });

  group('Oberfläche', () {
    Future<void> pump(WidgetTester tester, {bool mayWrite = true}) async {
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
            builder: (context, state) => const BudgetPlanScreen(),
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
    }

    Finder text(String value) => find.text(value.replaceAll(' €', ' €'));

    testWidgets('the budgets show what is spent, left or over; the goal '
        'that is not set is offered below', (tester) async {
      await pump(tester);
      expect(find.text('Lebensmittel'), findsOneWidget);
      expect(text('58,57 € / 50,00 €'), findsOneWidget);
      expect(text('8,57 € über Budget'), findsOneWidget);
      expect(find.text('Wohnen / Zuhause'), findsOneWidget);
      expect(text('50,00 € übrig'), findsOneWidget);
      expect(find.text('Sparziel festlegen'), findsOneWidget);
    });

    testWidgets('what is converted and what lacks a rate is said, also where '
        'nothing is left of it', (tester) async {
      final dollar = server.addBudgetAccount('Dollar', currency: 'USD');
      final yen = server.addBudgetAccount('Yen', currency: 'JPY');
      server
        ..budgetSubscriptionRates['USD>EUR'] = 0.5
        ..addBudgetEntry('Imbiss', -10, '2026-12-09', accountId: dollar)
        ..addBudgetEntry('Ramen', -900, '2026-12-08', accountId: yen);
      await pump(tester);
      expect(text('63,57 € / 50,00 €'), findsOneWidget);
      expect(
        find.text(
          'Umgerechnet zu Kursen vom 13.12.2026. Nicht enthalten, weil ein '
          'Wechselkurs fehlt: −900\u00a0¥',
        ),
        findsOne,
      );
    });

    testWidgets('a month gone by is measured against the plan of today and '
        'not judged', (tester) async {
      await pump(tester);
      await tester.tap(find.byTooltip('Vorheriger Monat'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Gemessen an deinem aktuellen Plan'),
        findsOne,
      );
      expect(text('7,00 € / 50,00 €'), findsOneWidget);
      expect(find.textContaining('übrig'), findsNothing);
      expect(find.textContaining('über Budget'), findsNothing);
    });

    testWidgets('the savings goal is set and then judged', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Sparziel festlegen'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Einnahmen minus Ausgaben'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '0');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.text('Der Betrag muss größer als null sein.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), '500');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.budgetPlans['__savings__'], 500);
      expect(find.text('Budget gespeichert'), findsOneWidget);
      expect(find.text('Sparziel'), findsOneWidget);
      expect(text('1.491,43 € / 500,00 €'), findsOneWidget);
      expect(find.text('Ziel erreicht'), findsOneWidget);
      expect(find.text('Sparziel festlegen'), findsNothing);
    });

    testWidgets('a budget is set for a category without one', (tester) async {
      server.budgetPlans.remove('housing');
      await pump(tester);
      await tester.tap(find.byTooltip('Kategoriebudget festlegen'));
      await tester.pumpAndSettle();
      // Only expense categories without a budget.
      expect(find.text('Wohnen / Zuhause'), findsWidgets);
      await tester.enterText(find.byType(TextField), '1.000,00');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.budgetPlans['housing'], 1000);
      expect(text('950,00 € / 1.000,00 €'), findsOneWidget);
    });

    testWidgets('a budget is changed, removed and brought back', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.text('Wohnen / Zuhause'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Monatlicher Betrag'), findsOne);
      expect(find.text('1000,00'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '1200');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.budgetPlans['housing'], 1200);

      await tester.tap(find.text('Wohnen / Zuhause'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Entfernen'));
      await tester.pumpAndSettle();
      expect(server.budgetPlans.containsKey('housing'), isFalse);
      expect(find.text('Wohnen / Zuhause'), findsNothing);
      await tester.tap(find.text('Rückgängig'));
      await tester.pumpAndSettle();
      expect(server.budgetPlans['housing'], 1200);
      expect(find.text('Wohnen / Zuhause'), findsOneWidget);
    });

    testWidgets('a pencil says what can be changed, and only to who may', (
      tester,
    ) async {
      await writer().setPlan('__savings__', 50000);
      await pump(tester);
      expect(find.byIcon(Icons.edit_outlined), findsNWidgets(3));
      await pump(tester, mayWrite: false);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
    });

    testWidgets('who may only read the budget sees the plan and changes '
        'nothing', (tester) async {
      await pump(tester, mayWrite: false);
      expect(find.byTooltip('Kategoriebudget festlegen'), findsNothing);
      expect(find.text('Sparziel festlegen'), findsNothing);
      await tester.tap(find.text('Lebensmittel'));
      await tester.pumpAndSettle();
      expect(find.text('Monatlicher Betrag'), findsNothing);
    });

    testWidgets('offline the plan says that it needs the server, and is '
        'read again on asking', (tester) async {
      server.offline = true;
      await pump(tester);
      expect(
        find.text('Der Plan braucht Verbindung zum Server.'),
        findsOneWidget,
      );
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await tester.pumpAndSettle();
      expect(find.text('Lebensmittel'), findsOneWidget);
    });

    testWidgets('offline a change does not go through and the amount '
        'stays', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Lebensmittel'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '80');
      server.offline = true;
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Ohne Verbindung zum Server geht das nicht.'),
        findsOneWidget,
      );
      expect(find.text('80'), findsOneWidget);
      expect(server.budgetPlans['food'], 50);
      server.offline = false;
    });
  });
}
