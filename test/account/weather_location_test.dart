import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/device_place.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/features/admin/weather_location_screen.dart';

import '../support/fake_place.dart';
import 'account_pages.dart';

/// An admin sets the place of the household's weather.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester) =>
      app.show(tester, const WeatherLocationScreen());

  Future<void> search(WidgetTester tester, String name) async {
    await tester.enterText(find.byType(TextField), name);
    await tester.tap(find.byTooltip('Suchen'));
    await app.settle(tester);
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Speichern'));
    await app.settle(tester);
  }

  testWidgets('nothing set up yet', (tester) async {
    await show(tester);

    expect(find.text('Ort fürs Wetter'), findsOneWidget);
    expect(find.text('Nicht eingerichtet'), findsOneWidget);
    expect(find.text('Noch kein Ort gewählt.'), findsOneWidget);
    expect(find.text('Wetter abschalten'), findsNothing);
  });

  testWidgets('a place found and saved switches Open-Meteo on', (tester) async {
    await show(tester);

    await search(tester, 'Köln');
    expect(find.text('Nordrhein-Westfalen, Deutschland'), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, 'Köln'));
    await app.settle(tester);
    expect(find.text('Ort: Köln'), findsOneWidget);
    await tester.tap(find.text('°F, mph'));
    await tester.tap(
      find.text('Standort automatisch alle 30 Minuten aktualisieren'),
    );
    await app.settle(tester);
    await save(tester);

    expect(app.server.weatherProvider, 'open-meteo');
    expect(app.server.weatherLat, 50.93333);
    expect(app.server.weatherLon, 6.95);
    expect(app.server.weatherCity, 'Köln');
    expect(app.server.weatherUnits, 'imperial');
    expect(app.server.weatherAutoLocate, isTrue);
    expect(find.text('Gespeichert.'), findsOneWidget);
    expect(find.text('Open-Meteo, Köln'), findsOneWidget);
    expect(find.text('Wetter abschalten'), findsOneWidget);
  });

  testWidgets('where the device is goes into the draft without a name, and '
      'saving sends it', (tester) async {
    final place = FakePlace(granted: false);
    await app.show(
      tester,
      const WeatherLocationScreen(),
      overrides: [devicePlaceProvider.overrideWithValue(place)],
    );
    await search(tester, 'Köln');
    await tester.tap(find.widgetWithText(ListTile, 'Köln'));
    await app.settle(tester);

    await tester.tap(find.text('Standort ermitteln'));
    await app.settle(tester);

    expect(place.asked, [true]);
    expect(find.text('Standort erfolgreich ermittelt.'), findsOneWidget);
    expect(find.text('Ort: 50.9375, 6.9603'), findsOneWidget);
    // Nothing is sent before "Speichern".
    expect(app.server.weatherChanges, 0);

    await save(tester);

    expect(app.server.weatherLat, 50.9375);
    expect(app.server.weatherLon, 6.9603);
    expect(app.server.weatherCity, '');
    expect(app.server.weatherProvider, 'open-meteo');
  });

  testWidgets('a device that does not say where it is leaves the draft', (
    tester,
  ) async {
    final place = FakePlace(failure: PlaceFailure.off);
    await app.show(
      tester,
      const WeatherLocationScreen(),
      overrides: [devicePlaceProvider.overrideWithValue(place)],
    );
    await search(tester, 'Köln');
    await tester.tap(find.widgetWithText(ListTile, 'Köln'));
    await app.settle(tester);

    await tester.tap(find.text('Standort ermitteln'));
    await app.settle(tester);

    expect(
      find.text(
        'Der Standort ist auf dem Gerät ausgeschaltet. Schalte ihn ein oder '
        'suche den Ort.',
      ),
      findsOneWidget,
    );
    expect(find.text('Ort: Köln'), findsOneWidget);
    expect(app.server.weatherChanges, 0);
  });

  testWidgets('switching off removes the place saved here', (tester) async {
    app.server
      ..weatherProvider = 'open-meteo'
      ..weatherLat = 50.93333
      ..weatherLon = 6.95
      ..weatherCity = 'Köln';
    await show(tester);
    expect(find.text('Open-Meteo, Köln'), findsOneWidget);

    await tester.tap(find.text('Wetter abschalten'));
    await app.settle(tester);
    expect(find.text('Wetter abschalten?'), findsOneWidget);
    await tester.tap(find.text('Wetter abschalten').last);
    await app.settle(tester);

    expect(app.server.weatherProvider, isNull);
    expect(app.server.weatherLat, isNull);
    expect(find.text('Nicht eingerichtet'), findsOneWidget);
    expect(find.text('Wetter abgeschaltet.'), findsOneWidget);
  });

  testWidgets('the server configuration is named and cannot be removed '
      'here', (tester) async {
    app.server.weatherServerCity = 'Berlin';
    await show(tester);

    expect(
      find.text('Open-Meteo aus der Serverkonfiguration, Berlin'),
      findsOneWidget,
    );
    expect(find.text('Wetter abschalten'), findsNothing);
  });

  testWidgets('what a search has to say', (tester) async {
    await show(tester);

    await search(tester, 'K');
    expect(find.text('Gib mindestens zwei Zeichen ein.'), findsOneWidget);
    await search(tester, 'Xyz');
    expect(find.textContaining('Kein Ort mit diesem Namen'), findsOneWidget);
    app.server.geocodeDown = true;
    await search(tester, 'Köln');
    expect(
      find.textContaining('Die Ortssuche ist gerade nicht erreichbar'),
      findsOneWidget,
    );
    app.server
      ..geocodeDown = false
      ..offline = true;
    await search(tester, 'Köln');
    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
  });

  testWidgets('saving without a place asks for one', (tester) async {
    await show(tester);

    await save(tester);

    expect(find.text('Such einen Ort und wähl ihn aus der Liste.'), findsOne);
    expect(app.server.weatherChanges, 0);
  });

  testWidgets('without a connection it says so and tries again', (
    tester,
  ) async {
    await show(tester);
    app.server.offline = true;
    await tester.tap(find.byType(BackButton));
    await app.settle(tester);
    await tester.tap(find.text('open'));
    await app.settle(tester);

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    app.server.offline = false;
    await tester.tap(find.text('Erneut versuchen'));
    await app.settle(tester);
    expect(find.text('Nicht eingerichtet'), findsOneWidget);
  });

  testWidgets('without the administration it says where it opens and '
      'keeps the place', (tester) async {
    await show(tester);
    await app.unlock.forget();
    expect(app.admin.stage, AdminStage.none);

    await search(tester, 'Köln');
    await tester.tap(find.widgetWithText(ListTile, 'Köln'));
    await app.settle(tester);
    await save(tester);

    expect(
      find.text(
        'Den Ort fürs Wetter stellt ein Admin mit angemeldeter Verwaltung '
        'ein (Mehr → Verwaltung).',
      ),
      findsOneWidget,
    );
    expect(find.text('Ort: Köln'), findsOneWidget);
    expect(app.server.weatherProvider, isNull);
  });
}
