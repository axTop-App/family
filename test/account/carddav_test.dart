import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/features/admin/carddav_screen.dart';

import 'account_pages.dart';

/// An admin connects CardDAV address books, picks them and syncs.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester, {String locale = 'de'}) =>
      app.show(tester, const CarddavScreen(), locale: locale);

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

  Future<void> fillIn(
    WidgetTester tester, {
    String url = 'https://dav.example.org/',
    String user = 'anna',
  }) async {
    await tapText(tester, 'CardDAV-Konto hinzufügen');
    await type(tester, 'Kontoname', 'Haus');
    await type(tester, 'CardDAV Server-URL', url);
    await type(tester, 'Benutzername', user);
    await type(tester, 'Passwort', 'geheim');
  }

  CheckboxListTile box(WidgetTester tester, String name) => tester
      .widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, name));

  TextButton button(WidgetTester tester, String label) =>
      tester.widget<TextButton>(
        find.ancestor(of: find.text(label), matching: find.byType(TextButton)),
      );

  testWidgets('without an account the page says so', (tester) async {
    await show(tester);

    expect(find.text('CardDAV Kontakte'), findsOneWidget);
    expect(find.textContaining('Verbinde mehrere CardDAV-Konten'), findsOne);
    expect(
      find.textContaining('Noch keine CardDAV-Konten verbunden'),
      findsOne,
    );
    expect(app.server.requests, contains('GET /contacts/cardav/accounts'));
  });

  testWidgets('an account shows its state and address books', (tester) async {
    app.server.connectCarddav(lastSync: '2026-12-12T08:00:00Z');
    await show(tester);

    expect(
      find.textContaining('Verbunden\nLetzte Synchronisation: '),
      findsOne,
    );
    expect(find.textContaining('https://dav.example.org/ · anna'), findsOne);
    expect(find.text('2 von 2 Adressbüchern aktiv'), findsOneWidget);
    expect(box(tester, 'Kontakte').value, isTrue);
    expect(button(tester, 'Alle aktivieren').onPressed, isNull);
    expect(find.textContaining('geheim'), findsNothing);
  });

  testWidgets('a failed run shows its reason', (tester) async {
    app.server.connectCarddav(
      lastSync: '2026-12-12T08:00:00Z',
      lastError: 'Invalid credentials: HTTP 401',
    );
    await show(tester);

    expect(find.textContaining('Zuletzt mit Fehlern'), findsOneWidget);
    expect(
      find.text('Letzter Lauf: Invalid credentials: HTTP 401'),
      findsOneWidget,
    );
  });

  testWidgets('address books switch one by one and all at once', (
    tester,
  ) async {
    app.server.connectCarddav();
    await show(tester);

    await tapText(tester, 'Verein');
    expect(app.server.carddavChanges, ['Verein false']);
    expect(find.text('Adressbuch deaktiviert'), findsOneWidget);
    expect(box(tester, 'Verein').value, isFalse);
    expect(find.text('1 von 2 Adressbüchern aktiv'), findsOneWidget);

    await tapText(tester, 'Alle deaktivieren');
    expect(app.server.carddavChanges, ['Verein false', 'Kontakte false']);
    expect(find.text('Alle Adressbücher deaktiviert'), findsOneWidget);
    expect(find.textContaining('Kein Adressbuch aktiviert'), findsOneWidget);
    final sync = find.ancestor(
      of: find.text('Jetzt synchronisieren'),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );
    expect(tester.widget<ButtonStyleButton>(sync).onPressed, isNull);

    await tapText(tester, 'Alle aktivieren');
    expect(app.server.carddavChanges.skip(2), ['Kontakte true', 'Verein true']);
    expect(find.text('2 von 2 Adressbüchern aktiv'), findsOneWidget);
  });

  testWidgets('a sync says so; a failed one leaves its reason', (tester) async {
    app.server.connectCarddav();
    await show(tester);
    expect(find.textContaining('Noch nicht synchronisiert'), findsOneWidget);
    expect(find.textContaining('Noch nie synchronisiert'), findsNothing);

    await tapText(tester, 'Jetzt synchronisieren');
    expect(app.server.carddavChanges, ['sync Radicale']);
    expect(find.text('CardDAV-Synchronisation erfolgreich'), findsOneWidget);
    expect(find.textContaining('Verbunden\nLetzte Synchronisation'), findsOne);

    app.server.carddavRemote = 'HTTP 401';
    await tapText(tester, 'Jetzt synchronisieren');
    expect(find.text('CardDAV-Synchronisation fehlgeschlagen'), findsOne);
    expect(find.text('Letzter Lauf: Invalid credentials: HTTP 401'), findsOne);
    expect(find.textContaining('Zuletzt mit Fehlern'), findsOneWidget);
  });

  testWidgets('reading the address books anew says so', (tester) async {
    app.server.connectCarddav();
    await show(tester);

    await tapText(tester, 'Adressbücher aktualisieren');
    expect(app.server.carddavChanges, ['refresh Radicale']);
    expect(find.text('Adressbücher aktualisiert'), findsOneWidget);

    app.server.carddavRemote = 'HTTP 401';
    await tapText(tester, 'Adressbücher aktualisieren');
    expect(
      find.text('Verbindung zum CardDAV-Server fehlgeschlagen'),
      findsOneWidget,
    );
  });

  testWidgets('connecting adds the account with its address books', (
    tester,
  ) async {
    await show(tester);
    await fillIn(tester);
    expect(find.textContaining('verschlüsselt auf deinem Server'), findsOne);
    await tapText(tester, 'Hinzufügen');

    expect(app.server.carddavChanges, ['add Haus']);
    expect(find.text('CardDAV-Konto erfolgreich hinzugefügt'), findsOneWidget);
    expect(find.text('Haus'), findsOneWidget);
    expect(find.text('2 von 2 Adressbüchern aktiv'), findsOneWidget);
    expect(app.server.carddavAccounts.single['password'], 'geheim');
  });

  testWidgets('a refusal of the foreign server shows under the form', (
    tester,
  ) async {
    await show(tester);
    await fillIn(tester);
    app.server.carddavRemote = 'HTTP 401';
    await tapText(tester, 'Hinzufügen');

    expect(find.text('Verbindung fehlgeschlagen: HTTP 401'), findsOneWidget);
    expect(field('Kontoname'), findsOneWidget);
    expect(app.server.carddavAccounts, isEmpty);
  });

  testWidgets('missing fields and a second account are named first', (
    tester,
  ) async {
    app.server.connectCarddav();
    await show(tester);
    await tapText(tester, 'CardDAV-Konto hinzufügen');
    await tapText(tester, 'Hinzufügen');
    expect(find.text('Bitte alle Pflichtfelder ausfüllen.'), findsOneWidget);

    await type(tester, 'Kontoname', 'Haus');
    await type(tester, 'CardDAV Server-URL', ' https://dav.example.org/ ');
    await type(tester, 'Benutzername', 'anna');
    await type(tester, 'Passwort', 'geheim');
    await tapText(tester, 'Hinzufügen');
    expect(
      find.text(
        'Ein Konto mit dieser Adresse und diesem Benutzernamen ist schon '
        'verbunden.',
      ),
      findsOneWidget,
    );
    expect(
      app.server.requests,
      isNot(contains('POST /contacts/cardav/accounts')),
    );
  });

  testWidgets('editing keeps the password unless one is typed', (tester) async {
    app.server.connectCarddav();
    await show(tester);
    await tapText(tester, 'Bearbeiten');

    expect(find.text('CardDAV-Konto bearbeiten'), findsOneWidget);
    expect(find.text('https://dav.example.org/'), findsOneWidget);
    expect(find.textContaining('Leer lassen, um das gespeicherte'), findsOne);
    await type(tester, 'Kontoname', 'Zuhause');
    await tapText(tester, 'Speichern');

    expect(app.server.carddavChanges, ['update Zuhause kept']);
    expect(app.server.carddavAccounts.single['password'], 'geheim');
    expect(find.text('Konto aktualisiert'), findsOneWidget);
    expect(find.text('Zuhause'), findsOneWidget);
  });

  testWidgets('another server needs the password again', (tester) async {
    app.server.connectCarddav();
    await show(tester);
    await tapText(tester, 'Bearbeiten');
    await type(tester, 'CardDAV Server-URL', 'https://anders.example.org/');
    await tapText(tester, 'Speichern');

    expect(
      find.text(
        'Für einen anderen Server oder Benutzernamen braucht es das '
        'Passwort neu.',
      ),
      findsOneWidget,
    );
    await type(tester, 'Passwort', 'neu');
    await tapText(tester, 'Speichern');
    expect(app.server.carddavChanges, ['update Radicale password']);
    expect(app.server.carddavAccounts.single['password'], 'neu');
  });

  testWidgets('disconnecting asks first; the contacts stay', (tester) async {
    app.server.connectCarddav();
    await show(tester);

    await tapText(tester, 'Verbindung trennen');
    expect(find.text('„Radicale“ trennen?'), findsOneWidget);
    expect(find.textContaining('Kontakte bleiben erhalten'), findsOneWidget);
    await tapText(tester, 'Abbrechen');
    expect(app.server.carddavChanges, isEmpty);

    await tapText(tester, 'Verbindung trennen');
    await tapText(tester, 'Verbindung trennen');
    expect(app.server.carddavChanges, ['remove Radicale']);
    expect(find.text('CardDAV-Konto entfernt'), findsOneWidget);
    expect(
      find.textContaining('Noch keine CardDAV-Konten verbunden'),
      findsOne,
    );
  });

  testWidgets('an account gone meanwhile is named', (tester) async {
    app.server.connectCarddav();
    await show(tester);
    app.server.carddavAccounts.clear();

    await tapText(tester, 'Jetzt synchronisieren');
    expect(find.text('Dieses Konto gibt es nicht mehr.'), findsOneWidget);
    expect(
      find.textContaining('Noch keine CardDAV-Konten verbunden'),
      findsOne,
    );
  });

  testWidgets('without network nothing changes and the page says so', (
    tester,
  ) async {
    app.server.connectCarddav();
    await show(tester);
    app.server.offline = true;

    await tapText(tester, 'Verein');
    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(box(tester, 'Verein').value, isTrue);

    await fillIn(tester, url: 'https://zwei.example.org/');
    await tapText(tester, 'Hinzufügen');
    // Under the form, and still in the bar from the page.
    expect(
      find.descendant(
        of: find.byType(ListView),
        matching: find.text('Das geht nur mit Verbindung zum Server.'),
      ),
      findsOne,
    );
    expect(find.text('https://zwei.example.org/'), findsOneWidget);
    expect(app.server.carddavChanges, isEmpty);
  });

  testWidgets('in English', (tester) async {
    app.server.connectCarddav();
    await show(tester, locale: 'en');

    expect(find.text('Sync now'), findsOneWidget);
    expect(find.text('2 of 2 address books active'), findsOneWidget);
  });
}
