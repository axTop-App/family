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

const _onlyHomeAssistant =
    'Dieser Server nutzt die Anmeldung mit Home Assistant. Melde dich im '
    'Browser mit Home Assistant an und erzeuge dort einen Kopplungscode.';
const _onlySso =
    'Dieser Server nutzt Single Sign-on. Melde dich im Browser an und '
    'erzeuge dort einen Kopplungscode.';
const _besideHomeAssistant =
    'Meldest du dich im Browser mit Home Assistant an? Dann nimm den '
    'Kopplungscode.';
const _besideSso =
    'Meldest du dich im Browser mit Single Sign-on an? Dann nimm den '
    'Kopplungscode.';

void main() {
  group('what a server says of its sign-in', () {
    Future<ServerInfo> probe(FakeServer server) => probeServer(
      Uri.parse('https://yuvomi.test'),
      httpClient: server.client,
    );

    test('Home Assistant beside the password', () async {
      final info = await probe(FakeServer()..sso = 'homeassistant');
      expect(info.passwordLoginEnabled, isTrue);
      expect(info.ssoEnabled, isTrue);
      expect(info.ssoHomeAssistant, isTrue);
    });

    test('Home Assistant alone', () async {
      final info = await probe(
        FakeServer()
          ..sso = 'homeassistant'
          ..passwordLogin = false,
      );
      expect(info.passwordLoginEnabled, isFalse);
      expect(info.ssoEnabled, isTrue);
      expect(info.ssoHomeAssistant, isTrue);
    });

    test('another source is plain single sign-on', () async {
      final info = await probe(FakeServer()..sso = 'oidc');
      expect(info.ssoEnabled, isTrue);
      expect(info.ssoHomeAssistant, isFalse);
    });

    test('an older server names no source', () async {
      final info = await probe(FakeServer()..passwordLogin = false);
      expect(info.ssoEnabled, isTrue);
      expect(info.ssoHomeAssistant, isFalse);
    });

    test('none at all', () async {
      final info = await probe(FakeServer());
      expect(info.passwordLoginEnabled, isTrue);
      expect(info.ssoEnabled, isFalse);
      expect(info.ssoHomeAssistant, isFalse);
    });
  });

  group('Anmeldeseite', () {
    late FakeServer server;
    late AppDatabase db;

    setUp(() {
      server = FakeServer();
      db = AppDatabase(NativeDatabase.memory());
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

    final beside = find.byKey(const ValueKey('sign in sso beside'));

    /// The sign-in step at the fake server.
    Future<void> signIn(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(MemorySessionStore()),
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
      await tester.enterText(
        find.byType(TextField).first,
        'https://yuvomi.test',
      );
      await tester.tap(find.text('Verbinden'));
      await settle(tester);
    }

    testWidgets('Home Assistant alone: the notice names it, the code is the '
        'only way in', (tester) async {
      server
        ..sso = 'homeassistant'
        ..passwordLogin = false;
      await signIn(tester);

      expect(find.text(_onlyHomeAssistant), findsOne);
      expect(find.text(_onlySso), findsNothing);
      expect(find.widgetWithText(TextField, 'Benutzername'), findsNothing);
      expect(find.widgetWithText(TextField, 'Kopplungscode'), findsOne);
      expect(beside, findsNothing);
    });

    testWidgets('Home Assistant beside the password: a line under the '
        'password points to the code', (tester) async {
      server.sso = 'homeassistant';
      await signIn(tester);

      expect(find.widgetWithText(TextField, 'Passwort'), findsOne);
      expect(tester.widget<Text>(beside).data, _besideHomeAssistant);
      expect(find.text(_onlyHomeAssistant), findsNothing);
      expect(
        tester.getTopLeft(beside).dy,
        greaterThan(
          tester.getBottomLeft(find.widgetWithText(TextField, 'Passwort')).dy,
        ),
      );

      // Where the code is made stands under its own field already.
      await tester.tap(find.text('Kopplungscode'));
      await settle(tester);
      expect(beside, findsNothing);
      expect(find.widgetWithText(TextField, 'Kopplungscode'), findsOne);
    });

    testWidgets('another source is called single sign-on, beside the '
        'password and alone', (tester) async {
      server.sso = 'oidc';
      await signIn(tester);
      expect(tester.widget<Text>(beside).data, _besideSso);

      await tester.tap(find.text('Anderer Server'));
      await settle(tester);
      server.passwordLogin = false;
      await tester.tap(find.text('Verbinden'));
      await settle(tester);
      expect(find.text(_onlySso), findsOne);
      expect(beside, findsNothing);
    });

    testWidgets('an older server that signs in without passwords names no '
        'source', (tester) async {
      server.passwordLogin = false;
      await signIn(tester);

      expect(find.text(_onlySso), findsOne);
      expect(find.text(_onlyHomeAssistant), findsNothing);
    });

    testWidgets('without single sign-on nothing points to the browser', (
      tester,
    ) async {
      await signIn(tester);

      expect(find.widgetWithText(TextField, 'Passwort'), findsOne);
      expect(beside, findsNothing);
      expect(find.text(_onlySso), findsNothing);
      expect(find.text(_onlyHomeAssistant), findsNothing);
    });
  });
}
