import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/documents/document_storage_admin.dart';
import 'package:yuvomi_mobile/features/admin/document_storage_screen.dart';

import 'account_pages.dart';

/// An admin sets where new documents go: WebDAV set up here, Google Drive
/// connected in the web app.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester, {String locale = 'de'}) =>
      app.show(tester, const DocumentStorageScreen(), locale: locale);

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

  Future<void> fillIn(WidgetTester tester) async {
    await tester.ensureVisible(find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await type(tester, 'URL', 'https://dav.example.org/dav');
    await type(tester, 'Benutzername', 'anna');
    await type(tester, 'Passwort', 'geheim');
  }

  testWidgets('the state says where new documents go', (tester) async {
    await show(tester);

    expect(find.text('Dokumentenspeicher'), findsOneWidget);
    expect(find.text('Datenbank'), findsOneWidget);
    expect(find.text('Ausgewähltes Ziel: Lokal'), findsOneWidget);
    expect(find.text('Upload-Ziel'), findsOneWidget);
    expect(
      find.text('Nicht konfiguriert (fehlende .env-Variablen)'),
      findsOneWidget,
    );
    expect(find.textContaining('GOOGLE_DRIVE_CLIENT_ID'), findsOneWidget);
    expect(find.text('Google Drive verbinden'), findsNothing);
    expect(field('Basispfad'), findsOneWidget);
    expect(app.server.requests, contains('GET /documents/storage/config'));
  });

  testWidgets('testing WebDAV says so; a refusal names its class', (
    tester,
  ) async {
    await show(tester);
    await fillIn(tester);
    await tapText(tester, 'Verbindung testen');

    expect(app.server.storageChanges, [
      'test https://dav.example.org/dav password',
    ]);
    expect(find.text('Verbindung erfolgreich'), findsOneWidget);

    app.server.storageRemote = 'HTTP 401';
    await tapText(tester, 'Verbindung testen');
    expect(find.text('Verbindung fehlgeschlagen: HTTP 401'), findsOneWidget);
    // Read anew, the fields stay as typed.
    expect(find.text('https://dav.example.org/dav'), findsOneWidget);
  });

  testWidgets('saved WebDAV is the upload target until another is chosen', (
    tester,
  ) async {
    await show(tester);
    await fillIn(tester);
    await tapText(tester, 'Speichern');

    expect(app.server.storageChanges, [
      'save enabled,url,username,path,password',
    ]);
    expect(find.text('Gespeichert'), findsOneWidget);
    expect(
      find.text('Ein Passwort ist gespeichert. Unverändert lassen.'),
      findsOneWidget,
    );

    // Measured: nobody chose a target yet, so the server takes WebDAV as
    // soon as it is switched on.
    expect(find.text('Ausgewähltes Ziel: WebDAV'), findsOneWidget);

    Future<void> choose(String target) async {
      final list = find.byType(DropdownButtonFormField<StorageBackend>);
      await tester.ensureVisible(list);
      await tester.tap(list);
      await app.settle(tester);
      await tapText(tester, target);
    }

    await choose('Lokal');
    expect(find.text('Ausgewähltes Ziel: Lokal'), findsOneWidget);
    await choose('WebDAV');
    expect(app.server.storageChanges.last, 'save selected_upload_backend');
    // No field typed in before takes the focus back.
    expect(
      tester.testTextInput.hasAnyClients,
      isFalse,
      reason: 'the keyboard stays closed',
    );
    expect(find.text('Ausgewähltes Ziel: WebDAV'), findsOneWidget);
    expect(
      find.text('https://dav.example.org/dav/yuvomi-documents'),
      findsOneWidget,
    );
    expect(find.text('Gespeicherte WebDAV-Dokumente: 0'), findsOneWidget);
  });

  testWidgets('a target not set up cannot be chosen', (tester) async {
    await show(tester);
    await tapText(tester, 'Lokal');

    final items = tester.widgetList<DropdownMenuItem<Object>>(
      find.byWidgetPredicate((w) => w is DropdownMenuItem),
    );
    // The field shows its chosen item too, then the menu its three.
    expect(items.map((item) => item.enabled), [true, true, false, false]);
  });

  testWidgets('a wrong address and an own network are named', (tester) async {
    await show(tester);
    await fillIn(tester);
    await type(tester, 'URL', 'ftp://dav.example.org');
    await tapText(tester, 'Speichern');
    expect(
      find.text(
        'Die URL muss mit http:// oder https:// beginnen und darf keine '
        'Zugangsdaten enthalten.',
      ),
      findsOneWidget,
    );

    await type(tester, 'URL', 'http://192.168.1.5/dav');
    await tapText(tester, 'Verbindung testen');
    expect(find.textContaining('liegt im eigenen Netz'), findsOneWidget);
    expect(app.server.storageChanges, isEmpty);
  });

  testWidgets('with documents on WebDAV a new path asks, then is refused', (
    tester,
  ) async {
    app.server.storeOnWebdav();
    await show(tester);
    expect(find.text('Gespeicherte WebDAV-Dokumente: 1'), findsOneWidget);
    await type(tester, 'Basispfad', 'anders');
    await tapText(tester, 'Speichern');

    expect(
      find.text(
        'Bestehende WebDAV-Dokumente müssen unter der neuen Konfiguration '
        'erreichbar sein. Änderung bestätigen?',
      ),
      findsOneWidget,
    );
    await tapText(tester, 'Speichern');

    expect(
      find.text(
        'Mit diesen Angaben lassen sich die vorhandenen Dokumente nicht '
        'lesen. Es bleibt beim alten Stand.',
      ),
      findsOneWidget,
    );
    expect(app.server.storagePath, 'yuvomi-documents');
  });

  testWidgets('asking can be cancelled; nothing is sent', (tester) async {
    app.server.storeOnWebdav();
    await show(tester);
    await type(tester, 'Benutzername', 'ben');
    await tapText(tester, 'Speichern');
    await tapText(tester, 'Abbrechen');

    expect(app.server.storageChanges, isEmpty);
  });

  testWidgets('with documents on WebDAV the address cannot go', (tester) async {
    app.server.storeOnWebdav();
    await show(tester);
    await type(tester, 'URL', '');
    await tapText(tester, 'Speichern');
    await tapText(tester, 'Speichern');

    expect(find.textContaining('müssen URL, Benutzername'), findsOneWidget);
    expect(app.server.storageUrl, 'https://dav.example.org/dav');
  });

  testWidgets('where the server wants it confirmed, the page asks then', (
    tester,
  ) async {
    app.server.storeOnWebdav(documents: 0);
    await show(tester);
    // Meanwhile somebody stored a document there.
    app.server.storageWebdavDocuments = 1;
    await type(tester, 'Benutzername', 'ben');
    await tapText(tester, 'Speichern');
    expect(find.textContaining('Änderung bestätigen?'), findsOneWidget);
    await tapText(tester, 'Speichern');

    expect(app.server.storageChanges, [
      'save enabled,url,username,path,confirm_existing_access',
    ]);
    expect(app.server.storageUser, 'ben');
    expect(find.text('Gespeichert'), findsOneWidget);
  });

  testWidgets('WebDAV cannot be switched off while it is the target', (
    tester,
  ) async {
    app.server.storeOnWebdav(documents: 0);
    await show(tester);
    await tester.ensureVisible(find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tapText(tester, 'Speichern');

    expect(find.textContaining('solange es das Upload-Ziel ist'), findsOne);
    expect(app.server.storageEnabled, isTrue);
  });

  testWidgets('fields the environment sets are locked and not sent', (
    tester,
  ) async {
    app.server
      ..storageUrl = 'https://env.example.org'
      ..storageFixed = {'url'};
    await show(tester);

    expect(tester.widget<TextField>(field('URL')).enabled, isFalse);
    expect(find.text('Durch Umgebungsvariable gesteuert'), findsOneWidget);
    await type(tester, 'Benutzername', 'anna');
    await tapText(tester, 'Speichern');
    expect(app.server.storageChanges, ['save enabled,username,path']);
  });

  testWidgets('Google Drive is connected in the web app', (tester) async {
    app.server.driveConfigured = true;
    await show(tester);

    expect(find.text('Nicht verbunden'), findsOneWidget);
    await tapText(tester, 'Google Drive verbinden');
    expect(app.opened.single.path, '/settings/modules/documents');

    app.server.driveConnected = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await app.settle(tester);
    expect(find.text('Verbunden'), findsOneWidget);
    expect(find.textContaining('Konto: ada@example.com'), findsOneWidget);
  });

  testWidgets('Drive is tested, and disconnected after asking', (tester) async {
    app.server
      ..driveConfigured = true
      ..driveConnected = true;
    await show(tester);
    // Drive's button comes before the one of WebDAV.
    await tester.ensureVisible(find.text('Verbindung testen').first);
    await tester.tap(find.text('Verbindung testen').first);
    await app.settle(tester);
    expect(app.server.storageChanges, ['drive test']);
    expect(find.text('Verbindung erfolgreich'), findsOneWidget);

    await tapText(tester, 'Verbindung trennen');
    expect(find.text('Google-Drive-Dokumentenspeicher trennen?'), findsOne);
    await tapText(tester, 'Verbindung trennen');

    expect(app.server.storageChanges.last, 'drive disconnect');
    expect(find.text('Google Drive getrennt.'), findsOneWidget);
    expect(find.text('Google Drive verbinden'), findsOneWidget);
  });

  testWidgets('with documents in Drive it cannot be disconnected', (
    tester,
  ) async {
    app.server
      ..driveConfigured = true
      ..driveConnected = true
      ..driveDocuments = 2;
    await show(tester);

    expect(find.textContaining('Wähle ein anderes Ziel'), findsOneWidget);
    final button = find.widgetWithText(TextButton, 'Verbindung trennen');
    expect(tester.widget<TextButton>(button).onPressed, isNull);
  });

  testWidgets('without network the page says so; fields stay', (tester) async {
    await show(tester);
    await fillIn(tester);
    app.server.offline = true;
    await tapText(tester, 'Speichern');

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(find.text('https://dav.example.org/dav'), findsOneWidget);
  });

  testWidgets('in English', (tester) async {
    await show(tester, locale: 'en');

    expect(find.text('Document storage'), findsOneWidget);
    expect(find.text('Upload destination'), findsOneWidget);
    expect(find.text('Test connection'), findsOneWidget);
  });
}
