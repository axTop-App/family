import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/app_look.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/features/budget/split_expenses_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/l10n/app_localizations_de.dart';

import '../support/fake_server.dart';
import '../support/split_seed.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// The shared expenses of groups: the overview, a group, its expenses in
/// parts and what happened.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;
  final l = AppLocalizationsDe();

  setUp(() {
    chosenAppLanguage = 'de';
    server = FakeServer()..clock = () => _now;
    db = AppDatabase(NativeDatabase.memory());
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    seedSplit(server);
  });

  tearDown(() {
    chosenAppLanguage = null;
    return db.close();
  });

  group('Modell und Reader', () {
    test('amounts keep the places the server wrote', () {
      expect(const SplitMoney('-10.00', 'EUR').minor, (
        minor: -1000,
        digits: 2,
      ));
      expect(const SplitMoney('1500', 'JPY').minor, (minor: 1500, digits: 0));
      expect(const SplitMoney('0.00', 'EUR').isZero, isTrue);
      expect(
        splitMoneyText(l, const SplitMoney('-10.00', 'EUR')),
        '10,00\u00a0€',
      );
    });

    test('reads the overview, groups and balances', () async {
      final reader = SplitReader(api);
      final dashboard = await reader.dashboard();
      expect(dashboard.owed, isEmpty);
      expect(dashboard.owing.single.amount, '10.00');
      expect(
        [for (final g in await reader.groups()) g.name],
        ['Urlaub Lissabon', 'WG'],
      );
      final archived = await reader.groups(archived: true);
      expect(archived.single.archived, isTrue);
      final balances = await reader.balances(1);
      expect(balances.debts.single.fromName, 'Ben');
      expect(balances.nets.last.net.isNegative, isTrue);
      expect(
        [for (final c in balances.categories) c.category],
        ['groceries', ''],
      );
      expect(
        () => reader.balances(99),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.notFound,
          ),
        ),
      );
    });

    test('reads the expenses in parts with the cursor of the answer', () async {
      final reader = SplitReader(api);
      final first = await reader.expenses(1, limit: 1);
      expect(first.items.single.title, 'Strom Dezember');
      expect(first.items.single.shares.last.money.amount, '30.00');
      expect(first.next, {
        'before_date': '2026-12-12',
        'before_at': '2026-12-13T09:59:15Z',
        'before_id': '2',
      });
      final second = await reader.expenses(1, after: first.next, limit: 1);
      expect(second.items.single.title, 'Wocheneinkauf');
      expect(second.next, isNull);
      expect(server.splitPages.last['before_id'], '2');
    });

    test('says the own balance as the web app does', () async {
      final reader = SplitReader(api);
      final group = (await reader.groups()).last;
      final balances = await reader.balances(1);
      expect(
        splitOwnBalance(l, group, balances, 2),
        'Du schuldest Ada 10,00\u00a0€',
      );
      expect(
        splitOwnBalance(l, group, balances, 1),
        'Ben schuldet dir 10,00\u00a0€',
      );
      final two = SplitBalances(
        nets: balances.nets,
        debts: [...balances.debts, ...balances.debts],
      );
      expect(
        splitOwnBalance(l, group, two, 2),
        'WG: Du schuldest 10,00\u00a0€',
      );
      expect(splitOwnBalance(l, group, two, 1), 'WG: Du bekommst 10,00\u00a0€');
      expect(
        splitOwnBalance(l, group, const SplitBalances(), 2),
        'WG: Ausgeglichen',
      );
    });

    test('words the activity as the web app does', () async {
      final page = await SplitReader(api).activity(1);
      final [payment, expense, member] = page.items;
      expect(splitActivityLabel(l, payment.type), 'Zahlung eingetragen');
      expect(splitActivityDetail(l, payment), 'Ada an Ben: 10,00\u00a0€');
      expect(splitActivityDetail(l, expense), 'Wocheneinkauf · 60,00\u00a0€');
      expect(expense.expenseDeleted, isTrue);
      expect(splitActivityDetail(l, member), isNull);
      expect(splitActivityLabel(l, 'something_new'), 'something_new');
    });
  });

  group('Seiten', () {
    Future<void> pump(
      WidgetTester tester, {
      String at = '/more/budget/split',
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: at,
        routes: [
          GoRoute(
            path: '/more/budget/split',
            builder: (context, state) => const SplitExpensesScreen(),
          ),
          GoRoute(
            path: '/more/budget/split/:groupId',
            builder: (context, state) => SplitGroupScreen(
              groupId: int.parse(state.pathParameters['groupId']!),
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
            splitReaderProvider.overrideWithValue(SplitReader(api)),
            clockProvider.overrideWith(_FixedClock.new),
            budgetMeProvider.overrideWithValue(2),
            budgetHeldProvider.overrideWithValue(
              const BudgetHeld(
                categories: {
                  'groceries': BudgetCategory(
                    key: 'groceries',
                    label: 'Lebensmittel',
                    income: false,
                  ),
                },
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

    testWidgets('the overview shows the totals and the groups', (tester) async {
      await pump(tester);
      expect(find.text('Alle Gruppen'), findsOneWidget);
      expect(find.text('Du schuldest 10,00\u00a0€'), findsOneWidget);
      expect(find.text('WG'), findsOneWidget);
      expect(find.text('Haushalt · 2 Mitglieder'), findsOneWidget);
      expect(find.text('Reise · 1 Mitglied'), findsOneWidget);
      expect(find.text('Alte Reise'), findsNothing);

      await tester.tap(find.text('Archiviert'));
      await tester.pumpAndSettle();
      expect(find.text('Alte Reise'), findsOneWidget);
      expect(find.text('Alle Gruppen'), findsNothing);
      expect(find.text('WG'), findsNothing);
    });

    testWidgets('without groups the overview says so', (tester) async {
      server
        ..splitGroups.clear()
        ..splitDashboard = {
          'total_owed': <Object>[],
          'total_owing': <Object>[],
          'groups': <Object>[],
          'recent_expenses': <Object>[],
        };
      await pump(tester);
      expect(find.text('Ausgeglichen'), findsOneWidget);
      expect(find.text('Noch keine Ausgabengruppen'), findsOneWidget);
      await tester.tap(find.text('Archiviert'));
      await tester.pumpAndSettle();
      expect(find.text('Nichts archiviert'), findsOneWidget);
    });

    testWidgets('without a connection it says so and reads again', (
      tester,
    ) async {
      server.offline = true;
      await pump(tester);
      expect(
        find.text('Gemeinsame Ausgaben brauchen Verbindung zum Server.'),
        findsOneWidget,
      );
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await tester.pumpAndSettle();
      expect(find.text('WG'), findsOneWidget);
    });

    testWidgets('read-only access reads, no access says so', (tester) async {
      server.areaAccess['budget'] = 'read';
      await pump(tester);
      expect(find.text('WG'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      server.areaAccess['budget'] = 'none';
      await pump(tester);
      expect(
        find.text('Dieses Konto darf das Budget nicht lesen.'),
        findsOneWidget,
      );
    });

    testWidgets('a group shows the balance, expenses, totals and activity', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.text('WG'));
      await tester.pumpAndSettle();
      expect(find.text('Du schuldest Ada 10,00\u00a0€'), findsOneWidget);
      expect(find.text('Du schuldest Ada'), findsOneWidget);
      expect(find.textContaining('Ben, Ada (Admin)'), findsOneWidget);
      expect(
        find.text('Bezahlt von: Ada · 12.12. · Ohne Kategorie'),
        findsOneWidget,
      );
      expect(
        find.text('Bezahlt von: Ben · 10.12. · Lebensmittel'),
        findsOneWidget,
      );

      await tester.tap(find.text('Strom Dezember'));
      await tester.pumpAndSettle();
      expect(find.text('Bezahlt von: Ada'), findsOneWidget);
      // The lines start at the edge of the sheet, not in its middle.
      expect(tester.getTopLeft(find.text('Bezahlt von: Ada')).dx, 24);
      expect(find.text('Aufteilung: Exakter Betrag'), findsOneWidget);
      expect(find.text('Ada: 15,30\u00a0€'), findsOneWidget);
      expect(find.text('Ben: 30,00\u00a0€'), findsOneWidget);
      expect(find.text('Abschlag'), findsOneWidget);
      Navigator.of(tester.element(find.text('Abschlag'))).pop();
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Aktivität'), 300);
      expect(find.text('Eigener Anteil: 45,30\u00a0€'), findsOneWidget);
      expect(find.text('Nach Kategorie'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Mitglied hinzugefügt'), 300);
      expect(find.text('Zahlung eingetragen'), findsOneWidget);
      expect(
        find.text('Ada an Ben: 10,00\u00a0€\nBen · 13.12.'),
        findsOneWidget,
      );
      expect(find.text('Ausgabe erstellt · Gelöscht'), findsOneWidget);
      expect(find.text('Ben · 02.11.2025'), findsOneWidget);
    });

    testWidgets('more expenses come with the cursor of the answer', (
      tester,
    ) async {
      server.splitExpenses[1] = [
        for (var i = 35; i > 0; i--)
          splitExpenseRow(i, 'Ausgabe $i', '1.00', date: '2026-12-01'),
      ];
      await pump(tester, at: '/more/budget/split/1');
      expect(find.text('Ausgabe 35'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Mehr laden'), 300);
      // Out of the very edge, where a tap would miss it.
      await Scrollable.ensureVisible(
        tester.element(find.text('Mehr laden').first),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      expect(find.text('Ausgabe 6'), findsOneWidget);
      expect(find.text('Ausgabe 5'), findsNothing);
      await tester.tap(find.text('Mehr laden').first);
      await tester.pumpAndSettle();
      expect(server.splitPages.last['before_id'], '6');
      await tester.scrollUntilVisible(find.text('Ausgabe 1'), 300);
      expect(find.text('Mehr laden'), findsNothing);
    });

    testWidgets('the groups are searched by name, whatever the case', (
      tester,
    ) async {
      await pump(tester);
      await tester.enterText(
        find.byKey(const ValueKey('split group search')),
        'LISS',
      );
      await tester.pump();
      expect(find.text('Urlaub Lissabon'), findsOneWidget);
      expect(find.text('WG'), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('split group search')),
        'Kasse',
      );
      await tester.pump();
      expect(find.text('Nichts gefunden'), findsOneWidget);
      // The totals over all groups stay.
      expect(find.text('Alle Gruppen'), findsOneWidget);
      await tester.tap(find.byTooltip('Löschen'));
      await tester.pump();
      expect(find.text('WG'), findsOneWidget);
      expect(find.text('Urlaub Lissabon'), findsOneWidget);
    });

    testWidgets('the expenses are filtered by category at the server, also '
        'when more are read', (tester) async {
      server.splitExpenses[1] = [
        for (var i = 40; i > 0; i--)
          splitExpenseRow(
            i,
            'Ausgabe $i',
            '1.00',
            date: '2026-12-01',
            category: i.isEven ? 'groceries' : null,
          ),
      ];
      await pump(tester, at: '/more/budget/split/1');
      expect(find.text('Ausgabe 39'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('split category filter')));
      await tester.pumpAndSettle();
      expect(find.text('Alle Kategorien'), findsOneWidget);
      expect(find.text('Ohne Kategorie'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('split category groceries')));
      await tester.pumpAndSettle();
      expect(server.splitPages.last['budget_category'], 'groceries');
      expect(find.text('Ausgabe 40'), findsOneWidget);
      expect(find.text('Ausgabe 39'), findsNothing);
      expect(
        find.byTooltip('Ausgaben nach Kategorie filtern: Lebensmittel'),
        findsOneWidget,
      );
      // Twenty of them: all in the first part, nothing more to read.
      await tester.scrollUntilVisible(find.text('Ausgabe 2'), 300);
      expect(find.text('Mehr laden'), findsNothing);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('split category filter')),
        -300,
      );
      await tester.tap(find.byKey(const ValueKey('split category filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('split category none')));
      await tester.pumpAndSettle();
      expect(server.splitPages.last['budget_category'], 'none');
      expect(find.text('Ausgabe 39'), findsOneWidget);
      expect(find.text('Ausgabe 40'), findsNothing);
    });

    testWidgets('more expenses of a category keep the filter', (tester) async {
      server.splitExpenses[1] = [
        for (var i = 70; i > 0; i--)
          splitExpenseRow(
            i,
            'Ausgabe $i',
            '1.00',
            date: '2026-12-01',
            category: i.isEven ? 'groceries' : null,
          ),
      ];
      await pump(tester, at: '/more/budget/split/1');
      await tester.tap(find.byKey(const ValueKey('split category filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('split category groceries')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Mehr laden'), 300);
      // Out of the very edge, where a tap would miss it.
      await Scrollable.ensureVisible(
        tester.element(find.text('Mehr laden').first),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mehr laden').first);
      await tester.pumpAndSettle();
      expect(server.splitPages.last['budget_category'], 'groceries');
      expect(server.splitPages.last['before_id'], '12');
      await tester.scrollUntilVisible(find.text('Ausgabe 2'), 300);
      expect(find.text('Ausgabe 3'), findsNothing);
    });

    testWidgets('a category without expenses says so; with one category '
        'there is no filter', (tester) async {
      server.splitBalances[1] = {
        ...server.splitBalances[1]!,
        'budget_category_totals': [
          {
            'budget_category': 'groceries',
            'currency': 'EUR',
            'total_minor': 100,
            'total': '1.00',
          },
          {
            'budget_category': 'leisure',
            'currency': 'EUR',
            'total_minor': 100,
            'total': '1.00',
          },
        ],
      };
      await pump(tester, at: '/more/budget/split/1');
      await tester.tap(find.byKey(const ValueKey('split category filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('split category leisure')));
      await tester.pumpAndSettle();
      expect(find.text('Keine Ausgaben in dieser Kategorie.'), findsOneWidget);

      server.splitBalances[1] = {
        ...server.splitBalances[1]!,
        'budget_category_totals': [
          {
            'budget_category': null,
            'currency': 'EUR',
            'total_minor': 100,
            'total': '1.00',
          },
        ],
      };
      await pump(tester, at: '/more/budget/split/1');
      expect(find.byKey(const ValueKey('split category filter')), findsNothing);
    });

    testWidgets('an archived group is read from the archive', (tester) async {
      await pump(tester, at: '/more/budget/split/3');
      expect(find.text('Alte Reise'), findsOneWidget);
      expect(find.text('Reise · Archiviert'), findsOneWidget);
      expect(find.text('Alte Reise: Ausgeglichen'), findsOneWidget);
      expect(find.text('Alles ist ausgeglichen.'), findsOneWidget);
    });

    testWidgets('a group the person is not in is gone', (tester) async {
      await pump(tester, at: '/more/budget/split/99');
      expect(find.text('Diese Gruppe gibt es nicht mehr.'), findsOneWidget);
    });
  });
}
