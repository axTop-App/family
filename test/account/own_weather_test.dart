import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/device_place.dart';
import 'package:yuvomi_mobile/core/today/weather.dart';
import 'package:yuvomi_mobile/core/today/weather_follow.dart';
import 'package:yuvomi_mobile/features/more/own_weather_screen.dart';

import '../support/fake_place.dart';
import 'account_pages.dart';

/// "Mein Standort": an account sets the place of its own weather, without
/// the administration.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  testWidgets('a place of its own counts, and the household\'s again after '
      'it is taken back', (tester) async {
    app.server
      ..role = 'member'
      ..weatherProvider = 'open-meteo'
      ..weatherLat = 52.52
      ..weatherLon = 13.41
      ..weatherCity = 'Berlin'
      ..weather = {
        'provider': 'open-meteo',
        'city': 'Halle (Saale)',
        'units': 'metric',
        'current': {'temp': 3, 'icon': 'cloud', 'desc': 'wmo.3'},
      };
    await app.show(tester, const OwnWeatherScreen());

    expect(find.text('Haushalts-Standardstandort aktiv'), findsOneWidget);
    expect(find.text('Berlin'), findsOneWidget);
    expect(find.text('Haushalts-Standard verwenden'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Halle');
    await tester.tap(find.byTooltip('Suchen'));
    await app.settle(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Halle (Saale)'));
    await app.settle(tester);

    expect(app.server.weatherUser['city'], 'Halle (Saale)');
    expect(app.server.weatherUser['lat'], '51.48158');
    // The household's place stays as it is.
    expect(app.server.weatherCity, 'Berlin');
    expect(find.text('Standort gespeichert'), findsOneWidget);
    expect(find.text('Eigener Standort aktiv'), findsOneWidget);
    // "Today" has the weather of the place at once.
    expect(
      Weather.decode(await app.db.readMeta(weatherKey))?.city,
      'Halle (Saale)',
    );

    await tester.tap(find.text('Haushalts-Standard verwenden'));
    await app.settle(tester);
    expect(app.server.weatherUser['lat'], isNull);
    expect(app.server.weatherUser['city'], isNull);
    expect(find.text('Auf Haushalts-Standard zurückgesetzt'), findsOneWidget);
    expect(find.text('Haushalts-Standardstandort aktiv'), findsOneWidget);
  });

  testWidgets('without weather in the household it says so', (tester) async {
    await app.show(tester, const OwnWeatherScreen());
    expect(
      find.text('Für den Haushalt ist kein Wetter eingerichtet.'),
      findsOneWidget,
    );
  });

  group('the place of the device', () {
    const follow = Key('own weather follow');
    late FakePlace place;

    /// A household in Berlin with Open-Meteo.
    void berlin() => app.server
      ..role = 'member'
      ..weatherProvider = 'open-meteo'
      ..weatherLat = 52.52
      ..weatherLon = 13.41
      ..weatherCity = 'Berlin'
      ..weather = {
        'provider': 'open-meteo',
        'city': '',
        'units': 'metric',
        'current': {'temp': 3, 'icon': 'cloud', 'desc': 'wmo.3'},
      };

    Future<void> show(WidgetTester tester, {DevicePlace? device}) => app.show(
      tester,
      const OwnWeatherScreen(),
      overrides: [devicePlaceProvider.overrideWithValue(device ?? place)],
    );

    Future<void> tap(WidgetTester tester, Finder what) async {
      await tester.tap(what);
      await app.settle(tester);
    }

    bool follows(WidgetTester tester) =>
        tester.widget<SwitchListTile>(find.byKey(follow)).value;

    bool followLocked(WidgetTester tester) =>
        tester.widget<SwitchListTile>(find.byKey(follow)).onChanged == null;

    bool imperial(WidgetTester tester) => tester
        .widget<SegmentedButton<bool>>(
          find.byKey(const Key('own weather units')),
        )
        .selected
        .single;

    setUp(() => place = FakePlace(granted: false));

    testWidgets('becomes the own place, rounded and without a name', (
      tester,
    ) async {
      berlin();
      const channel = MethodChannel('yuvomi/place');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final asked = <Object?>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        asked.add(call.arguments);
        return {'lat': 50.93751, 'lon': 6.96032};
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await show(tester, device: const SystemDevicePlace());

      await tap(tester, find.text('Standort ermitteln'));

      // The person is asked for the permission.
      expect(asked, [
        {'ask': true},
      ]);
      expect(app.server.weatherUserBodies, [
        {'lat': 50.9375, 'lon': 6.9603, 'city': null},
      ]);
      expect(find.text('Standort erfolgreich ermittelt.'), findsOneWidget);
      expect(find.text('Eigener Standort aktiv'), findsOneWidget);
      expect(find.text('50.94, 6.96'), findsOneWidget);
      // The household's place stays, and "Today" has the weather at once.
      expect(app.server.weatherCity, 'Berlin');
      expect(await app.db.readMeta(weatherKey), isNotNull);
    });

    for (final (failure, text) in const [
      (
        PlaceFailure.denied,
        'Der Zugriff auf den Standort ist nicht erlaubt. Gib ihn in den '
            'Einstellungen des Geräts frei oder suche den Ort.',
      ),
      (
        PlaceFailure.off,
        'Der Standort ist auf dem Gerät ausgeschaltet. Schalte ihn ein '
            'oder suche den Ort.',
      ),
      (
        PlaceFailure.failed,
        'Der Standort ließ sich nicht ermitteln. Suche den Ort.',
      ),
    ]) {
      testWidgets('says why there is none: ${failure.name}', (tester) async {
        berlin();
        place.failure = failure;
        await show(tester);

        await tap(tester, find.text('Standort ermitteln'));

        expect(find.text(text), findsOneWidget);
        expect(app.server.weatherUserBodies, isEmpty);
        expect(find.text('Haushalts-Standardstandort aktiv'), findsOneWidget);
        // The page is free again.
        place.failure = null;
        await tap(tester, find.text('Standort ermitteln'));
        expect(find.text('Eigener Standort aktiv'), findsOneWidget);
      });
    }

    testWidgets('units of its own are sent alone and count before the '
        'household\'s', (tester) async {
      berlin();
      app.server
        ..weatherUser['lat'] = '51.48'
        ..weatherUser['lon'] = '11.97'
        ..weatherUser['city'] = 'Halle (Saale)';
      await show(tester);
      expect(imperial(tester), isFalse);

      await tap(tester, find.text('°F, mph'));

      expect(app.server.weatherUserBodies, [
        {'units': 'imperial'},
      ]);
      expect(imperial(tester), isTrue);
      expect(app.server.weatherUser['city'], 'Halle (Saale)');
      // The household keeps its own.
      expect(app.server.weatherUnits, 'metric');
      expect(await app.db.readMeta(weatherKey), isNotNull);

      await tap(tester, find.text('°C, km/h'));
      expect(app.server.weatherUserBodies.last, {'units': 'metric'});
      expect(imperial(tester), isFalse);
    });

    testWidgets('without units of its own the household\'s show', (
      tester,
    ) async {
      berlin();
      app.server.weatherUnits = 'imperial';
      await show(tester);

      expect(imperial(tester), isTrue);
    });

    testWidgets('following is switched on with the place of the device, and '
        'off alone', (tester) async {
      berlin();
      await show(tester);
      expect(follows(tester), isFalse);
      expect(
        find.text(
          'Solange die App vorn oder die Übersicht der Web-App offen ist, '
          'folgt dein Standort dem Gerät.',
        ),
        findsOneWidget,
      );

      await tap(tester, find.byKey(follow));

      expect(place.asked, [true]);
      expect(app.server.weatherUserBodies, [
        {'lat': 50.9375, 'lon': 6.9603, 'city': null, 'auto_locate': true},
      ]);
      expect(follows(tester), isTrue);
      expect(find.text('Eigener Standort aktiv'), findsOneWidget);
      // The sync in front knows, and that the device was asked just now.
      expect(await app.db.readMeta(weatherFollowKey), '1');
      expect(await app.db.readMeta(weatherFollowedAtKey), isNotNull);

      await tap(tester, find.byKey(follow));

      expect(place.asked, [true]);
      expect(app.server.weatherUserBodies.last, {'auto_locate': false});
      expect(follows(tester), isFalse);
      expect(await app.db.readMeta(weatherFollowKey), '');
      // The place stays.
      expect(app.server.weatherUser['lat'], '50.9375');
    });

    testWidgets('following stays off where the device does not say where '
        'it is', (tester) async {
      berlin();
      place.failure = PlaceFailure.denied;
      await show(tester);

      await tap(tester, find.byKey(follow));

      expect(find.textContaining('nicht erlaubt'), findsOneWidget);
      expect(app.server.weatherUserBodies, isEmpty);
      expect(follows(tester), isFalse);
      expect(await app.db.readMeta(weatherFollowKey), '');
    });

    testWidgets('the switch shows what counts: the household\'s choice '
        'where the account made none', (tester) async {
      berlin();
      app.server.weatherAutoLocate = true;
      await show(tester);

      expect(follows(tester), isTrue);
      expect(await app.db.readMeta(weatherFollowKey), '1');

      await tap(tester, find.byKey(follow));

      expect(app.server.weatherUserBodies, [
        {'auto_locate': false},
      ]);
      expect(follows(tester), isFalse);
    });

    testWidgets('following needs Open-Meteo or a place of its own', (
      tester,
    ) async {
      berlin();
      app.server.weatherProvider = 'openweathermap';
      await show(tester);

      expect(followLocked(tester), isTrue);
      expect(
        find.text(
          'Geht nur mit Open-Meteo als Wetterdienst des Haushalts oder mit '
          'einem eigenen Standort.',
        ),
        findsOneWidget,
      );
      await tap(tester, find.byKey(follow));
      expect(place.asked, isEmpty);
    });

    testWidgets('without a provider following waits for a place of its own', (
      tester,
    ) async {
      app.server.role = 'member';
      await show(tester);
      expect(followLocked(tester), isTrue);

      await tap(tester, find.text('Standort ermitteln'));

      expect(followLocked(tester), isFalse);
    });

    testWidgets('going back to the household takes units and following '
        'back as well', (tester) async {
      berlin();
      app.server
        ..weatherUser['lat'] = '51.48'
        ..weatherUser['lon'] = '11.97'
        ..weatherUser['city'] = 'Halle (Saale)'
        ..weatherUser['units'] = 'imperial'
        ..weatherUser['auto_locate'] = true;
      await show(tester);
      expect(imperial(tester), isTrue);
      expect(follows(tester), isTrue);

      await tap(tester, find.text('Haushalts-Standard verwenden'));

      expect(app.server.weatherUserBodies, [
        {
          'lat': null,
          'lon': null,
          'city': null,
          'units': null,
          'auto_locate': null,
        },
      ]);
      expect(app.server.weatherUser.values, everyElement(isNull));
      expect(imperial(tester), isFalse);
      expect(follows(tester), isFalse);
      expect(await app.db.readMeta(weatherFollowKey), '');
    });
  });
}
