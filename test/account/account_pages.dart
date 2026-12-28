import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/features/screensaver/screensaver_host.dart';
import 'package:yuvomi_mobile/core/account/own_account.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/admin/admin_vault.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/share/page_out.dart';
import 'package:yuvomi_mobile/core/widgets/area_scaffold.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/fake_vault.dart';
import '../support/memory_session_store.dart';

/// What a page of the own account needs around it in a test: a server, a
/// device that is signed in, and the administration, open.
class AccountPages {
  /// Ada, signed in on the device; [modules] are her rights, and [role]
  /// says whether she is an admin.
  AccountPages({
    Map<String, String> modules = const {'tasks': 'write'},
    String role = 'admin',
  }) {
    store = MemorySessionStore(
      Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        account: Account(
          user: SessionUser(
            id: 1,
            username: 'ada',
            displayName: 'Ada',
            avatarColor: '#FF2D55',
            role: role,
          ),
          modules: modules,
        ),
      ),
    );
  }

  final server = FakeServer()..role = 'admin';
  final vault = FakeVault();
  final db = AppDatabase(NativeDatabase.memory());
  late final MemorySessionStore store;
  late ProviderContainer container;

  /// How often the app asked for a sync after a change.
  int syncs = 0;

  /// The pages of the web app opened in the browser.
  final opened = <Uri>[];

  AdminUnlock get unlock => container.read(adminUnlockProvider.notifier);
  AdminState get admin => container.read(adminUnlockProvider);

  /// Lets the answers of the server arrive, one after the other, and the
  /// page follow them.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pumpAndSettle();
  }

  /// Shows a page that leads to [page], signs the administration in
  /// (unless [signedOut]) and opens [page]. Where [page] leads to others by
  /// their path, [routes] says what stands there.
  Future<void> show(
    WidgetTester tester,
    Widget page, {
    String locale = 'de',
    PageOut? out,
    List<Override> overrides = const [],
    Map<String, GoRouterWidgetBuilder> routes = const {},
    bool signedOut = false,
  }) async {
    // Tall enough for a whole form: a list builds only what is in view.
    tester.view
      ..physicalSize = const Size(800, 1800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final home = Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => page)),
            child: const Text('open'),
          ),
        ),
      ),
    );
    const delegates = [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          databaseProvider.overrideWithValue(db),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          adminVaultProvider.overrideWithValue(vault),
          // No picture is decoded in a test: each counts as decoded.
          screensaverDecoderProvider.overrideWithValue((_, _) async => true),
          accountSyncProvider.overrideWithValue(() => syncs++),
          webOpenerProvider.overrideWithValue((page) async => opened.add(page)),
          if (out != null) pageOutProvider.overrideWithValue(out),
          ...overrides,
        ],
        child: routes.isEmpty
            ? MaterialApp(
                locale: Locale(locale),
                localizationsDelegates: delegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: home,
              )
            : MaterialApp.router(
                locale: Locale(locale),
                localizationsDelegates: delegates,
                supportedLocales: AppLocalizations.supportedLocales,
                routerConfig: GoRouter(
                  routes: [
                    GoRoute(path: '/', builder: (_, _) => home),
                    for (final MapEntry(:key, :value) in routes.entries)
                      GoRoute(path: key, builder: value),
                  ],
                ),
              ),
      ),
    );
    // The timer that locks ends with the page.
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      // A page that watched the database lets go of it a moment later.
      await tester.pump(const Duration(seconds: 1));
      await db.close();
    });
    await tester.pumpAndSettle();
    container = ProviderScope.containerOf(tester.element(find.text('open')));
    if (!signedOut) {
      unawaited(
        unlock.signIn(
          'password',
          const VaultPrompt(title: 'Verwaltung', subtitle: 'Wer ist da?'),
        ),
      );
      await settle(tester);
      expect(admin.stage, AdminStage.open);
    }
    vault.prompts.clear();
    server.requests.clear();
    await tester.tap(find.text('open'));
    await settle(tester);
  }

  /// Whether the page under test is still shown, or the one that led to it.
  bool get left => find.text('open').evaluate().isNotEmpty;
}
