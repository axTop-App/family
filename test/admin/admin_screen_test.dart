import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/admin/admin_vault.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/lock/app_lock.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/admin/admin_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/fake_vault.dart';
import '../support/memory_session_store.dart';

/// What the page of the administration shows and does.
void main() {
  late FakeServer server;
  late FakeVault vault;
  late MemorySessionStore store;

  setUpAll(initializeDateFormatting);

  setUp(() {
    server = FakeServer()..role = 'admin';
    vault = FakeVault();
    store = MemorySessionStore(
      Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        account: const Account(
          user: SessionUser(
            id: 1,
            username: 'dev',
            displayName: 'Dev Admin',
            avatarColor: '#FF2D55',
            role: 'admin',
          ),
          modules: {'tasks': 'write'},
        ),
      ),
    );
  });

  Future<void> show(
    WidgetTester tester, {
    String locale = 'de',
    Widget child = const AdminScreen(),
    int? appLock,
  }) async {
    // Room for every entry of the open administration.
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          adminVaultProvider.overrideWithValue(vault),
          appLockAtStartProvider.overrideWithValue(appLock),
        ],
        child: MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: child,
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The timer that locks ends with the page.
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  /// Lets the answers of the server arrive, one after the other, and the
  /// page follow them.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pumpAndSettle();
  }

  Future<void> signIn(
    WidgetTester tester, [
    String password = 'password',
  ]) async {
    await tester.enterText(find.byType(TextField), password);
    await tester.tap(find.widgetWithText(FilledButton, 'Anmelden'));
    await settle(tester);
  }

  group('signing in', () {
    testWidgets('the page says what it is for, whom it signs in and what '
        'the device keeps', (tester) async {
      await show(tester);

      expect(find.text('Verwaltung'), findsOneWidget);
      expect(find.textContaining('Was nur Admins dürfen'), findsOneWidget);
      expect(find.textContaining('verschlüsselt auf diesem Gerät'), findsOne);
      expect(find.text('Konto: dev'), findsOneWidget);
      expect(find.text('Passwort'), findsOneWidget);
      expect(find.text('Jetzt sperren'), findsNothing);
    });

    testWidgets('the password opens it: who, with which rights, until '
        'when', (tester) async {
      await show(tester);

      await signIn(tester);

      // The account of the device, which is the one that signed in.
      expect(find.text('Dev Admin'), findsOneWidget);
      expect(find.text('Mit Admin-Rechten'), findsOneWidget);
      expect(find.textContaining('Offen bis '), findsOneWidget);
      // What every account can do with this sign-in.
      expect(find.text('Mein Profil'), findsOneWidget);
      expect(find.text('Passwort ändern'), findsOneWidget);
      expect(find.text('Zweiter Faktor'), findsOneWidget);
      // What only an admin sets.
      expect(find.text('Bereiche des Haushalts'), findsOneWidget);
      expect(find.text('Reihenfolge der Mitglieder'), findsOneWidget);
      expect(find.text('Feiertage und Ferien'), findsOneWidget);
      expect(find.text('Region und Sprache'), findsOneWidget);
      expect(find.text('Haushaltsoptionen'), findsOneWidget);
      expect(find.text('Ort fürs Wetter'), findsOneWidget);
      expect(find.text('Kalender-Synchronisation'), findsOneWidget);
      expect(find.text('Erinnerungs-Synchronisation'), findsOneWidget);
      expect(find.text('Dokumentenspeicher'), findsOneWidget);
      expect(find.text('DMS'), findsOneWidget);
      expect(find.text('CardDAV Kontakte'), findsOneWidget);
      expect(find.text('Rezeptdienste'), findsOneWidget);
      expect(find.text('Haushaltskanäle'), findsOneWidget);
      expect(find.text('E-Mail (SMTP)'), findsOneWidget);
      expect(find.text('Wandtabletts'), findsOneWidget);
      expect(find.text('Immich'), findsOneWidget);
      expect(find.text('Mitglieder'), findsOneWidget);
      expect(find.text('Zwei-Faktor-Anmeldung'), findsOneWidget);
      expect(find.text('Rollen und Rechte'), findsOneWidget);
      expect(find.text('Vorsorge-Arten'), findsOneWidget);
      expect(find.textContaining('Danach genügt zum Entsperren'), findsOne);
      expect(find.text('Jetzt sperren'), findsOneWidget);
      expect(find.text('Verwaltung abmelden'), findsOneWidget);
      expect(find.text('Passwort'), findsNothing);
      // The system asked before the sign-in was kept, in words.
      expect(vault.prompts.single.title, 'Anmeldung aufbewahren');
      expect(vault.secret, isNotNull);
    });

    testWidgets('an account without the rights of an admin is told what '
        'opens', (tester) async {
      server.role = 'member';
      await show(tester);

      await signIn(tester);

      expect(find.textContaining('Ohne Admin-Rechte'), findsOneWidget);
      expect(find.text('Mit Admin-Rechten'), findsNothing);
      expect(find.text('Bereiche des Haushalts'), findsNothing);
      expect(find.text('Reihenfolge der Mitglieder'), findsNothing);
      expect(find.text('Feiertage und Ferien'), findsNothing);
      expect(find.text('Region und Sprache'), findsNothing);
      expect(find.text('Haushaltsoptionen'), findsNothing);
      expect(find.text('Immich'), findsNothing);
      expect(find.text('Ort fürs Wetter'), findsNothing);
      expect(find.text('Kalender-Synchronisation'), findsNothing);
      expect(find.text('Erinnerungs-Synchronisation'), findsNothing);
      expect(find.text('Dokumentenspeicher'), findsNothing);
      expect(find.text('DMS'), findsNothing);
      expect(find.text('CardDAV Kontakte'), findsNothing);
      expect(find.text('Rezeptdienste'), findsNothing);
      expect(find.text('Haushaltskanäle'), findsNothing);
      expect(find.text('E-Mail (SMTP)'), findsNothing);
      expect(find.text('Wandtabletts'), findsNothing);
      expect(find.text('Mitglieder'), findsNothing);
      expect(find.text('Zwei-Faktor-Anmeldung'), findsNothing);
      expect(find.text('Rollen und Rechte'), findsNothing);
      expect(find.text('Vorsorge-Arten'), findsNothing);
    });

    testWidgets('a wrong password is said in words and the form stays', (
      tester,
    ) async {
      await show(tester);

      await signIn(tester, 'falsch');

      expect(find.text('Das Passwort stimmt nicht.'), findsOneWidget);
      expect(find.text('Passwort'), findsOneWidget);
      // The field is empty again.
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        isEmpty,
      );
    });

    testWidgets('too many tries are said in words', (tester) async {
      server.failures.add((method: 'POST', path: '/auth/login', status: 429));
      await show(tester);

      await signIn(tester);

      expect(find.text('Zu viele Versuche. Warte einen Moment.'), findsOne);
    });

    testWidgets('a server without passwords is said in words', (tester) async {
      server.refusals.add((
        method: 'POST',
        path: '/auth/login',
        status: 403,
        reason: 'password_login_disabled',
      ));
      await show(tester);

      await signIn(tester);

      expect(find.textContaining('mit Passwort abgeschaltet'), findsOneWidget);
    });

    testWidgets('without a connection it says that it needs one', (
      tester,
    ) async {
      server.offline = true;
      await show(tester);

      await signIn(tester);

      expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
      expect(find.text('Passwort'), findsOneWidget);
    });

    testWidgets('nothing is sent without a password', (tester) async {
      await show(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Anmelden'));
      await settle(tester);

      expect(server.requests, isEmpty);
    });
  });

  group('the second factor', () {
    setUp(() => server.secondFactor = true);

    testWidgets('is asked for after the password', (tester) async {
      await show(tester);

      await signIn(tester);

      expect(find.text('Zweiter Faktor'), findsOneWidget);
      expect(find.text('Code'), findsOneWidget);
      expect(find.text('Passwort'), findsNothing);

      await tester.enterText(find.byType(TextField), '000000');
      await tester.tap(find.widgetWithText(FilledButton, 'Anmelden'));
      await settle(tester);
      expect(find.text('Der Code stimmt nicht.'), findsOneWidget);
      expect(find.text('Code'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '123456');
      await tester.tap(find.widgetWithText(FilledButton, 'Anmelden'));
      await settle(tester);
      expect(find.text('Mit Admin-Rechten'), findsOneWidget);
    });

    testWidgets('back leads to the password again', (tester) async {
      await show(tester);
      await signIn(tester);

      await tester.tap(find.text('Zurück'));
      await settle(tester);

      expect(find.text('Passwort'), findsOneWidget);
      expect(find.text('Zweiter Faktor'), findsNothing);
    });
  });

  group('locking and unlocking', () {
    testWidgets('lock now locks, unlocking asks the system and no '
        'password', (tester) async {
      await show(tester);
      await signIn(tester);

      await tester.tap(find.text('Jetzt sperren'));
      await settle(tester);

      expect(find.text('Die Verwaltung ist gesperrt.'), findsOneWidget);
      expect(find.text('Passwort'), findsNothing);
      expect(find.text('Mit Admin-Rechten'), findsNothing);
      expect(find.text('Mein Profil'), findsNothing);
      expect(find.text('Passwort ändern'), findsNothing);
      expect(find.text('Zweiter Faktor'), findsNothing);

      await tester.tap(find.text('Entsperren'));
      await settle(tester);

      expect(find.text('Mit Admin-Rechten'), findsOneWidget);
      expect(vault.prompts.last.title, 'Verwaltung entsperren');
      expect(vault.prompts.last.subtitle, 'Dev Admin');
    });

    testWidgets('a sign-in kept from before is found locked', (tester) async {
      await show(tester);
      await signIn(tester);
      await tester.pumpWidget(const SizedBox());

      await show(tester);

      expect(find.text('Die Verwaltung ist gesperrt.'), findsOneWidget);
      expect(find.text('Entsperren'), findsOneWidget);
    });

    testWidgets('giving up at the system leaves it locked without a '
        'reproach', (tester) async {
      await show(tester);
      await signIn(tester);
      await tester.tap(find.text('Jetzt sperren'));
      await settle(tester);
      vault.fault = VaultFault.canceled;

      await tester.tap(find.text('Entsperren'));
      await settle(tester);

      expect(find.text('Die Verwaltung ist gesperrt.'), findsOneWidget);
      expect(find.textContaining('nicht geklappt'), findsNothing);
    });

    testWidgets('a sign-in the server ended asks for the password and '
        'says why', (tester) async {
      await show(tester);
      await signIn(tester);
      await tester.tap(find.text('Jetzt sperren'));
      await settle(tester);
      server.browserSessions.clear();

      await tester.tap(find.text('Entsperren'));
      await settle(tester);

      expect(find.textContaining('am Server beendet'), findsOneWidget);
      expect(find.text('Passwort'), findsOneWidget);
    });

    testWidgets('changed fingerprints ask for the password and say why', (
      tester,
    ) async {
      await show(tester);
      await signIn(tester);
      await tester.tap(find.text('Jetzt sperren'));
      await settle(tester);
      vault.fault = VaultFault.invalidated;

      await tester.tap(find.text('Entsperren'));
      await settle(tester);

      expect(find.textContaining('haben sich geändert'), findsOneWidget);
      expect(find.text('Passwort'), findsOneWidget);
    });

    testWidgets('without a connection it stays locked and says so', (
      tester,
    ) async {
      await show(tester);
      await signIn(tester);
      await tester.tap(find.text('Jetzt sperren'));
      await settle(tester);
      server.offline = true;

      await tester.tap(find.text('Entsperren'));
      await settle(tester);

      expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
      expect(find.text('Die Verwaltung ist gesperrt.'), findsOneWidget);
    });
  });

  group('signing the administration out', () {
    testWidgets('asks first, ends it on the server and says so', (
      tester,
    ) async {
      await show(tester);
      await signIn(tester);

      await tester.tap(find.text('Verwaltung abmelden'));
      await settle(tester);
      expect(find.text('Verwaltung abmelden?'), findsOneWidget);
      expect(server.browserSessions, hasLength(1));

      await tester.tap(
        find.widgetWithText(FilledButton, 'Verwaltung abmelden'),
      );
      await settle(tester);

      expect(find.text('Verwaltung abgemeldet.'), findsOneWidget);
      expect(find.text('Passwort'), findsOneWidget);
      expect(server.browserSessions, isEmpty);
      expect(vault.secret, isNull);
    });

    testWidgets('can be given up', (tester) async {
      await show(tester);
      await signIn(tester);

      await tester.tap(find.text('Verwaltung abmelden'));
      await settle(tester);
      await tester.tap(find.text('Abbrechen'));
      await settle(tester);

      expect(find.text('Mit Admin-Rechten'), findsOneWidget);
      expect(server.browserSessions, hasLength(1));
    });

    testWidgets('without a connection says that the server did not hear '
        'of it', (tester) async {
      await show(tester);
      await signIn(tester);
      server.offline = true;

      await tester.tap(find.text('Verwaltung abmelden'));
      await settle(tester);
      await tester.tap(
        find.widgetWithText(FilledButton, 'Verwaltung abmelden'),
      );
      await settle(tester);

      expect(find.textContaining('nichts erfahren'), findsOneWidget);
      expect(find.text('Passwort'), findsOneWidget);
      expect(vault.secret, isNull);
    });
  });

  group('a device without a lock', () {
    setUp(() => vault.state = VaultReady.noLock);

    testWidgets('is told that nothing is kept, before and after signing '
        'in', (tester) async {
      await show(tester);
      expect(find.textContaining('keine Gerätesperre'), findsOneWidget);

      await signIn(tester);

      expect(find.textContaining('Danach endet die Anmeldung'), findsOne);
      expect(find.text('Jetzt sperren'), findsNothing);
      expect(find.text('Verwaltung abmelden'), findsOneWidget);
      expect(vault.prompts, isEmpty);
    });
  });

  group('the time an unlocking holds', () {
    testWidgets('is a quarter of an hour until another one is chosen', (
      tester,
    ) async {
      await show(tester);

      final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip));
      expect(chips.map((c) => (c.label as Text).data), [
        '1 Minute',
        '5 Minuten',
        '15 Minuten',
        '30 Minuten',
        '1 Stunde',
      ]);
      expect(
        chips.where((c) => c.selected).map((c) => (c.label as Text).data),
        ['15 Minuten'],
      );

      await tester.ensureVisible(find.text('5 Minuten'));
      await tester.tap(find.text('5 Minuten'));
      await settle(tester);

      expect(store.minutes, 5);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '5 Minuten'))
            .selected,
        isTrue,
      );
    });
  });

  group('only fingerprint or face', () {
    Finder choice() => find.byKey(const Key('admin strict'));
    SwitchListTile tile(WidgetTester tester) =>
        tester.widget<SwitchListTile>(choice());

    testWidgets('is offered off, says what it does, and the system asks '
        'for a fingerprint alone before it goes on', (tester) async {
      await show(tester);

      expect(find.text('Nur Fingerabdruck oder Gesicht'), findsOneWidget);
      expect(
        find.text(
          'Die Gerätesperre (PIN, Muster, Passwort) öffnet die Verwaltung '
          'dann nicht und bestätigt keine Buchung.',
        ),
        findsOneWidget,
      );
      expect(tile(tester).value, isFalse);

      await tester.ensureVisible(choice());
      await tester.tap(choice());
      await settle(tester);

      expect(vault.prompts.single.title, 'Nur Fingerabdruck oder Gesicht');
      expect(vault.prompts.single.subtitle, 'Dev Admin');
      expect(vault.prompts.single.biometricOnly, isTrue);
      expect(tile(tester).value, isTrue);
      expect(store.biometricOnly, isTrue);
    });

    testWidgets('giving up at the system leaves it as it was', (tester) async {
      await show(tester);
      vault.fault = VaultFault.canceled;

      await tester.ensureVisible(choice());
      await tester.tap(choice());
      await settle(tester);

      expect(tile(tester).value, isFalse);
      expect(store.biometricOnly, isFalse);
    });

    testWidgets('without a fingerprint or face it cannot be turned on, and '
        'the page says what is missing', (tester) async {
      vault.enrolled = false;
      await show(tester);

      expect(tile(tester).onChanged, isNull);
      expect(
        find.text(
          'Dafür muss am Gerät ein Fingerabdruck oder ein Gesicht '
          'eingerichtet sein.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('on with no fingerprint left: the page says the way out, '
        'and it goes off once the password opened the administration', (
      tester,
    ) async {
      store.biometricOnly = true;
      vault.enrolled = false;
      await show(tester);

      expect(tile(tester).value, isTrue);
      expect(tile(tester).onChanged, isNull);
      expect(
        find.textContaining('kein Fingerabdruck und kein Gesicht mehr'),
        findsOneWidget,
      );

      await signIn(tester);
      expect(tile(tester).onChanged, isNotNull);
      await tester.ensureVisible(choice());
      await tester.tap(choice());
      await settle(tester);

      expect(tile(tester).value, isFalse);
      expect(store.biometricOnly, isFalse);
    });

    testWidgets('on, the page no longer names the lock of the device: '
        'before signing in, open and locked', (tester) async {
      store.biometricOnly = true;
      await show(tester);
      expect(
        find.textContaining(
          'genügt zum Entsperren dein Fingerabdruck oder '
          'dein Gesicht.',
        ),
        findsOneWidget,
      );

      await signIn(tester);
      expect(
        find.text('Danach genügt zum Entsperren Fingerabdruck oder Gesicht.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Jetzt sperren'));
      await settle(tester);
      expect(
        find.text('Entsperre sie mit Fingerabdruck oder Gesicht.'),
        findsOneWidget,
      );
      expect(find.textContaining('Gerätesperre.'), findsNothing);
      expect(find.textContaining('Sperre dieses Geräts'), findsNothing);
    });

    testWidgets('off, the page names the lock of the device as before', (
      tester,
    ) async {
      await show(tester);
      expect(
        find.textContaining('dein Gesicht oder die Gerätesperre.'),
        findsOneWidget,
      );

      await signIn(tester);
      expect(
        find.text(
          'Danach genügt zum Entsperren Fingerabdruck, Gesicht oder '
          'Gerätesperre.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Jetzt sperren'));
      await settle(tester);
      expect(
        find.text(
          'Entsperre sie mit Fingerabdruck, Gesicht oder der Sperre dieses '
          'Geräts.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a device without a lock is not offered it', (tester) async {
      vault.state = VaultReady.noLock;
      await show(tester);

      expect(choice(), findsNothing);
    });

    testWidgets('with the lock of the app the page says that the '
        'administration asks on its own', (tester) async {
      store.biometricOnly = true;
      await show(tester, appLock: 5);

      expect(
        find.text(
          'Solange die App entsperrt ist. Die Verwaltung fragt selbst nach '
          'Fingerabdruck oder Gesicht und sperrt sich mit der App.',
        ),
        findsOneWidget,
      );
    });
  });

  group('with the lock of the app', () {
    testWidgets('there is no time to choose; it holds as long as the app is '
        'unlocked', (tester) async {
      await show(tester, appLock: 5);

      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.text('Entsperren gilt für'), findsOneWidget);
      expect(find.byKey(const Key('admin hold with app')), findsOneWidget);
      expect(
        find.textContaining('Solange die App entsperrt ist'),
        findsOneWidget,
      );

      await signIn(tester);

      expect(find.text('Offen, bis die App sich sperrt'), findsOneWidget);
      expect(find.textContaining('Offen bis '), findsNothing);
    });

    testWidgets('the line on "More" says it is open until the app locks', (
      tester,
    ) async {
      await show(tester, child: const Scaffold(body: AdminTile()), appLock: 5);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AdminTile)),
      );
      unawaited(
        container
            .read(adminUnlockProvider.notifier)
            .signIn('password', const VaultPrompt(title: 'a', subtitle: 'b')),
      );
      await settle(tester);

      expect(find.text('Offen, bis die App sich sperrt'), findsOneWidget);
    });
  });

  group('the line on "More"', () {
    testWidgets('says where the administration stands', (tester) async {
      await show(tester, child: const Scaffold(body: AdminTile()));
      expect(find.text('Verwaltung'), findsOneWidget);
      expect(find.text('Mit Passwort anmelden'), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AdminTile)),
      );
      const prompt = VaultPrompt(title: 'a', subtitle: 'b');
      final unlock = container.read(adminUnlockProvider.notifier);
      unawaited(unlock.signIn('password', prompt));
      await settle(tester);
      expect(find.textContaining('Offen bis '), findsOneWidget);

      unawaited(unlock.lock());
      await settle(tester);
      expect(find.text('Gesperrt'), findsOneWidget);
    });
  });

  testWidgets('in English', (tester) async {
    await show(tester, locale: 'en');

    expect(find.text('Administration'), findsOneWidget);
    expect(find.text('Account: dev'), findsOneWidget);
    expect(find.text('1 hour'), findsOneWidget);
    expect(find.text('15 minutes'), findsOneWidget);
    expect(find.text('Fingerprint or face only'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'password');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await settle(tester);

    expect(find.text('With admin rights'), findsOneWidget);
    expect(find.text('Lock now'), findsOneWidget);
    expect(find.text('Sign out of administration'), findsOneWidget);
  });
}
