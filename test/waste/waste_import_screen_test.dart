import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/waste/waste_import.dart';
import 'package:yuvomi_mobile/core/waste/waste_sources.dart';
import 'package:yuvomi_mobile/core/waste/waste_types.dart';
import 'package:yuvomi_mobile/core/waste/waste_writer.dart';
import 'package:yuvomi_mobile/features/waste/waste_import_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// The page a calendar file is looked at and read in on.
void main() {
  setUpAll(initializeDateFormatting);

  const rest = WasteType(id: 1, name: 'Restmüll', color: '#78808C');
  const paper = WasteType(
    id: 2,
    name: 'Papier',
    color: '#D97706',
    sortOrder: 1,
  );
  const glass = WasteType(
    id: 4,
    name: 'Glas',
    color: '#059669',
    archived: true,
    sortOrder: 3,
  );
  const types = [rest, paper, glass];

  WasteImportPreview preview({
    String digest = 'd1',
    List<WasteImportLabel>? labels,
    List<WasteImportNote> notes = const [],
    List<WasteImportBlock> blocking = const [],
    int? sourceId,
    int? version,
  }) => WasteImportPreview(
    digest: digest,
    coverageStart: DateTime.utc(2026, 12, 14),
    coverageEnd: DateTime.utc(2027, 1, 13),
    events: 9,
    pickups: 9,
    labels:
        labels ??
        const [
          WasteImportLabel(
            key: 'bio + restmüll',
            label: 'Bio + Restmüll',
            count: 1,
          ),
          WasteImportLabel(key: 'gelber sack', label: 'Gelber Sack', count: 2),
          WasteImportLabel(
            key: 'restmüll',
            label: 'Restmüll',
            count: 3,
            suggested: 1,
          ),
        ],
    notes: notes,
    blocking: blocking,
    sourceId: sourceId,
    expectedVersion: version,
  );

  // What the server answers, one after another; the last one again.
  var previews = <({WasteImportPreview? preview, WasteFailure? failure})>[];
  var looked = 0;
  var results = <({WasteImportResult? result, WasteFailure? failure})>[];
  final sent = <WasteImportDraft>[];
  final keys = <String>[];
  WasteImportResult? done;
  var rereads = 0;
  // Holds the answer to reading in back while it is set.
  Completer<void>? sending;

  const read = WasteImportResult(sourceName: 'Abfuhr 2027', added: 9);

  setUp(() {
    previews = [(preview: preview(), failure: null)];
    looked = 0;
    results = [(result: read, failure: null)];
    sent.clear();
    keys.clear();
    done = null;
    rereads = 0;
    sending = null;
  });

  Widget view({
    List<WasteType> held = types,
    WasteSource? source,
    String fileName = 'Abfuhr 2027.ics',
    String locale = 'de',
    Future<void>? wait,
  }) => MaterialApp(
    locale: Locale(locale),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: WasteImportView(
        fileName: fileName,
        source: source,
        types: held,
        preview: () async {
          await wait;
          final at = looked++;
          return previews[at < previews.length ? at : previews.length - 1];
        },
        commit: (draft, key) async {
          sent.add(draft);
          keys.add(key);
          final at = sent.length - 1;
          await sending?.future;
          return results[at < results.length ? at : results.length - 1];
        },
        onDone: (result) => done = result,
        reread: () async => rereads++,
      ),
    ),
  );

  Future<void> show(
    WidgetTester tester, {
    List<WasteType> held = types,
    WasteSource? source,
    String fileName = 'Abfuhr 2027.ics',
    String locale = 'de',
  }) async {
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      view(held: held, source: source, fileName: fileName, locale: locale),
    );
    await tester.pumpAndSettle();
  }

  Finder inLabel(String key, Finder what) => find.descendant(
    of: find.byKey(ValueKey('waste-label-$key')),
    matching: what,
  );
  Finder chip(String key, String name) =>
      inLabel(key, find.widgetWithText(FilterChip, name));
  bool chosen(WidgetTester tester, String key, String name) =>
      tester.widget<FilterChip>(chip(key, name)).selected;

  // Once read in, the page waits to be closed and its button keeps
  // turning: there is nothing to settle.
  Future<void> run(WidgetTester tester, [String button = 'Einlesen']) async {
    await tester.tap(find.widgetWithText(FilledButton, button));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('asks the server when it opens and shows what the file '
      'comes to', (tester) async {
    final wait = Completer<void>();
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(view(wait: wait.future));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    wait.complete();
    await tester.pumpAndSettle();

    expect(looked, 1);
    expect(find.text('Abfuhr 2027.ics'), findsOneWidget);
    expect(
      find.text('9 Termine vom 14. Dez. 2026 bis 13. Jan. 2027'),
      findsOneWidget,
    );
    expect(find.text('Bezeichnungen'), findsOneWidget);
    expect(inLabel('gelber sack', find.text('2 Termine')), findsOneWidget);
    expect(inLabel('bio + restmüll', find.text('1 Termin')), findsOneWidget);
    // The name of the calendar comes from the file.
    expect(find.widgetWithText(TextField, 'Abfuhr 2027'), findsOneWidget);
    expect(sent, isEmpty);
  });

  testWidgets('leaving asks once something was decided, not before', (
    tester,
  ) async {
    await show(tester);
    PopScope<Object?> scope() =>
        tester.widget(find.byWidgetPredicate((w) => w is PopScope));
    expect(scope().canPop, isTrue);

    await tester.tap(chip('restmüll', 'Papier'));
    await tester.pumpAndSettle();
    expect(scope().canPop, isFalse);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Verwerfen'), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(chosen(tester, 'restmüll', 'Papier'), isTrue);

    // As it was: nothing to lose.
    await tester.tap(chip('restmüll', 'Papier'));
    await tester.pumpAndSettle();
    expect(scope().canPop, isTrue);
  });

  testWidgets('starts every wording with the kind of its name, or as a '
      'new kind called like it', (tester) async {
    await show(tester);

    expect(chosen(tester, 'restmüll', 'Restmüll'), isTrue);
    expect(chosen(tester, 'restmüll', 'Papier'), isFalse);
    expect(chosen(tester, 'restmüll', 'Neue Abfallart'), isFalse);
    expect(chosen(tester, 'gelber sack', 'Neue Abfallart'), isTrue);
    expect(
      inLabel('gelber sack', find.widgetWithText(TextField, 'Gelber Sack')),
      findsOneWidget,
    );
    // An archived kind is no choice.
    expect(chip('restmüll', 'Glas'), findsNothing);
  });

  testWidgets('reads in what was decided: two kinds for one wording, a '
      'new kind with its own name, one left out', (tester) async {
    await show(tester);

    // Two bins in one entry.
    await tester.tap(chip('bio + restmüll', 'Restmüll'));
    await tester.pump();
    await tester.enterText(
      inLabel('bio + restmüll', find.byType(TextField)),
      'Bio',
    );
    // The sack goes to paper instead of a new kind.
    await tester.tap(chip('gelber sack', 'Neue Abfallart'));
    await tester.pump();
    expect(
      inLabel('gelber sack', find.text('Wird nicht eingelesen.')),
      findsOneWidget,
    );
    await tester.tap(chip('gelber sack', 'Papier'));
    await tester.pump();
    expect(
      inLabel('gelber sack', find.text('Wird nicht eingelesen.')),
      findsNothing,
    );
    // The rest is left out.
    await tester.tap(chip('restmüll', 'Restmüll'));
    await tester.pump();
    expect(
      inLabel('restmüll', find.text('Wird nicht eingelesen.')),
      findsOneWidget,
    );
    await run(tester);

    expect(sent.single.decisions, {
      'name': 'Abfuhr 2027',
      'mappings': [
        {
          'normalized_label': 'bio + restmüll',
          'type_ids': [1],
          'new_type': {'name': 'Bio'},
        },
        {
          'normalized_label': 'gelber sack',
          'type_ids': [2],
        },
        {'normalized_label': 'restmüll', 'ignored': true},
      ],
      'skip_event_keys': <String>[],
      'preview_digest': 'd1',
    });
    expect(done, same(read));
  });

  testWidgets('wants a name for the calendar and for every new kind', (
    tester,
  ) async {
    await show(tester);

    await tester.enterText(find.widgetWithText(TextField, 'Abfuhr 2027'), ' ');
    await run(tester);
    expect(find.text('Gib dem Kalender einen Namen.'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Name des Kalenders'),
      'Stadt',
    );
    await tester.pump();
    expect(find.text('Gib dem Kalender einen Namen.'), findsNothing);
    await tester.enterText(inLabel('gelber sack', find.byType(TextField)), '');
    await run(tester);
    expect(find.text('Gib jeder neuen Abfallart einen Namen.'), findsOneWidget);
    expect(sent, isEmpty);
  });

  testWidgets('names what the server left out and what it cannot read, '
      'and reads in only once that is agreed to', (tester) async {
    previews = [
      (
        preview: preview(
          notes: const [
            WasteImportNote('cancelled_excluded', 1),
            WasteImportNote('skipped_unparsable', 2),
            WasteImportNote('something_new', 1),
          ],
          blocking: const [
            WasteImportBlock(
              code: 'unbounded_recurrence',
              eventKey: 'uid:u1',
              name: 'Glas',
            ),
            WasteImportBlock(
              code: 'unsupported_rdate',
              eventKey: 'uid:rd',
              name: 'Schadstoff',
            ),
          ],
        ),
        failure: null,
      ),
    ];
    await show(tester);

    expect(find.text('1 abgesagter Eintrag ist ausgelassen.'), findsOneWidget);
    expect(
      find.text('2 Einträge ohne lesbares Datum sind ausgelassen.'),
      findsOneWidget,
    );
    expect(
      find.text('Der Server hat einzelne Einträge ausgelassen.'),
      findsOneWidget,
    );
    expect(find.text('„Glas“ wiederholt sich ohne Ende.'), findsOneWidget);
    expect(
      find.text('„Schadstoff“ zählt Zusatztermine einzeln auf.'),
      findsOneWidget,
    );

    await run(tester);
    expect(
      find.text(
        'Bestätige, dass die nicht lesbaren Einträge ausgelassen werden.',
      ),
      findsOneWidget,
    );
    expect(sent, isEmpty);

    await tester.tap(find.text('Ohne diese Einträge einlesen'));
    await tester.pump();
    await run(tester);
    expect(sent.single.decisions['skip_event_keys'], ['uid:u1', 'uid:rd']);
  });

  testWidgets('sends the same content under the same key, another one '
      'under a new key; a refusal stands on the page', (tester) async {
    results = [
      (result: null, failure: WasteFailure.unanswered),
      (result: null, failure: WasteFailure.unanswered),
      (result: read, failure: null),
    ];
    await show(tester);

    await run(tester);
    expect(find.textContaining('Es kam keine Antwort.'), findsOneWidget);
    await run(tester);
    await tester.tap(chip('restmüll', 'Papier'));
    await tester.pump();
    expect(find.textContaining('Es kam keine Antwort.'), findsNothing);
    await run(tester);

    expect(keys[1], keys[0]);
    expect(keys[2], isNot(keys[0]));
    expect(done, same(read));
  });

  testWidgets('with a preview that no longer holds fetches it again and '
      'keeps what was decided', (tester) async {
    previews = [
      (preview: preview(), failure: null),
      (
        preview: preview(
          digest: 'd2',
          labels: const [
            WasteImportLabel(
              key: 'gelber sack',
              label: 'Gelber Sack',
              count: 3,
            ),
            WasteImportLabel(
              key: 'restmüll',
              label: 'Restmüll',
              count: 3,
              suggested: 1,
            ),
            WasteImportLabel(key: 'schadstoff', label: 'Schadstoff', count: 1),
          ],
        ),
        failure: null,
      ),
    ];
    results = [
      (result: null, failure: WasteFailure.stale),
      (result: read, failure: null),
    ];
    await show(tester);
    await tester.tap(chip('gelber sack', 'Neue Abfallart'));
    await tester.pump();
    await tester.tap(chip('gelber sack', 'Papier'));
    await tester.pump();

    await run(tester);

    expect(looked, 2);
    expect(
      find.textContaining('haben sich inzwischen geändert'),
      findsOneWidget,
    );
    expect(inLabel('gelber sack', find.text('3 Termine')), findsOneWidget);
    expect(chosen(tester, 'gelber sack', 'Papier'), isTrue);
    expect(chosen(tester, 'gelber sack', 'Neue Abfallart'), isFalse);
    // The new wording starts as any does.
    expect(chosen(tester, 'schadstoff', 'Neue Abfallart'), isTrue);
    expect(
      find.byKey(const ValueKey('waste-label-bio + restmüll')),
      findsNothing,
    );

    await run(tester);
    expect(sent.last.preview.digest, 'd2');
    expect(keys.last, isNot(keys.first));
    expect(done, same(read));
  });

  testWidgets('after a kind was deleted lets the person decide anew', (
    tester,
  ) async {
    results = [(result: null, failure: WasteFailure.kindGone)];
    await show(tester);
    await tester.tap(chip('gelber sack', 'Neue Abfallart'));
    await tester.pump();
    await tester.tap(chip('gelber sack', 'Papier'));
    await tester.pump();

    await run(tester);
    expect(find.textContaining('gibt es nicht mehr'), findsOneWidget);
    // The area was read again: paper is gone.
    await tester.pumpWidget(view(held: const [rest, glass]));
    await tester.pumpAndSettle();

    expect(chip('gelber sack', 'Papier'), findsNothing);
    expect(chosen(tester, 'gelber sack', 'Neue Abfallart'), isTrue);
    expect(chosen(tester, 'restmüll', 'Restmüll'), isTrue);
    expect(done, isNull);
  });

  testWidgets('chooses a kind the device learns of late where nobody '
      'chose yet, instead of making it a second time', (tester) async {
    // The device holds paper only; the server names kind 1 for the rest.
    await show(tester, held: const [paper]);

    expect(rereads, 1);
    expect(chip('restmüll', 'Restmüll'), findsNothing);
    expect(chosen(tester, 'restmüll', 'Neue Abfallart'), isTrue);
    // The sack is decided: paper.
    await tester.tap(chip('gelber sack', 'Neue Abfallart'));
    await tester.pump();
    await tester.tap(chip('gelber sack', 'Papier'));
    await tester.pump();

    await tester.pumpWidget(view());
    await tester.pump();

    expect(chosen(tester, 'restmüll', 'Restmüll'), isTrue);
    expect(chosen(tester, 'restmüll', 'Neue Abfallart'), isFalse);
    expect(chosen(tester, 'gelber sack', 'Papier'), isTrue);
    expect(chosen(tester, 'gelber sack', 'Restmüll'), isFalse);
    await run(tester);
    expect((sent.single.decisions['mappings'] as List).last, {
      'normalized_label': 'restmüll',
      'type_ids': [1],
    });
  });

  testWidgets('asks for the kinds again only where the server names one '
      'the device does not hold', (tester) async {
    await show(tester);

    expect(rereads, 0);
  });

  testWidgets('takes no typing while it sends what it shows', (tester) async {
    sending = Completer<void>();
    await show(tester);
    bool locked(Finder field) => tester.widget<TextField>(field).readOnly;
    final name = find.widgetWithText(TextField, 'Abfuhr 2027');
    final kind = inLabel('gelber sack', find.byType(TextField));
    expect(locked(name), isFalse);
    expect(locked(kind), isFalse);

    await run(tester);

    expect(locked(name), isTrue);
    expect(locked(kind), isTrue);
    sending!.complete();
    await tester.pump();
    expect(done, same(read));
  });

  testWidgets('says why there is no preview, and tries again where that '
      'can help', (tester) async {
    previews = [
      (preview: null, failure: WasteFailure.offline),
      (preview: preview(), failure: null),
    ];
    await show(tester);

    expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
    expect(find.text('Bezeichnungen'), findsNothing);
    await tester.tap(find.text('Erneut versuchen'));
    await tester.pumpAndSettle();
    expect(find.text('Bezeichnungen'), findsOneWidget);

    previews = [(preview: null, failure: WasteFailure.noEvents)];
    looked = 0;
    await tester.pumpWidget(const SizedBox());
    await show(tester);
    expect(
      find.text('Die Datei enthält keine Kalendereinträge.'),
      findsOneWidget,
    );
    expect(find.text('Erneut versuchen'), findsNothing);
  });

  group('for a calendar that exists', () {
    final source = WasteSource(
      id: 7,
      name: 'Abfuhr 2027',
      version: 3,
      coverageStart: DateTime.utc(2026, 12, 14),
      coverageEnd: DateTime.utc(2027, 1, 13),
    );
    WasteImportPreview again() => preview(
      sourceId: 7,
      version: 3,
      labels: const [
        WasteImportLabel(
          key: 'bio + restmüll',
          label: 'Bio + Restmüll',
          count: 1,
          remembered: [1, 4],
        ),
        WasteImportLabel(
          key: 'restmüll',
          label: 'Restmüll',
          count: 3,
          suggested: 1,
          remembered: [1],
        ),
        WasteImportLabel(key: 'schadstoff', label: 'Schadstoff', count: 1),
        WasteImportLabel(
          key: 'weihnachtsbaum',
          label: 'Weihnachtsbaum',
          count: 1,
          rememberedIgnored: true,
        ),
      ],
    );

    testWidgets('starts with what held the last time and asks for no '
        'name', (tester) async {
      previews = [(preview: again(), failure: null)];
      await show(tester, source: source);

      expect(find.text('Für „Abfuhr 2027“'), findsOneWidget);
      expect(find.text('Name des Kalenders'), findsNothing);
      expect(chosen(tester, 'bio + restmüll', 'Restmüll'), isTrue);
      // The archived kind it stood for is there, and chosen.
      expect(chosen(tester, 'bio + restmüll', 'Glas'), isTrue);
      expect(chip('restmüll', 'Glas'), findsNothing);
      expect(
        inLabel('weihnachtsbaum', find.text('Wird nicht eingelesen.')),
        findsOneWidget,
      );
      expect(chosen(tester, 'schadstoff', 'Neue Abfallart'), isTrue);

      await run(tester);
      final decisions = sent.single.decisions;
      expect(decisions.containsKey('name'), isFalse);
      expect(decisions['expected_version'], 3);
      expect((decisions['mappings'] as List).first, {
        'normalized_label': 'bio + restmüll',
        'type_ids': [1, 4],
      });
    });

    testWidgets('that is gone says so and offers nothing more', (tester) async {
      previews = [(preview: again(), failure: null)];
      results = [(result: null, failure: WasteFailure.gone)];
      await show(tester, source: source);

      await run(tester);

      expect(find.text('Diesen Kalender gibt es nicht mehr.'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Einlesen'), findsNothing);
      expect(find.text('Erneut versuchen'), findsNothing);
    });
  });

  group('for a subscription', () {
    // Subscribed; nothing was read in from it yet.
    const feed = WasteSource(
      id: 9,
      name: 'Stadtwerke',
      fromUrl: true,
      version: 0,
      url: 'https://stadt.example/abfuhr.ics',
      needsMapping: true,
    );
    Future<void> open(WidgetTester tester, {String locale = 'de'}) =>
        show(tester, source: feed, fileName: '', locale: locale);

    testWidgets('names the calendar instead of a file and asks for no '
        'name', (tester) async {
      previews = [(preview: preview(sourceId: 9, version: 0), failure: null)];
      results = [
        (
          result: const WasteImportResult(sourceName: 'Stadtwerke', added: 9),
          failure: null,
        ),
      ];
      await open(tester);

      expect(find.text('Stadtwerke'), findsOneWidget);
      expect(find.text('Für „Stadtwerke“'), findsNothing);
      expect(find.text('Datei'), findsNothing);
      expect(find.text('Name des Kalenders'), findsNothing);
      expect(
        find.text('9 Termine vom 14. Dez. 2026 bis 13. Jan. 2027'),
        findsOneWidget,
      );
      expect(chosen(tester, 'restmüll', 'Restmüll'), isTrue);

      await tester.tap(chip('bio + restmüll', 'Restmüll'));
      await tester.pump();
      await run(tester);

      final decisions = sent.single.decisions;
      expect(decisions.containsKey('name'), isFalse);
      expect(decisions['expected_version'], 0);
      expect(done!.sourceName, 'Stadtwerke');
    });

    testWidgets('says that there is nothing to decide where the address '
        'gives what is read in', (tester) async {
      previews = [(preview: null, failure: WasteFailure.nothingNew)];
      await open(tester);

      expect(
        find.text(
          'Die Adresse liefert nichts Neues. Es gibt nichts zuzuordnen.',
        ),
        findsOneWidget,
      );
      expect(find.text('Erneut versuchen'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Einlesen'), findsNothing);
    });

    testWidgets('says why the server could not fetch it, and tries '
        'again', (tester) async {
      previews = [
        (preview: null, failure: WasteFailure.fetchUnreachable),
        (preview: null, failure: WasteFailure.fetchStatus),
        (preview: null, failure: WasteFailure.fetchNoEvents),
        (preview: null, failure: WasteFailure.busy),
        (preview: preview(sourceId: 9, version: 0), failure: null),
      ];
      await open(tester);

      Future<void> again() async {
        await tester.tap(find.text('Erneut versuchen'));
        await tester.pumpAndSettle();
      }

      expect(
        find.text('Unter der Adresse ist der Kalender nicht erreichbar.'),
        findsOneWidget,
      );
      await again();
      expect(
        find.text('Die Adresse antwortet mit einem Fehler.'),
        findsOneWidget,
      );
      await again();
      expect(find.text('Die Adresse liefert keinen Kalender.'), findsOneWidget);
      await again();
      expect(find.textContaining('ruft diese Adresse gerade ab'), findsOne);
      await again();
      expect(find.text('Bezeichnungen'), findsOneWidget);
      expect(looked, 5);
    });

    testWidgets('whose address went back while the person decided says '
        'so and offers nothing more', (tester) async {
      previews = [(preview: preview(sourceId: 9, version: 0), failure: null)];
      results = [(result: null, failure: WasteFailure.nothingNew)];
      await open(tester);

      await tester.tap(chip('bio + restmüll', 'Restmüll'));
      await tester.pump();
      await run(tester);

      expect(find.textContaining('liefert nichts Neues'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Einlesen'), findsNothing);
      expect(done, isNull);
    });

    testWidgets('keeps a fetch that fails while reading in under what '
        'was decided', (tester) async {
      previews = [(preview: preview(sourceId: 9, version: 0), failure: null)];
      results = [
        (result: null, failure: WasteFailure.fetchUnreachable),
        (
          result: const WasteImportResult(sourceName: 'Stadtwerke', added: 9),
          failure: null,
        ),
      ];
      await open(tester);

      await tester.tap(chip('bio + restmüll', 'Restmüll'));
      await tester.pump();
      await run(tester);
      expect(
        find.text('Unter der Adresse ist der Kalender nicht erreichbar.'),
        findsOneWidget,
      );
      expect(chosen(tester, 'bio + restmüll', 'Restmüll'), isTrue);

      await run(tester);
      expect(done, isNotNull);
      // The same content: the same try.
      expect(keys[1], keys[0]);
    });

    testWidgets('speaks English', (tester) async {
      previews = [(preview: null, failure: WasteFailure.nothingNew)];
      await open(tester, locale: 'en');
      expect(
        find.text('The address gives nothing new. There is nothing to assign.'),
        findsOneWidget,
      );
    });
  });

  testWidgets('speaks English', (tester) async {
    previews = [
      (
        preview: preview(
          notes: const [WasteImportNote('cancelled_excluded', 2)],
          blocking: const [
            WasteImportBlock(
              code: 'unbounded_recurrence',
              eventKey: 'uid:u1',
              name: 'Glas',
            ),
          ],
        ),
        failure: null,
      ),
    ];
    await show(tester, locale: 'en');

    expect(
      find.text('9 collection days from Dec 14, 2026 to Jan 13, 2027'),
      findsOneWidget,
    );
    expect(find.text('2 cancelled entries are left out.'), findsOneWidget);
    expect(find.text('“Glas” repeats without an end.'), findsOneWidget);
    expect(find.text('Read in without these entries'), findsOneWidget);
    expect(find.text('Labels'), findsOneWidget);
    expect(inLabel('gelber sack', find.text('2 days')), findsOneWidget);
    expect(chip('gelber sack', 'New kind of waste'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Read in'), findsOneWidget);
  });
}
