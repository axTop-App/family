import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/waste/waste_import.dart';
import 'package:yuvomi_mobile/core/waste/waste_sources.dart';
import 'package:yuvomi_mobile/core/waste/waste_writer.dart';
import 'package:yuvomi_mobile/features/waste/waste_sources_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// The page of the collection calendars and the sheet of one.
void main() {
  setUpAll(initializeDateFormatting);

  final file = WasteSource(
    id: 1,
    name: 'Abfuhr 2027',
    version: 2,
    coverageStart: DateTime.utc(2026, 12, 14),
    coverageEnd: DateTime.utc(2027, 1, 20),
    lastImport: DateTime.utc(2026, 12, 9, 12),
  );
  final old = WasteSource(
    id: 2,
    name: 'Abfuhr 2026',
    coverageStart: DateTime.utc(2026, 1, 5),
    coverageEnd: DateTime.utc(2026, 11, 30),
    needsRefresh: true,
  );
  const address = 'https://stadt.example/abfuhr.ics';
  // Subscribed, and what it names waits for a decision.
  const feed = WasteSource(
    id: 3,
    name: 'Stadtwerke',
    fromUrl: true,
    version: 0,
    needsRefresh: true,
    url: address,
    refreshMinutes: 1440,
    needsMapping: true,
  );
  final sources = [old, file, feed];
  // Read in, and fetched every week.
  final fine = WasteSource(
    id: 4,
    name: 'Kreis',
    fromUrl: true,
    version: 3,
    coverageStart: DateTime.utc(2026, 12, 14),
    coverageEnd: DateTime.utc(2027, 3, 1),
    lastImport: DateTime.utc(2026, 12, 9, 12),
    url: 'https://kreis.example/muell.ics',
    refreshMinutes: 10080,
    nextAttempt: DateTime.utc(2026, 12, 16, 12),
  );
  // Read in once; the last fetch failed.
  final failing = WasteSource(
    id: 5,
    name: 'Zweckverband',
    fromUrl: true,
    version: 2,
    coverageStart: DateTime.utc(2026, 12, 14),
    coverageEnd: DateTime.utc(2027, 3, 1),
    url: 'https://zv.example/abfuhr.ics',
    refreshMinutes: 360,
    fetchProblem: WasteFetchProblem.status,
    failedStatus: 404,
    nextAttempt: DateTime.utc(2026, 12, 9, 18, 30),
  );

  final calls = <String>[];
  WasteFailure? answer;
  WasteImportResult? picked;

  /// What subscribing and fetching answer, and what deciding about the
  /// wordings of a subscription comes to.
  ({WasteRefresh? done, WasteFailure? failure}) fetched = (
    done: null,
    failure: WasteFailure.unanswered,
  );
  WasteImportResult? reviewed;
  bool? mapped;
  Completer<void>? fetching;

  WasteSourceActions actions() => WasteSourceActions(
    pick: (source) async {
      calls.add('pick ${source?.id}');
      return picked;
    },
    rename: (id, name) async {
      calls.add('rename $id $name');
      return answer;
    },
    delete: (id) async {
      calls.add('delete $id');
      return answer;
    },
    subscribe: (draft, key) async {
      calls.add('subscribe ${draft.trimmedName} ${draft.trimmedUrl}');
      return fetched;
    },
    refresh: (id) async {
      calls.add('refresh $id');
      await fetching?.future;
      return fetched;
    },
    review: (source) async {
      calls.add('review ${source.id}');
      return reviewed;
    },
    mappings: (source) async {
      calls.add('mappings ${source.id}');
      return mapped;
    },
  );

  WasteRefresh came(
    WasteRefreshOutcome outcome,
    WasteSource source, {
    int added = 0,
    int changed = 0,
    int removed = 0,
    WasteFetchProblem? problem,
  }) => WasteRefresh(
    outcome: outcome,
    source: source,
    added: added,
    changed: changed,
    removed: removed,
    problem: problem,
  );

  setUp(() {
    calls.clear();
    answer = null;
    picked = null;
    reviewed = null;
    mapped = null;
    fetching = null;
    fetched = (done: null, failure: WasteFailure.unanswered);
  });

  Widget app(Widget body, String locale) => MaterialApp(
    locale: Locale(locale),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: body),
  );

  Future<void> show(
    WidgetTester tester, {
    List<WasteSource>? held,
    bool write = true,
    String locale = 'de',
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      app(
        WasteSourcesView(
          sources: held ?? sources,
          actions: write ? actions() : null,
        ),
        locale,
      ),
    );
    await tester.pump();
  }

  Future<void> open(WidgetTester tester, String name) async {
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
  }

  testWidgets('names every calendar, where it is from, what it covers '
      'and how it stands', (tester) async {
    await show(tester);

    expect(find.text('Kalenderdatei einlesen'), findsOneWidget);
    expect(find.text('Abfuhr 2027'), findsOneWidget);
    expect(find.text('Datei · 14. Dez. 2026 – 20. Jan. 2027'), findsOneWidget);
    expect(find.text('Zuletzt eingelesen am 9. Dez. 2026'), findsOneWidget);
    expect(find.text('Datei · 5. Jan. 2026 – 30. Nov. 2026'), findsOneWidget);
    expect(find.text('Bringt keine künftigen Termine mehr.'), findsOneWidget);
    expect(find.text('Kalender abonnieren'), findsOneWidget);
  });

  testWidgets('says of a subscription what it covers, that nothing came '
      'from it yet, what waits and what failed', (tester) async {
    await show(tester, held: [feed, fine, failing]);

    // An address nothing came from has not run out.
    expect(find.text('Abo-Adresse · noch nichts eingelesen'), findsOneWidget);
    expect(find.text('Zuordnung offen'), findsOneWidget);
    expect(find.text('Bringt keine künftigen Termine mehr.'), findsNothing);
    expect(
      find.text('Abo-Adresse · 14. Dez. 2026 – 1. März 2027'),
      findsNWidgets(2),
    );
    expect(find.text('Zuletzt eingelesen am 9. Dez. 2026'), findsOneWidget);
    expect(find.text('Letzter Abruf gescheitert'), findsOneWidget);
  });

  testWidgets('says that there is none, and how to get one for who may '
      'write', (tester) async {
    await show(tester, held: const []);
    expect(find.text('Noch kein Abfuhrkalender'), findsOneWidget);
    expect(find.textContaining('Kalenderdatei (ICS)'), findsOneWidget);

    await show(tester, held: const [], write: false);
    expect(find.text('Noch kein Abfuhrkalender'), findsOneWidget);
    expect(find.textContaining('Kalenderdatei (ICS)'), findsNothing);
    expect(find.text('Kalenderdatei einlesen'), findsNothing);
    expect(find.text('Kalender abonnieren'), findsNothing);
  });

  testWidgets('an account that may only read sees the calendars and can '
      'change nothing', (tester) async {
    await show(tester, write: false);

    expect(find.text('Abfuhr 2027'), findsOneWidget);
    expect(find.text('Kalenderdatei einlesen'), findsNothing);
    await open(tester, 'Abfuhr 2027');
    expect(find.text('Kalender bearbeiten'), findsNothing);
  });

  group('the page', () {
    Future<void> page(
      WidgetTester tester,
      List<WasteSource> held,
      Future<void> Function() read,
    ) async {
      await tester.pumpWidget(
        app(
          WasteSourcesPage(sources: held, read: read, actions: actions()),
          'de',
        ),
      );
    }

    testWidgets('holding no calendar reads before it says so', (tester) async {
      final done = Completer<void>();
      var reads = 0;
      await page(tester, const [], () {
        reads++;
        return done.future;
      });
      await tester.pump();

      expect(reads, 1);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Noch kein Abfuhrkalender'), findsNothing);

      done.complete();
      await tester.pumpAndSettle();
      expect(find.text('Noch kein Abfuhrkalender'), findsOneWidget);
    });

    testWidgets('holding calendars shows them while it reads, and reads '
        'again when pulled down', (tester) async {
      var reads = 0;
      final done = Completer<void>();
      await page(tester, sources, () {
        reads++;
        return reads == 1 ? done.future : Future.value();
      });
      await tester.pump();
      expect(reads, 1);
      expect(find.text('Abfuhr 2027'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      done.complete();
      await tester.pumpAndSettle();

      await tester.fling(find.text('Abfuhr 2027'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(reads, 2);
    });
  });

  testWidgets('reading in a file says what came of it; giving up says '
      'nothing', (tester) async {
    await show(tester);

    await tester.tap(find.text('Kalenderdatei einlesen'));
    await tester.pumpAndSettle();
    expect(calls, ['pick null']);
    expect(find.byType(SnackBar), findsNothing);

    picked = const WasteImportResult(
      sourceName: 'Abfuhr 2027',
      added: 5,
      changed: 1,
      removed: 2,
    );
    await tester.tap(find.text('Kalenderdatei einlesen'));
    await tester.pumpAndSettle();
    expect(
      find.text('„Abfuhr 2027“ eingelesen: 5 neu, 1 geändert, 2 entfernt.'),
      findsOneWidget,
    );
  });

  group('the sheet of a calendar', () {
    testWidgets('sends a name only when it changed', (tester) async {
      await show(tester);
      await open(tester, 'Abfuhr 2027');

      expect(find.text('Kalender bearbeiten'), findsOneWidget);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      expect(find.text('Kalender bearbeiten'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);

      await open(tester, 'Abfuhr 2027');
      await tester.enterText(find.byType(TextField), ' Abfuhrkalender Stadt ');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(calls, ['rename 1 Abfuhrkalender Stadt']);
      expect(find.text('Kalender umbenannt.'), findsOneWidget);
    });

    testWidgets('a name typed before going on to something else is '
        'filed', (tester) async {
      await show(tester);
      await open(tester, 'Abfuhr 2027');
      await tester.enterText(find.byType(TextField), 'Stadt');
      await tester.tap(find.text('Erneut einlesen'));
      await tester.pumpAndSettle();
      expect(calls.first, 'rename 1 Stadt');
      expect(calls, hasLength(greaterThan(1)));
    });

    testWidgets('takes a name as long as the server does', (tester) async {
      final long = 'a' * 120;
      await show(tester, held: [WasteSource(id: 9, name: long)]);
      await open(tester, long);

      await tester.enterText(find.byType(TextField), '${long}b');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(calls, ['rename 9 ${long}b']);

      calls.clear();
      await open(tester, long);
      await tester.enterText(find.byType(TextField), 'c' * 170);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(calls, ['rename 9 ${'c' * 150}']);
    });

    testWidgets('wants a name, and a refusal stands in the sheet', (
      tester,
    ) async {
      await show(tester);
      await open(tester, 'Abfuhr 2027');

      await tester.enterText(find.byType(TextField), '  ');
      await tester.tap(find.text('Speichern'));
      await tester.pump();
      expect(find.text('Gib dem Kalender einen Namen.'), findsOneWidget);
      expect(calls, isEmpty);

      answer = WasteFailure.offline;
      await tester.enterText(find.byType(TextField), 'Stadt');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(find.text('Kalender bearbeiten'), findsOneWidget);
    });

    testWidgets('reads a calendar from a file in again', (tester) async {
      picked = const WasteImportResult(
        sourceName: 'Abfuhr 2027',
        added: 1,
        removed: 1,
      );
      await show(tester);
      await open(tester, 'Abfuhr 2027');

      expect(
        find.text('Eine neue Datei ersetzt die Termine dieses Kalenders.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Erneut einlesen'));
      await tester.pumpAndSettle();

      expect(calls, ['pick 1']);
      expect(
        find.text('„Abfuhr 2027“ eingelesen: 1 neu, 0 geändert, 1 entfernt.'),
        findsOneWidget,
      );
    });

    testWidgets('leads to what the wordings stand for, and says when '
        'something was saved there', (tester) async {
      mapped = true;
      await show(tester);
      await open(tester, 'Abfuhr 2027');

      expect(
        find.text('Welche Bezeichnung zu welcher Abfallart gehört.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Zuordnungen'));
      await tester.pumpAndSettle();

      expect(calls, ['mappings 1']);
      expect(find.text('Kalender bearbeiten'), findsNothing);
      expect(find.text('Zuordnungen gespeichert.'), findsOneWidget);
    });

    testWidgets('says nothing where the wordings were only looked at, for '
        'a subscription too', (tester) async {
      mapped = false;
      await show(tester);
      await open(tester, 'Stadtwerke');

      await tester.ensureVisible(find.text('Zuordnungen'));
      await tester.tap(find.text('Zuordnungen'));
      await tester.pumpAndSettle();

      expect(calls, ['mappings 3']);
      expect(find.text('Zuordnungen gespeichert.'), findsNothing);
    });

    testWidgets('of a subscription names its address and how often it is '
        'fetched, and that neither can be changed', (tester) async {
      await show(tester, held: [fine]);
      await open(tester, 'Kreis');

      expect(find.text('Erneut einlesen'), findsNothing);
      expect(find.text('https://kreis.example/muell.ics'), findsOneWidget);
      expect(find.text('Abruf: wöchentlich'), findsOneWidget);
      expect(find.text('Jetzt aktualisieren'), findsOneWidget);
      expect(find.text('Zuordnung prüfen'), findsNothing);
      expect(
        find.textContaining('Adresse und Abstand lassen sich nicht ändern'),
        findsOneWidget,
      );
      expect(find.textContaining('Nächster Versuch'), findsNothing);
      expect(find.text('Löschen'), findsOneWidget);
    });

    testWidgets('of a subscription is renamed like any calendar', (
      tester,
    ) async {
      await show(tester, held: [fine]);
      await open(tester, 'Kreis');

      await tester.enterText(find.byType(TextField), 'Landkreis');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(calls, ['rename 4 Landkreis']);
    });

    testWidgets('of a subscription says why the last fetch failed and '
        'when the server tries again', (tester) async {
      await show(tester, held: [failing]);
      await open(tester, 'Zweckverband');

      expect(
        find.text('Die Adresse antwortet mit einem Fehler (404).'),
        findsOneWidget,
      );
      expect(find.textContaining('Nächster Versuch: 9. Dez. 2026'), findsOne);
      expect(find.text('Abruf: alle 6 Stunden'), findsOneWidget);
      expect(find.text('Jetzt aktualisieren'), findsOneWidget);
    });

    testWidgets('of a subscription whose wordings wait leads to them '
        'instead of fetching', (tester) async {
      reviewed = const WasteImportResult(sourceName: 'Stadtwerke', added: 4);
      await show(tester);
      await open(tester, 'Stadtwerke');

      expect(find.text(address), findsOneWidget);
      expect(find.text('Abruf: täglich'), findsOneWidget);
      expect(
        find.textContaining('ruft der Server ihn nicht von selbst ab'),
        findsOneWidget,
      );
      expect(find.text('Jetzt aktualisieren'), findsNothing);
      await tester.tap(find.text('Zuordnung prüfen'));
      await tester.pumpAndSettle();

      expect(calls, ['review 3']);
      expect(
        find.text('„Stadtwerke“ eingelesen: 4 neu, 0 geändert, 0 entfernt.'),
        findsOneWidget,
      );
    });

    testWidgets('fetches a subscription now and says that nothing '
        'changed', (tester) async {
      fetching = Completer<void>();
      fetched = (
        done: came(WasteRefreshOutcome.unchanged, fine),
        failure: null,
      );
      await show(tester, held: [fine]);
      await open(tester, 'Kreis');

      await tester.tap(find.text('Jetzt aktualisieren'));
      await tester.pump();
      // The sheet waits, and nothing in it answers a tap.
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.text('Jetzt aktualisieren'), warnIfMissed: false);
      await tester.tap(find.text('Löschen'), warnIfMissed: false);
      await tester.pump();
      expect(calls, ['refresh 4']);

      fetching!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Kalender bearbeiten'), findsNothing);
      expect(find.text('„Kreis“ ist unverändert.'), findsOneWidget);
    });

    testWidgets('fetches a subscription now and says what was read '
        'in', (tester) async {
      fetched = (
        done: came(
          WasteRefreshOutcome.committed,
          fine,
          added: 2,
          changed: 1,
          removed: 3,
        ),
        failure: null,
      );
      await show(tester, held: [fine]);
      await open(tester, 'Kreis');

      await tester.tap(find.text('Jetzt aktualisieren'));
      await tester.pumpAndSettle();
      expect(
        find.text('„Kreis“ eingelesen: 2 neu, 1 geändert, 3 entfernt.'),
        findsOneWidget,
      );
    });

    testWidgets('goes on to the wordings where a fetch names a new '
        'one', (tester) async {
      fetched = (
        done: came(WasteRefreshOutcome.needsMapping, fine),
        failure: null,
      );
      await show(tester, held: [fine]);
      await open(tester, 'Kreis');

      await tester.tap(find.text('Jetzt aktualisieren'));
      await tester.pumpAndSettle();
      expect(calls, ['refresh 4', 'review 4']);
      // Nobody decided: nothing is said.
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('says why a fetch by hand failed', (tester) async {
      fetched = (
        done: came(
          WasteRefreshOutcome.failed,
          failing,
          problem: WasteFetchProblem.status,
        ),
        failure: null,
      );
      await show(tester, held: [failing]);
      await open(tester, 'Zweckverband');

      await tester.tap(find.text('Jetzt aktualisieren'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Abruf gescheitert: Die Adresse antwortet mit einem Fehler (404).',
        ),
        findsOneWidget,
      );
    });

    testWidgets('keeps a fetch the server did not take in the sheet', (
      tester,
    ) async {
      fetched = (done: null, failure: WasteFailure.busy);
      await show(tester, held: [fine]);
      await open(tester, 'Kreis');

      await tester.tap(find.text('Jetzt aktualisieren'));
      await tester.pumpAndSettle();
      expect(find.text('Kalender bearbeiten'), findsOneWidget);
      expect(find.textContaining('ruft diese Adresse gerade ab'), findsOne);

      fetched = (done: null, failure: WasteFailure.offline);
      await tester.tap(find.text('Jetzt aktualisieren'));
      await tester.pumpAndSettle();
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(calls, ['refresh 4', 'refresh 4']);
    });

    testWidgets('deletes after asking, and says what goes with it', (
      tester,
    ) async {
      await show(tester);
      await open(tester, 'Abfuhr 2026');

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('„Abfuhr 2026“ löschen?'), findsOneWidget);
      expect(
        find.text(
          'Die Abholungen aus diesem Kalender verschwinden. Die Abfallarten '
          'bleiben.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Abbrechen').last);
      await tester.pumpAndSettle();
      expect(calls, isEmpty);

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();
      expect(calls, ['delete 2']);
      expect(find.text('Kalender gelöscht.'), findsOneWidget);
    });
  });

  group('subscribing', () {
    Future<void> subscribe(WidgetTester tester) async {
      await tester.tap(find.text('Kalender abonnieren'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Stadtwerke');
      await tester.enterText(find.byType(TextField).last, address);
      await tester.tap(find.text('Abonnieren'));
      await tester.pumpAndSettle();
    }

    testWidgets('leads to the wordings the calendar names', (tester) async {
      fetched = (
        done: came(WasteRefreshOutcome.needsMapping, feed),
        failure: null,
      );
      reviewed = const WasteImportResult(sourceName: 'Stadtwerke', added: 6);
      await show(tester, held: const []);

      await subscribe(tester);

      expect(calls, ['subscribe Stadtwerke $address', 'review 3']);
      expect(
        find.text('„Stadtwerke“ eingelesen: 6 neu, 0 geändert, 0 entfernt.'),
        findsOneWidget,
      );
    });

    testWidgets('says that the calendar is there where the first fetch '
        'failed', (tester) async {
      fetched = (
        done: came(
          WasteRefreshOutcome.failed,
          const WasteSource(id: 8, name: 'Stadtwerke', fromUrl: true),
          problem: WasteFetchProblem.unreachable,
        ),
        failure: null,
      );
      await show(tester, held: const []);

      await subscribe(tester);

      expect(calls, ['subscribe Stadtwerke $address']);
      expect(
        find.text(
          '„Stadtwerke“ ist abonniert, der erste Abruf ist aber '
          'gescheitert: Unter der Adresse ist der Kalender nicht erreichbar.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('given up says nothing', (tester) async {
      await show(tester, held: const []);
      await tester.tap(find.text('Kalender abonnieren'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();

      expect(calls, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });
  });

  testWidgets('speaks English', (tester) async {
    await show(tester, locale: 'en');

    expect(find.text('Read in a calendar file'), findsOneWidget);
    expect(find.text('Subscribe to a calendar'), findsOneWidget);
    expect(find.text('File · Dec 14, 2026 – Jan 20, 2027'), findsOneWidget);
    expect(find.text('Last read in on Dec 9, 2026'), findsOneWidget);
    expect(find.text('Subscription · nothing read in yet'), findsOneWidget);
    expect(find.text('Labels to assign'), findsOneWidget);
    expect(find.text('Brings no more collections ahead.'), findsOneWidget);
    await open(tester, 'Abfuhr 2027');
    expect(find.text('Edit calendar'), findsOneWidget);
    expect(find.text('Read in again'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await show(tester, held: [failing], locale: 'en');
    expect(find.text('Last fetch failed'), findsOneWidget);
    await open(tester, 'Zweckverband');
    expect(
      find.text('The address answers with an error (404).'),
      findsOneWidget,
    );
    expect(find.text('Fetched: every 6 hours'), findsOneWidget);
    expect(find.textContaining('Next try: Dec 9, 2026'), findsOneWidget);
    expect(find.text('Refresh now'), findsOneWidget);
  });
}
