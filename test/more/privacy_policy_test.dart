import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/widgets/privacy_policy.dart';
import 'package:yuvomi_mobile/features/more/more_screen.dart';
import 'package:yuvomi_mobile/features/onboarding/onboarding_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

const _address = 'https://family.axtop.app/datenschutz/';

void main() {
  setUpAll(() => initializeDateFormatting('de'));

  late FakeServer server;
  late AppDatabase db;
  late List<Uri> opened;
  var takes = true;

  setUp(() {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
    opened = [];
    takes = true;
  });

  Future<void> show(
    WidgetTester tester,
    Widget page, {
    bool signedIn = true,
    bool fakeOpener = true,
  }) async {
    tester.view
      ..physicalSize = const Size(800, 3000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            MemorySessionStore(
              signedIn
                  ? Session(
                      server: Uri.parse('https://yuvomi.test'),
                      credential: server.credential,
                      account: const Account(
                        user: SessionUser(
                          id: 2,
                          username: 'ben',
                          displayName: 'Ben',
                          avatarColor: '#34C759',
                        ),
                        modules: {'tasks': 'write'},
                      ),
                    )
                  : null,
            ),
          ),
          databaseProvider.overrideWithValue(db),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
          if (fakeOpener)
            privacyOpenerProvider.overrideWithValue((page) async {
              opened.add(page);
              return takes;
            }),
        ],
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: page,
        ),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      await db.close();
    });
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> tap(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Datenschutz'));
    await tester.tap(find.text('Datenschutz'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('"Mehr" opens the policy in the browser', (tester) async {
    await show(tester, const MoreScreen());
    await tap(tester);
    // The bare address: nothing about the person, household or server.
    expect(opened, [Uri.parse(_address)]);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('it can be read before signing in', (tester) async {
    await show(tester, const OnboardingScreen(), signedIn: false);
    await tap(tester);
    expect(opened, [Uri.parse(_address)]);
    expect(server.requests, isEmpty);
  });

  testWidgets('without a browser the app names the address', (tester) async {
    takes = false;
    await show(tester, const OnboardingScreen(), signedIn: false);
    await tap(tester);
    expect(
      find.text(
        'Hier lässt sich keine Webseite öffnen. Die Datenschutzerklärung '
        'steht unter $_address.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a refusal of the system counts as no browser', (tester) async {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => throw PlatformException(code: 'ACTIVITY_NOT_FOUND'),
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await show(
      tester,
      const OnboardingScreen(),
      signedIn: false,
      fakeOpener: false,
    );
    await tap(tester);
    expect(find.textContaining(_address), findsOneWidget);
  });
}
