import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/budget/budget_conversion.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/today/day_notes.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/features/today/today_overview.dart';
import 'package:yuvomi_mobile/features/today/today_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/memory_session_store.dart';

/// "Today": the budget of the month, and what its sums lack.
void main() {
  setUpAll(initializeDateFormatting);

  Future<void> show(
    WidgetTester tester,
    BudgetSummary summary, {
    DayNotes notes = const DayNotes(),
    bool onlyMine = false,
    bool mayRead = true,
  }) async {
    final session = Session(
      server: Uri.parse('https://yuvomi.test'),
      credential: 'secret',
      account: Account(
        user: const SessionUser(
          id: 1,
          username: 'ada',
          displayName: 'Ada',
          avatarColor: '#FF2D55',
        ),
        modules: {if (mayRead) 'budget': 'write'},
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
          householdZoneProvider.overrideWith((ref) => Stream.value(null)),
          householdCurrencyProvider.overrideWith((ref) => Stream.value('EUR')),
          dayNotesProvider.overrideWith((ref) => Stream.value(notes)),
          budgetHeldProvider.overrideWithValue(
            BudgetHeld(
              month: BudgetMonth(summary: summary, entries: const []),
            ),
          ),
        ],
        child: MaterialApp.router(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: GoRouter(
            routes: [
              GoRoute(
                path: '/more/:rest(.*)',
                builder: (context, state) => Text(state.uri.path),
              ),
              GoRoute(
                path: '/',
                builder: (_, _) => Scaffold(
                  body: Consumer(
                    builder: (context, ref, _) => ListView(
                      children: todayOverviewTiles(
                        context,
                        ref,
                        clock: DateTime.utc(2026, 12, 22, 9),
                        onlyMine: onlyMine,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final tile = find.byKey(const ValueKey('today budget'));
  final lacking = BudgetConversion.fromJson(const {
    'approx': false,
    'rates_at': null,
    'unconverted': [
      {'currency': 'CHF', 'income': 0, 'expenses': -7.2, 'transfers': 0},
    ],
  });
  const lacks = 'Nicht enthalten, weil ein Wechselkurs fehlt: −7,20\u00a0CHF';

  testWidgets('says behind the balance what lacks a rate', (tester) async {
    await show(
      tester,
      BudgetSummary(
        month: '2026-12',
        expenses: -500,
        balance: -500,
        conversion: lacking,
      ),
    );
    expect(tile, findsOne);
    expect(find.textContaining('5,00'), findsOne);
    expect(find.textContaining(lacks), findsOne);
  });

  testWidgets('also where nothing else is booked', (tester) async {
    await show(tester, BudgetSummary(month: '2026-12', conversion: lacking));
    expect(find.textContaining(lacks), findsOne);
  });

  group('what is open in the shared expenses', () {
    DayNotes open(List<Object> net) => DayNotes.decode(
      DayNotes.fromOverview({
        'splitBalance': {
          'net': net,
          'positions': [
            {
              'direction': 'owed',
              'name': 'Cem',
              'groupId': 3,
              'currency': 'CHF',
              'amountMinor': 900,
              'amount': 9,
            },
            {
              'direction': 'owe',
              'name': 'Ben',
              'groupId': 7,
              'currency': 'EUR',
              'amountMinor': 1250,
              'amount': 12.5,
            },
          ],
        },
      }).encode(),
    );
    final split = find.byKey(const ValueKey('today split'));

    testWidgets('stands alone too, under "Mine" as well', (tester) async {
      await show(
        tester,
        const BudgetSummary(month: '2026-12'),
        onlyMine: true,
        notes: open([
          {'currency': 'CHF', 'netMinor': 0, 'amount': 0},
          {'currency': 'EUR', 'netMinor': -1250, 'amount': '-12.50'},
        ]),
      );
      expect(split, findsOne);
      expect(tile, findsNothing);
      expect(find.text('Du schuldest Ben · −12,50\u00a0€ · +1'), findsOne);
    });

    testWidgets('names who owes the person', (tester) async {
      await show(
        tester,
        const BudgetSummary(month: '2026-12'),
        notes: open([
          {'currency': 'CHF', 'netMinor': 900, 'amount': 9},
        ]),
      );
      expect(find.text('Cem schuldet dir · +9,00\u00a0CHF · +1'), findsOne);
    });

    testWidgets('leads to the group, and needs the budget', (tester) async {
      final notes = open([
        {'currency': 'EUR', 'netMinor': -1250, 'amount': '-12.50'},
      ]);
      const summary = BudgetSummary(month: '2026-12');
      await show(tester, summary, notes: notes);
      await tester.tap(split);
      await tester.pumpAndSettle();
      expect(find.text('/more/budget/split/7'), findsOne);

      await tester.pumpWidget(const SizedBox());
      await show(tester, summary, notes: notes, mayRead: false);
      expect(split, findsNothing);
    });

    testWidgets('is gone once all of it evens out', (tester) async {
      await show(
        tester,
        const BudgetSummary(month: '2026-12'),
        notes: open(const []),
      );
      expect(split, findsNothing);
    });
  });

  testWidgets('an empty month has no row', (tester) async {
    await show(tester, const BudgetSummary(month: '2026-12'));
    expect(tile, findsNothing);
  });
}
