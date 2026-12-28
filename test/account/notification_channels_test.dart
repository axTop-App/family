import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/notifications/notification_channels.dart';
import 'package:yuvomi_mobile/features/admin/notification_channels_screen.dart';

import 'account_pages.dart';

/// An admin sets up the channels the server sends reminders through.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester, {String locale = 'de'}) =>
      app.show(tester, const NotificationChannelsScreen(), locale: locale);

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

  Future<void> pick(WidgetTester tester, String now, String then) async {
    await tapText(tester, now);
    await tapText(tester, then);
  }

  /// What the form says under itself, not in a snack bar.
  Finder below(String text) =>
      find.descendant(of: find.byType(ListView), matching: find.text(text));

  Map<String, dynamic> lastBody() {
    final line = app.server.channelChanges.last;
    return jsonDecode(line.substring(line.indexOf('{')))
        as Map<String, dynamic>;
  }

  testWidgets('without a channel the page says so', (tester) async {
    await show(tester);

    expect(find.text('Haushaltskanäle'), findsOneWidget);
    expect(find.textContaining('zusätzlich hinaus'), findsOneWidget);
    expect(find.text('Noch keine Haushaltskanäle eingerichtet.'), findsOne);
    expect(app.server.requests, contains('GET /notifications/channels'));
  });

  testWidgets('a channel shows state, service, target and its last test', (
    tester,
  ) async {
    app.server
      ..connectChannel(lastSuccessAt: '2026-12-12T08:00:00Z')
      ..connectChannel(
        name: 'Gotify',
        provider: 'gotify',
        config: {'baseUrl': 'https://gotify.example.org', 'priority': 5},
        secrets: {'appToken': 'x'},
        enabled: false,
        lastError: 'Gotify authentication failed.',
      )
      ..connectChannel(
        name: 'Annas Kanal',
        provider: 'email',
        config: {'toAddress': 'anna@example.org'},
        scope: 'user',
      );
    await show(tester);

    expect(
      find.textContaining(
        'Aktiv · ntfy\nhttps://ntfy.example.org/familie\n'
        'Zuletzt erfolgreich: ',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('Deaktiviert · Gotify\nhttps://gotify.example.org'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Letzter Versuch fehlgeschlagen ('),
      findsOneWidget,
    );
    expect(find.textContaining('Anmeldung abgelehnt'), findsOneWidget);
    expect(find.textContaining('authentication'), findsNothing);
    expect(
      find.textContaining(
        'Aktiv · E-Mail · Persönlicher Kanal\n'
        'anna@example.org\nNoch nie getestet',
      ),
      findsOneWidget,
    );
    // Three cards, but only two may be changed.
    expect(find.text('Test senden'), findsNWidgets(3));
    expect(find.text('Kanal bearbeiten'), findsNWidgets(2));
    expect(find.text('Löschen'), findsNWidgets(3));
  });

  testWidgets('adding ntfy with a token sends it once', (tester) async {
    await show(tester);
    await tapText(tester, 'Kanal hinzufügen');
    await type(tester, 'Name', 'Handy');
    await type(tester, 'Basis-URL', 'https://ntfy.example.org');
    await type(tester, 'ntfy Topic', 'familie');
    await pick(tester, 'Keine', 'Bearer-Token');
    await tapText(tester, 'Speichern');
    expect(below('Bitte das Token eingeben.'), findsOneWidget);
    expect(app.server.channelChanges, isEmpty);

    await type(tester, 'ntfy Token', 'tk_1');
    await pick(tester, 'default', 'high');
    await tapText(tester, 'Speichern');
    expect(app.server.channelChanges, ['add ntfy Handy']);
    final saved = app.server.notificationChannels.single;
    expect(saved['config'], {
      'baseUrl': 'https://ntfy.example.org',
      'topic': 'familie',
      'priority': 'high',
      'authType': 'token',
    });
    expect(saved['secrets'], {'token': 'tk_1'});
    expect(find.text('Kanal gespeichert.'), findsOneWidget);
    expect(find.text('Handy'), findsOneWidget);
  });

  testWidgets('the form says what is missing before it sends', (tester) async {
    await show(tester);
    await tapText(tester, 'Kanal hinzufügen');
    await tapText(tester, 'Speichern');
    expect(below('Bitte einen Namen eingeben.'), findsOneWidget);

    await type(tester, 'Name', 'Hook');
    await pick(tester, 'ntfy', 'Webhook');
    await type(tester, 'Webhook-URL', 'ftp://example.org');
    await tapText(tester, 'Speichern');
    expect(below('Die URL muss mit http:// oder https:// beginnen.'), findsOne);

    await type(tester, 'Webhook-URL', 'https://example.org/hooks/x');
    await type(tester, 'Payload-Vorlage (optional)', '{"t": {{title}}}');
    await tapText(tester, 'Speichern');
    expect(
      below(
        'Mit Beispielwerten eingesetzt ergibt die Vorlage kein gültiges JSON.',
      ),
      findsOne,
    );

    await type(tester, 'Payload-Vorlage (optional)', '{"t": "{{foo}}"}');
    await tapText(tester, 'Speichern');
    expect(
      below(
        'Die Vorlage kennt nur diese Platzhalter: '
        '{{title}}, {{body}}, {{url}}, {{tag}}.',
      ),
      findsOne,
    );
    expect(app.server.channelChanges, isEmpty);

    await type(tester, 'Payload-Vorlage (optional)', '{"t": "{{title}}"}');
    await tapText(tester, 'Speichern');
    expect(app.server.channelChanges, ['add webhook Hook']);
  });

  testWidgets('mail without SMTP says so; one address only', (tester) async {
    app.server.emailReady = false;
    await show(tester);
    await tapText(tester, 'Kanal hinzufügen');
    await type(tester, 'Name', 'Mail');
    await pick(tester, 'ntfy', 'E-Mail');

    expect(find.textContaining('SMTP ist noch nicht eingerichtet'), findsOne);
    await type(tester, 'Empfängeradresse', 'a@b.de, c@d.de');
    await tapText(tester, 'Speichern');
    expect(below('Bitte eine gültige E-Mail-Adresse eingeben.'), findsOne);
  });

  testWidgets('a private address is refused with the switch named', (
    tester,
  ) async {
    await show(tester);
    await tapText(tester, 'Kanal hinzufügen');
    await type(tester, 'Name', 'Handy');
    await type(tester, 'Basis-URL', 'http://192.168.1.5');
    await type(tester, 'ntfy Topic', 'familie');
    await tapText(tester, 'Speichern');

    expect(
      below(
        'Die Adresse liegt in einem privaten Netz. Das lässt der Server nur '
        'zu, wenn dort NOTIFICATION_ALLOW_PRIVATE_NETWORK=true gesetzt ist.',
      ),
      findsOne,
    );
    expect(app.left, isFalse);
  });

  testWidgets('a server from 2.98 names that refusal; the page says the same', (
    tester,
  ) async {
    app.server.channelRefusalsNamed = true;
    await show(tester);
    await tapText(tester, 'Kanal hinzufügen');
    await type(tester, 'Name', 'Handy');
    await type(tester, 'Basis-URL', 'http://192.168.1.5');
    await type(tester, 'ntfy Topic', 'familie');
    await tapText(tester, 'Speichern');

    expect(
      below(
        'Die Adresse liegt in einem privaten Netz. Das lässt der Server nur '
        'zu, wenn dort NOTIFICATION_ALLOW_PRIVATE_NETWORK=true gesetzt ist.',
      ),
      findsOne,
    );
    expect(app.left, isFalse);
  });

  testWidgets('a test that meets a private address says so, not "failed"', (
    tester,
  ) async {
    app.server
      ..connectChannel()
      ..channelRefusalsNamed = true
      ..channelTestPrivate = true;
    await show(tester);

    await tapText(tester, 'Test senden');
    expect(
      find.text(
        'Die Adresse liegt in einem privaten Netz. Das lässt der Server nur '
        'zu, wenn dort NOTIFICATION_ALLOW_PRIVATE_NETWORK=true gesetzt ist.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Test fehlgeschlagen'), findsNothing);
  });

  testWidgets('changing keeps a token left empty; the service stays', (
    tester,
  ) async {
    app.server.connectChannel(
      name: 'Gotify',
      provider: 'gotify',
      config: {'baseUrl': 'https://gotify.example.org', 'priority': 5},
      secrets: {'appToken': 'alt'},
    );
    await show(tester);
    await tapText(tester, 'Kanal bearbeiten');

    expect(find.byType(DropdownButtonFormField<ChannelService>), findsNothing);
    expect(find.widgetWithText(InputDecorator, 'Gotify'), findsWidgets);
    expect(find.text('Leer lassen, um das Secret beizubehalten'), findsOne);
    await type(tester, 'Name', 'Gotify Küche');
    await tapText(tester, 'Speichern');

    expect(lastBody().containsKey('secrets'), isFalse);
    expect(lastBody().containsKey('provider'), isFalse);
    final saved = app.server.notificationChannels.single;
    expect(saved['name'], 'Gotify Küche');
    expect(saved['secrets'], {'appToken': 'alt'});
  });

  testWidgets('a test that arrives is said', (tester) async {
    app.server.connectChannel();
    await show(tester);

    await tapText(tester, 'Test senden');
    expect(app.server.channelChanges, ['test Handy']);
    expect(find.text('Testbenachrichtigung gesendet.'), findsOneWidget);
    expect(find.textContaining('Zuletzt erfolgreich: '), findsOneWidget);
  });

  testWidgets('a failed test names its reason, not "offline"', (tester) async {
    app.server
      ..connectChannel()
      ..channelTestError = 'ECONNREFUSED';
    await show(tester);

    await tapText(tester, 'Test senden');
    expect(
      find.text(
        'Test fehlgeschlagen: Der Dienst ist nicht erreichbar (ECONNREFUSED).',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Letzter Versuch fehlgeschlagen'), findsOne);

    app.server.channelTestError = 'ntfy returned HTTP 507';
    await tapText(tester, 'Test senden');
    expect(
      find.text('Test fehlgeschlagen: Der Dienst antwortete mit HTTP 507.'),
      findsOneWidget,
    );
  });

  testWidgets('switching off and on is one tap', (tester) async {
    app.server.connectChannel();
    await show(tester);

    await tapText(tester, 'Deaktivieren');
    expect(lastBody(), {'enabled': false});
    expect(find.textContaining('Deaktiviert · ntfy'), findsOneWidget);
    await tapText(tester, 'Aktivieren');
    expect(lastBody(), {'enabled': true});
  });

  testWidgets('deleting asks first', (tester) async {
    app.server.connectChannel();
    await show(tester);

    await tapText(tester, 'Löschen');
    expect(find.text('Diesen Benachrichtigungskanal löschen?'), findsOne);
    expect(find.textContaining('auch keine dringende'), findsOneWidget);
    await tapText(tester, 'Abbrechen');
    expect(app.server.channelChanges, isEmpty);

    await tapText(tester, 'Löschen');
    await tapText(tester, 'Löschen');
    expect(app.server.channelChanges, ['delete Handy']);
    expect(find.text('Kanal gelöscht.'), findsOneWidget);
    expect(find.text('Noch keine Haushaltskanäle eingerichtet.'), findsOne);
  });

  testWidgets('a channel gone meanwhile is named', (tester) async {
    app.server.connectChannel();
    await show(tester);
    app.server.notificationChannels.clear();

    await tapText(tester, 'Test senden');
    expect(find.text('Diesen Kanal gibt es nicht mehr.'), findsOneWidget);
    expect(find.text('Noch keine Haushaltskanäle eingerichtet.'), findsOne);
  });

  testWidgets('without network nothing changes and the page says so', (
    tester,
  ) async {
    app.server.connectChannel();
    await show(tester);
    app.server.offline = true;

    await tapText(tester, 'Test senden');
    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    await tapText(tester, 'Deaktivieren');
    expect(find.text('Deaktivieren'), findsOneWidget);
    expect(app.server.channelChanges, isEmpty);
  });

  testWidgets('leaving a filled form asks first', (tester) async {
    await show(tester);
    await tapText(tester, 'Kanal hinzufügen');
    await type(tester, 'Name', 'Halb');

    await tester.binding.handlePopRoute();
    await app.settle(tester);
    expect(find.text('Eingaben verwerfen?'), findsOneWidget);
  });

  testWidgets('in English', (tester) async {
    app.server.connectChannel();
    await show(tester, locale: 'en');

    expect(find.text('Household channels'), findsOneWidget);
    expect(find.text('Send test'), findsOneWidget);
  });
}
