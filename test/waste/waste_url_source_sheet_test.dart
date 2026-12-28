import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/waste/waste_sources.dart';
import 'package:yuvomi_mobile/core/waste/waste_writer.dart';
import 'package:yuvomi_mobile/features/waste/waste_url_source_sheet.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// The sheet a calendar is subscribed to on.
void main() {
  const address = 'https://stadt.example/abfuhr.ics';
  final sent = <({Map<String, dynamic> body, String key})>[];
  ({WasteRefresh? done, WasteFailure? failure}) answer = (
    done: null,
    failure: WasteFailure.unanswered,
  );
  Completer<void>? waiting;
  Object? closedWith;
  var closed = false;

  const subscribed = WasteRefresh(
    outcome: WasteRefreshOutcome.needsMapping,
    source: WasteSource(id: 3, name: 'Stadtwerke', fromUrl: true, version: 0),
  );

  setUp(() {
    sent.clear();
    answer = (done: null, failure: WasteFailure.unanswered);
    waiting = null;
    closedWith = null;
    closed = false;
  });

  Future<void> show(WidgetTester tester, {String locale = 'de'}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                closedWith = await showModalBottomSheet<WasteRefresh>(
                  context: context,
                  isScrollControlled: true,
                  builder: (context) => WasteUrlSourceSheet(
                    subscribe: (draft, key) async {
                      sent.add((body: draft.body, key: key));
                      await waiting?.future;
                      return answer;
                    },
                  ),
                );
                closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder field(int index) => find.byType(TextField).at(index);
  Future<void> fill(
    WidgetTester tester, {
    String name = 'Stadtwerke',
    String url = address,
  }) async {
    await tester.enterText(field(0), name);
    await tester.enterText(field(1), url);
  }

  Future<void> run(WidgetTester tester, [String label = 'Abonnieren']) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('starts with https and a fetch a day, and closes with what '
      'the first fetch came to', (tester) async {
    answer = (done: subscribed, failure: null);
    await show(tester);

    expect(find.text('Kalender abonnieren'), findsOneWidget);
    expect(tester.widget<TextField>(field(1)).controller!.text, 'https://');
    expect(find.text('täglich'), findsOneWidget);
    await fill(tester, name: '  Stadtwerke ', url: ' $address ');
    await run(tester);

    expect(sent.single.body, {
      'name': 'Stadtwerke',
      'url': address,
      'refresh_interval_minutes': 1440,
    });
    expect(closed, isTrue);
    expect(closedWith, same(subscribed));
  });

  testWidgets('lets the rhythm of the fetch be chosen', (tester) async {
    answer = (done: subscribed, failure: null);
    await show(tester);
    await fill(tester);

    await tester.tap(find.byKey(const ValueKey('waste-url-interval')));
    await tester.pumpAndSettle();
    for (final choice in const [
      'stündlich',
      'alle 6 Stunden',
      'alle 12 Stunden',
      'wöchentlich',
      'alle 30 Tage',
    ]) {
      expect(find.text(choice), findsOneWidget);
    }
    await tester.tap(find.text('wöchentlich').last);
    await tester.pumpAndSettle();
    await run(tester);

    expect(sent.single.body['refresh_interval_minutes'], 10080);
  });

  testWidgets('wants a name and an address of the web before it sends', (
    tester,
  ) async {
    await show(tester);

    await run(tester);
    expect(find.text('Gib dem Kalender einen Namen.'), findsOneWidget);

    await tester.enterText(field(0), 'Stadtwerke');
    await tester.pump();
    expect(find.text('Gib dem Kalender einen Namen.'), findsNothing);
    await run(tester);
    expect(find.text('Gib die Adresse des Kalenders ein.'), findsOneWidget);

    await tester.enterText(field(1), 'webcal://stadt.example/abfuhr.ics');
    await run(tester);
    expect(find.text('Das ist keine Webadresse.'), findsOneWidget);
    expect(sent, isEmpty);
    expect(closed, isFalse);
  });

  testWidgets('keeps what the server refuses in the sheet', (tester) async {
    answer = (done: null, failure: WasteFailure.urlNotHttps);
    await show(tester);
    await fill(tester, url: 'http://stadt.example/abfuhr.ics');
    await run(tester);

    expect(
      find.text('Der Server nimmt nur Adressen, die mit https:// beginnen.'),
      findsOneWidget,
    );
    expect(closed, isFalse);

    answer = (done: null, failure: WasteFailure.offline);
    await run(tester);
    expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
    expect(
      tester.widget<TextField>(field(1)).controller!.text,
      'http://stadt.example/abfuhr.ics',
    );
  });

  testWidgets('sends the same try under the same key, and another content '
      'under a new one', (tester) async {
    await show(tester);
    await fill(tester);

    await run(tester);
    await run(tester);
    expect(sent, hasLength(2));
    expect(sent[1].key, sent[0].key);

    await tester.enterText(field(0), 'Stadtwerke Köln');
    await run(tester);
    expect(sent[2].key, isNot(sent[0].key));

    // Back to what was sent first is still another try than the last.
    await tester.enterText(field(0), 'Stadtwerke');
    await run(tester);
    expect(sent[3].key, isNot(sent[2].key));
    await run(tester);
    expect(sent[4].key, sent[3].key);
  });

  testWidgets('holds still while it sends', (tester) async {
    waiting = Completer<void>();
    answer = (done: subscribed, failure: null);
    await show(tester);
    await fill(tester);

    await tester.tap(find.text('Abonnieren'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.widget<TextField>(field(0)).readOnly, isTrue);
    expect(tester.widget<TextField>(field(1)).readOnly, isTrue);
    expect(
      tester.widget<TextButton>(find.byType(TextButton).last).onPressed,
      isNull,
    );
    expect(sent, hasLength(1));

    waiting!.complete();
    await tester.pumpAndSettle();
    expect(closedWith, same(subscribed));
  });

  testWidgets('speaks English', (tester) async {
    await show(tester, locale: 'en');

    expect(find.text('Subscribe to a calendar'), findsOneWidget);
    expect(find.text('Address'), findsOneWidget);
    expect(find.text('daily'), findsOneWidget);
    await run(tester, 'Subscribe');
    expect(find.text('Give the calendar a name.'), findsOneWidget);
  });
}
