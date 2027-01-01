import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/features/admin/email_settings_screen.dart';
import 'package:yuvomi_mobile/features/admin/notification_channels_screen.dart';

import 'account_pages.dart';

/// An admin sets up how the server sends mail, and tries it.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester, {String locale = 'de'}) =>
      app.show(tester, const EmailSettingsScreen(), locale: locale);

  Future<void> tapText(WidgetTester tester, String text) async {
    final found = find.text(text).last;
    await tester.ensureVisible(found);
    await tester.tap(found);
    await app.settle(tester);
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.ensureVisible(field(label));
    await tester.enterText(field(label), text);
    await tester.pump();
  }

  void setUpSmtp() {
    app.server.emailConfig.addAll({
      'host': 'smtp.example.org',
      'port': 2525,
      'secure': 'none',
      'user': 'smtp-user',
      'fromAddress': 'yuvomi@example.org',
      'fromName': 'Familie',
    });
    app.server.emailPassword = 'geheim';
  }

  Map<String, dynamic> lastPut() =>
      app.server.emailChanges.whereType<Map<String, dynamic>>().last;

  testWidgets('without SMTP the page says what is missing', (tester) async {
    await show(tester);

    expect(find.text('E-Mail (SMTP)'), findsOneWidget);
    expect(find.textContaining('Ohne SMTP-Server verschickt'), findsOne);
    expect(find.textContaining('Noch nicht eingerichtet'), findsOne);
    expect(tester.widget<TextField>(field('Port')).controller!.text, '587');
    expect(find.text('STARTTLS'), findsOneWidget);
    expect(
      find.text('Leer lassen, um das gespeicherte Passwort beizubehalten.'),
      findsNothing,
    );
    expect(app.server.requests, contains('GET /email/config'));
  });

  testWidgets('setting it up sends every field once', (tester) async {
    await show(tester);
    await type(tester, 'SMTP-Host', ' smtp.example.org ');
    await type(tester, 'Port', '465');
    await tapText(tester, 'STARTTLS');
    await tapText(tester, 'SSL/TLS');
    await type(tester, 'Benutzername', 'smtp-user');
    await type(tester, 'Passwort', 'geheim');
    await type(tester, 'Absender-Adresse', 'yuvomi@example.org');
    await type(tester, 'Absender-Name', 'Familie');
    await tapText(tester, 'Speichern');

    expect(lastPut(), {
      'host': 'smtp.example.org',
      'port': 465,
      'secure': 'ssl',
      'user': 'smtp-user',
      'pass': 'geheim',
      'fromAddress': 'yuvomi@example.org',
      'fromName': 'Familie',
    });
    expect(find.text('Einstellungen gespeichert.'), findsOneWidget);
    expect(find.textContaining('Eingerichtet'), findsOne);
    expect(tester.widget<TextField>(field('Passwort')).controller!.text, '');
    expect(
      find.text('Leer lassen, um das gespeicherte Passwort beizubehalten.'),
      findsOneWidget,
    );
  });

  testWidgets('a stored password stays where the field is left empty', (
    tester,
  ) async {
    setUpSmtp();
    await show(tester);
    await type(tester, 'Absender-Name', 'Yuvomi Familie');
    await tapText(tester, 'Speichern');

    expect(lastPut().containsKey('pass'), isFalse);
    expect(lastPut()['fromName'], 'Yuvomi Familie');
    expect(app.server.emailPassword, 'geheim');
  });

  testWidgets('a wrong port or sender is named before anything is sent', (
    tester,
  ) async {
    await show(tester);
    await type(tester, 'Port', '70000');
    await tapText(tester, 'Speichern');
    expect(find.text('Bitte einen Port von 1 bis 65535 eingeben.'), findsOne);

    await type(tester, 'Port', '587');
    await type(tester, 'Absender-Adresse', 'yuvomi');
    await tapText(tester, 'Verbindung testen');
    expect(find.text('Bitte eine gültige E-Mail-Adresse eingeben.'), findsOne);
    expect(app.server.emailChanges, isEmpty);
  });

  testWidgets('a field from the environment is locked and not sent', (
    tester,
  ) async {
    setUpSmtp();
    app.server.emailConfig['envControlled'] = {'host': true, 'pass': true};
    await show(tester);

    expect(tester.widget<TextField>(field('SMTP-Host')).enabled, isFalse);
    expect(find.text('Durch Umgebungsvariable gesteuert'), findsNWidgets(2));
    await type(tester, 'Passwort', 'egal');
    await type(tester, 'Benutzername', 'neu');
    await tapText(tester, 'Speichern');
    expect(lastPut().containsKey('host'), isFalse);
    expect(lastPut().containsKey('pass'), isFalse);
    expect(lastPut()['user'], 'neu');
  });

  testWidgets('a test that arrives is said under the button', (tester) async {
    setUpSmtp();
    await show(tester);
    await tapText(tester, 'Verbindung testen');

    expect(find.text('Testmail erfolgreich gesendet.'), findsOneWidget);
    // Nothing changed, so nothing was saved first.
    expect(app.server.emailChanges, ['test']);
  });

  testWidgets('the test saves first what changed', (tester) async {
    setUpSmtp();
    await show(tester);
    await type(tester, 'Port', '587');
    await tapText(tester, 'Verbindung testen');

    expect(app.server.emailChanges.length, 2);
    expect(lastPut()['port'], 587);
    expect(app.server.emailChanges.last, 'test');
    expect(find.text('Testmail erfolgreich gesendet.'), findsOneWidget);
    // Saved, so leaving asks nothing.
    await tester.binding.handlePopRoute();
    await app.settle(tester);
    expect(find.text('Eingaben verwerfen?'), findsNothing);
  });

  testWidgets('a failed test names its reason', (tester) async {
    setUpSmtp();
    await show(tester);
    for (final (reason, text) in [
      ('auth', 'Der Server hat Benutzername oder Passwort abgelehnt.'),
      (
        'connection',
        'Der Server ist unter diesem Host und Port nicht erreichbar.',
      ),
      ('tls', 'Die verschlüsselte Verbindung kam nicht zustande.'),
      ('rejected', 'Der Server hat die Testmail nicht angenommen.'),
      ('mystery', 'Die Testmail konnte nicht gesendet werden.'),
    ]) {
      app.server.emailTestFailure = reason;
      await tapText(tester, 'Verbindung testen');
      expect(find.textContaining(text), findsOneWidget, reason: reason);
    }
  });

  testWidgets('a server that says nothing, or stops, is told apart from one '
      'out of reach', (tester) async {
    setUpSmtp();
    await show(tester);
    app.server.emailTestFailure = 'greeting';
    await tapText(tester, 'Verbindung testen');
    expect(find.textContaining('keine Begrüßung gesendet'), findsOneWidget);
    app.server
      ..emailTestFailure = 'stalled'
      ..emailTestStep = 'RCPT TO';
    await tapText(tester, 'Verbindung testen');
    expect(find.textContaining('beim Schritt RCPT TO nicht'), findsOneWidget);
  });

  testWidgets('a test without SMTP says what to enter first', (tester) async {
    await show(tester);
    await tapText(tester, 'Verbindung testen');

    expect(
      find.text('Trage zuerst SMTP-Host und Absender-Adresse ein.'),
      findsOneWidget,
    );
  });

  testWidgets('without an own address the page leads to the profile', (
    tester,
  ) async {
    setUpSmtp();
    app.server.emailRecipient = false;
    await show(tester);
    await tapText(tester, 'Verbindung testen');

    expect(find.textContaining('und die fehlt noch'), findsOneWidget);
    expect(find.text('Mein Profil öffnen'), findsOneWidget);
  });

  testWidgets('without network nothing is sent and the entries stay', (
    tester,
  ) async {
    setUpSmtp();
    await show(tester);
    app.server.offline = true;
    await type(tester, 'Absender-Name', 'Neu');
    await tapText(tester, 'Speichern');

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(
      tester.widget<TextField>(field('Absender-Name')).controller!.text,
      'Neu',
    );
    await tapText(tester, 'Verbindung testen');
    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(app.server.emailChanges, isEmpty);
  });

  testWidgets('leaving changed entries asks first', (tester) async {
    await show(tester);
    await type(tester, 'SMTP-Host', 'smtp.example.org');

    await tester.binding.handlePopRoute();
    await app.settle(tester);
    expect(find.text('Eingaben verwerfen?'), findsOneWidget);
  });

  testWidgets('the channel form leads to SMTP where mail cannot go out', (
    tester,
  ) async {
    app.server.emailReady = false;
    await app.show(tester, const NotificationChannelsScreen());
    await tapText(tester, 'Kanal hinzufügen');
    await tapText(tester, 'ntfy');
    await tapText(tester, 'E-Mail');

    expect(find.text('SMTP einrichten'), findsOneWidget);
  });

  testWidgets('in English', (tester) async {
    setUpSmtp();
    await show(tester, locale: 'en');

    expect(find.text('Email (SMTP)'), findsOneWidget);
    expect(find.text('Test connection'), findsOneWidget);
    expect(find.text('None'), findsOneWidget);
  });
}
