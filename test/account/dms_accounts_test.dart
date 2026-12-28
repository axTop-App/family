import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/features/admin/dms_accounts_screen.dart';

import 'account_pages.dart';

/// An admin connects Paperless-ngx or Papra, tests and removes it.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester, {String locale = 'de'}) =>
      app.show(tester, const DmsAccountsScreen(), locale: locale);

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
    String url = 'https://paperless.example.org',
  }) async {
    await tapText(tester, 'DMS verbinden');
    await type(tester, 'Anzeigename', 'Archiv');
    await type(tester, 'Server-URL', url);
    await type(tester, 'API-Token', 'geheim');
  }

  testWidgets('without an account the page says so', (tester) async {
    await show(tester);

    expect(find.text('DMS'), findsOneWidget);
    expect(find.textContaining('Paperless-ngx oder Papra'), findsOneWidget);
    expect(find.text('Noch keine DMS-Verbindung eingerichtet.'), findsOne);
    expect(app.server.requests, contains('GET /documents/dms/accounts'));
  });

  testWidgets('accounts show address, system and last test, by name', (
    tester,
  ) async {
    app.server
      ..connectDms(name: 'Zuhause', lastCheck: '2026-12-11T08:00:00Z')
      ..connectDms(
        name: 'büro',
        url: 'https://papra.example.org',
        provider: 'papra',
      );
    await show(tester);

    final names = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((tile) => (tile.title! as Text).data)
        .toList();
    expect(names, ['büro', 'Zuhause']);
    expect(find.textContaining('https://papra.example.org\nPapra'), findsOne);
    expect(find.textContaining('Noch nie getestet'), findsOneWidget);
    expect(find.textContaining('Zuletzt getestet: '), findsOneWidget);
    expect(find.textContaining('token'), findsNothing);
  });

  testWidgets('a test says how it went and reads the page anew', (
    tester,
  ) async {
    app.server.connectDms();
    await show(tester);

    await tapText(tester, 'Verbindung testen');
    expect(app.server.dmsChanges, ['test Paperless']);
    expect(find.text('Verbindung erfolgreich.'), findsOneWidget);
    expect(find.textContaining('Zuletzt getestet: '), findsOneWidget);

    app.server.dmsCheck = {'ok': false, 'status': 401};
    await tapText(tester, 'Verbindung testen');
    expect(find.text('Verbindung fehlgeschlagen (401).'), findsOneWidget);

    app.server.dmsCheck = {
      'ok': false,
      'status': 0,
      'error': 'The DMS could not be reached.',
      'reason': 'remote_unreachable',
      'detail': 'ECONNREFUSED',
    };
    await tapText(tester, 'Verbindung testen');
    expect(find.text('Verbindung fehlgeschlagen: ECONNREFUSED'), findsOne);
  });

  testWidgets('removing asks first', (tester) async {
    app.server.connectDms();
    await show(tester);

    await tapText(tester, 'Entfernen');
    expect(find.textContaining('Vorschau'), findsOneWidget);
    expect(find.textContaining('Auch der Download geht verloren'), findsOne);
    await tapText(tester, 'Abbrechen');
    expect(app.server.dmsChanges, isEmpty);

    await tapText(tester, 'Entfernen');
    await tapText(tester, 'Entfernen');
    expect(app.server.dmsChanges, ['remove Paperless']);
    expect(find.text('DMS-Verbindung entfernt.'), findsOneWidget);
    expect(find.text('Noch keine DMS-Verbindung eingerichtet.'), findsOne);
  });

  testWidgets('a removed account gone meanwhile is named', (tester) async {
    app.server.connectDms();
    await show(tester);
    app.server.dmsAccounts.clear();

    await tapText(tester, 'Entfernen');
    await tapText(tester, 'Entfernen');
    expect(find.text('Dieses DMS-Konto gibt es nicht mehr.'), findsOne);
    expect(find.text('Noch keine DMS-Verbindung eingerichtet.'), findsOne);
  });

  testWidgets('connecting Paperless-ngx adds it to the list', (tester) async {
    await show(tester);
    await fillIn(tester);
    expect(field('Organisation-ID'), findsNothing);
    await tapText(tester, 'Hinzufügen');

    expect(app.server.dmsChanges, [
      'add paperless Archiv https://paperless.example.org',
    ]);
    expect(find.text('DMS-Verbindung hinzugefügt.'), findsOneWidget);
    expect(find.text('Archiv'), findsOneWidget);
    expect(app.server.dmsAccounts.single['api_token'], 'geheim');
  });

  testWidgets('Papra asks for the organisation too', (tester) async {
    await show(tester);
    await fillIn(tester, url: 'https://papra.example.org');
    await tapText(tester, 'Paperless-ngx');
    await tapText(tester, 'Papra');
    expect(field('Organisation-ID'), findsOneWidget);

    await tapText(tester, 'Hinzufügen');
    expect(find.text('Bitte alle Pflichtfelder ausfüllen.'), findsOneWidget);
    expect(app.server.dmsChanges, isEmpty);

    await type(tester, 'Organisation-ID', 'org-7');
    await tapText(tester, 'Hinzufügen');
    expect(app.server.dmsChanges, [
      'add papra Archiv https://papra.example.org',
    ]);
    expect(app.server.dmsAccounts.single['org_id'], 'org-7');
    expect(find.textContaining('Papra'), findsWidgets);
  });

  testWidgets('a refusal shows under the form, which stays open', (
    tester,
  ) async {
    app.server.connectDms(name: 'Alt');
    await show(tester);
    await fillIn(tester);
    await tapText(tester, 'Hinzufügen');

    expect(
      find.text('Mit dieser Server-URL ist schon ein DMS verbunden.'),
      findsOneWidget,
    );
    expect(field('Anzeigename'), findsOneWidget);

    await type(tester, 'Server-URL', 'paperless.example.org');
    await tapText(tester, 'Hinzufügen');
    expect(
      find.text('Die Server-URL muss mit http:// oder https:// beginnen.'),
      findsOneWidget,
    );
    expect(app.server.dmsAccounts, hasLength(1));
  });

  testWidgets('leaving a filled form asks first', (tester) async {
    await show(tester);
    await fillIn(tester);
    await tester.binding.handlePopRoute();
    await app.settle(tester);

    expect(find.text('Eingaben verwerfen?'), findsOneWidget);
  });

  testWidgets('without network the page says so; the form stays', (
    tester,
  ) async {
    app.server.connectDms();
    await show(tester);
    await fillIn(tester, url: 'https://zwei.example.org');
    app.server.offline = true;
    await tapText(tester, 'Hinzufügen');

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(find.text('https://zwei.example.org'), findsOneWidget);
    expect(app.server.dmsChanges, isEmpty);
  });

  testWidgets('without network a test or removal says so', (tester) async {
    app.server.connectDms();
    await show(tester);
    app.server.offline = true;

    await tapText(tester, 'Verbindung testen');
    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    await tapText(tester, 'Entfernen');
    await tapText(tester, 'Entfernen');
    expect(app.server.dmsAccounts, hasLength(1));
    expect(find.text('Paperless'), findsOneWidget);
  });

  testWidgets('in English', (tester) async {
    app.server.connectDms();
    await show(tester, locale: 'en');

    expect(find.text('Test connection'), findsOneWidget);
    expect(find.text('Remove'), findsOneWidget);
    expect(find.text('Connect DMS'), findsOneWidget);
  });
}
