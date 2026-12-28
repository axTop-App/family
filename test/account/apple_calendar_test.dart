import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/features/admin/calendar_sync_screen.dart';

import 'account_pages.dart';

/// An admin connects, syncs and disconnects the Apple calendar.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester, {String locale = 'de'}) =>
      app.show(tester, const CalendarSyncScreen(), locale: locale);

  Future<void> tapText(WidgetTester tester, String text) async {
    final found = find.text(text).last;
    await tester.ensureVisible(found);
    await tester.tap(found);
    await app.settle(tester);
  }

  Future<void> type(WidgetTester tester, String label, String text) async {
    final field = find.widgetWithText(TextField, label);
    await tester.ensureVisible(field);
    await tester.enterText(field, text);
    await tester.pump();
  }

  void connected({int events = 2}) {
    app.server
      ..appleConfigured = true
      ..appleConnected = true
      ..appleLastSync = '2026-12-12T08:05:00Z'
      ..appleMirrored = events;
  }

  testWidgets('not connected, the card offers to connect', (tester) async {
    await show(tester);

    expect(find.text('Apple Calendar (iCloud)'), findsOneWidget);
    expect(find.text('Veraltet'), findsOneWidget);
    expect(find.text('Nicht verbunden'), findsOneWidget);
    expect(
      find.text(
        'Die Apple-Synchronisation wird aus Kompatibilitätsgründen weiterhin '
        'unterstützt.',
      ),
      findsOneWidget,
    );
    expect(find.text('Apple Calendar verbinden'), findsOneWidget);
    expect(find.text('Jetzt synchronisieren'), findsNothing);
    expect(find.text('Verbindung trennen'), findsNothing);
  });

  testWidgets('connecting sends the address trimmed, the password as typed', (
    tester,
  ) async {
    await show(tester);
    await tapText(tester, 'Apple Calendar verbinden');

    final url = find.widgetWithText(TextField, 'CalDAV Server-URL');
    expect(
      tester.widget<TextField>(url).controller!.text,
      'https://caldav.icloud.com',
    );
    expect(find.text('Kontoname'), findsNothing);
    expect(find.textContaining('account.apple.com'), findsOneWidget);
    await type(tester, 'CalDAV Server-URL', ' https://caldav.icloud.com ');
    await type(tester, 'Apple-ID (E-Mail)', ' ada@example.com ');
    await type(tester, 'App-spezifisches Passwort', 'abcd-efgh ');
    await tapText(tester, 'Verbinden & testen');

    expect(app.server.bodies['POST /calendar/apple/connect'], {
      'url': 'https://caldav.icloud.com',
      'username': 'ada@example.com',
      'password': 'abcd-efgh ',
    });
    expect(find.text('Apple Calendar verbunden.'), findsOneWidget);
    expect(find.text('Verbunden'), findsOneWidget);
    expect(find.text('Jetzt synchronisieren'), findsOneWidget);
    expect(find.text('Verbindung trennen'), findsOneWidget);
  });

  testWidgets('a refusal of iCloud shows under the form', (tester) async {
    await show(tester);
    await tapText(tester, 'Apple Calendar verbinden');
    await type(tester, 'Apple-ID (E-Mail)', 'ada@example.com');
    await type(tester, 'App-spezifisches Passwort', 'falsch');
    app.server.appleRemote = (reason: 'remote_auth_failed', detail: 'HTTP 401');
    await tapText(tester, 'Verbinden & testen');

    expect(find.text('Verbindung fehlgeschlagen: HTTP 401'), findsOneWidget);
    expect(find.text('Verbinden & testen'), findsOneWidget);
    expect(app.server.appleConnected, isFalse);
  });

  testWidgets('an address without http and empty fields are refused', (
    tester,
  ) async {
    await show(tester);
    await tapText(tester, 'Apple Calendar verbinden');
    await tapText(tester, 'Verbinden & testen');
    expect(find.text('Bitte alle Pflichtfelder ausfüllen.'), findsOneWidget);

    await type(tester, 'CalDAV Server-URL', 'caldav.icloud.com');
    await type(tester, 'Apple-ID (E-Mail)', 'ada@example.com');
    await type(tester, 'App-spezifisches Passwort', 'abcd');
    await tapText(tester, 'Verbinden & testen');

    expect(
      find.text('Die Adresse muss mit http:// oder https:// beginnen.'),
      findsOneWidget,
    );
  });

  testWidgets('no calendars at iCloud is said', (tester) async {
    app.server.appleNoCalendars = true;
    await show(tester);
    await tapText(tester, 'Apple Calendar verbinden');
    await type(tester, 'Apple-ID (E-Mail)', 'ada@example.com');
    await type(tester, 'App-spezifisches Passwort', 'abcd');
    await tapText(tester, 'Verbinden & testen');

    expect(find.textContaining('keine Kalender'), findsOneWidget);
  });

  testWidgets('syncing says so and shows the time', (tester) async {
    connected();
    app.server.appleLastSync = null;
    await show(tester);
    expect(find.text('Verbunden'), findsOneWidget);

    await tapText(tester, 'Jetzt synchronisieren');

    expect(app.server.caldavChanges, ['apple sync']);
    expect(find.text('Apple Calendar synchronisiert.'), findsOneWidget);
    expect(find.textContaining('Verbunden · Zuletzt:'), findsOneWidget);
  });

  testWidgets('a failed sync shows what the foreign server said', (
    tester,
  ) async {
    connected();
    await show(tester);
    app.server.appleRemote = (reason: 'remote_auth_failed', detail: 'HTTP 401');
    await tapText(tester, 'Jetzt synchronisieren');

    expect(find.text('Verbindung fehlgeschlagen: HTTP 401'), findsOneWidget);
    expect(
      find.textContaining('Letzter Lauf: Invalid credentials: PROPFIND'),
      findsOneWidget,
    );
  });

  testWidgets('disconnecting keeps the events, removing them asks first', (
    tester,
  ) async {
    connected();
    await show(tester);
    await tapText(tester, 'Verbindung trennen');
    expect(find.text('Apple Calendar-Verbindung trennen?'), findsOneWidget);
    await tapText(tester, 'Verbindung trennen');
    expect(find.text('Konto trennen und 2 Termine löschen?'), findsOneWidget);
    await tapText(tester, 'Behalten');

    expect(app.server.caldavChanges, ['apple disconnect false']);
    expect(find.text('Apple Calendar getrennt.'), findsOneWidget);
    expect(find.text('Nicht verbunden'), findsOneWidget);
    expect(
      find.text(
        '2 übernommene Termine dieser Verbindung liegen noch in Yuvomi.',
      ),
      findsOneWidget,
    );

    await tapText(tester, 'Übernommene Termine entfernen');
    expect(find.text('2 übernommene Termine löschen?'), findsOneWidget);
    await tapText(tester, 'Löschen');

    expect(app.server.caldavChanges.last, 'apple remove 2');
    expect(find.text('2 Termine entfernt.'), findsOneWidget);
    expect(find.text('Übernommene Termine entfernen'), findsNothing);
  });

  testWidgets('disconnecting can take the events along', (tester) async {
    connected(events: 1);
    await show(tester);
    await tapText(tester, 'Verbindung trennen');
    await tapText(tester, 'Verbindung trennen');
    expect(find.text('Konto trennen und 1 Termin löschen?'), findsOneWidget);
    await tapText(tester, 'Löschen');

    expect(app.server.caldavChanges, ['apple disconnect true']);
    expect(find.text('Übernommene Termine entfernen'), findsNothing);
  });

  testWidgets('without events disconnecting asks only once', (tester) async {
    connected(events: 0);
    await show(tester);
    await tapText(tester, 'Verbindung trennen');
    await tapText(tester, 'Verbindung trennen');

    expect(app.server.caldavChanges, ['apple disconnect false']);
  });

  testWidgets('set up in the server only syncs', (tester) async {
    app.server
      ..appleConfigured = true
      ..appleLastSync = '2026-12-12T08:05:00Z';
    await show(tester);

    expect(find.textContaining('Konfiguriert (via .env) · Zuletzt:'), findsOne);
    expect(find.text('Jetzt synchronisieren'), findsOneWidget);
    expect(find.text('Verbindung trennen'), findsNothing);
    expect(find.text('Apple Calendar verbinden'), findsNothing);
  });

  testWidgets('disconnected meanwhile, a sync says so and reads anew', (
    tester,
  ) async {
    connected();
    await show(tester);
    app.server
      ..appleConfigured = false
      ..appleConnected = false;
    await tapText(tester, 'Jetzt synchronisieren');

    expect(find.text('Es ist kein Apple-Kalender verbunden.'), findsOneWidget);
    expect(find.text('Apple Calendar verbinden'), findsOneWidget);
  });

  testWidgets('without network nothing changes', (tester) async {
    connected();
    await show(tester);
    app.server.offline = true;
    await tapText(tester, 'Jetzt synchronisieren');

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(app.server.caldavChanges, isEmpty);
    expect(find.text('Verbindung trennen'), findsOneWidget);
  });

  testWidgets('in English', (tester) async {
    connected();
    await show(tester, locale: 'en');

    expect(find.text('Apple Calendar (iCloud)'), findsOneWidget);
    expect(find.text('Legacy'), findsOneWidget);
    expect(find.textContaining('Connected · Last:'), findsOneWidget);
    expect(find.text('Disconnect'), findsOneWidget);
  });
}
