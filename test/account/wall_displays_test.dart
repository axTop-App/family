import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/features/admin/wall_displays_screen.dart';

import 'account_pages.dart';

/// An admin sets up the tablets on the wall.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester, {String locale = 'de'}) =>
      app.show(tester, const WallDisplaysScreen(), locale: locale);

  Future<void> tapText(WidgetTester tester, String text) async {
    final found = find.text(text).last;
    await tester.ensureVisible(found);
    await tester.tap(found);
    await app.settle(tester);
  }

  /// Confirms the question the page asked.
  Future<void> confirm(WidgetTester tester, String button) async {
    await tester.tap(
      find
          .descendant(of: find.byType(AlertDialog), matching: find.text(button))
          .last,
    );
    await app.settle(tester);
  }

  void pairedKitchen() => app.server.connectWallDisplay(
    devices: [
      (
        label: 'Flur-Tablet',
        revoked: false,
        lastSeenAt: '2026-12-12T08:30:00Z',
      ),
      (label: '', revoked: true, lastSeenAt: null),
    ],
  );

  testWidgets('without a tablet the page explains and says so', (tester) async {
    await show(tester);

    expect(find.text('Wandtabletts'), findsOneWidget);
    expect(find.textContaining('eigenes Konto'), findsOneWidget);
    expect(
      find.text('Es zeigt Kalender, Aufgaben, Belohnungen und Wetter.'),
      findsOneWidget,
    );
    // In the explanation and in the note under the address.
    expect(find.textContaining('/pair'), findsWidgets);
    expect(find.text('Noch kein Wandtablett angelegt.'), findsOneWidget);
    expect(app.server.requests, contains('GET /displays'));
  });

  testWidgets('a tablet shows whether it is paired and its devices', (
    tester,
  ) async {
    pairedKitchen();
    app.server.connectWallDisplay(name: 'Flur');
    await show(tester);

    expect(find.text('Küche'), findsOneWidget);
    expect(find.text('Gekoppelt'), findsOneWidget);
    expect(find.text('Noch nicht gekoppelt'), findsOneWidget);
    expect(find.text('Flur-Tablet'), findsOneWidget);
    expect(find.textContaining('Zuletzt gesehen:'), findsOneWidget);
    expect(find.text('Unbenanntes Gerät'), findsOneWidget);
    expect(find.textContaining('Widerrufen:'), findsOneWidget);
    expect(find.text('Widerrufen'), findsOneWidget);
    expect(find.text('Entfernen'), findsOneWidget);
  });

  testWidgets('creating asks for a name and shows the new tablet', (
    tester,
  ) async {
    await show(tester);
    await tapText(tester, 'Wandtablett anlegen');
    expect(find.textContaining('Zum Beispiel „Küche“'), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' Küche ');
    await confirm(tester, 'Wandtablett anlegen');

    expect(app.server.wallDisplayChanges, ['create Küche']);
    expect(find.textContaining('„Küche“ angelegt.'), findsOneWidget);
    expect(find.text('Noch nicht gekoppelt'), findsOneWidget);
  });

  testWidgets('a pairing code is shown once, grouped, with the address', (
    tester,
  ) async {
    app.server.connectWallDisplay();
    await show(tester);
    await tapText(tester, 'Kopplungscode erzeugen');

    expect(find.text('GC3R4 JCVE6'), findsOneWidget);
    expect(find.textContaining('15 Minuten gültig'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.textContaining('://'),
      ),
      findsOneWidget,
    );
    await tapText(tester, 'Kopieren');
    expect(find.text('Kopiert'), findsOneWidget);

    // The tablet pairs while the code is shown.
    (app.server.wallDisplays.single['devices'] as List).add({
      'id': 7,
      'label': 'Flur-Tablet',
      'last_seen_at': '2026-12-12T14:10:00Z',
      'revoked_at': null,
    });
    await tapText(tester, 'Schließen');
    expect(find.text('GC3R4 JCVE6'), findsNothing);
    expect(app.server.wallDisplayChanges, ['code Küche']);
    expect(find.text('Gekoppelt'), findsOneWidget);
    expect(find.text('Flur-Tablet'), findsOneWidget);
  });

  testWidgets('revoking asks first; a revoked device can be removed', (
    tester,
  ) async {
    pairedKitchen();
    await show(tester);
    await tapText(tester, 'Widerrufen');
    expect(find.text('Zugang dieses Geräts beenden?'), findsOneWidget);
    await confirm(tester, 'Widerrufen');

    expect(app.server.wallDisplayChanges, ['revoke Flur-Tablet']);
    expect(find.text('Zugang des Geräts beendet.'), findsOneWidget);
    expect(find.text('Noch nicht gekoppelt'), findsOneWidget);
    expect(find.text('Entfernen'), findsNWidgets(2));

    await tester.tap(find.text('Entfernen').first);
    await app.settle(tester);
    expect(find.text('Eintrag dieses Geräts entfernen?'), findsOneWidget);
    await confirm(tester, 'Entfernen');
    expect(app.server.wallDisplayChanges.last, 'remove Flur-Tablet');
    expect(find.text('Flur-Tablet'), findsNothing);
  });

  testWidgets('a device paired meanwhile is not removed', (tester) async {
    final display = app.server.connectWallDisplay(
      devices: [(label: 'Alt', revoked: true, lastSeenAt: null)],
    );
    await show(tester);
    // Paired again on the server since the page was read.
    ((display['devices'] as List).first as Map)['revoked_at'] = null;
    await tapText(tester, 'Entfernen');
    await confirm(tester, 'Entfernen');

    expect(
      find.text('Dieses Gerät ist noch gekoppelt. Widerrufe es zuerst.'),
      findsOneWidget,
    );
  });

  testWidgets('the screensaver is one switch', (tester) async {
    app.server.connectWallDisplay();
    await show(tester);
    await tapText(tester, 'Foto-Bildschirmschoner zeigen');

    expect(app.server.wallDisplayChanges, [
      'patch Küche {"show_screensaver":true}',
    ]);
    expect(find.text('Küche zeigt den Foto-Bildschirmschoner.'), findsOne);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );
  });

  testWidgets('settings start from the defaults and save all five', (
    tester,
  ) async {
    app.server.connectWallDisplay();
    await show(tester);
    await tapText(tester, 'Geräte-Einstellungen');

    expect(find.textContaining('Hier noch nicht gespeichert'), findsOne);
    expect(find.text('22 Uhr'), findsOneWidget);
    expect(find.text('6 Uhr'), findsOneWidget);
    expect(find.text('5 Minuten'), findsOneWidget);

    await tapText(tester, '5 Minuten');
    await tapText(tester, '10 Minuten');
    await tapText(tester, 'Foto füllt den Bildschirm');
    await tapText(tester, 'Speichern');

    expect(
      app.server.wallDisplayChanges.single,
      'patch Küche {"device_settings":{"night_from":22,"night_until":6,'
      '"idle_seconds":600,"show_clock":true,"cover_photo":true}}',
    );
    expect(find.text('„Küche“ gespeichert.'), findsOneWidget);
  });

  testWidgets('never, and only in the night hours', (tester) async {
    app.server.connectWallDisplay();
    await show(tester);
    await tapText(tester, 'Geräte-Einstellungen');
    await tapText(tester, '5 Minuten');
    await tester.tap(find.text('Nie').last);
    await app.settle(tester);
    await tapText(tester, 'Nur in den Nachtstunden starten');
    await tapText(tester, 'Speichern');

    expect(
      app.server.wallDisplayChanges.single,
      'patch Küche {"device_settings":{"night_from":22,"night_until":6,'
      '"idle_seconds":0,"show_clock":true,"cover_photo":false,'
      '"night_only":true}}',
    );

    await tapText(tester, 'Geräte-Einstellungen');
    expect(find.text('Nie'), findsOneWidget);
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(
              SwitchListTile,
              'Nur in den Nachtstunden starten',
            ),
          )
          .value,
      isTrue,
    );
  });

  testWidgets('an older server offers neither', (tester) async {
    app.server
      ..version = '2.95.0'
      ..connectWallDisplay();
    await show(tester);
    await tapText(tester, 'Geräte-Einstellungen');
    expect(find.text('Nur in den Nachtstunden starten'), findsNothing);
    await tapText(tester, '5 Minuten');
    expect(find.text('15 Minuten'), findsWidgets);
    expect(find.text('Nie'), findsNothing);
  });

  testWidgets('what is stored shows, whatever the version says', (
    tester,
  ) async {
    app.server
      ..version = '2.95.0'
      ..connectWallDisplay(
        settings: {
          'night_from': 21,
          'night_until': 7,
          'idle_seconds': 0,
          'show_clock': true,
          'cover_photo': false,
          'night_only': true,
        },
      );
    await show(tester);
    await tapText(tester, 'Geräte-Einstellungen');
    expect(find.text('Nie'), findsOneWidget);
    expect(find.text('Nur in den Nachtstunden starten'), findsOneWidget);
  });

  testWidgets('the hour of the other end cannot be chosen', (tester) async {
    app.server.connectWallDisplay(
      settings: {
        'night_from': 21,
        'night_until': 7,
        'idle_seconds': 60,
        'show_clock': false,
        'cover_photo': false,
      },
    );
    await show(tester);
    await tapText(tester, 'Geräte-Einstellungen');
    expect(find.textContaining('Hier noch nicht gespeichert'), findsNothing);
    expect(find.text('1 Minute'), findsOneWidget);

    await tapText(tester, '21 Uhr');
    final seven = tester.widget<DropdownMenuItem<int>>(
      find.ancestor(
        of: find.text('7 Uhr').last,
        matching: find.byType(DropdownMenuItem<int>),
      ),
    );
    expect(seven.enabled, isFalse);
  });

  testWidgets('leaving changed settings asks first', (tester) async {
    app.server.connectWallDisplay(
      settings: {
        'night_from': 22,
        'night_until': 6,
        'idle_seconds': 300,
        'show_clock': true,
        'cover_photo': false,
      },
    );
    await show(tester);
    await tapText(tester, 'Geräte-Einstellungen');
    await tapText(tester, 'Uhrzeit im Bildschirmschoner anzeigen');

    await tester.binding.handlePopRoute();
    await app.settle(tester);
    expect(find.text('Eingaben verwerfen?'), findsOneWidget);
  });

  testWidgets('deleting asks with the name', (tester) async {
    app.server.connectWallDisplay();
    await show(tester);
    await tapText(tester, 'Löschen');
    expect(find.text('„Küche“ löschen?'), findsOneWidget);
    await confirm(tester, 'Löschen');

    expect(app.server.wallDisplayChanges, ['delete Küche']);
    expect(find.text('Noch kein Wandtablett angelegt.'), findsOneWidget);
  });

  testWidgets('a tablet gone meanwhile is named', (tester) async {
    app.server.connectWallDisplay();
    await show(tester);
    app.server.wallDisplays.clear();
    await tapText(tester, 'Kopplungscode erzeugen');

    expect(find.text('Dieses Wandtablett gibt es nicht mehr.'), findsOne);
    expect(find.text('Noch kein Wandtablett angelegt.'), findsOneWidget);
  });

  testWidgets('without network nothing changes and the page says so', (
    tester,
  ) async {
    pairedKitchen();
    await show(tester);
    app.server.offline = true;

    await tapText(tester, 'Foto-Bildschirmschoner zeigen');
    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    await tapText(tester, 'Kopplungscode erzeugen');
    expect(find.text('GC3R4 JCVE6'), findsNothing);
    await tapText(tester, 'Geräte-Einstellungen');
    await tapText(tester, 'Speichern');
    expect(
      find.descendant(
        of: find.byType(ListView),
        matching: find.text('Das geht nur mit Verbindung zum Server.'),
      ),
      findsOneWidget,
    );
    expect(app.server.wallDisplayChanges, isEmpty);
  });

  testWidgets('in English', (tester) async {
    pairedKitchen();
    await show(tester, locale: 'en');

    expect(find.text('Wall tablets'), findsOneWidget);
    expect(
      find.text('It shows Calendar, Tasks, Rewards and Weather.'),
      findsOneWidget,
    );
    expect(find.text('Generate pairing code'), findsOneWidget);
  });
}
