import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/waste/waste_schedules.dart';
import 'package:yuvomi_mobile/core/waste/waste_types.dart';
import 'package:yuvomi_mobile/core/waste/waste_writer.dart';
import 'package:yuvomi_mobile/features/waste/waste_types_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// The page of the kinds of waste and the sheet of one.
void main() {
  const rest = WasteType(id: 1, name: 'Restmüll', color: '#78808C');
  const paper = WasteType(
    id: 2,
    name: 'Papier',
    color: '#D97706',
    sortOrder: 1,
  );
  const green = WasteType(
    id: 3,
    name: 'Grünschnitt',
    color: '#123456',
    sortOrder: 2,
  );
  const glass = WasteType(
    id: 4,
    name: 'Glas',
    color: '#059669',
    archived: true,
    sortOrder: 3,
  );
  const types = [rest, paper, green, glass];
  // A Wednesday.
  final today = DateTime.utc(2026, 12, 9);
  final rhythms = [
    WasteSchedule(
      id: 1,
      typeId: 1,
      kind: WasteRecurrence.weekly,
      anchor: DateTime.utc(2026, 12, 2),
      interval: 2,
      weekdays: const {3},
    ),
    WasteSchedule(
      id: 2,
      typeId: 2,
      kind: WasteRecurrence.monthWeekday,
      anchor: DateTime.utc(2027, 1, 12),
      weekdays: const {2},
      monthDay: 2,
      validUntil: DateTime.utc(2027, 12, 31),
    ),
    WasteSchedule(
      id: 3,
      typeId: 4,
      kind: WasteRecurrence.monthDay,
      anchor: DateTime.utc(2026, 11, 30),
      monthDay: -1,
      active: false,
    ),
  ];

  setUpAll(initializeDateFormatting);

  final calls = <String>[];
  final keys = <String>[];
  final orders = <List<int>>[];
  WasteFailure? answer;
  (WasteTypeDraft, WasteTypeDraft)? changed;
  WasteTypeDraft? added;
  (WasteScheduleDraft, WasteScheduleDraft)? rhythmChanged;
  WasteScheduleDraft? rhythmAdded;
  WasteTypeActions actions() => WasteTypeActions(
    add: (draft, key) async {
      calls.add('add ${draft.trimmedName}');
      keys.add(key);
      added = draft;
      return answer;
    },
    update: (id, before, draft) async {
      calls.add('update $id');
      changed = (before, draft);
      return answer;
    },
    archive: (id, archived) async {
      calls.add('archive $id $archived');
      return answer;
    },
    delete: (id) async {
      calls.add('delete $id');
      return answer;
    },
    order: (wanted) async {
      orders.add([for (final type in wanted) type.id]);
      return answer;
    },
    addSchedule: (typeId, draft, key) async {
      calls.add('add rhythm $typeId');
      rhythmAdded = draft;
      return answer;
    },
    updateSchedule: (id, before, draft) async {
      calls.add('update rhythm $id');
      rhythmChanged = (before, draft);
      return answer;
    },
    deleteSchedule: (id) async {
      calls.add('delete rhythm $id');
      return answer;
    },
  );

  setUp(() {
    calls.clear();
    keys.clear();
    orders.clear();
    answer = null;
    changed = null;
    added = null;
    rhythmChanged = null;
    rhythmAdded = null;
  });

  Future<void> show(
    WidgetTester tester, {
    List<WasteType> held = types,
    List<WasteSchedule> schedules = const [],
    bool write = true,
    String locale = 'de',
  }) async {
    // Tall enough for every kind with its rhythms.
    tester.view.physicalSize = const Size(1080, 2600);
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
          body: WasteTypesView(
            types: held,
            schedules: schedules,
            today: today,
            actions: write ? actions() : null,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> open(WidgetTester tester, String name) async {
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
  }

  double top(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  testWidgets('names the kinds in the order of the household and the '
      'archived ones under them', (tester) async {
    await show(tester);

    expect(top(tester, 'Restmüll'), lessThan(top(tester, 'Papier')));
    expect(top(tester, 'Papier'), lessThan(top(tester, 'Grünschnitt')));
    expect(top(tester, 'Grünschnitt'), lessThan(top(tester, 'Archiviert')));
    expect(top(tester, 'Archiviert'), lessThan(top(tester, 'Glas')));
    expect(find.text('Abfallart hinzufügen'), findsOneWidget);
    expect(find.byIcon(Icons.drag_handle), findsNWidgets(3));
  });

  testWidgets('says so where the household has no kind of waste', (
    tester,
  ) async {
    await show(tester, held: const []);

    expect(find.text('Noch keine Abfallarten'), findsOneWidget);
    expect(find.text('Abfallart hinzufügen'), findsOneWidget);

    await show(tester, held: const [], write: false);
    expect(find.text('Noch keine Abfallarten'), findsOneWidget);
    expect(find.text('Abfallart hinzufügen'), findsNothing);
  });

  testWidgets('a tap opens the sheet with name and colour; saving sends '
      'what the sheet opened with and what it holds now', (tester) async {
    await show(tester);
    await open(tester, 'Grünschnitt');

    expect(find.text('Abfallart bearbeiten'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Grünschnitt'), findsOneWidget);
    // The ten of the app and its own.
    expect(find.bySemanticsLabel(RegExp(r'^Farbe \d+$')), findsNWidgets(11));
    expect(find.text('Mit einer Vorlage starten'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Gartenabfall');
    await tester.tap(find.bySemanticsLabel('Farbe 3'));
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    expect(calls, ['update 3']);
    expect(changed!.$1.name, 'Grünschnitt');
    expect(changed!.$1.color, '#123456');
    expect(changed!.$2.name, 'Gartenabfall');
    expect(changed!.$2.color, '#16A34A');
    expect(find.text('Abfallart gespeichert.'), findsOneWidget);
    expect(find.text('Abfallart bearbeiten'), findsNothing);
  });

  testWidgets('a new kind starts from a preset that gives name, colour '
      'and icon; a preset whose name is taken is not offered', (tester) async {
    await show(tester);
    await tester.tap(find.text('Abfallart hinzufügen'));
    await tester.pumpAndSettle();

    expect(find.text('Neue Abfallart'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Bioabfall'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Sperrmüll'), findsOneWidget);
    // Taken, the archived one too.
    expect(find.widgetWithText(ActionChip, 'Restmüll'), findsNothing);
    expect(find.widgetWithText(ActionChip, 'Papier'), findsNothing);
    expect(find.widgetWithText(ActionChip, 'Glas'), findsNothing);
    expect(find.text('Archivieren'), findsNothing);
    expect(find.text('Löschen'), findsNothing);

    await tester.tap(find.widgetWithText(ActionChip, 'Sperrmüll'));
    await tester.pump();
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    expect(calls, ['add Sperrmüll']);
    expect(added!.color, '#D946EF');
    expect(added!.icon, 'armchair');
    expect(find.text('Abfallart gespeichert.'), findsOneWidget);
  });

  testWidgets('a kind needs a name; the same one goes again under the '
      'same key, another one under a new key', (tester) async {
    answer = WasteFailure.unanswered;
    await show(tester);
    await tester.tap(find.text('Abfallart hinzufügen'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Speichern'));
    await tester.pump();
    expect(find.text('Der Name fehlt.'), findsOneWidget);
    expect(calls, isEmpty);

    await tester.enterText(find.byType(TextField), 'Altkleider');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Es kam keine Antwort.'), findsOneWidget);
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Kleider');
    answer = null;
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    expect(calls, ['add Altkleider', 'add Altkleider', 'add Kleider']);
    expect(added!.icon, isNull);
    expect(keys[1], keys[0]);
    expect(keys[2], isNot(keys[0]));
  });

  testWidgets('a name that is too long is said and not sent', (tester) async {
    await show(tester);
    await tester.tap(find.text('Abfallart hinzufügen'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'n' * 101);
    await tester.tap(find.text('Speichern'));
    await tester.pump();

    expect(find.text('Der Text ist zu lang.'), findsOneWidget);
    expect(calls, isEmpty);
  });

  testWidgets('a kind is archived, an archived one taken back out', (
    tester,
  ) async {
    await show(tester);
    await open(tester, 'Papier');
    await tester.tap(find.text('Archivieren'));
    await tester.pumpAndSettle();

    expect(calls, ['archive 2 true']);
    expect(find.text('„Papier“ archiviert.'), findsOneWidget);

    await open(tester, 'Glas');
    expect(find.text('Archivieren'), findsNothing);
    await tester.tap(find.text('Wiederherstellen'));
    await tester.pumpAndSettle();

    expect(calls.last, 'archive 4 false');
    expect(find.text('„Glas“ wiederhergestellt.'), findsOneWidget);
  });

  testWidgets('deleting asks first', (tester) async {
    await show(tester);
    await open(tester, 'Grünschnitt');
    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();

    expect(find.text('Abfallart „Grünschnitt“ löschen?'), findsOneWidget);
    await tester.tap(find.text('Abbrechen').last);
    await tester.pumpAndSettle();
    expect(calls, isEmpty);

    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Löschen').last);
    await tester.pumpAndSettle();

    expect(calls, ['delete 3']);
    expect(find.text('Abfallart gelöscht.'), findsOneWidget);
  });

  testWidgets('a kind that is still in use stays, and the sheet names '
      'archiving', (tester) async {
    answer = WasteFailure.inUse;
    await show(tester);
    await open(tester, 'Restmüll');
    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Löschen').last);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Diese Abfallart hat noch Rhythmen oder Abholungen. Archiviere sie '
        'stattdessen.',
      ),
      findsOneWidget,
    );
    expect(find.text('Abfallart bearbeiten'), findsOneWidget);
  });

  group('dragging', () {
    Future<void> dragLastToTop(WidgetTester tester) async {
      final from = tester.getCenter(find.byIcon(Icons.drag_handle).last);
      final to = tester.getCenter(find.byIcon(Icons.drag_handle).first);
      final gesture = await tester.startGesture(from);
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 1; i <= 10; i++) {
        await gesture.moveTo(
          Offset(from.dx, from.dy + (to.dy - from.dy - 20) * i / 10),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await gesture.up();
      await tester.pumpAndSettle();
    }

    testWidgets('a kind up sends the kinds that are not archived in the '
        'new order', (tester) async {
      await show(tester);

      await dragLastToTop(tester);

      expect(orders.single, [3, 1, 2]);
    });

    testWidgets('an order the server did not take is said', (tester) async {
      answer = WasteFailure.offline;
      await show(tester);

      await dragLastToTop(tester);

      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      // What the device holds shows again.
      expect(top(tester, 'Restmüll'), lessThan(top(tester, 'Grünschnitt')));
    });
  });

  testWidgets('an account that may only read sees the kinds and can '
      'change nothing', (tester) async {
    await show(tester, write: false);

    expect(find.text('Restmüll'), findsOneWidget);
    expect(find.text('Glas'), findsOneWidget);
    expect(find.text('Abfallart hinzufügen'), findsNothing);
    expect(find.byIcon(Icons.drag_handle), findsNothing);
    await open(tester, 'Restmüll');
    expect(find.text('Abfallart bearbeiten'), findsNothing);
  });

  group('the page', () {
    Future<void> page(
      WidgetTester tester,
      List<WasteType> held,
      Future<void> Function() read,
    ) => tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: WasteTypesPage(
            types: held,
            today: today,
            read: read,
            actions: actions(),
          ),
        ),
      ),
    );

    testWidgets('reads once before it says that there are no kinds', (
      tester,
    ) async {
      var reads = 0;
      final done = Completer<void>();
      Future<void> read() {
        reads++;
        return done.future;
      }

      await page(tester, const [], read);
      await tester.pump();
      expect(reads, 1);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Noch keine Abfallarten'), findsNothing);

      // The read brought them.
      await page(tester, types, read);
      await tester.pump();
      expect(find.text('Restmüll'), findsOneWidget);

      // Or it brought none.
      await page(tester, const [], read);
      done.complete();
      await tester.pumpAndSettle();
      expect(find.text('Noch keine Abfallarten'), findsOneWidget);
      expect(reads, 1);
    });

    testWidgets('holding kinds it shows them while it reads, and reads '
        'again when pulled down', (tester) async {
      var reads = 0;
      final done = Completer<void>();
      await page(tester, types, () {
        reads++;
        return reads == 1 ? done.future : Future.value();
      });
      await tester.pump();
      expect(reads, 1);
      expect(find.text('Restmüll'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      done.complete();
      await tester.pumpAndSettle();

      await tester.fling(find.text('Restmüll'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(reads, 2);
    });
  });

  group('rhythms', () {
    testWidgets('stand under their kind as a sentence, with the end and '
        '"paused" where that holds', (tester) async {
      await show(tester, schedules: rhythms);

      expect(find.text('Alle 2 Wochen: Mi'), findsOneWidget);
      expect(find.text('Monatlich am zweiten Dienstag'), findsOneWidget);
      expect(find.text('ab 12. Jan. 2027 · bis 31. Dez. 2027'), findsOneWidget);
      expect(find.text('Monatlich am letzten Tag'), findsOneWidget);
      expect(find.text('pausiert'), findsOneWidget);
      expect(
        top(tester, 'Restmüll'),
        lessThan(top(tester, 'Alle 2 Wochen: Mi')),
      );
      expect(top(tester, 'Alle 2 Wochen: Mi'), lessThan(top(tester, 'Papier')));
      // The archived kind keeps its rhythm.
      expect(
        top(tester, 'Glas'),
        lessThan(top(tester, 'Monatlich am letzten Tag')),
      );
      // One for every kind that is in use.
      expect(find.text('Rhythmus hinzufügen'), findsNWidgets(3));
    });

    testWidgets('a tap opens the sheet of the rhythm; saving sends what '
        'it opened with and what it holds now', (tester) async {
      await show(tester, schedules: rhythms);
      await open(tester, 'Alle 2 Wochen: Mi');

      expect(find.text('Rhythmus bearbeiten'), findsOneWidget);
      await tester.tap(find.byTooltip('Abstand erhöhen'));
      await tester.pump();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(calls, ['update rhythm 1']);
      expect(rhythmChanged!.$2.changesOver(rhythmChanged!.$1), {'interval': 3});
      expect(find.text('Rhythmus gespeichert.'), findsOneWidget);
    });

    testWidgets('a new one is filed for the kind it was asked for', (
      tester,
    ) async {
      await show(tester, schedules: rhythms);

      // Under "Grünschnitt", the third kind.
      await tester.tap(find.text('Rhythmus hinzufügen').last);
      await tester.pumpAndSettle();
      expect(find.text('Neuer Rhythmus'), findsOneWidget);
      expect(find.text('Grünschnitt'), findsNWidgets(2));
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(calls, ['add rhythm 3']);
      expect(rhythmAdded!.fields['weekdays'], ['WE']);
      expect(find.text('Rhythmus gespeichert.'), findsOneWidget);
    });

    testWidgets('is deleted from its sheet', (tester) async {
      await show(tester, schedules: rhythms);
      await open(tester, 'Monatlich am letzten Tag');

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();

      expect(calls, ['delete rhythm 3']);
      expect(find.text('Rhythmus gelöscht.'), findsOneWidget);
    });

    testWidgets('an account that may only read sees them and can change '
        'nothing', (tester) async {
      await show(tester, schedules: rhythms, write: false);

      expect(find.text('Alle 2 Wochen: Mi'), findsOneWidget);
      expect(find.text('Rhythmus hinzufügen'), findsNothing);
      await open(tester, 'Alle 2 Wochen: Mi');
      expect(find.text('Rhythmus bearbeiten'), findsNothing);
    });

    testWidgets('speak English', (tester) async {
      await show(tester, schedules: rhythms, locale: 'en');

      expect(find.text('Every 2 weeks: Wed'), findsOneWidget);
      expect(find.text('Monthly on the second Tuesday'), findsOneWidget);
      expect(find.text('Monthly on the last day'), findsOneWidget);
      expect(find.text('paused'), findsOneWidget);
      expect(find.text('Add a schedule'), findsNWidgets(3));
    });
  });

  testWidgets('speaks English', (tester) async {
    await show(tester, locale: 'en');

    expect(find.text('Add a kind of waste'), findsOneWidget);
    expect(find.text('Archived'), findsOneWidget);
    await tester.tap(find.text('Add a kind of waste'));
    await tester.pumpAndSettle();
    expect(find.text('New kind of waste'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'General waste'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Bulky waste'), findsOneWidget);
    expect(find.text('Start from a preset'), findsOneWidget);
  });
}
