import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/own_account.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/admin/admin_vault.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/widgets/area_scaffold.dart';
import 'package:yuvomi_mobile/features/rewards/reward_setup_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import 'account_pages.dart';

/// A page of the administration on a device where it was never signed in:
/// it leads there instead of offering to try again.
void main() {
  late AccountPages app;
  late GoRouter router;
  late ProviderContainer container;

  Future<void> show(WidgetTester tester) async {
    app = AccountPages();
    app.server.setParticipant(2, true);
    router = GoRouter(
      initialLocation: '/setup',
      routes: [
        GoRoute(
          path: '/setup',
          builder: (context, state) => const RewardSetupScreen(),
        ),
        GoRoute(
          path: '/more/admin',
          builder: (context, state) =>
              const Scaffold(body: Text('Seite der Verwaltung')),
        ),
      ],
    );
    tester.view
      ..physicalSize = const Size(800, 1800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(app.store),
          databaseProvider.overrideWithValue(app.db),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
          httpClientFactoryProvider.overrideWithValue(() => app.server.client),
          adminVaultProvider.overrideWithValue(app.vault),
          accountSyncProvider.overrideWithValue(() {}),
          webOpenerProvider.overrideWithValue((page) async {}),
        ],
        child: MaterialApp.router(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      await app.db.close();
    });
    await app.settle(tester);
    container = ProviderScope.containerOf(
      tester.element(find.byType(RewardSetupScreen)),
    );
  }

  testWidgets('never signed in: the button opens the administration, and '
      'the page reads again on the way back', (tester) async {
    await show(tester);
    expect(container.read(adminUnlockProvider).stage, AdminStage.none);
    expect(
      find.text(
        'Zum Einrichten melde zuerst die Verwaltung an (Mehr → Verwaltung).',
      ),
      findsOneWidget,
    );
    // Trying again would only say the same.
    expect(find.text('Erneut versuchen'), findsNothing);

    await tester.tap(find.text('Verwaltung anmelden'));
    await app.settle(tester);
    expect(find.text('Seite der Verwaltung'), findsOneWidget);

    unawaited(
      container
          .read(adminUnlockProvider.notifier)
          .signIn(
            'password',
            const VaultPrompt(title: 'Verwaltung', subtitle: 'Wer ist da?'),
          ),
    );
    await app.settle(tester);
    expect(container.read(adminUnlockProvider).stage, AdminStage.open);
    router.pop();
    await app.settle(tester);

    expect(find.text('Verwaltung anmelden'), findsNothing);
    expect(find.widgetWithText(SwitchListTile, 'Ben'), findsOneWidget);
  });

  testWidgets('back without signing in: the page says the same again', (
    tester,
  ) async {
    await show(tester);
    await tester.tap(find.text('Verwaltung anmelden'));
    await app.settle(tester);
    router.pop();
    await app.settle(tester);

    expect(find.text('Verwaltung anmelden'), findsOneWidget);
    expect(find.widgetWithText(SwitchListTile, 'Ben'), findsNothing);
  });
}
