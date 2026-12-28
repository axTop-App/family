import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_patterns.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_writer.dart';
import 'package:yuvomi_mobile/features/schedule/schedule_pattern_screen.dart';
import 'package:yuvomi_mobile/features/schedule/schedule_patterns_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// The page of the own patterns and the page of one pattern: what they
/// show, ask, check and hand on.
void main() {
  const early = ShiftType(
    id: 2,
    name: 'Frühschicht',
    shortCode: 'F',
    start: '06:00',
    end: '14:00',
    createdBy: 1,
    fields: [ShiftField(id: 7, name: 'Station')],
  );
  const night = ShiftType(
    id: 1,
    name: 'Nachtschicht',
    start: '22:00',
    end: '06:00',
    createdBy: 1,
  );
  const onCall = ShiftType(
    id: 3,
    name: 'Bereitschaft',
    shortCode: 'B',
    createdBy: 4,
  );
  final today = DateTime.utc(2026, 12, 10);

  ShiftPattern pattern(
    int id,
    String name, {
    DateTime? anchor,
    int cycle = 7,
    DateTime? from,
    DateTime? until,
    bool active = true,
    Map<int, List<PatternShift>> days = const {},
  }) => ShiftPattern(
    id: id,
    userId: 1,
    name: name,
    anchor: anchor ?? DateTime.utc(2026, 12, 7),
    cycle: cycle,
    validFrom: from,
    validUntil: until,
    active: active,
    days: days,
  );

  final rota = pattern(
    1,
    'Wechselschicht',
    cycle: 14,
    days: {
      0: [
        const PatternShift(typeId: 2, values: {7: '3B'}),
      ],
      9: [const PatternShift(typeId: 1)],
    },
  );

  late List<ShiftPattern> patterns;
  late List<ShiftType> types;
  late StateSetter rebuild;
  var mayWrite = true;

  /// What the server is made to answer next: a failure of the schedule or
  /// a sentence of the administration.
  Object? answer;
  ({int? id, Object? failure})? made;

  final added = <({PatternDraft draft, String key})>[];
  final changed = <({int id, PatternDraft before, PatternDraft draft})>[];
  final deleted = <int>[];
  var closed = 0;

  SchedulePatternActions actions() => SchedulePatternActions(
    add: (draft, key) async {
      added.add((draft: draft, key: key));
      return made ?? (id: 9, failure: answer);
    },
    change: (id, before, draft) async {
      changed.add((id: id, before: before, draft: draft));
      return answer;
    },
    delete: (id) async {
      deleted.add(id);
      return answer;
    },
  );

  setUp(() {
    patterns = [rota];
    types = const [onCall, early, night];
    answer = null;
    made = null;
    added.clear();
    changed.clear();
    deleted.clear();
    closed = 0;
  });

  Widget app(String locale, Widget home) => MaterialApp(
    locale: Locale(locale),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );

  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// The page of one pattern: a new one, or the one with the number [id].
  Future<void> open(
    WidgetTester tester, {
    int? id,
    bool writes = true,
    String locale = 'de',
    String? person,
  }) async {
    tall(tester);
    mayWrite = writes;
    await tester.pumpWidget(
      app(
        locale,
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return PatternEditor(
              id: id,
              patterns: patterns,
              types: types,
              today: today,
              actions: mayWrite ? actions() : null,
              onClose: () => closed++,
              person: person,
            );
          },
        ),
      ),
    );
    await tester.pump();
  }

  /// What the device holds after reading the schedule again.
  Future<void> reread(
    WidgetTester tester, {
    List<ShiftPattern>? held,
    List<ShiftType>? kinds,
    bool? writes,
  }) async {
    rebuild(() {
      patterns = held ?? patterns;
      types = kinds ?? types;
      mayWrite = writes ?? mayWrite;
    });
    await tester.pumpAndSettle();
  }

  Future<void> enter(WidgetTester tester, String label, String text) async {
    await tester.enterText(find.widgetWithText(TextField, label), text);
    await tester.pump();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
  }

  /// Adds a shift of the kind shown as [kind] to the day [number].
  Future<void> addShift(WidgetTester tester, int number, String kind) async {
    await tester.tap(find.text('Schicht hinzufügen').at(number - 1));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(SimpleDialog), matching: find.text(kind)),
    );
    await tester.pumpAndSettle();
  }

  /// Chooses [date] (`24.12.2026`) for the day under [label].
  Future<void> pick(WidgetTester tester, String label, String date) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(InputDatePickerFormField), date);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  const earlyText = 'Frühschicht · 06:00 – 14:00';
  const nightText = 'Nachtschicht · 22:00 – morgen 06:00';

  group('the page of the patterns', () {
    final opened = <int>[];
    var adds = 0;

    Future<void> show(
      WidgetTester tester, {
      bool writes = true,
      String locale = 'de',
      String? person,
      Widget? choice,
    }) async {
      tall(tester);
      opened.clear();
      adds = 0;
      await tester.pumpWidget(
        app(
          locale,
          Scaffold(
            body: SchedulePatternsPage(
              patterns: patterns,
              today: today,
              onOpen: (pattern) => opened.add(pattern.id),
              onAdd: writes ? () => adds++ : null,
              person: person,
              choice: choice,
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('names every pattern with its cycle, its beginning, its '
        'time and whether it is off', (tester) async {
      patterns = [
        pattern(1, 'Wechselschicht', anchor: DateTime.utc(2026, 11, 23)),
        pattern(
          2,
          'Januar',
          cycle: 1,
          from: DateTime.utc(2027, 1, 1),
          until: DateTime.utc(2027, 1, 31),
        ),
        pattern(3, 'Ab März', from: DateTime.utc(2027, 3, 1)),
        pattern(4, 'Alt', until: DateTime.utc(2026, 11, 30), active: false),
      ];
      await show(tester);
      expect(find.text('Wechselschicht'), findsOneWidget);
      // Without an end of its own it is followed until "Januar" begins.
      expect(
        find.text(
          '7 Tage · Beginn Mo., 23. Nov. 2026\n'
          'Ab Fr., 1. Jan. 2027 verdeckt von „Januar“',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          '1 Tag · Beginn Mo., 7. Dez. 2026\n'
          'Gültig Fr., 1. Jan. 2027 – So., 31. Jan. 2027',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          '7 Tage · Beginn Mo., 7. Dez. 2026\nGültig ab Mo., 1. März 2027',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          '7 Tage · Beginn Mo., 7. Dez. 2026\n'
          'Gültig bis Mo., 30. Nov. 2026\nNicht aktiv',
        ),
        findsOneWidget,
      );
      // Only one of them says something about today.
      expect(find.textContaining('Vorrang'), findsNothing);
      expect(find.textContaining('Heute verdeckt'), findsNothing);

      await tester.tap(find.text('Januar'));
      expect(opened, [2]);
      await tester.tap(find.text('Muster hinzufügen'));
      expect(adds, 1);
    });

    testWidgets('says which one is followed where two are valid today', (
      tester,
    ) async {
      patterns = [
        pattern(2, 'Neu', from: DateTime.utc(2026, 12, 1)),
        pattern(1, 'Wechselschicht'),
        pattern(3, 'Später', from: DateTime.utc(2027, 1, 1)),
      ];
      await show(tester);
      expect(
        find.text(
          '7 Tage · Beginn Mo., 7. Dez. 2026\n'
          'Gültig ab Di., 1. Dez. 2026\nHat heute Vorrang',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          '7 Tage · Beginn Mo., 7. Dez. 2026\nHeute verdeckt von „Neu“',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Vorrang'), findsOneWidget);
      expect(find.textContaining('verdeckt'), findsOneWidget);
    });

    testWidgets('says that there is none, and offers a new one only to who '
        'may write', (tester) async {
      patterns = [];
      await show(tester);
      expect(find.text('Noch kein Muster.'), findsOneWidget);
      expect(find.text('Muster hinzufügen'), findsOneWidget);
      expect(find.textContaining('In der Web-App heißt es'), findsOneWidget);

      patterns = [rota];
      await show(tester, writes: false);
      expect(find.text('Muster hinzufügen'), findsNothing);
      await tester.tap(find.text('Wechselschicht'));
      expect(opened, [1]);
    });

    testWidgets('speaks English', (tester) async {
      patterns = [
        pattern(1, 'Rota', active: false),
        pattern(2, 'One', cycle: 1),
      ];
      await show(tester, locale: 'en');
      expect(
        find.text('7 days · starts Mon, Dec 7, 2026\nNot active'),
        findsOneWidget,
      );
      expect(find.text('1 day · starts Mon, Dec 7, 2026'), findsOneWidget);
      expect(find.text('Add pattern'), findsOneWidget);
    });
    testWidgets('of another member: the choice on top, his name in the '
        'hint', (tester) async {
      await show(tester, person: 'Ben', choice: const Text('choice'));
      expect(find.text('choice'), findsOneWidget);
      expect(
        find.textContaining('wiederholt die Schichten von Ben'),
        findsOneWidget,
      );
      expect(find.textContaining('deine Schichten'), findsNothing);
      expect(
        tester.getTopLeft(find.text('choice')).dy,
        lessThan(tester.getTopLeft(find.text('Wechselschicht')).dy),
      );
      await tester.tap(find.text('Wechselschicht'));
      expect(opened, [1]);
    });
  });

  group('a new pattern', () {
    testWidgets('starts today with seven days off and is active', (
      tester,
    ) async {
      patterns = [];
      await open(tester);
      expect(find.text('Neues Muster'), findsOneWidget);
      expect(find.text('Do., 10. Dez. 2026'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(
              find.widgetWithText(TextField, 'Zykluslänge in Tagen'),
            )
            .controller!
            .text,
        '7',
      );
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      expect(find.text('Kein Datum'), findsNWidgets(2));
      expect(find.text('Tag 1 · Do., 10. Dez.'), findsOneWidget);
      expect(find.text('Tag 7 · Mi., 16. Dez.'), findsOneWidget);
      expect(find.textContaining('Tag 8'), findsNothing);
      expect(find.text('Frei'), findsNWidgets(7));
      expect(find.text('Schicht hinzufügen'), findsNWidgets(7));
      // Nothing to delete yet.
      expect(find.text('Löschen'), findsNothing);
    });

    testWidgets('is filed with what was entered and the shifts of its '
        'days, and the page closes', (tester) async {
      patterns = [];
      await open(tester);
      await enter(tester, 'Name', ' Spätdienst ');
      await enter(tester, 'Zykluslänge in Tagen', '3');
      expect(find.text('Schicht hinzufügen'), findsNWidgets(3));
      await addShift(tester, 1, earlyText);
      await enter(tester, 'Station', '3B');
      await addShift(tester, 1, 'Bereitschaft');
      await addShift(tester, 3, nightText);
      expect(find.text('Frei'), findsOneWidget);
      await save(tester);

      expect(added.single.draft.details(), {
        'name': 'Spätdienst',
        'anchor_date': '2026-12-10',
        'cycle_length': 3,
        'valid_from': null,
        'valid_until': null,
        'is_active': true,
      });
      expect(added.single.draft.dayRows(), [
        {
          'position': 0,
          'shift_type_id': 2,
          'field_values': {'7': '3B'},
        },
        {
          'position': 0,
          'shift_type_id': 3,
          'field_values': <String, dynamic>{},
        },
        {
          'position': 2,
          'shift_type_id': 1,
          'field_values': <String, dynamic>{},
        },
      ]);
      expect(closed, 1);
      expect(changed, isEmpty);
    });

    testWidgets('takes its beginning, its time and whether it is off', (
      tester,
    ) async {
      patterns = [];
      await open(tester);
      await enter(tester, 'Name', 'Januar');
      await pick(tester, 'Zyklus beginnt am', '04.01.2027');
      await pick(tester, 'Gültig ab', '01.01.2027');
      await pick(tester, 'Gültig bis', '31.01.2027');
      await tester.tap(find.byType(Switch));
      await tester.pump();
      expect(find.text('Tag 1 · Mo., 4. Jan.'), findsOneWidget);
      await save(tester);
      expect(added.single.draft.details(), {
        'name': 'Januar',
        'anchor_date': '2027-01-04',
        'cycle_length': 7,
        'valid_from': '2027-01-01',
        'valid_until': '2027-01-31',
        'is_active': false,
      });
    });

    testWidgets('lets a day of its time be taken away again', (tester) async {
      patterns = [];
      await open(tester);
      await enter(tester, 'Name', 'Januar');
      await pick(tester, 'Gültig ab', '01.01.2027');
      expect(find.text('Kein Datum'), findsOneWidget);
      await tester.tap(find.byTooltip('„Gültig ab“ leeren'));
      await tester.pump();
      expect(find.text('Kein Datum'), findsNWidgets(2));
      await save(tester);
      expect(added.single.draft.details()['valid_from'], isNull);
    });

    testWidgets('is not sent without a name, with a length that is none or '
        'with a time that ends before it begins', (tester) async {
      patterns = [];
      await open(tester);
      await save(tester);
      expect(find.text('Der Name fehlt.'), findsOneWidget);

      await enter(tester, 'Name', 'Spätdienst');
      expect(find.text('Der Name fehlt.'), findsNothing);
      for (final length in ['0', '400', '']) {
        await enter(tester, 'Zykluslänge in Tagen', length);
        await save(tester);
        expect(find.text('Ein Zyklus hat 1 bis 366 Tage.'), findsOneWidget);
      }
      // The days stay as the last length that made sense.
      expect(find.text('Schicht hinzufügen'), findsNWidgets(7));

      await enter(tester, 'Zykluslänge in Tagen', '366');
      await pick(tester, 'Gültig ab', '01.02.2027');
      await pick(tester, 'Gültig bis', '31.01.2027');
      await save(tester);
      expect(find.text('„Gültig ab“ liegt nach „Gültig bis“.'), findsOneWidget);
      expect(added, isEmpty);
      expect(closed, 0);
    });

    testWidgets('lets a shift be changed to another kind and removed', (
      tester,
    ) async {
      patterns = [];
      await open(tester);
      await enter(tester, 'Name', 'Spätdienst');
      await addShift(tester, 2, earlyText);
      await enter(tester, 'Station', '3B');
      await addShift(tester, 2, 'Bereitschaft');
      await addShift(tester, 4, 'Bereitschaft');

      // The first shift of the second day becomes a night shift, which
      // asks for nothing.
      await tester.tap(find.text(earlyText));
      await tester.pumpAndSettle();
      await tester.tap(find.text(nightText).last);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Station'), findsNothing);

      await tester.tap(find.byTooltip('Schicht an Tag 4 entfernen'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Schicht an Tag 4 entfernen'), findsNothing);
      expect(find.text('Frei'), findsNWidgets(6));

      await save(tester);
      expect(
        [
          for (final row in added.single.draft.dayRows())
            '${row['position']}:${row['shift_type_id']}:${row['field_values']}',
        ],
        ['1:1:{}', '1:3:{}'],
      );
    });

    testWidgets('keeps the keyboard away after a kind was chosen', (
      tester,
    ) async {
      patterns = [];
      await open(tester);
      await tester.showKeyboard(find.widgetWithText(TextField, 'Name'));
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);
      await addShift(tester, 1, 'Bereitschaft');
      expect(tester.testTextInput.isVisible, isFalse);

      await tester.showKeyboard(find.widgetWithText(TextField, 'Name'));
      await tester.pump();
      await tester.tap(find.text('Bereitschaft'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(nightText).last);
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);

      await tester.showKeyboard(find.widgetWithText(TextField, 'Name'));
      await tester.pump();
      await pick(tester, 'Gültig ab', '01.01.2027');
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('says where a kind of shift is needed first', (tester) async {
      patterns = [];
      types = const [];
      await open(tester);
      expect(
        find.textContaining('braucht der Haushalt eine Schichtart'),
        findsOneWidget,
      );
      expect(find.text('Schicht hinzufügen'), findsNothing);
    });

    testWidgets('asks before it hides another active pattern, and sends '
        'only after the yes', (tester) async {
      await open(tester);
      await enter(tester, 'Name', 'Spätdienst');
      await save(tester);
      expect(find.text('Überschneidung mit „Wechselschicht“'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(added, isEmpty);
      expect(closed, 0);
      expect(find.text('Spätdienst'), findsOneWidget);

      await save(tester);
      await tester.tap(find.text('Trotzdem speichern'));
      await tester.pumpAndSettle();
      expect(added, hasLength(1));
      expect(closed, 1);
    });

    testWidgets('does not ask where the times do not meet, where the other '
        'is off or where it is off itself', (tester) async {
      patterns = [
        pattern(1, 'Bis Jahresende', until: DateTime.utc(2026, 12, 31)),
      ];
      await open(tester);
      await enter(tester, 'Name', 'Ab Januar');
      await pick(tester, 'Gültig ab', '01.01.2027');
      await save(tester);
      expect(find.textContaining('Überschneidung'), findsNothing);
      expect(added, hasLength(1));

      patterns = [pattern(1, 'Aus', active: false)];
      await open(tester);
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      await enter(tester, 'Name', 'Neu');
      await save(tester);
      expect(find.textContaining('Überschneidung'), findsNothing);
      expect(added, hasLength(2));

      patterns = [rota];
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      await enter(tester, 'Name', 'Ruht');
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await save(tester);
      expect(find.textContaining('Überschneidung'), findsNothing);
      expect(added, hasLength(3));
    });

    testWidgets('whose answer got lost stays as it was sent and is sent '
        'again under the same key', (tester) async {
      patterns = [];
      made = (id: null, failure: ScheduleFailure.unanswered);
      await open(tester);
      await enter(tester, 'Name', 'Spätdienst');
      await addShift(tester, 1, 'Bereitschaft');
      await save(tester);
      expect(find.textContaining('Es kam keine Antwort.'), findsOneWidget);
      expect(closed, 0);
      // Nothing can be changed until it is known.
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Name'))
            .enabled,
        isFalse,
      );
      expect(find.text('Schicht hinzufügen'), findsNothing);
      // The device read again and holds the pattern; that is no reason to
      // ask whether the pattern may hide itself.
      await reread(tester, held: [pattern(9, 'Spätdienst')]);

      made = (id: 9, failure: null);
      await save(tester);
      expect(find.textContaining('Überschneidung'), findsNothing);
      expect(added, hasLength(2));
      expect(added.last.key, added.first.key);
      expect(closed, 1);
    });

    testWidgets('that was changed after a refusal is a new try', (
      tester,
    ) async {
      patterns = [];
      answer = ScheduleFailure.offline;
      made = (id: null, failure: ScheduleFailure.offline);
      await open(tester);
      await enter(tester, 'Name', 'Spätdienst');
      await save(tester);
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(find.text('Spätdienst'), findsOneWidget);
      expect(closed, 0);

      await save(tester);
      expect(added.last.key, added.first.key);
      await enter(tester, 'Name', 'Spätschicht');
      expect(find.text('Das geht nur mit Verbindung.'), findsNothing);
      made = null;
      answer = null;
      await save(tester);
      expect(added, hasLength(3));
      expect(added.last.key, isNot(added.first.key));
      expect(closed, 1);
    });

    testWidgets('whose days could not be set stays open, and saving again '
        'changes the pattern there is', (tester) async {
      patterns = [];
      made = (id: 9, failure: ScheduleFailure.temporary);
      await open(tester);
      await enter(tester, 'Name', 'Spätdienst');
      await addShift(tester, 1, 'Bereitschaft');
      await save(tester);
      expect(
        find.textContaining('Das Muster ist angelegt, seine Zyklustage noch'),
        findsOneWidget,
      );
      expect(closed, 0);
      // What is left may be entered anew, and the pattern can be deleted.
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Name'))
            .enabled,
        isTrue,
      );
      expect(find.text('Löschen'), findsOneWidget);

      // The device has read the pattern without its days.
      await reread(tester, held: [pattern(9, 'Spätdienst', anchor: today)]);
      await save(tester);
      expect(added, hasLength(1));
      expect(changed.single.id, 9);
      expect(changed.single.before.dayRows(), isEmpty);
      expect(changed.single.before.details(), changed.single.draft.details());
      expect(changed.single.draft.dayRows().single['shift_type_id'], 3);
      expect(closed, 1);
    });

    testWidgets('whose days could not be set and that the device could not '
        'read either is changed from what was sent', (tester) async {
      patterns = [];
      made = (id: 9, failure: ScheduleFailure.offline);
      await open(tester);
      await enter(tester, 'Name', 'Spätdienst');
      await addShift(tester, 1, 'Bereitschaft');
      await save(tester);
      await save(tester);
      expect(added, hasLength(1));
      expect(changed.single.id, 9);
      expect(changed.single.before.details()['name'], 'Spätdienst');
      expect(changed.single.before.dayRows(), isEmpty);
    });

    testWidgets('loses a shift whose kind the household no longer has', (
      tester,
    ) async {
      patterns = [];
      await open(tester);
      await enter(tester, 'Name', 'Spätdienst');
      await addShift(tester, 1, 'Bereitschaft');
      await addShift(tester, 2, nightText);
      answer = ScheduleFailure.typeGone;
      made = (id: null, failure: ScheduleFailure.typeGone);
      await save(tester);
      expect(
        find.textContaining('Die Schichtart gibt es nicht mehr.'),
        findsOneWidget,
      );
      await reread(tester, kinds: const [early, night]);
      expect(find.text('Bereitschaft'), findsNothing);
      expect(find.text('Frei'), findsNWidgets(6));

      made = null;
      answer = null;
      await save(tester);
      expect(added.last.draft.dayRows().single['shift_type_id'], 1);
    });
  });

  group('a pattern that is there', () {
    testWidgets('shows what it holds, each day of the cycle with its next '
        'date', (tester) async {
      await open(tester, id: 1);
      expect(find.text('Muster'), findsOneWidget);
      expect(find.text('Wechselschicht'), findsOneWidget);
      expect(find.text('Mo., 7. Dez. 2026'), findsOneWidget);
      // The cycle began on Monday the 7th; today is the fourth day.
      expect(find.text('Tag 1 · Mo., 21. Dez.'), findsOneWidget);
      expect(find.text('Tag 3 · Mi., 23. Dez.'), findsOneWidget);
      expect(find.text('Tag 4 · Do., 10. Dez.'), findsOneWidget);
      expect(find.text('Tag 14 · So., 20. Dez.'), findsOneWidget);
      expect(find.text(earlyText), findsOneWidget);
      expect(find.text('3B'), findsOneWidget);
      expect(find.text(nightText), findsOneWidget);
      expect(find.text('Frei'), findsNWidgets(12));
      expect(find.text('Löschen'), findsOneWidget);
    });

    testWidgets('tells a screen reader the button to add a shift apart '
        'from the day, also on a day off', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, id: 1);
      // The first day has a shift, the second has none.
      for (final (index, label) in [
        (0, 'Schicht an Tag 1 hinzufügen'),
        (1, 'Schicht an Tag 2 hinzufügen'),
      ]) {
        final node = tester.getSemantics(
          find.text('Schicht hinzufügen').at(index),
        );
        expect(node.label, label);
      }
      // The heading of a day is read as that, not as its first shift.
      expect(
        tester.getSemantics(find.text('Tag 1 · Mo., 21. Dez.')).label,
        'Tag 1 · Mo., 21. Dez.',
      );
      expect(
        tester.getSemantics(find.text('Tag 2 · Di., 22. Dez.')).label,
        'Tag 2 · Di., 22. Dez.',
      );
      handle.dispose();
    });

    testWidgets('names the next dates of a cycle of seven days as the '
        'server counts them', (tester) async {
      patterns = [pattern(1, 'Woche')];
      await open(tester, id: 1);
      expect(find.text('Tag 3 · Mi., 16. Dez.'), findsOneWidget);
      expect(find.text('Tag 4 · Do., 10. Dez.'), findsOneWidget);
    });

    testWidgets('closes without sending where nothing was changed', (
      tester,
    ) async {
      await open(tester, id: 1);
      await save(tester);
      expect(changed, isEmpty);
      expect(added, isEmpty);
      expect(closed, 1);
    });

    testWidgets('is changed from what the device holds to what was '
        'entered', (tester) async {
      await open(tester, id: 1);
      await enter(tester, 'Name', 'Wechsel');
      await enter(tester, 'Station', '4A');
      await addShift(tester, 2, 'Bereitschaft');
      await save(tester);
      final sent = changed.single;
      expect(sent.id, 1);
      expect(sent.before.details()['name'], 'Wechselschicht');
      expect(sent.before.dayRows(), hasLength(2));
      expect(sent.draft.details()['name'], 'Wechsel');
      expect(
        [
          for (final row in sent.draft.dayRows())
            '${row['position']}:${row['shift_type_id']}:${row['field_values']}',
        ],
        ['0:2:{7: 4A}', '1:3:{}', '9:1:{}'],
      );
      expect(closed, 1);
      expect(added, isEmpty);
    });

    testWidgets('is compared with what the device holds when it is saved', (
      tester,
    ) async {
      await open(tester, id: 1);
      await enter(tester, 'Name', 'Wechsel');
      await reread(
        tester,
        held: [pattern(1, 'Inzwischen', cycle: 14, active: false)],
      );
      // The form stays as it was entered.
      expect(find.text('Wechsel'), findsOneWidget);
      expect(find.text(earlyText), findsOneWidget);
      await save(tester);
      // Switched on again from what the device holds, so the question of
      // hiding another does not come: there is no other.
      expect(changed.single.before.details()['name'], 'Inzwischen');
      expect(changed.single.before.details()['is_active'], isFalse);
      expect(changed.single.draft.details()['is_active'], isTrue);
    });

    testWidgets('says which days fall away where the cycle gets shorter, '
        'and keeps them until it is saved', (tester) async {
      await open(tester, id: 1);
      await enter(tester, 'Zykluslänge in Tagen', '7');
      expect(
        find.text(
          'Die Tage 8 bis 14 entfallen beim Speichern mit ihren Schichten.',
        ),
        findsOneWidget,
      );
      expect(find.text(nightText), findsNothing);
      expect(find.textContaining('Tag 8'), findsNothing);

      // A slip of the finger costs nothing.
      await enter(tester, 'Zykluslänge in Tagen', '14');
      expect(find.textContaining('entfallen'), findsNothing);
      expect(find.text(nightText), findsOneWidget);

      await enter(tester, 'Zykluslänge in Tagen', '9');
      expect(
        find.text(
          'Die Tage 10 bis 14 entfallen beim Speichern mit ihren Schichten.',
        ),
        findsOneWidget,
      );
      await enter(tester, 'Zykluslänge in Tagen', '7');
      await save(tester);
      expect(changed.single.draft.details()['cycle_length'], 7);
      expect(changed.single.draft.dayRows().single['position'], 0);
      expect(changed.single.before.dayRows(), hasLength(2));
    });

    testWidgets('names the one day that falls away', (tester) async {
      patterns = [
        pattern(
          1,
          'Kurz',
          cycle: 3,
          days: {
            2: [const PatternShift(typeId: 1)],
          },
        ),
      ];
      await open(tester, id: 1);
      await enter(tester, 'Zykluslänge in Tagen', '2');
      expect(
        find.text('Tag 3 entfällt beim Speichern mit seinen Schichten.'),
        findsOneWidget,
      );
      // Days without a shift fall away without a word.
      await enter(tester, 'Zykluslänge in Tagen', '3');
      await tester.tap(find.byTooltip('Schicht an Tag 3 entfernen'));
      await tester.pumpAndSettle();
      await enter(tester, 'Zykluslänge in Tagen', '2');
      expect(find.textContaining('entfäll'), findsNothing);
    });

    testWidgets('asks before it hides another where it is switched on '
        'again', (tester) async {
      patterns = [rota, pattern(2, 'Ruht', active: false)];
      await open(tester, id: 2);
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await save(tester);
      expect(find.text('Überschneidung mit „Wechselschicht“'), findsOneWidget);
      await tester.tap(find.text('Trotzdem speichern'));
      await tester.pumpAndSettle();
      expect(changed.single.draft.details()['is_active'], isTrue);

      // One that was active is not asked about.
      await tester.pumpWidget(const SizedBox());
      patterns = [rota, pattern(2, 'Aktiv')];
      changed.clear();
      await open(tester, id: 2);
      await enter(tester, 'Name', 'Anders');
      await save(tester);
      expect(find.textContaining('Überschneidung'), findsNothing);
      expect(changed, hasLength(1));
    });

    testWidgets('says why the server refused and keeps what was entered', (
      tester,
    ) async {
      await open(tester, id: 1);
      await enter(tester, 'Name', 'Wechsel');
      for (final (failure, text) in [
        (ScheduleFailure.offline, 'Das geht nur mit Verbindung.'),
        (ScheduleFailure.readOnly, 'Du darfst den Schichtplan nur lesen.'),
        (
          ScheduleFailure.patternGone,
          'Das Muster gibt es nicht mehr. Der Schichtplan wird neu geladen.',
        ),
        (
          ScheduleFailure.cycleConflict,
          'Am Server stehen noch Schichten hinter dem Ende des Zyklus. Der '
              'Schichtplan wird neu geladen; versuche es danach noch einmal.',
        ),
      ]) {
        answer = failure;
        await save(tester);
        expect(find.text(text), findsOneWidget);
        expect(find.text('Wechsel'), findsOneWidget);
      }
      expect(closed, 0);
      // The device has lost the pattern; the page stays as it is.
      await reread(tester, held: []);
      expect(find.text('Wechsel'), findsOneWidget);
      expect(find.text(earlyText), findsOneWidget);
    });

    testWidgets('is deleted after a question', (tester) async {
      await open(tester, id: 1);
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Muster „Wechselschicht“ löschen?'), findsOneWidget);
      expect(
        find.text(
          'Seine Tage verschwinden aus dem Schichtplan. Ausnahmen und '
          'Zusatzschichten bleiben.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(deleted, isEmpty);
      expect(closed, 0);

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();
      expect(deleted, [1]);
      expect(closed, 1);
    });

    testWidgets('that could not be deleted says why', (tester) async {
      answer = ScheduleFailure.offline;
      await open(tester, id: 1);
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(closed, 0);
    });

    testWidgets('asks before what was entered goes', (tester) async {
      await open(tester, id: 1);
      // Nothing entered: nothing to ask.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Eingaben verwerfen?'), findsNothing);

      await enter(tester, 'Station', '4A');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Eingaben verwerfen?'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(closed, 0);
      expect(find.text('4A'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verwerfen'));
      await tester.pumpAndSettle();
      expect(closed, 1);
      expect(changed, isEmpty);
    });

    testWidgets('only shows where the account may not write', (tester) async {
      await open(tester, id: 1, writes: false);
      expect(find.text('Wechselschicht'), findsOneWidget);
      expect(find.text(earlyText), findsOneWidget);
      expect(find.text('3B'), findsOneWidget);
      expect(find.text('Speichern'), findsNothing);
      expect(find.text('Löschen'), findsNothing);
      expect(find.text('Schicht hinzufügen'), findsNothing);
      expect(find.byTooltip('Schicht an Tag 1 entfernen'), findsNothing);
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Name'))
            .enabled,
        isFalse,
      );
      expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
      await tester.tap(find.text('Zyklus beginnt am'));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsNothing);
      // Nothing to throw away.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Eingaben verwerfen?'), findsNothing);
    });

    testWidgets('stays as it is where the account loses the right to write '
        'while it is open', (tester) async {
      await open(tester, id: 1);
      await enter(tester, 'Name', 'Wechsel');
      await reread(tester, writes: false);
      expect(tester.takeException(), isNull);
      expect(find.text('Wechsel'), findsOneWidget);
      expect(find.text('Speichern'), findsNothing);
      expect(find.text('Schicht hinzufügen'), findsNothing);
    });

    testWidgets('that the device does not hold is said to be gone', (
      tester,
    ) async {
      await open(tester, id: 99);
      expect(find.text('Das Muster gibt es nicht mehr.'), findsOneWidget);
      expect(find.text('Speichern'), findsNothing);
    });

    testWidgets('speaks English', (tester) async {
      await open(tester, id: 1, locale: 'en');
      expect(find.text('Pattern'), findsOneWidget);
      expect(find.text('Cycle starts on'), findsOneWidget);
      expect(find.text('Cycle length in days'), findsOneWidget);
      expect(find.text('Day 4 · Thu, Dec 10'), findsOneWidget);
      expect(find.text('Add shift'), findsNWidgets(14));
      await enter(tester, 'Cycle length in days', '7');
      expect(
        find.text('Days 8 to 14 are dropped with their shifts when you save.'),
        findsOneWidget,
      );
    });
    testWidgets('of another member says whose it is, and a sentence of the '
        'administration stands as it is', (tester) async {
      const sentence =
          'Die Tage und Muster anderer ändert ein Admin mit angemeldeter '
          'Verwaltung (Mehr → Verwaltung).';
      await open(tester, id: 1, person: 'Ben');
      expect(find.text('Für Ben'), findsOneWidget);
      await enter(tester, 'Name', 'Wechsel');
      answer = sentence;
      await save(tester);
      expect(find.text(sentence), findsOneWidget);
      expect(find.text('Wechsel'), findsOneWidget);
      expect(changed.single.draft.name, 'Wechsel');
      expect(closed, 0);

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();
      expect(deleted, [1]);
      expect(find.text(sentence), findsOneWidget);
      expect(closed, 0);
    });
  });
}
