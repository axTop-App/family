import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/rewards/rewards_providers.dart';
import 'package:yuvomi_mobile/features/today/today_overview.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/memory_session_store.dart';

/// "Today": the redemptions an admin has to confirm.
void main() {
  Future<void> show(
    WidgetTester tester, {
    required String role,
    required int pending,
  }) async {
    final session = Session(
      server: Uri.parse('https://yuvomi.test'),
      credential: 'secret',
      account: Account(
        user: SessionUser(
          id: 1,
          username: 'ada',
          displayName: 'Ada',
          avatarColor: '#FF2D55',
          role: role,
        ),
        modules: const {'rewards': 'write'},
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
          householdZoneProvider.overrideWith((ref) => Stream.value(null)),
          householdCurrencyProvider.overrideWith((ref) => Stream.value('EUR')),
          rewardsStateProvider.overrideWith(
            (ref) => Stream.value((
              loaded: true,
              householdPending: pending,
              requireApproval: true,
              unsettled: null,
            )),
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

  testWidgets('an admin is told how many requests the household has open, '
      'also those of the others, which a device is not given', (tester) async {
    await show(tester, role: 'admin', pending: 2);
    expect(find.text('2 Einlösungen zu bestätigen'), findsOneWidget);
  });

  testWidgets('nothing waits: no row', (tester) async {
    await show(tester, role: 'admin', pending: 0);
    expect(find.textContaining('zu bestätigen'), findsNothing);
  });

  testWidgets('a member decides on none and is not told', (tester) async {
    await show(tester, role: 'member', pending: 2);
    expect(find.textContaining('zu bestätigen'), findsNothing);
  });
}
