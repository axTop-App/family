import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/budget/budget_conversion.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/features/today/today_overview.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/memory_session_store.dart';

/// "Today": the budget of the month, and what its sums lack.
void main() {
  setUpAll(initializeDateFormatting);

  Future<void> show(WidgetTester tester, BudgetSummary summary) async {
    final session = Session(
      server: Uri.parse('https://yuvomi.test'),
      credential: 'secret',
      account: const Account(
        user: SessionUser(
          id: 1,
          username: 'ada',
          displayName: 'Ada',
          avatarColor: '#FF2D55',
        ),
        modules: {'budget': 'write'},
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
          householdZoneProvider.overrideWith((ref) => Stream.value(null)),
          householdCurrencyProvider.overrideWith((ref) => Stream.value('EUR')),
          budgetHeldProvider.overrideWithValue(
            BudgetHeld(
              month: BudgetMonth(summary: summary, entries: const []),
            ),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => ListView(
                children: todayOverviewTiles(
                  context,
                  ref,
                  clock: DateTime.utc(2026, 12, 22, 9),
                  onlyMine: false,
                ),
              ),
            ),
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

  testWidgets('an empty month has no row', (tester) async {
    await show(tester, const BudgetSummary(month: '2026-12'));
    expect(tile, findsNothing);
  });
}
