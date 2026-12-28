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
import 'package:yuvomi_mobile/features/budget/budget_account_form_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_accounts_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 12, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

const _blue = 'var(--chart-series-4)';

/// The colour of an account: one of the seven tones of the web app or
/// none of its own, chosen in the form and shown at the account.
void main() {
  setUpAll(initializeDateFormatting);

  group('Modell', () {
    test('an account reads its colour, and the form sends it', () {
      final account = BudgetAccount.fromJson({
        'id': 1,
        'name': 'Sparbuch',
        'color': _blue,
      })!;
      expect(account.color, _blue);
      final draft = BudgetAccountDraft.of(account);
      expect(draft.color, _blue);
      expect(budgetAccountBody(draft)['color'], _blue);
      // None of its own is sent as such, so that the server clears it.
      final plain = budgetAccountBody(draft.copyWith(color: ''));
      expect(plain.containsKey('color'), isTrue);
      expect(plain['color'], isNull);
      expect(draft.copyWith(color: ''), isNot(draft));
      expect(
        BudgetAccountDraft.of(
          BudgetAccount.fromJson({'id': 2, 'name': 'Giro', 'color': null})!,
        ).color,
        '',
      );
    });

    test('the tones are those of the web app, light and dark, and without '
        'one the tone of the budget', () {
      const light = ColorScheme.light();
      const dark = ColorScheme.dark();
      expect(budgetAccountTones, hasLength(7));
      expect(budgetAccountTones.toSet(), budgetAccountToneValues.keys.toSet());
      expect(budgetAccountTones.first, 'var(--chart-series-2)');
      expect(budgetAccountTone(light, _blue), const Color(0xFF0284C7));
      expect(budgetAccountTone(dark, _blue), const Color(0xFF60A5FA));
      expect(budgetAccountTone(light, null), budgetModuleTone(light));
      expect(budgetAccountTone(dark, ''), budgetModuleTone(dark));
      // A colour from before the tones is what it says.
      expect(budgetAccountTone(light, '#AA3366'), const Color(0xFFAA3366));
      // What nobody knows is the tone of the budget, not an error.
      expect(
        budgetAccountTone(light, 'var(--something)'),
        budgetModuleTone(light),
      );
    });
  });

  group('Seiten', () {
    late FakeServer server;
    late AppDatabase db;
    late SyncEngine engine;
    late ApiClient api;
    late int giro;
    late int sparbuch;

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
      giro = server.addBudgetAccount('Giro', starting: 1000);
      sparbuch = server.addBudgetAccount('Sparbuch', type: 'savings');
      await engine.run();
    });

    tearDown(() {
      chosenAppLanguage = null;
      return db.close();
    });

    Future<GoRouter> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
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
            builder: (context, state) => const BudgetAccountsScreen(),
          ),
          GoRoute(
            path: '/more/budget/accounts/new',
            builder: (context, state) => const BudgetAccountFormScreen(),
          ),
          GoRoute(
            path: '/more/budget/accounts/:id/edit',
            builder: (context, state) => BudgetAccountFormScreen(
              accountId: int.parse(state.pathParameters['id']!),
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
            budgetReaderProvider.overrideWithValue(BudgetReader(api)),
            clockProvider.overrideWith(_FixedClock.new),
            budgetRefreshProvider.overrideWithValue(sync),
            budgetMayWriteProvider.overrideWithValue(true),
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
      return router;
    }

    Map<String, dynamic> account(int id) =>
        server.budgetAccounts.firstWhere((a) => a['id'] == id);

    /// The colour of the symbol of the account [name] in the list.
    Color? symbol(WidgetTester tester, String name) => tester
        .widget<Icon>(
          find.descendant(
            of: find.widgetWithText(ListTile, name),
            matching: find.byType(Icon),
          ),
        )
        .color;

    Future<void> dot(WidgetTester tester, String name) async {
      final finder = find.bySemanticsLabel(name);
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('the form offers the default and the seven tones by name, '
        'and no word of the web app', (tester) async {
      final router = await pump(tester);
      router.push('/more/budget/accounts/$sparbuch/edit');
      await tester.pumpAndSettle();
      expect(find.text('Farbe'), findsOne);
      for (final name in const [
        'Standardfarbe',
        'Türkis',
        'Blau',
        'Violett',
        'Magenta',
        'Orange',
        'Grün',
        'Ocker',
      ]) {
        expect(find.bySemanticsLabel(name), findsOne, reason: name);
      }
      expect(find.textContaining('Web-App'), findsNothing);
    });

    testWidgets('blue chosen is sent as the tone of the web app, and the '
        'account shows it', (tester) async {
      final router = await pump(tester);
      final context = tester.element(find.byType(BudgetAccountsScreen));
      final scheme = Theme.of(context).colorScheme;
      expect(symbol(tester, 'Sparbuch'), budgetModuleTone(scheme));

      router.push('/more/budget/accounts/$sparbuch/edit');
      await tester.pumpAndSettle();
      await dot(tester, 'Blau');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(server.bodies['PUT /budget/accounts/$sparbuch']!['color'], _blue);
      expect(account(sparbuch)['color'], _blue);
      expect(symbol(tester, 'Sparbuch'), budgetAccountTone(scheme, _blue));
      expect(symbol(tester, 'Giro'), budgetModuleTone(scheme));
    });

    testWidgets('the default takes the colour away again', (tester) async {
      account(sparbuch)['color'] = _blue;
      await engine.run(fresh: true);
      final router = await pump(tester);
      router.push('/more/budget/accounts/$sparbuch/edit');
      await tester.pumpAndSettle();
      await dot(tester, 'Standardfarbe');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      final body = server.bodies['PUT /budget/accounts/$sparbuch']!;
      expect(body.containsKey('color'), isTrue);
      expect(body['color'], isNull);
      expect(account(sparbuch)['color'], isNull);
    });

    testWidgets('a colour from before the tones stays a dot of its own and '
        'is kept where only the name changes', (tester) async {
      account(giro)['color'] = '#AA3366';
      await engine.run(fresh: true);
      final router = await pump(tester);
      router.push('/more/budget/accounts/$giro/edit');
      await tester.pumpAndSettle();
      // Seven tones and the one the account has.
      expect(find.bySemanticsLabel('Farbe 8'), findsOne);
      await tester.enterText(find.byType(TextFormField).first, 'Girokonto');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(account(giro)['name'], 'Girokonto');
      expect(account(giro)['color'], '#AA3366');
    });

    testWidgets('a new account is filed with its colour', (tester) async {
      final router = await pump(tester);
      router.push('/more/budget/accounts/new');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Urlaub');
      await dot(tester, 'Grün');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.budgetAccounts.last['name'], 'Urlaub');
      expect(server.budgetAccounts.last['color'], 'var(--chart-series-7)');
    });

    test('the test server takes a tone or a hex colour and no other '
        'variable, as measured', () async {
      final writer = BudgetWriter(
        api: api,
        refresh: () async {},
        refreshRights: () async {},
        sessionEnded: () async {},
      );
      expect(
        await writer.updateAccount(giro, {'color': 'var(--module-budget)'}),
        BudgetWriteFailure.refused,
      );
      expect(await writer.updateAccount(giro, {'color': '#aa3366'}), isNull);
      // Without the field the colour stays; empty clears it.
      expect(await writer.updateAccount(giro, {'name': 'Giro'}), isNull);
      expect(account(giro)['color'], '#aa3366');
      expect(await writer.updateAccount(giro, {'color': ''}), isNull);
      expect(account(giro)['color'], isNull);
    });
  });
}
