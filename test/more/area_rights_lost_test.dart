import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/widgets/area_scaffold.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// When the account loses the right to an area while its page is open.
void main() {
  late FakeServer server;
  late AppDatabase db;

  setUp(() {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
  });

  Account account(String notes) => Account(
    user: const SessionUser(
      id: 2,
      username: 'ben',
      displayName: 'Ben',
      avatarColor: '#34C759',
    ),
    modules: {'notes': notes},
  );

  Future<ProviderContainer> show(WidgetTester tester) async {
    await tester.runAsync(
      () => db.writeMeta(
        AreaStore.readAtKey('notes'),
        DateTime.now().toUtc().toIso8601String(),
      ),
    );
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Start')),
          routes: [
            GoRoute(
              path: 'notes',
              builder: (_, _) => AreaScaffold(
                module: 'notes',
                title: 'Notizen',
                builder: (context) => ListView(
                  children: [
                    TextButton(
                      onPressed: () => context.push('/notes/sub'),
                      child: const Text('Unterseite'),
                    ),
                  ],
                ),
              ),
              routes: [
                GoRoute(
                  path: 'sub',
                  builder: (_, _) => const Scaffold(body: Text('Darüber')),
                ),
              ],
            ),
          ],
        ),
      ],
    );
    final scope = ProviderScope(
      overrides: [
        sessionStoreProvider.overrideWithValue(
          MemorySessionStore(
            Session(
              server: Uri.parse('https://yuvomi.test'),
              credential: server.credential,
              account: account('write'),
            ),
          ),
        ),
        databaseProvider.overrideWithValue(db),
        httpClientFactoryProvider.overrideWithValue(() => server.client),
        reminderNotifierProvider.overrideWithValue(FakeNotifier()),
        backgroundJobsProvider.overrideWithValue(FakeJobs()),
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
    );
    await tester.pumpWidget(scope);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      await db.close();
    });
    await tester.pumpAndSettle();
    router.push('/notes');
    await tester.pumpAndSettle();
    expect(find.text('Notizen'), findsOneWidget);
    return ProviderScope.containerOf(tester.element(find.text('Notizen')));
  }

  Future<void> loseRight(WidgetTester tester, ProviderContainer c) async {
    await tester.runAsync(
      () => c.read(authProvider.notifier).updateAccount(account('none')),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the page of the area closes while it is on top', (tester) async {
    final c = await show(tester);
    await loseRight(tester, c);
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Notizen'), findsNothing);
  });

  testWidgets('a page opened over it stays, and the area then says it is '
      'closed to the account', (tester) async {
    final c = await show(tester);
    await tester.tap(find.text('Unterseite'));
    await tester.pumpAndSettle();
    expect(find.text('Darüber'), findsOneWidget);

    await loseRight(tester, c);
    expect(find.text('Darüber'), findsOneWidget);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.text('Notizen'), findsOneWidget);
    expect(find.text('Kein Zugriff'), findsOneWidget);
  });
}
