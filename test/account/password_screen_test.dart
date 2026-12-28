import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/admin/admin_vault.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/features/admin/password_screen.dart';

import 'account_pages.dart';

/// What the page for a new password shows and does.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Finder field(String label) => find.widgetWithText(TextField, label);
  Finder submit() => find.widgetWithText(FilledButton, 'Passwort ändern');

  Future<void> enter(
    WidgetTester tester, {
    String current = 'password',
    String next = 'new-secret-1',
    String? again,
  }) async {
    await tester.enterText(field('Aktuelles Passwort'), current);
    await tester.enterText(field('Neues Passwort'), next);
    await tester.enterText(field('Neues Passwort wiederholen'), again ?? next);
    await tester.pump();
  }

  Future<void> tapSubmit(WidgetTester tester) async {
    await tester.ensureVisible(submit());
    await tester.tap(submit());
    await app.settle(tester);
  }

  const patch = 'PATCH /auth/me/password';

  testWidgets('says what the server does with a new password', (tester) async {
    await app.show(tester, const PasswordScreen());

    expect(find.textContaining('alle anderen Geräte und Browser'), findsOne);
    expect(find.textContaining('Diese App bleibt angemeldet.'), findsOne);
    expect(tester.widgetList<TextField>(find.byType(TextField)), hasLength(3));
    expect(
      tester
          .widgetList<TextField>(find.byType(TextField))
          .every((f) => f.obscureText),
      isTrue,
    );
  });

  testWidgets('an account with passkeys is told that they go with the '
      'password; without any, or on a server that knows none, nothing is '
      'said', (tester) async {
    app.server.passkeys = [
      {
        'id': 1,
        'name': 'Laptop',
        'created_at': '2026-12-01T08:00:00Z',
        'last_used_at': null,
      },
    ];
    await app.show(tester, const PasswordScreen());
    expect(
      find.text(
        'Wenn du dein Passwort änderst, werden alle deine Passkeys entfernt. '
        'Richte sie danach erneut ein.',
      ),
      findsOneWidget,
    );
    expect(app.admin.stage, AdminStage.open);
  });

  testWidgets('no passkeys, no word about them', (tester) async {
    app.server.passkeys = [];
    await app.show(tester, const PasswordScreen());
    expect(find.byKey(const ValueKey('password passkeys')), findsNothing);
    expect(app.server.requests, contains('GET /auth/passkeys'));
  });

  testWidgets('a server before passkeys: no word about them', (tester) async {
    await app.show(tester, const PasswordScreen());
    expect(find.byKey(const ValueKey('password passkeys')), findsNothing);
    expect(find.textContaining('Passkey'), findsNothing);
    // The page works as before.
    await enter(tester);
    await tapSubmit(tester);
    expect(app.server.password, 'new-secret-1');
  });

  testWidgets('a new password keeps the app signed in', (tester) async {
    await app.show(tester, const PasswordScreen());
    final old = app.server.credential;

    await enter(tester);
    await tapSubmit(tester);

    expect(app.server.password, 'new-secret-1');
    expect(app.server.credential, isNot(old));
    expect(
      app.container.read(authProvider).value!.credential,
      app.server.credential,
    );
    expect(app.store.session!.credential, app.server.credential);
    expect(app.left, isTrue);
    expect(find.text('Passwort geändert.'), findsOneWidget);
    expect(app.admin.stage, AdminStage.open);
  });

  testWidgets('empty fields are said at each of them', (tester) async {
    await app.show(tester, const PasswordScreen());

    await tapSubmit(tester);

    expect(find.text('Bitte ausfüllen.'), findsNWidgets(3));
    expect(app.server.requests, isNot(contains(patch)));

    // What is said goes once the field is filled.
    await tester.enterText(field('Aktuelles Passwort'), 'password');
    await tester.pump();
    expect(find.text('Bitte ausfüllen.'), findsNWidgets(2));
  });

  testWidgets('a short password and a different repetition are said and '
      'nothing is sent', (tester) async {
    await app.show(tester, const PasswordScreen());

    await enter(tester, next: '1234567');
    await tapSubmit(tester);

    expect(find.text('Mindestens 8 Zeichen.'), findsOneWidget);

    await enter(tester, again: 'new-secret-2');
    await tapSubmit(tester);

    expect(find.text('Mindestens 8 Zeichen.'), findsNothing);
    expect(find.text('Die Passwörter stimmen nicht überein.'), findsOneWidget);
    expect(app.server.requests, isNot(contains(patch)));
    expect(app.server.password, 'password');
  });

  testWidgets('a wrong current password is said at its field', (tester) async {
    await app.show(tester, const PasswordScreen());
    final old = app.server.credential;

    await enter(tester, current: 'wrong');
    await tapSubmit(tester);

    expect(find.text('Das aktuelle Passwort stimmt nicht.'), findsOneWidget);
    expect(app.server.password, 'password');
    expect(app.server.credential, old);
    expect(app.left, isFalse);

    await tester.enterText(field('Aktuelles Passwort'), 'password');
    await tester.pump();
    expect(find.text('Das aktuelle Passwort stimmt nicht.'), findsNothing);
    await tapSubmit(tester);

    expect(app.server.password, 'new-secret-1');
    expect(app.left, isTrue);
  });

  testWidgets('without a connection it says so and nothing changes', (
    tester,
  ) async {
    await app.show(tester, const PasswordScreen());

    await enter(tester);
    app.server.offline = true;
    await tapSubmit(tester);

    expect(
      find.text('Das geht nur mit Verbindung zum Server.'),
      findsOneWidget,
    );
    expect(app.server.password, 'password');
    expect(app.left, isFalse);
  });

  testWidgets('locked meanwhile, it asks the system first', (tester) async {
    await app.show(tester, const PasswordScreen());

    await enter(tester);
    await app.unlock.lock();
    await tapSubmit(tester);

    expect(app.vault.prompts.single.title, 'Verwaltung entsperren');
    expect(app.server.password, 'new-secret-1');
    expect(
      app.container.read(authProvider).value!.credential,
      app.server.credential,
    );
  });

  testWidgets('who gives up at the system changes nothing', (tester) async {
    await app.show(tester, const PasswordScreen());

    await enter(tester);
    await app.unlock.lock();
    app.vault.fault = VaultFault.canceled;
    await tapSubmit(tester);

    expect(find.text('Die Verwaltung ist gesperrt.'), findsOneWidget);
    expect(app.server.requests, isNot(contains(patch)));
    expect(app.server.password, 'password');
  });

  testWidgets('a device that could not sign in anew is told so and led to '
      'the sign-in', (tester) async {
    await app.show(tester, const PasswordScreen());
    app.server.dropped.add((method: 'POST', path: '/auth/devices'));

    await enter(tester);
    await tapSubmit(tester);

    expect(find.text('Passwort geändert'), findsOneWidget);
    expect(
      find.textContaining('konnte sich danach nicht neu anmelden'),
      findsOneWidget,
    );
    expect(app.server.password, 'new-secret-1');
    // Until the person has read it, the device stays as it is.
    expect(app.container.read(authProvider).value, isNotNull);

    await tester.tap(find.text('Zur Anmeldung'));
    await app.settle(tester);

    expect(app.container.read(authProvider).value, isNull);
    expect(app.container.read(sessionEndedProvider), isTrue);
    expect(app.store.session, isNull);
  });

  testWidgets('in English', (tester) async {
    await app.show(tester, const PasswordScreen(), locale: 'en');

    expect(find.text('Change password'), findsNWidgets(2));
    expect(field('Current password'), findsOneWidget);
    expect(field('New password'), findsOneWidget);
    expect(field('Repeat new password'), findsOneWidget);

    await tester.ensureVisible(
      find.widgetWithText(FilledButton, 'Change password'),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Change password'));
    await app.settle(tester);

    expect(find.text('Please fill in.'), findsNWidgets(3));
  });
}
