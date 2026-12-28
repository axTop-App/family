import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/screensaver/screensaver.dart';
import 'package:yuvomi_mobile/features/admin/immich_settings_screen.dart';
import 'package:yuvomi_mobile/features/screensaver/screensaver_host.dart';

import 'account_pages.dart';

/// An admin connects the Immich server of the photo screensaver and tests
/// it, as in the web app's settings.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester, {String locale = 'de'}) =>
      app.show(tester, const ImmichSettingsScreen(), locale: locale);

  Future<void> tapText(WidgetTester tester, String text) async {
    final found = find.text(text).last;
    await tester.ensureVisible(found);
    await tester.tap(found);
    await app.settle(tester);
  }

  Finder field(String name) => find.byKey(ValueKey('immich $name'));

  Future<void> type(WidgetTester tester, String name, String text) async {
    await tester.ensureVisible(field(name));
    await tester.enterText(field(name), text);
    await tester.pump();
  }

  String textOf(WidgetTester tester, String name) =>
      tester.widget<TextField>(field(name)).controller!.text;

  const album = '4f1c2a9e-8b7d-4e3a-9c5b-1d2e3f4a5b6c';

  void setUpImmich() {
    app.server
      ..immichUrl = 'https://photos.example.org'
      ..immichKey = 'secret';
  }

  testWidgets('without Immich the page says what is missing', (tester) async {
    await show(tester);

    expect(find.text('Immich'), findsOneWidget);
    expect(find.textContaining('Zeigt einen Bildschirmschoner'), findsOne);
    expect(
      find.text(
        'Noch nicht eingerichtet: Es fehlen Server-URL oder API-Schlüssel.',
      ),
      findsOneWidget,
    );
    expect(find.text('URL des Immich-Servers *'), findsOneWidget);
    expect(app.server.requests, contains('GET /screensaver/config'));
  });

  testWidgets('setting it up and testing saves first, then says it works', (
    tester,
  ) async {
    await show(tester);
    await type(tester, 'url', ' https://photos.example.org/api/ ');
    await type(tester, 'apiKey', 'secret');
    await type(tester, 'albumId', album);
    await tapText(tester, 'Verbindung testen');

    expect(app.server.immichChanges, [
      {
        'url': 'https://photos.example.org/api',
        'albumId': album,
        'apiKey': 'secret',
      },
      'test',
    ]);
    expect(
      find.text('Verbindung zu Immich erfolgreich hergestellt.'),
      findsOneWidget,
    );
    expect(
      find.text('Server-URL und API-Schlüssel sind gespeichert.'),
      findsOneWidget,
    );
    expect(textOf(tester, 'url'), 'https://photos.example.org/api');
    expect(textOf(tester, 'apiKey'), isEmpty);
  });

  testWidgets('a stored key stays where its field is left empty', (
    tester,
  ) async {
    setUpImmich();
    await show(tester);
    expect(
      find.text(
        'Leer lassen, um den gespeicherten API-Schlüssel beizubehalten.',
      ),
      findsOneWidget,
    );

    await type(tester, 'albumId', album);
    await tapText(tester, 'Speichern');

    expect(app.server.immichChanges.single, {
      'url': 'https://photos.example.org',
      'albumId': album,
    });
    expect(app.server.immichKey, 'secret');
    expect(find.text('Immich-Konfiguration gespeichert.'), findsOneWidget);
  });

  testWidgets('a wrong URL or album is named before anything is sent', (
    tester,
  ) async {
    await show(tester);
    await type(tester, 'url', 'photos.example.org');
    await type(tester, 'albumId', 'album-1');
    await tapText(tester, 'Speichern');

    expect(
      find.text(
        'Die Server-URL ist ungültig. Sie muss mit http:// oder https:// '
        'beginnen.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Die Album-ID ist ungültig. Sie steht in Immich in der Adresse des '
        'Albums.',
      ),
      findsOneWidget,
    );
    expect(app.server.immichChanges, isEmpty);
  });

  testWidgets('a field from the environment is locked and not sent', (
    tester,
  ) async {
    setUpImmich();
    app.server.immichFromEnvironment.add('url');
    await show(tester);

    expect(tester.widget<TextField>(field('url')).enabled, isFalse);
    expect(find.text('Durch Umgebungsvariable gesteuert'), findsOneWidget);
    await type(tester, 'albumId', album);
    await tapText(tester, 'Speichern');
    expect(app.server.immichChanges.single, {'albumId': album});
  });

  testWidgets('a failed test names its reason', (tester) async {
    setUpImmich();
    await show(tester);

    app.server.immichTestFailure = 'immich_api_key_rejected';
    await tapText(tester, 'Verbindung testen');
    expect(find.textContaining('Immich lehnt den API-Schlüssel ab.'), findsOne);

    app.server.immichTestFailure = 'immich_http_status';
    await tapText(tester, 'Verbindung testen');
    expect(
      find.textContaining(
        'Immich hat mit einem Fehler geantwortet (Status '
        '500).',
      ),
      findsOne,
    );

    app.server.immichTestFailure = 'immich_unreachable';
    await tapText(tester, 'Verbindung testen');
    expect(
      find.text(
        'Immich ist nicht erreichbar. Die Server-URL prüfen und ob Immich '
        'läuft.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a test without URL or key says what to enter first', (
    tester,
  ) async {
    await show(tester);
    await tapText(tester, 'Verbindung testen');

    expect(
      find.text('Für den Test fehlen die Server-URL oder der API-Schlüssel.'),
      findsOneWidget,
    );
  });

  testWidgets('without network nothing is sent and the entries stay', (
    tester,
  ) async {
    await show(tester);
    app.server.offline = true;
    await type(tester, 'url', 'https://photos.example.org');
    await tapText(tester, 'Speichern');

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(textOf(tester, 'url'), 'https://photos.example.org');
    expect(app.server.immichChanges, isEmpty);
  });

  testWidgets('leaving changed entries asks first', (tester) async {
    await show(tester);
    await type(tester, 'url', 'https://photos.example.org');

    await tester.binding.handlePopRoute();
    await app.settle(tester);
    expect(find.text('Eingaben verwerfen?'), findsOneWidget);
  });

  testWidgets('a member\'s administration reads no setup', (tester) async {
    app.server.role = 'member';
    await show(tester);

    expect(find.byKey(const ValueKey('immich url')), findsNothing);
    expect(app.server.immichChanges, isEmpty);
  });

  testWidgets('in English', (tester) async {
    await show(tester, locale: 'en');

    expect(find.text('Immich server URL *'), findsOneWidget);
    expect(find.text('Test connection'), findsOneWidget);
    await tapText(tester, 'Preview');
    expect(find.text('Could not load a photo from Immich.'), findsOneWidget);
  });

  group('the preview', () {
    final saver = find.byKey(const Key('screensaver'));
    const none = 'Ein Foto aus Immich konnte nicht geladen werden.';

    // The page under the photo screensaver, as in the app, which lies
    // around every page.
    Future<void> showUnderPhotos(WidgetTester tester) async {
      await app.show(
        tester,
        const ScreensaverHost(child: ImmichSettingsScreen()),
        overrides: [pickStartProvider.overrideWithValue((_) => 0)],
      );
      // The screensaver watches the database: that has to end before the
      // database closes.
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
    }

    List<String> asked() => [
      for (final request in app.server.requests)
        if (request.contains('/screensaver/')) request,
    ];

    testWidgets('saves first, then lays the photos over the page; a touch '
        'ends them', (tester) async {
      setUpImmich();
      app.server.screensaverOn = true;
      await showUnderPhotos(tester);
      expect(find.text('Vorschau'), findsOneWidget);
      expect(saver, findsNothing);

      await type(tester, 'albumId', album);
      await tapText(tester, 'Vorschau');

      expect(app.server.immichChanges, [
        {'url': 'https://photos.example.org', 'albumId': album},
      ]);
      expect(asked(), [
        'GET /screensaver/config',
        'PUT /screensaver/config',
        'GET /screensaver/config',
        'GET /screensaver/photos',
        'GET /screensaver/photos/11111111-1111-4111-8111-111111111111',
      ]);
      expect(saver, findsOneWidget);
      expect(find.text(none), findsNothing);

      await tester.tapAt(const Offset(400, 900));
      await app.settle(tester);
      expect(saver, findsNothing);
      expect(find.text('Vorschau'), findsOneWidget);
      expect(textOf(tester, 'albumId'), album);
    });

    testWidgets('without a photo the page says so', (tester) async {
      setUpImmich();
      app.server.screensaverPhotos = [];
      await showUnderPhotos(tester);
      await tapText(tester, 'Vorschau');

      expect(asked(), contains('GET /screensaver/photos'));
      expect(saver, findsNothing);
      expect(find.text(none), findsOneWidget);
    });

    testWidgets('a photo that cannot be had says the same', (tester) async {
      setUpImmich();
      app.server
        ..screensaverOn = true
        ..brokenScreensaverPhotos.add('11111111-1111-4111-8111-111111111111');
      await showUnderPhotos(tester);
      await tapText(tester, 'Vorschau');

      expect(saver, findsNothing);
      expect(find.text(none), findsOneWidget);
    });

    testWidgets('a wrong URL starts nothing', (tester) async {
      app.server.screensaverOn = true;
      await showUnderPhotos(tester);
      await type(tester, 'url', 'photos.example.org');
      await tapText(tester, 'Vorschau');

      expect(
        find.text(
          'Die Server-URL ist ungültig. Sie muss mit http:// oder https:// '
          'beginnen.',
        ),
        findsOneWidget,
      );
      expect(asked(), ['GET /screensaver/config']);
      expect(saver, findsNothing);
      expect(find.text(none), findsNothing);
    });

    testWidgets('without network nothing starts', (tester) async {
      setUpImmich();
      app.server.screensaverOn = true;
      await showUnderPhotos(tester);
      app.server.offline = true;
      await tapText(tester, 'Vorschau');

      expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
      expect(saver, findsNothing);
      expect(find.text(none), findsNothing);
    });
  });
}
