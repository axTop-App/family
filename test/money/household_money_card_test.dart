import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/own_account.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/admin/admin_vault.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/money/money.dart';
import 'package:yuvomi_mobile/core/money/money_admin.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/money/household_money_card.dart';
import 'package:yuvomi_mobile/features/money/money_providers.dart';
import 'package:yuvomi_mobile/features/money/money_screen.dart' show MoneyCard;
import 'package:yuvomi_mobile/features/rewards/rewards_overview.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/fake_vault.dart';
import '../support/memory_session_store.dart';

const _prompt = VaultPrompt(title: 'Verwaltung', subtitle: 'Ada');

Session _session(String role, {bool display = false}) => Session(
  server: Uri.parse('https://yuvomi.test'),
  credential: 'device',
  display: display,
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

/// The pocket money of every account on the overview of the rewards, for
/// an admin, read with the administration.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late FakeVault vault;
  late AppDatabase db;
  late MemorySessionStore store;
  late ProviderContainer container;

  setUp(() {
    server = FakeServer()..role = 'admin';
    vault = FakeVault();
    db = AppDatabase(NativeDatabase.memory());
    store = MemorySessionStore(
      Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        account: _session('admin').account,
      ),
    );
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pumpAndSettle();
  }

  AdminUnlock unlock() => container.read(adminUnlockProvider.notifier);

  /// Shows [page] (the card alone by default) with routes to where it
  /// leads, and signs the administration in where [signIn].
  Future<void> show(
    WidgetTester tester, {
    Widget? page,
    bool signIn = true,
    List<Override> overrides = const [],
  }) async {
    tester.view
      ..physicalSize = const Size(800, 1800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Widget shown(String text) => Scaffold(body: Center(child: Text(text)));
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: page ?? ListView(children: const [HouseholdMoneyCard()]),
          ),
        ),
        GoRoute(
          path: '/more/rewards/accounts',
          builder: (_, _) => shown('accounts page'),
          routes: [
            GoRoute(
              path: 'account',
              builder: (_, state) => shown(
                'account of ${(state.extra! as HouseholdAccount).name}',
              ),
            ),
          ],
        ),
        GoRoute(path: '/more/admin', builder: (_, _) => shown('admin page')),
        GoRoute(
          path: '/more/rewards/money',
          builder: (_, _) => shown('own money'),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          databaseProvider.overrideWithValue(db),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          adminVaultProvider.overrideWithValue(vault),
          accountSyncProvider.overrideWithValue(() {}),
          ...overrides,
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
    // The timer that locks and the member pictures end before the database.
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      await db.close();
    });
    await tester.pumpAndSettle();
    container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    if (signIn) {
      unawaited(unlock().signIn('password', _prompt));
      await settle(tester);
      expect(container.read(adminUnlockProvider).stage, AdminStage.open);
    }
    vault.prompts.clear();
  }

  void ben() => server
    ..openMoneyAccount(
      2,
      plan: {
        'amount_minor': 250,
        'frequency': 'weekly',
        'next_run_date': '2026-12-21',
      },
    )
    ..bookMoney(2, 350);

  group('card', () {
    testWidgets('open: every account with plan and balance; a line opens '
        'the account, "Verwalten" the page of all', (tester) async {
      ben();
      await show(tester);

      expect(find.text('Taschengeld'), findsOneWidget);
      expect(find.text('Ben'), findsOneWidget);
      expect(find.textContaining('3,50'), findsOneWidget);
      expect(find.textContaining('jede Woche'), findsOneWidget);

      await tester.tap(find.text('Ben'));
      await settle(tester);
      expect(find.text('account of Ben'), findsOneWidget);

      GoRouter.of(tester.element(find.text('account of Ben'))).pop();
      await settle(tester);
      await tester.tap(find.text('Verwalten'));
      await settle(tester);
      expect(find.text('accounts page'), findsOneWidget);
    });

    testWidgets('locked: "Entsperren" asks the system and then shows the '
        'accounts', (tester) async {
      ben();
      await show(tester);
      unawaited(unlock().lock());
      await settle(tester);

      expect(find.text('Ben'), findsNothing);
      expect(
        find.text('Die Guthaben aller Konten zeigt die Verwaltung.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Entsperren'));
      await settle(tester);

      expect(vault.prompts.single.title, 'Verwaltung entsperren');
      expect(find.text('Ben'), findsOneWidget);
    });

    testWidgets('giving up at the system leaves it locked without a word', (
      tester,
    ) async {
      ben();
      await show(tester);
      unawaited(unlock().lock());
      await settle(tester);
      vault.fault = VaultFault.canceled;

      await tester.tap(find.text('Entsperren'));
      await settle(tester);

      expect(find.text('Ben'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('signed out: "Verwaltung anmelden" leads there', (
      tester,
    ) async {
      ben();
      await show(tester, signIn: false);

      expect(find.text('Ben'), findsNothing);
      await tester.tap(find.text('Verwaltung anmelden'));
      await settle(tester);

      expect(find.text('admin page'), findsOneWidget);
      expect(server.requests, isNot(contains('GET /rewards/money')));
    });

    testWidgets('without a connection it says so and tries again', (
      tester,
    ) async {
      ben();
      server.offline = true;
      await show(tester, signIn: false);
      server.offline = false;
      unawaited(unlock().signIn('password', _prompt));
      await settle(tester);
      server.offline = true;
      container.invalidate(householdMoneyProvider);
      await settle(tester);

      expect(find.text('Ben'), findsNothing);
      expect(
        find.text('Das geht nur mit Verbindung zum Server.'),
        findsOneWidget,
      );

      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await settle(tester);

      expect(find.text('Ben'), findsOneWidget);
    });

    testWidgets('no account yet, but members without one: the sentence of '
        'the web app and "Verwalten"', (tester) async {
      await show(tester);

      expect(
        find.textContaining('Eröffne ein Konto für ein Kind'),
        findsOneWidget,
      );
      expect(find.text('Verwalten'), findsOneWidget);
    });

    testWidgets('a sign-in the server does not let act as an admin shows no '
        'card', (tester) async {
      ben();
      server.role = 'member';
      await show(tester);

      expect(container.read(adminUnlockProvider).admin, isFalse);
      expect(find.byKey(const Key('household money')), findsNothing);
      expect(server.requests, isNot(contains('GET /rewards/money')));
    });
  });

  group('overview', () {
    const state = (
      loaded: true,
      householdPending: 0,
      requireApproval: false,
      unsettled: null,
    );

    final own = MoneyBook(
      account: const MoneyAccount(
        userId: 1,
        balance: 700,
        currency: 'EUR',
        digits: 2,
      ),
    );

    Widget overview(Session session) => RewardsOverview(
      session: session,
      state: state,
      onRefresh: () async {},
      onPerson: (_) {},
    );

    testWidgets('an admin sees every account; the own card gives way', (
      tester,
    ) async {
      ben();
      await show(
        tester,
        page: overview(_session('admin')),
        overrides: [moneyBookProvider.overrideWithValue(own)],
      );

      expect(find.byKey(const Key('household money')), findsOneWidget);
      expect(find.text('Ben'), findsOneWidget);
      expect(find.byType(MoneyCard), findsNothing);
    });

    testWidgets('signed out, an admin sees the own card and the way to the '
        'administration', (tester) async {
      await show(
        tester,
        page: overview(_session('admin')),
        signIn: false,
        overrides: [moneyBookProvider.overrideWithValue(own)],
      );

      expect(find.byType(MoneyCard), findsOneWidget);
      expect(find.text('Verwaltung anmelden'), findsOneWidget);
    });

    testWidgets('a wall display is told nothing of taking part', (
      tester,
    ) async {
      ben();
      await tester.runAsync(
        () => db
            .into(db.rewardStandings)
            .insert(
              const RewardStandingRow(
                userId: 2,
                name: 'Ben',
                color: '#0A84FF',
                balance: 8,
                position: 0,
              ),
            ),
      );
      await show(
        tester,
        page: overview(_session('member', display: true)),
        signIn: false,
      );

      expect(find.text('Ben'), findsOneWidget);
      expect(
        find.textContaining('nimmst am Punktesystem nicht teil'),
        findsNothing,
      );
    });

    testWidgets('a member sees no card of the household', (tester) async {
      await show(
        tester,
        page: overview(_session('member')),
        signIn: false,
        overrides: [moneyBookProvider.overrideWithValue(own)],
      );

      expect(find.byKey(const Key('household money')), findsNothing);
      expect(find.byType(MoneyCard), findsOneWidget);
    });
  });
}
