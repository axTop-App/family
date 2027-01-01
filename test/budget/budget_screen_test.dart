import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/app_look.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/features/budget/budget_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_search_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_stats_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 12, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// What the pages of the budget show and read.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late SyncEngine engine;
  late ApiClient api;
  late int refreshes;

  setUpAll(initializeDateFormatting);

  setUp(() async {
    chosenAppLanguage = 'de';
    refreshes = 0;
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
      ..budgetAccounts.add({'id': 1, 'name': 'Girokonto'})
      ..addBudgetEntry(
        'Gehalt',
        2500,
        '2026-12-01',
        category: 'Erwerbseinkommen',
      )
      ..addBudgetEntry(
        'Miete',
        -900,
        '2026-12-03',
        category: 'housing',
        subcategory: 'rent_mortgage',
        parent: 2,
        accountId: 1,
      )
      ..addBudgetEntry(
        'Supermarkt',
        -54.37,
        '2026-12-10',
        responsible: [
          {'id': 1, 'display_name': 'Ada', 'color': '#FF3B30'},
          {'id': 2, 'display_name': 'Ben', 'color': '#34C759'},
        ],
      )
      ..addBudgetEntry('Strom', -80, '2026-12-20', pending: true)
      ..addBudgetEntry('Streaming', -12.99, '2027-01-28', expected: true)
      ..addBudgetEntry('Miete', -900, '2026-11-03', category: 'housing')
      ..addBudgetEntry(
        'Geschenk',
        -45,
        '2026-12-06',
        owner: 2,
        visibility: 'shared_amount',
      );
    await engine.run();
  });

  tearDown(() {
    chosenAppLanguage = null;
    return db.close();
  });

  Future<void> pump(
    WidgetTester tester,
    Widget page, {
    double height = 2400,
  }) async {
    tester.view.physicalSize = Size(1080, height);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          sessionStoreProvider.overrideWithValue(MemorySessionStore(null)),
          budgetReaderProvider.overrideWithValue(BudgetReader(api)),
          clockProvider.overrideWith(_FixedClock.new),
          budgetRefreshProvider.overrideWithValue(() async {
            refreshes++;
            // As the sync: a run without network fails quietly.
            try {
              await engine.run(fresh: true);
            } on Exception {
              return;
            }
          }),
        ],
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: page,
        ),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      // The database lets go of what the page watched on the next turn.
      await tester.pump(const Duration(seconds: 1));
    });
    await tester.pumpAndSettle();
  }

  Future<void> month(WidgetTester tester) =>
      pump(tester, const Scaffold(body: BudgetMonthView()));

  group('Monat', () {
    testWidgets('the running month with its sums, expected entries apart', (
      tester,
    ) async {
      await month(tester);
      expect(find.text('Dezember 2026'), findsOne);
      expect(find.text('2.500,00\u00a0€'), findsOne);
      expect(find.text('−999,37\u00a0€'), findsOne);
      expect(find.text('+1.500,63\u00a0€'), findsOne);
      expect(find.text('1 erwartete Buchung: −80,00\u00a0€'), findsOne);
      expect(find.text('Strom'), findsOne);
      expect(find.textContaining('20.12. · Lebensmittel · Erwartet'), findsOne);
      expect(
        find.textContaining('Wohnen / Zuhause › Miete / Kreditrate · Serie'),
        findsOne,
      );
      expect(find.text('+2.500,00\u00a0€'), findsOne);
      // The household shares its budget: no choice of view.
      expect(find.text('Meine'), findsNothing);
    });

    testWidgets('accounts in other currencies: what is converted, what '
        'lacks, also the month before and what is expected', (tester) async {
      final franc = server.addBudgetAccount('Franken', currency: 'CHF');
      server
        ..addBudgetEntry('Zug', -30, '2026-12-08', accountId: franc)
        ..addBudgetEntry('Hotel', -70, '2026-11-08', accountId: franc)
        ..addBudgetEntry(
          'Maut',
          -40,
          '2026-12-22',
          pending: true,
          accountId: franc,
        );
      await engine.run(fresh: true);
      await month(tester);
      const lacks = 'Nicht enthalten, weil ein Wechselkurs fehlt:';
      expect(find.text('$lacks −30,00\u00a0CHF'), findsOne);
      expect(find.text('Nov: $lacks −70,00\u00a0CHF'), findsOne);
      expect(find.text('$lacks −40,00\u00a0CHF'), findsOne);
      expect(find.text('−999,37\u00a0€'), findsOne);
    });

    testWidgets('an older server names no rate: the budget\'s own currency '
        'counts as it is', (tester) async {
      server.version = '2.95.0';
      final giro = server.addBudgetAccount('Giro');
      server.addBudgetEntry('Zug', -30, '2026-12-08', accountId: giro);
      await engine.run(fresh: true);
      await pump(tester, const Scaffold(body: BudgetMonthView()), height: 6000);
      final held = ProviderScope.containerOf(
        tester.element(find.byType(BudgetMonthView)),
      ).read(budgetHeldProvider);
      expect(
        held.householdCents(
          held.month!.entries.firstWhere((entry) => entry.title == 'Zug'),
        ),
        -3000,
      );
    });

    testWidgets('an entry stands in the currency of its account; what the '
        'page adds up counts with the rate', (tester) async {
      final franc = server.addBudgetAccount('Franken', currency: 'CHF');
      final crowns = server.addBudgetAccount('Kronen', currency: 'SEK');
      server
        ..budgetSubscriptionRates['CHF>EUR'] = 1.1
        ..addBudgetEntry(
          'Zug',
          -30,
          '2026-12-08',
          category: 'housing',
          subcategory: 'fuel',
          accountId: franc,
        )
        ..addBudgetEntry(
          'Tanken',
          -50,
          '2026-12-09',
          category: 'housing',
          subcategory: 'fuel',
        )
        ..addBudgetEntry(
          'Fähre',
          -200,
          '2026-12-10',
          category: 'housing',
          subcategory: 'fuel',
          accountId: crowns,
        )
        ..addBudgetEntry(
          'Maut',
          -90,
          '2026-12-11',
          category: 'housing',
          subcategory: 'parking',
          accountId: crowns,
        );
      await engine.run(fresh: true);
      await pump(tester, const Scaffold(body: BudgetMonthView()), height: 6000);
      expect(find.text('−30,00\u00a0CHF'), findsOne);
      expect(find.text('−50,00\u00a0€'), findsOne);
      expect(find.text('−200,00\u00a0kr'), findsOne);

      final held = ProviderScope.containerOf(
        tester.element(find.byType(BudgetMonthView)),
      ).read(budgetHeldProvider);
      expect(
        held.householdCents(
          held.month!.entries.firstWhere((entry) => entry.title == 'Zug'),
        ),
        -3300,
      );
      final chip = find.widgetWithText(ChoiceChip, 'Wohnen / Zuhause');
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      String sub(String key) => tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(ValueKey('budget sub $key')),
              matching: find.byType(Text),
            ),
          )
          .data!;
      expect(sub('fuel'), endsWith(' · −83,00\u00a0€ · −200,00\u00a0kr'));
      expect(sub('parking'), endsWith(' · −90,00\u00a0kr'));
      expect(sub('parking'), isNot(contains('€')));

      await tester.tap(find.text('Zug'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('−30,00\u00a0CHF'),
        ),
        findsOne,
      );
    });

    testWidgets('a month read later goes by the rates read with it', (
      tester,
    ) async {
      final franc = server.addBudgetAccount('Franken', currency: 'CHF');
      server.budgetSubscriptionRates['CHF>EUR'] = 1.1;
      for (final sub in ['fuel', 'parking']) {
        server.addBudgetEntry(
          'Zug $sub',
          -30,
          '2026-11-08',
          category: 'housing',
          subcategory: sub,
          accountId: franc,
        );
      }
      server.addBudgetEntry('Kiosk', -5, '2026-11-09');
      await engine.run(fresh: true);
      server.budgetSubscriptionRates['CHF>EUR'] = 1.2;
      await pump(tester, const Scaffold(body: BudgetMonthView()), height: 6000);
      await tester.tap(
        find.byTooltip(
          lookupAppLocalizations(const Locale('de')).budgetPreviousMonth,
        ),
      );
      await tester.pumpAndSettle();
      final chip = find.widgetWithText(ChoiceChip, 'Wohnen / Zuhause');
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('budget sub fuel')),
          matching: find.textContaining('−36,00'),
        ),
        findsOne,
      );
    });

    testWidgets('a category narrows the list', (tester) async {
      await month(tester);
      final housing = find.widgetWithText(ChoiceChip, 'Wohnen / Zuhause');
      await tester.ensureVisible(housing);
      await tester.pumpAndSettle();
      await tester.tap(housing);
      await tester.pumpAndSettle();
      expect(find.text('Miete'), findsOne);
      expect(find.text('Supermarkt'), findsNothing);
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Alle'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Alle'));
      await tester.pumpAndSettle();
      expect(find.text('Supermarkt'), findsOne);
    });

    testWidgets('against the month before, what was spent is compared as an '
        'amount: more spent reads "+"', (tester) async {
      await month(tester);
      final trend = tester
          .widget<Text>(find.byKey(const ValueKey('budget trend')))
          .data!;
      expect(
        trend,
        'Ausgaben +99,37\u00a0€ ggü. Nov · Einnahmen +2.500,00\u00a0€ ggü. Nov',
      );
    });

    testWidgets('another month is read while shown; without network it '
        'says so, and the running month stays', (tester) async {
      await month(tester);
      await tester.tap(find.byTooltip('Vorheriger Monat'));
      await tester.pumpAndSettle();
      expect(find.text('November 2026'), findsOne);
      expect(find.text('Miete'), findsOne);
      expect(find.text('Supermarkt'), findsNothing);
      // November is read, and October after it to compare with.
      expect(server.queries['GET /budget'], {'month': '2026-10'});

      await tester.tap(find.byTooltip('Nächster Monat'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Nächster Monat'));
      await tester.pumpAndSettle();
      expect(find.text('Januar 2027'), findsOne);
      expect(find.text('Streaming'), findsOne);
      expect(find.textContaining('Abo'), findsOne);

      server.offline = true;
      await tester.tap(find.byTooltip('Nächster Monat'));
      await tester.pumpAndSettle();
      expect(find.textContaining('braucht Verbindung zum Server'), findsOne);
      await tester.tap(find.byTooltip('Zum laufenden Monat'));
      await tester.pumpAndSettle();
      expect(find.text('Dezember 2026'), findsOne);
      expect(find.text('Supermarkt'), findsOne);
    });

    testWidgets('where each keeps an own budget, "Haushalt" reads the '
        'household; what others share only by amount is "Privat"', (
      tester,
    ) async {
      server.budgetMode = 'personal';
      await engine.run(fresh: true);
      await month(tester);
      expect(find.text('Meine'), findsOne);
      expect(find.text('Privat'), findsNothing);

      await tester.tap(find.text('Haushalt'));
      await tester.pumpAndSettle();
      expect(refreshes, 1);
      expect(await db.readMeta(budgetScopeKey), 'household');
      // As the title of the entry and as its category.
      expect(find.widgetWithText(ListTile, 'Privat'), findsOne);
      expect(find.widgetWithText(ChoiceChip, 'Privat'), findsOne);
      await tester.tap(find.widgetWithText(ListTile, 'Privat'));
      await tester.pumpAndSettle();
      expect(
        find.text('Von dieser Buchung siehst du nur Datum und Betrag.'),
        findsOne,
      );
      expect(find.text('Andere sehen nur Datum und Betrag'), findsOne);
    });

    testWidgets('switched without network, the other view is not shown as '
        'if it were the one held', (tester) async {
      server.budgetMode = 'personal';
      await engine.run(fresh: true);
      await month(tester);
      expect(find.text('Supermarkt'), findsOne);

      server.offline = true;
      await tester.tap(find.text('Haushalt'));
      await tester.pumpAndSettle();
      expect(find.textContaining('braucht Verbindung zum Server'), findsOne);
      expect(find.text('Supermarkt'), findsNothing);

      await tester.tap(find.text('Meine'));
      await tester.pumpAndSettle();
      expect(find.text('Supermarkt'), findsOne);
    });

    testWidgets('an entry shows account, series and who is responsible', (
      tester,
    ) async {
      await month(tester);
      await tester.tap(find.text('Miete'));
      await tester.pumpAndSettle();
      expect(find.text('Girokonto'), findsOne);
      expect(find.text('Teil einer Serie'), findsOne);
      expect(find.text('Eingetragen von'), findsOne);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Supermarkt'));
      await tester.pumpAndSettle();
      expect(find.text('Zuständig'), findsOne);
      expect(find.text('Ben'), findsOne);
      // Shared mode: nobody hides anything.
      expect(find.text('Sichtbar für'), findsNothing);
    });
  });

  group('Zuständige und Nur Ausgaben', () {
    test('groups: an entry for two in both, members in their order, '
        'nobody last', () {
      const ada = (id: 1, name: 'Ada', color: null);
      const ben = (id: 2, name: 'Ben', color: null);
      const clara = (id: 6, name: 'Clara', color: null);
      BudgetEntry entry(String title, List<BudgetPerson> people) => BudgetEntry(
        title: title,
        cents: -100,
        date: '2026-12-19',
        category: 'other',
        responsible: people,
      );
      final groups = groupBudgetByResponsible(
        [
          entry('Supermarkt', [clara, ada, ben]),
          entry('Semmeln', []),
          entry('Miete', [ada, ben]),
          entry('Gehalt', []),
        ],
        order: [2, 1],
      );
      expect(
        [
          for (final group in groups)
            [group.person?.name, for (final e in group.entries) e.title],
        ],
        [
          ['Ben', 'Supermarkt', 'Miete'],
          ['Ada', 'Supermarkt', 'Miete'],
          ['Clara', 'Supermarkt'],
          [null, 'Semmeln', 'Gehalt'],
        ],
      );
    });

    testWidgets('one of those responsible narrows the list from the sheet; '
        'it stays over a change of month and goes with its chip', (
      tester,
    ) async {
      await month(tester);
      expect(
        find.byKey(const ValueKey('budget responsible filter')),
        findsNothing,
      );
      await tester.tap(find.text('Supermarkt'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Nur Buchungen von Ada'), findsOne);
      await tester.tap(find.byKey(const ValueKey('budget responsible 1')));
      await tester.pumpAndSettle();

      expect(find.text('Zuständig'), findsNothing);
      expect(find.text('Supermarkt'), findsOne);
      expect(find.text('Gehalt'), findsNothing);
      expect(find.text('Miete'), findsNothing);
      final chip = find.byKey(const ValueKey('budget responsible filter'));
      expect(find.descendant(of: chip, matching: find.text('Ada')), findsOne);

      await tester.tap(find.byTooltip('Vorheriger Monat'));
      await tester.pumpAndSettle();
      expect(find.text('Keine Buchungen für Ada'), findsOne);
      expect(find.text('Miete'), findsNothing);
      await tester.tap(find.byTooltip('Nächster Monat'));
      await tester.pumpAndSettle();
      expect(find.text('Supermarkt'), findsOne);

      await tester.ensureVisible(find.byTooltip('Zuständigen-Filter aufheben'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Zuständigen-Filter aufheben'));
      await tester.pumpAndSettle();
      expect(chip, findsNothing);
      expect(find.text('Gehalt'), findsOne);
    });

    testWidgets('"Nach Zuständigen" groups the list and is kept', (
      tester,
    ) async {
      await month(tester);
      await tester.tap(find.byKey(const ValueKey('budget group responsible')));
      await tester.pumpAndSettle();
      expect(await db.readMeta(budgetGroupResponsibleKey), '1');

      Finder head(String name) => find.widgetWithText(ListTile, name);
      expect(head('Ada'), findsOne);
      expect(head('Ben'), findsOne);
      expect(head('Niemand zuständig'), findsOne);
      // Supermarkt stands under both of its people.
      expect(find.text('Supermarkt'), findsNWidgets(2));
      final ada = tester.getTopLeft(head('Ada')).dy;
      final ben = tester.getTopLeft(head('Ben')).dy;
      final nobody = tester.getTopLeft(head('Niemand zuständig')).dy;
      expect(ada < ben && ben < nobody, isTrue);

      await tester.tap(find.byKey(const ValueKey('budget group responsible')));
      await tester.pumpAndSettle();
      expect(await db.readMeta(budgetGroupResponsibleKey), '0');
      expect(head('Niemand zuständig'), findsNothing);
      expect(find.text('Supermarkt'), findsOne);
    });

    testWidgets('"Nur Ausgaben" leaves income and balance out and is kept', (
      tester,
    ) async {
      await db.writeMeta(budgetExpensesOnlyKey, '1');
      await month(tester);
      expect(find.text('Ausgaben'), findsOne);
      expect(find.text('−999,37 €'), findsOne);
      expect(find.text('Einnahmen'), findsNothing);
      expect(find.text('Saldo'), findsNothing);
      expect(
        find.byTooltip('Nur Ausgaben anzeigen, Einnahmen und Saldo ausblenden'),
        findsOne,
      );

      await tester.tap(find.byKey(const ValueKey('budget expenses only')));
      await tester.pumpAndSettle();
      expect(await db.readMeta(budgetExpensesOnlyKey), '0');
      expect(find.text('Einnahmen'), findsOne);
      expect(find.text('+1.500,63 €'), findsOne);
    });

    testWidgets('a month without anyone responsible offers no grouping', (
      tester,
    ) async {
      await month(tester);
      await tester.tap(find.byTooltip('Vorheriger Monat'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('budget group responsible')),
        findsNothing,
      );
    });
  });

  group('Suche und Auswertung', () {
    testWidgets('the search reads all months; without network it says so', (
      tester,
    ) async {
      await pump(tester, const BudgetSearchScreen());
      await tester.enterText(find.byType(TextField), 'miete');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('Miete'), findsNWidgets(2));
      expect(find.textContaining('03.11.2026'), findsOne);
      expect(server.queries['GET /budget'], {'q': 'miete'});

      server.offline = true;
      await tester.enterText(find.byType(TextField), 'strom');
      await tester.tap(find.byTooltip('Suchen'));
      await tester.pumpAndSettle();
      expect(find.textContaining('braucht Verbindung zum Server'), findsOne);
    });

    testWidgets('the evaluation shows sums, the stretch before and the '
        'categories; "Jahr" asks for the year', (tester) async {
      server.budgetStats = {
        'range': 'month',
        'from': '2026-12-01',
        'to': '2026-12-31',
        'totals': {'income': 2500, 'expenses': -967.36, 'balance': 1532.64},
        'series': [
          for (var day = 1; day <= 31; day++)
            {
              'period': '2026-12-${day.toString().padLeft(2, '0')}',
              'income': day == 1 ? 2500 : 0,
              'expenses': day == 3 ? -900 : 0,
              'balance': 0,
            },
        ],
        'byCategory': [
          {'category': 'Erwerbseinkommen', 'income': 2500, 'expenses': 0},
          {'category': 'housing', 'income': 0, 'expenses': -900},
          {'category': 'food', 'income': 0, 'expenses': -67.36},
        ],
        'comparison': {'income': 0, 'expenses': -980, 'balance': -980},
        'plans': {},
      };
      await pump(tester, const BudgetStatsScreen());
      expect(find.text('Dezember 2026'), findsOne);
      expect(find.text('2.500,00\u00a0€'), findsNWidgets(2));
      expect(find.text('Zeitraum davor: −980,00\u00a0€'), findsNWidgets(2));
      expect(find.text('Ausgaben nach Kategorie'), findsOne);
      expect(find.text('Wohnen / Zuhause'), findsOne);
      expect(
        find.bySemanticsLabel('Einnahmen und Ausgaben im Verlauf'),
        findsOne,
      );
      expect(server.queries['GET /budget/stats'], {
        'range': 'month',
        'anchor': '2026-12-12',
      });

      await tester.tap(find.text('Jahr'));
      await tester.pumpAndSettle();
      expect(server.queries['GET /budget/stats']!['range'], 'year');
      await tester.tap(find.byTooltip('Früher'));
      await tester.pumpAndSettle();
      expect(find.text('2025'), findsOne);
      expect(server.queries['GET /budget/stats']!['anchor'], '2025-01-01');

      server.offline = true;
      await tester.tap(find.byTooltip('Früher'));
      await tester.pumpAndSettle();
      expect(find.textContaining('braucht Verbindung zum Server'), findsOne);
    });
  });

  testWidgets('the evaluation measures a category against its plan, in a '
      'month only', (tester) async {
    server
      ..budgetEntries.clear()
      ..budgetPlans.clear()
      ..budgetPlans.addAll({'food': 50, 'housing': 1000})
      ..addBudgetEntry('Essen', -60, '2026-12-08', category: 'food')
      ..addBudgetEntry('Miete', -900, '2026-12-08', category: 'housing');
    await pump(tester, const BudgetStatsScreen(), height: 4000);
    Text of(String amount) => tester.widget(find.text('von $amount,00\u00a0€'));
    final scheme = Theme.of(tester.element(find.byType(BudgetStatsScreen)))
        .colorScheme;
    expect(of('50').style!.color, scheme.error);
    expect(of('50').semanticsLabel, contains('zu 120 % ausgeschöpft'));
    expect(of('1.000').style!.color, scheme.onSurfaceVariant);

    // The plan of the rent is the longest of all: its mark ends the scale.
    final marks = find.byKey(const ValueKey('budget target'));
    expect(marks, findsNWidgets(2));
    final bar = tester.getRect(find.byType(LinearProgressIndicator).first);
    expect(tester.getRect(marks.first).right, moreOrLessEquals(bar.right));
    final shares = tester
        .widgetList<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        )
        .map((bar) => bar.value);
    expect(shares, [0.9, 0.06]);

    await tester.tap(find.text('Jahr'));
    await tester.pumpAndSettle();
    expect(marks, findsNothing);
  });

  testWidgets('the evaluation says what is converted, here and before, and '
      'is not empty where all of it lacks a rate', (tester) async {
    server.budgetEntries.clear();
    final franc = server.addBudgetAccount('Franken', currency: 'CHF');
    server
      ..addBudgetEntry('Zug', -30, '2026-12-08', accountId: franc)
      ..addBudgetEntry('Hotel', -70, '2026-11-08', accountId: franc);
    await pump(tester, const BudgetStatsScreen());
    const lacks = 'Nicht enthalten, weil ein Wechselkurs fehlt:';
    expect(find.text('$lacks −30,00\u00a0CHF'), findsOne);
    expect(find.text('Zeitraum davor: $lacks −70,00\u00a0CHF'), findsOne);
    expect(find.text('In diesem Zeitraum ist nichts gebucht.'), findsNothing);
  });

  group('Budgetmonat ab einem anderen Tag', () {
    setUp(() async {
      server
        ..budgetMonthStart = 10
        ..addBudgetEntry('Vorher', -1, '2026-12-09')
        ..addBudgetEntry('Danach', -2, '2027-01-09');
      await engine.run(fresh: true);
    });

    testWidgets('the month names the days it covers and holds their entries', (
      tester,
    ) async {
      await month(tester);
      expect(find.text('Dezember 2026'), findsOne);
      expect(find.text('10.12.2026 – 09.01.2027'), findsOne);
      expect(find.text('Danach'), findsOne);
      expect(find.text('Vorher'), findsNothing);
      await tester.tap(find.byTooltip('Vorheriger Monat'));
      await tester.pumpAndSettle();
      expect(find.text('November 2026'), findsOne);
      expect(find.text('10.11.2026 – 09.12.2026'), findsOne);
      expect(find.text('Vorher'), findsOne);
    });

    testWidgets('the evaluation steps by these months, one at a time', (
      tester,
    ) async {
      server.budgetMonthStart = 11;
      await tester.runAsync(() => engine.run(fresh: true));
      server.budgetMonthStart = 27;
      await pump(tester, const BudgetStatsScreen());
      // The answer counts, not what the device held.
      expect(find.text('Dezember 2026'), findsOne);
      expect(find.text('27.11.2026 – 26.12.2026'), findsOne);
      await tester.tap(find.byTooltip('Später'));
      await tester.pumpAndSettle();
      expect(find.text('Januar 2027'), findsOne);
      expect(server.queries['GET /budget/stats']!['anchor'], '2026-12-27');
      for (final name in ['Dezember 2026', 'November 2026']) {
        await tester.tap(find.byTooltip('Früher'));
        await tester.pumpAndSettle();
        expect(find.text(name), findsOne);
      }
      await tester.tap(find.text('Jahr'));
      await tester.pumpAndSettle();
      expect(find.text('2026'), findsOne);
      expect(find.text('27.12.2025 – 26.12.2026'), findsOne);
    });
  });
}
