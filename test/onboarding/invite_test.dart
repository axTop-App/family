import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/onboarding/onboarding_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// An invitation belongs in the browser: the app signs in with accounts that
/// exist and makes none itself (Google Play asks an app that does for a way
/// to delete them).
const _notice =
    'Das ist ein Einladungslink. Öffne ihn im Browser und richte dort dein '
    'Konto ein. Danach meldest du dich hier an.';

void main() {
  test('an invitation link is found in what was shared', () {
    expect(
      invitingServer(
        'Hallo Clara, hier dein Zugang: '
        'https://yuvomi.example.org/join?token=abc123. Bis bald!',
      ).toString(),
      'https://yuvomi.example.org',
    );
    expect(
      invitingServer('(http://192.168.1.5:3000/familie/join/?token=f00)')
          .toString(),
      'http://192.168.1.5:3000/familie',
    );

    expect(invitingServer('https://yuvomi.example.org/join'), isNull);
    expect(invitingServer('https://yuvomi.example.org/joint?token=x'), isNull);
    expect(invitingServer('yuvomi.example.org'), isNull);
  });

  group('the sign-in', () {
    late FakeServer server;
    late AppDatabase db;
    late MemorySessionStore store;

    setUp(() {
      server = FakeServer();
      db = AppDatabase(NativeDatabase.memory());
      store = MemorySessionStore();
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
    }

    Future<ProviderContainer> show(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(800, 2400)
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
          ],
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const OnboardingScreen(),
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
        await db.close();
      });
      await settle(tester);
      return ProviderScope.containerOf(
        tester.element(find.byType(OnboardingScreen)),
      );
    }

    String address(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField).first).controller!.text;

    testWidgets('offers no way to make an account', (tester) async {
      await show(tester);

      expect(find.textContaining('Einladung'), findsNothing);
      expect(find.textContaining('Konto'), findsNothing);
      expect(find.text(_notice), findsNothing);
    });

    testWidgets('an invitation link where the address goes is sent to the '
        'browser', (tester) async {
      await show(tester);
      await tester.enterText(
        find.byType(TextField).first,
        'https://yuvomi.test/join?token=f00',
      );
      await tester.tap(find.text('Verbinden'));
      await settle(tester);

      expect(find.text(_notice), findsOneWidget);
      expect(address(tester), 'https://yuvomi.test');
      expect(server.requests, isEmpty);

      // The account is there: on to the sign-in at the same server.
      await tester.tap(find.text('Verbinden'));
      await settle(tester);
      expect(find.text('Benutzername'), findsOneWidget);
      expect(find.text(_notice), findsNothing);
    });

    testWidgets('a shared invitation link says the same and sends nothing', (
      tester,
    ) async {
      final app = await show(tester);
      app
          .read(pendingInviteProvider.notifier)
          .set(Uri.parse('https://yuvomi.test'));
      await settle(tester);

      expect(find.text(_notice), findsOneWidget);
      expect(address(tester), 'https://yuvomi.test');
      expect(server.requests, isEmpty);
      expect(app.read(pendingInviteProvider), isNull);
    });

    testWidgets('a shared invitation link leads back from the sign-in', (
      tester,
    ) async {
      final app = await show(tester);
      await tester.enterText(
        find.byType(TextField).first,
        'https://anders.test',
      );
      await tester.tap(find.text('Verbinden'));
      await settle(tester);
      expect(find.text('Benutzername'), findsOneWidget);

      app
          .read(pendingInviteProvider.notifier)
          .set(Uri.parse('https://yuvomi.test'));
      await settle(tester);

      expect(find.text(_notice), findsOneWidget);
      expect(address(tester), 'https://yuvomi.test');
    });
  });
}
