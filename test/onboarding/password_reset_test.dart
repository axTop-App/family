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

const _token = 'f00dfeedf00dfeedf00dfeed';

void main() {
  test('the token comes from a link or alone', () {
    expect(
      resetTokenOf(
        ' http://10.0.2.2:3056/reset-password?token=0ddf47f40ca3dbe1d15a5287 ',
      ),
      '0ddf47f40ca3dbe1d15a5287',
    );
    expect(
      resetTokenOf('https://x.test/reset-password?a=1&token=ab-c_d'),
      'ab-c_d',
    );
    expect(resetTokenOf(_token), _token);
    expect(resetTokenOf('https://x.test/reset-password'), isNull);
    expect(resetTokenOf('hallo'), isNull);
    expect(resetTokenOf(''), isNull);
  });

  group('Passwort vergessen', () {
    late FakeServer server;
    late AppDatabase db;

    setUp(() {
      server = FakeServer()..resetTokens[_token] = 'ben';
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

    Finder byKey(String key) => find.byKey(ValueKey(key));

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await settle(tester);
    }

    /// The sign-in step at the fake server, with [username] typed.
    Future<void> signIn(WidgetTester tester, {String username = ''}) async {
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
      await tap(tester, find.text('Verbinden'));
      if (username.isNotEmpty) {
        await tester.enterText(
          find.widgetWithText(TextField, 'Benutzername'),
          username,
        );
      }
    }

    String? errorShown(WidgetTester tester, String text) =>
        find.text(text).evaluate().isEmpty ? null : text;

    testWidgets('only where the household offers it', (tester) async {
      server.passwordReset = false;
      await signIn(tester);
      expect(find.text('Anmelden'), findsWidgets);
      expect(byKey('sign in forgot password'), findsNothing);
    });

    testWidgets('a server that does not say offers it, as in the web app', (
      tester,
    ) async {
      server.passwordReset = null;
      await signIn(tester);
      expect(byKey('sign in forgot password'), findsOne);
      expect(find.text('Passwort vergessen?'), findsOne);
    });

    testWidgets('a link is asked for, the one pasted sets the new password; '
        'what the web app checks is checked first', (tester) async {
      server.passwordReset = true;
      await signIn(tester, username: 'ben');
      await tap(tester, byKey('sign in forgot password'));

      expect(find.text('Passwort zurücksetzen'), findsOne);
      final identifier = tester.widget<TextField>(byKey('reset identifier'));
      expect(identifier.controller!.text, 'ben');
      await tap(tester, byKey('reset send'));
      expect(server.resetRequests, ['ben']);
      expect(
        find.text(
          'Falls ein passendes Konto existiert, wurde ein Link zum '
          'Zurücksetzen gesendet.',
        ),
        findsOne,
      );

      await tester.enterText(byKey('reset link'), 'hallo');
      await tap(tester, byKey('reset check'));
      expect(
        errorShown(
          tester,
          'Dieser Link zum Zurücksetzen ist unvollständig - fordere einen '
          'neuen an.',
        ),
        isNotNull,
      );
      expect(byKey('reset password'), findsNothing);

      await tester.enterText(
        byKey('reset link'),
        'https://yuvomi.test/reset-password?token=falsch-falsch-falsch',
      );
      await tap(tester, byKey('reset check'));
      expect(
        find.text(
          'Dieser Link zum Zurücksetzen ist ungültig oder abgelaufen - '
          'fordere einen neuen an.',
        ),
        findsOne,
      );
      expect(byKey('reset password'), findsNothing);

      await tester.enterText(
        byKey('reset link'),
        'https://yuvomi.test/reset-password?token=$_token',
      );
      await tap(tester, byKey('reset check'));
      expect(byKey('reset password'), findsOne);
      expect(find.text('Mindestens 8 Zeichen.'), findsOne);

      await tester.enterText(byKey('reset password'), 'kurz');
      await tester.enterText(byKey('reset confirm'), 'kurz');
      await tap(tester, byKey('reset save'));
      expect(
        find.text('Das Passwort muss mindestens 8 Zeichen lang sein.'),
        findsOne,
      );
      await tester.enterText(byKey('reset password'), 'neues-passwort-1');
      await tester.enterText(byKey('reset confirm'), 'neues-passwort-2');
      await tap(tester, byKey('reset save'));
      expect(find.text('Die Passwörter stimmen nicht überein.'), findsOne);
      expect(server.newPasswords, isEmpty);

      await tester.enterText(byKey('reset confirm'), 'neues-passwort-1');
      await tap(tester, byKey('reset save'));
      expect(server.newPasswords, {'ben': 'neues-passwort-1'});
      expect(
        find.text(
          'Dein Passwort wurde geändert. Du kannst dich jetzt anmelden.',
        ),
        findsOne,
      );
      await tap(tester, byKey('reset back to sign in'));
      expect(find.text('Passwort zurücksetzen'), findsNothing);
      expect(byKey('sign in forgot password'), findsOne);
    });

    testWidgets('a link used meanwhile goes back to the link', (tester) async {
      server.passwordReset = true;
      await signIn(tester);
      await tap(tester, byKey('sign in forgot password'));
      await tester.enterText(byKey('reset link'), _token);
      await tap(tester, byKey('reset check'));
      server.resetTokens.clear();
      await tester.enterText(byKey('reset password'), 'neues-passwort-1');
      await tester.enterText(byKey('reset confirm'), 'neues-passwort-1');
      await tap(tester, byKey('reset save'));
      expect(byKey('reset password'), findsNothing);
      expect(
        find.text(
          'Dieser Link zum Zurücksetzen ist ungültig oder abgelaufen - '
          'fordere einen neuen an.',
        ),
        findsOne,
      );
    });

    testWidgets('nothing typed is said; without network too', (tester) async {
      server.passwordReset = true;
      await signIn(tester);
      await tap(tester, byKey('sign in forgot password'));
      await tap(tester, byKey('reset send'));
      expect(
        find.text('Gib deinen Benutzernamen oder deine E-Mail-Adresse ein.'),
        findsOne,
      );
      expect(server.resetRequests, isEmpty);

      server.offline = true;
      await tester.enterText(byKey('reset identifier'), 'ben');
      await tap(tester, byKey('reset send'));
      expect(find.textContaining('nicht erreichbar'), findsOne);
      expect(find.textContaining('Falls ein passendes Konto'), findsNothing);
    });
  });
}
