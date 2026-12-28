import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/displays/keep_screen_on.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/more/more_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// "More" on a wall display: the areas and the pairing, nothing of a
/// person's account.
void main() {
  setUpAll(() => initializeDateFormatting('de'));

  testWidgets('no search, account, settings or administration; unpairing '
      'forgets the pairing on the device only', (tester) async {
    final server = FakeServer()..displayCodes.add('37NHJ9RNX3');
    final db = AppDatabase(NativeDatabase.memory());
    final credential = await tester.runAsync(
      () => pairDisplay(
        Uri.parse('https://yuvomi.test'),
        code: '37NHJ9RNX3',
        httpClient: server.client,
      ),
    );
    final store = MemorySessionStore(
      Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: credential!,
        display: true,
        account: const Account(
          user: SessionUser(
            id: 9,
            username: 'display-9',
            displayName: 'Küche',
            avatarColor: '#007AFF',
          ),
          modules: {'tasks': 'read', 'calendar': 'read', 'rewards': 'read'},
        ),
      ),
    );
    final screen = <bool>[];
    tester.view
      ..physicalSize = const Size(800, 3000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          databaseProvider.overrideWithValue(db),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
          screenKeeperProvider.overrideWithValue((on) async => screen.add(on)),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            ref.watch(keepScreenOnProvider);
            return MaterialApp.router(
              locale: const Locale('de'),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              routerConfig: GoRouter(
                routes: [
                  GoRoute(
                    path: '/',
                    builder: (context, state) => const MoreScreen(),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      await db.close();
    });
    await tester.pumpAndSettle();
    final app = ProviderScope.containerOf(
      tester.element(find.byType(MoreScreen)),
    );

    expect(find.text('Wandanzeige „Küche“'), findsOneWidget);
    for (final gone in [
      'Suchen',
      'Abmelden',
      'Geräte',
      'Eigene Einstellungen',
      'Schnellzugriffe',
      'App-Sperre',
      'Verwaltung',
    ]) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    // The screen stays on while the app runs as the display.
    expect(screen.last, isTrue);

    await tester.tap(find.byKey(const ValueKey('display unpair')));
    await tester.pumpAndSettle();
    expect(find.text('Kopplung aufheben?'), findsOneWidget);
    server.requests.clear();
    await tester.tap(find.text('Kopplung aufheben').last);
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }

    expect(app.read(authProvider).value, isNull);
    expect(server.requests, isEmpty);
    expect(screen.last, isFalse);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });
}
