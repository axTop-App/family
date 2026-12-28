import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/widgets/area_scaffold.dart';
import 'package:yuvomi_mobile/features/rewards/rewards_widgets.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// Since Nr. 61 the app leads into the web app only where it cannot do a
/// thing itself.
void main() {
  late FakeServer server;
  late AppDatabase db;

  setUp(() {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
  });

  Session session(Map<String, String> modules) => Session(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    account: Account(
      user: const SessionUser(
        id: 2,
        username: 'ben',
        displayName: 'Ben',
        avatarColor: '#34C759',
      ),
      modules: modules,
    ),
  );

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    Map<String, String> modules = const {'notes': 'write'},
  }) async {
    await tester.runAsync(
      () => db.writeMeta(
        AreaStore.readAtKey('notes'),
        DateTime.now().toUtc().toIso8601String(),
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            MemorySessionStore(session(modules)),
          ),
          databaseProvider.overrideWithValue(db),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
        ],
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: child,
        ),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      await db.close();
    });
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
  }

  AreaScaffold area(List<AreaMenuEntry> menu) => AreaScaffold(
    module: 'notes',
    title: 'Notizen',
    menu: menu,
    builder: (context) => const AreaEmpty(
      icon: Icons.note_outlined,
      title: 'Noch keine Notizen',
      description: 'Leer.',
    ),
  );

  testWidgets('an area without entries of its own has no menu, and an empty '
      'area no button', (tester) async {
    await show(tester, area(const []));

    expect(find.text('Noch keine Notizen'), findsOneWidget);
    expect(find.byTooltip('Mehr'), findsNothing);
    expect(find.byType(TextButton), findsNothing);
    expect(find.text('In der Web-App öffnen'), findsNothing);
  });

  testWidgets('the menu of an area holds its own entries and no way into the '
      'web app', (tester) async {
    final tapped = <String>[];
    await show(
      tester,
      area([(label: 'Kategorien', onTap: () => tapped.add('Kategorien'))]),
    );

    await tester.tap(find.byTooltip('Mehr'));
    await tester.pumpAndSettle();
    expect(find.byType(PopupMenuItem<int>), findsOneWidget);
    expect(find.text('In der Web-App öffnen'), findsNothing);
    await tester.tap(find.text('Kategorien'));
    await tester.pumpAndSettle();
    expect(tapped, ['Kategorien']);
  });

  testWidgets('an account that may only read the rewards is told so, without '
      'a way into the web app', (tester) async {
    await show(
      tester,
      Consumer(
        builder: (context, ref, _) => Scaffold(
          body: ListView(
            children: rewardNotices(
              context,
              session: session(const {'rewards': 'read'}),
              state: (
                loaded: true,
                householdPending: 0,
                requireApproval: null,
                unsettled: null,
              ),
              onRefresh: () async {},
            ),
          ),
        ),
      ),
      modules: const {'rewards': 'read'},
    );

    expect(
      find.textContaining('darf die Belohnungen nur lesen'),
      findsOneWidget,
    );
    expect(find.byType(TextButton), findsNothing);
    expect(find.text('In der Web-App öffnen'), findsNothing);
  });
}
