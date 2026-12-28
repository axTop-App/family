import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_writer.dart';
import 'package:yuvomi_mobile/features/schedule/schedule_setup_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// The page of the kinds of shift and the extra fields of the household,
/// and what its two sheets ask, check and hand on.
void main() {
  const station = CustomField(id: 7, name: 'Station', createdBy: 1);
  const car = CustomField(id: 8, name: 'Fahrzeug', createdBy: 4);
  const early = ShiftType(
    id: 2,
    name: 'Frühschicht',
    shortCode: 'F',
    start: '06:00',
    end: '14:00',
    color: '#EA580C',
    createdBy: 1,
    fields: [ShiftField(id: 7, name: 'Station')],
  );
  const night = ShiftType(
    id: 1,
    name: 'Nachtschicht',
    start: '22:00',
    end: '06:00',
    color: '#3B82F6',
    createdBy: 1,
  );
  const onCall = ShiftType(
    id: 3,
    name: 'Bereitschaft',
    shortCode: 'B',
    color: '#16A34A',
    createdBy: 1,
  );
  const members = [
    ScheduleMember(id: 1, name: 'Dev Admin'),
    ScheduleMember(id: 4, name: 'Kind'),
  ];

  late List<ShiftType> types;
  late List<CustomField> fields;
  late StateSetter rebuild;

  /// Whether the account may write the schedule.
  var mayWrite = true;

  /// What the server is made to answer next.
  ScheduleFailure? answer;
  ({int? id, ScheduleFailure? failure})? made;

  final added = <({ShiftTypeDraft draft, String key})>[];
  final changed = <({int id, ShiftTypeDraft before, ShiftTypeDraft draft})>[];
  final deleted = <int>[];
  final addedFields = <({String name, String key})>[];
  final renamed = <({int id, String name})>[];
  final deletedFields = <int>[];

  ScheduleSetupActions actions() => ScheduleSetupActions(
    addType: (draft, key) async {
      added.add((draft: draft, key: key));
      return made ?? (id: 9, failure: answer);
    },
    changeType: (id, before, draft) async {
      changed.add((id: id, before: before, draft: draft));
      return answer;
    },
    deleteType: (id) async {
      deleted.add(id);
      return answer;
    },
    addField: (name, key) async {
      addedFields.add((name: name, key: key));
      return answer;
    },
    renameField: (id, name) async {
      renamed.add((id: id, name: name));
      return answer;
    },
    deleteField: (id) async {
      deletedFields.add(id);
      return answer;
    },
  );

  setUp(() {
    types = const [onCall, early, night];
    fields = const [car, station];
    answer = null;
    made = null;
    for (final list in <List<Object?>>[
      added,
      changed,
      deleted,
      addedFields,
      renamed,
      deletedFields,
    ]) {
      list.clear();
    }
  });

  Future<void> mount(
    WidgetTester tester, {
    bool writes = true,
    String locale = 'de',
  }) async {
    tester.view.physicalSize = const Size(800, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    mayWrite = writes;
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return ScheduleSetupPage(
                types: types,
                fields: fields,
                members: members,
                userId: 1,
                actions: mayWrite ? actions() : null,
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// What the device holds after reading the schedule again.
  Future<void> reread(
    WidgetTester tester, {
    List<ShiftType>? kinds,
    List<CustomField>? extras,
  }) async {
    rebuild(() {
      types = kinds ?? types;
      fields = extras ?? fields;
    });
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
  }

  Future<void> name(WidgetTester tester, String text) async {
    await tester.enterText(find.widgetWithText(TextField, 'Name'), text);
    await tester.pump();
  }

  /// Sets the time under [label] to [hour]:[minute].
  Future<void> time(
    WidgetTester tester,
    String label,
    String hour,
    String minute,
  ) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();
    final inputs = find.descendant(
      of: find.byType(TimePickerDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(inputs.at(0), hour);
    await tester.enterText(inputs.at(1), minute);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  /// Attaches the extra field [field] to the kind in the sheet.
  Future<void> attach(WidgetTester tester, String field) async {
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(field).last);
    await tester.pumpAndSettle();
  }

  bool sheetOpen() => find.text('Speichern').evaluate().isNotEmpty;

  group('the page', () {
    testWidgets('lists the kinds with code, times and fields, and the extra '
        'fields of the household', (tester) async {
      await mount(tester);

      expect(find.text('Schichtarten'), findsOneWidget);
      expect(find.text('Bereitschaft'), findsOneWidget);
      expect(find.text('B'), findsOneWidget);
      expect(find.text('06:00 – 14:00\nStation'), findsOneWidget);
      expect(find.text('22:00 – morgen 06:00'), findsOneWidget);
      expect(find.text('Zusatzfelder'), findsOneWidget);
      expect(find.text('Station'), findsOneWidget);
      // The car is somebody else's.
      expect(find.text('von Kind'), findsOneWidget);
      expect(find.text('Schichtart hinzufügen'), findsOneWidget);
      expect(find.text('Zusatzfeld hinzufügen'), findsOneWidget);
    });

    testWidgets('says whose a kind is, and opens nothing for what is not '
        'the person\'s own', (tester) async {
      types = const [
        ShiftType(id: 5, name: 'Praktikum', createdBy: 4),
        ShiftType(id: 6, name: 'Altlast'),
        ShiftType(id: 7, name: 'Fremd', createdBy: 12),
      ];
      fields = const [car];
      await mount(tester);

      expect(find.text('von Kind'), findsNWidgets(2));
      expect(find.text('ohne Besitzer'), findsOneWidget);
      expect(find.text('von jemand anderem'), findsOneWidget);
      for (final row in const ['Praktikum', 'Altlast', 'Fremd', 'Fahrzeug']) {
        await open(tester, row);
        expect(sheetOpen(), isFalse);
      }
    });

    testWidgets('without the right to write shows the lists only', (
      tester,
    ) async {
      await mount(tester, writes: false);

      expect(find.text('Frühschicht'), findsOneWidget);
      expect(find.text('Schichtart hinzufügen'), findsNothing);
      expect(find.text('Zusatzfeld hinzufügen'), findsNothing);
      await open(tester, 'Frühschicht');
      await open(tester, 'Station');
      expect(sheetOpen(), isFalse);
    });

    testWidgets('says where there is nothing yet', (tester) async {
      types = const [];
      fields = const [];
      await mount(tester);

      // Since Nr. 108 as the web app's empty state, for who may write.
      expect(find.text('Noch keine Schichtarten'), findsOneWidget);
      expect(find.textContaining('Noch kein Zusatzfeld.'), findsOneWidget);
    });

    testWidgets('speaks English as well', (tester) async {
      await mount(tester, locale: 'en');

      expect(find.text('Shift types'), findsOneWidget);
      expect(find.text('Extra fields'), findsOneWidget);
      expect(find.text('Add shift type'), findsOneWidget);
      expect(find.text('by Kind'), findsOneWidget);
      await open(tester, 'Add extra field');
      expect(find.text('New extra field'), findsOneWidget);
    });
  });

  group('the sheet of a kind of shift', () {
    testWidgets('files a new one with name, code, times and colour', (
      tester,
    ) async {
      await mount(tester);
      await open(tester, 'Schichtart hinzufügen');

      expect(find.text('Neue Schichtart'), findsOneWidget);
      expect(find.text('Löschen'), findsNothing);
      await name(tester, 'Spätschicht');
      await tester.enterText(find.widgetWithText(TextField, 'Kürzel'), 'S');
      await tester.tap(find.text('Feste Zeiten'));
      await tester.pumpAndSettle();
      expect(find.text('08:00'), findsOneWidget);
      await time(tester, 'Beginn', '14', '00');
      await time(tester, 'Ende', '22', '30');
      // The keyboard of the text fields does not come back with the time.
      expect(tester.testTextInput.isVisible, isFalse);
      await tester.tap(find.bySemanticsLabel('Farbe 9'));
      await save(tester);

      expect(added.single.draft.details(), {
        'name': 'Spätschicht',
        'short_code': 'S',
        'start_time': '14:00',
        'end_time': '22:30',
        'color': '#EA580C',
      });
      expect(added.single.draft.attachment(), isEmpty);
      expect(sheetOpen(), isFalse);
    });

    testWidgets('without fixed times names none', (tester) async {
      await mount(tester);
      await open(tester, 'Schichtart hinzufügen');
      await name(tester, 'Rufdienst');
      await save(tester);

      expect(added.single.draft.details(), {
        'name': 'Rufdienst',
        'short_code': null,
        'start_time': null,
        'end_time': null,
        'color': '#0891B2',
      });
    });

    testWidgets('says that the name is missing and sends nothing', (
      tester,
    ) async {
      await mount(tester);
      await open(tester, 'Schichtart hinzufügen');
      await name(tester, '   ');
      await save(tester);

      expect(find.text('Der Name fehlt.'), findsOneWidget);
      expect(added, isEmpty);
    });

    testWidgets('attaches extra fields, somebody else\'s among them, puts '
        'them in order and sets what the overview shows', (tester) async {
      await mount(tester);
      await open(tester, 'Schichtart hinzufügen');
      await name(tester, 'Spätschicht');
      expect(tester.testTextInput.isVisible, isTrue);
      await attach(tester, 'Fahrzeug');
      // The keyboard does not come back once the choice is made.
      expect(tester.testTextInput.isVisible, isFalse);
      await attach(tester, 'Station');
      // Nothing is left to attach.
      expect(find.byType(DropdownButtonFormField<int>), findsNothing);

      await tester.tap(find.byTooltip('„Station“ nach oben'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('In der Übersicht der Web-App zeigen').first);
      await tester.pumpAndSettle();
      await save(tester);

      expect(added.single.draft.attachment(), [
        {'custom_field_id': 7, 'position': 0, 'show_in_overlay': true},
        {'custom_field_id': 8, 'position': 1, 'show_in_overlay': false},
      ]);
    });

    testWidgets('says where the household has no extra field', (tester) async {
      fields = const [];
      types = const [onCall];
      await mount(tester);
      await open(tester, 'Schichtart hinzufügen');

      expect(find.textContaining('unter „Zusatzfelder“'), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<int>), findsNothing);
    });

    testWidgets('opens with what the kind has, and sends nothing '
        'unchanged', (tester) async {
      await mount(tester);
      await open(tester, 'Frühschicht');

      expect(find.text('Schichtart'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Frühschicht'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'F'), findsOneWidget);
      expect(find.text('06:00'), findsOneWidget);
      expect(find.text('14:00'), findsOneWidget);
      expect(find.byTooltip('„Station“ lösen'), findsOneWidget);
      expect(find.text('Löschen'), findsOneWidget);
      await save(tester);

      expect(changed, isEmpty);
      expect(sheetOpen(), isFalse);
    });

    testWidgets('changes it from what the device holds', (tester) async {
      await mount(tester);
      await open(tester, 'Frühschicht');
      await name(tester, 'Früh');
      await time(tester, 'Ende', '13', '30');
      await save(tester);

      final change = changed.single;
      expect(change.id, 2);
      expect(change.before.details()['name'], 'Frühschicht');
      expect(change.draft.details(), {
        'name': 'Früh',
        'short_code': 'F',
        'start_time': '06:00',
        'end_time': '13:30',
        'color': '#EA580C',
      });
      expect(change.draft.attachment(), change.before.attachment());
      expect(sheetOpen(), isFalse);
    });

    testWidgets('takes its times away', (tester) async {
      await mount(tester);
      await open(tester, 'Frühschicht');
      await tester.tap(find.text('Feste Zeiten'));
      await tester.pumpAndSettle();
      await save(tester);

      expect(changed.single.draft.details()['start_time'], isNull);
      expect(changed.single.draft.details()['end_time'], isNull);
    });

    testWidgets('detaches a field', (tester) async {
      await mount(tester);
      await open(tester, 'Frühschicht');
      await tester.tap(find.byTooltip('„Station“ lösen'));
      await tester.pumpAndSettle();
      // It is there to attach again.
      expect(find.byType(DropdownButtonFormField<int>), findsOneWidget);
      await save(tester);

      expect(changed.single.before.attachment(), hasLength(1));
      expect(changed.single.draft.attachment(), isEmpty);
    });

    testWidgets('keeps a colour from elsewhere to choose', (tester) async {
      types = const [
        ShiftType(id: 5, name: 'Bunt', color: '#123456', createdBy: 1),
      ];
      await mount(tester);
      await open(tester, 'Bunt');

      expect(find.bySemanticsLabel('Farbe 11'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Farbe 1'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Farbe 11'), findsOneWidget);
    });

    testWidgets('says why the server refused and stays with what was '
        'entered', (tester) async {
      answer = ScheduleFailure.typeGone;
      await mount(tester);
      await open(tester, 'Frühschicht');
      await name(tester, 'Früh');
      await save(tester);

      expect(
        find.text(
          'Die Schichtart gibt es nicht mehr. Der Schichtplan wird neu '
          'geladen.',
        ),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextField, 'Früh'), findsOneWidget);
    });

    testWidgets('follows the device: a field that is deleted meanwhile '
        'leaves the kind', (tester) async {
      answer = ScheduleFailure.fieldGone;
      await mount(tester);
      await open(tester, 'Frühschicht');
      await name(tester, 'Früh');
      await save(tester);
      expect(find.textContaining('Zusatzfeld gibt es nicht mehr'), findsOne);

      await reread(
        tester,
        kinds: const [
          ShiftType(
            id: 2,
            name: 'Frühschicht',
            shortCode: 'F',
            start: '06:00',
            end: '14:00',
            color: '#EA580C',
            createdBy: 1,
          ),
        ],
        extras: const [car],
      );
      expect(find.byTooltip('„Station“ lösen'), findsNothing);

      answer = null;
      await save(tester);
      expect(changed.last.draft.attachment(), isEmpty);
      expect(changed.last.before.attachment(), isEmpty);
      expect(changed.last.draft.details()['name'], 'Früh');
    });

    testWidgets('stays as it is where the account loses the right to write '
        'while it is open, and says what the server answers', (tester) async {
      answer = ScheduleFailure.readOnly;
      await mount(tester);
      await open(tester, 'Frühschicht');
      await name(tester, 'Früh');
      // The rights and the schedule are read again, and the page loses
      // its buttons.
      rebuild(() {
        mayWrite = false;
        types = [...types];
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await save(tester);

      expect(find.text('Du darfst den Schichtplan nur lesen.'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Früh'), findsOneWidget);
      expect(changed, hasLength(1));
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(find.text('Schichtart hinzufügen'), findsNothing);
      await open(tester, 'Frühschicht');
      expect(sheetOpen(), isFalse);
    });

    testWidgets('is deleted after asking', (tester) async {
      await mount(tester);
      await open(tester, 'Bereitschaft');
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Schichtart „Bereitschaft“ löschen?'), findsOneWidget);
      await tester.tap(find.text('Abbrechen').last);
      await tester.pumpAndSettle();
      expect(deleted, isEmpty);
      expect(sheetOpen(), isTrue);

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();

      expect(deleted, [3]);
      expect(sheetOpen(), isFalse);
    });

    testWidgets('that is still used says so and stays', (tester) async {
      answer = ScheduleFailure.typeInUse;
      await mount(tester);
      await open(tester, 'Frühschicht');
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();

      expect(find.textContaining('wird noch benutzt'), findsOneWidget);
      expect(sheetOpen(), isTrue);
    });

    testWidgets('filed without its fields says so, and from then on changes '
        'the kind there is', (tester) async {
      made = (id: 9, failure: ScheduleFailure.temporary);
      await mount(tester);
      await open(tester, 'Schichtart hinzufügen');
      await name(tester, 'Spätschicht');
      await attach(tester, 'Station');
      await save(tester);

      expect(find.textContaining('Die Schichtart ist angelegt'), findsOne);
      // Nothing is held back: the rest is a change.
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Name'))
            .enabled,
        isTrue,
      );

      await save(tester);

      expect(added, hasLength(1));
      final change = changed.single;
      expect(change.id, 9);
      expect(change.before.details(), change.draft.details());
      expect(change.before.attachment(), isEmpty);
      expect(change.draft.attachment(), [
        {'custom_field_id': 7, 'position': 0, 'show_in_overlay': false},
      ]);
      expect(sheetOpen(), isFalse);
    });

    testWidgets('filed without its fields and renamed afterwards sends the '
        'name as a change of what the device holds by then', (tester) async {
      made = (id: 9, failure: ScheduleFailure.temporary);
      await mount(tester);
      await open(tester, 'Schichtart hinzufügen');
      await name(tester, 'Spätschicht');
      await attach(tester, 'Station');
      await save(tester);
      await reread(
        tester,
        kinds: const [
          onCall,
          early,
          night,
          ShiftType(id: 9, name: 'Spätschicht', color: '#0891B2', createdBy: 1),
        ],
      );
      await name(tester, 'Spät');
      await save(tester);

      final change = changed.single;
      expect(change.before.details()['name'], 'Spätschicht');
      expect(change.draft.details()['name'], 'Spät');
      expect(change.draft.attachment(), hasLength(1));
    });

    testWidgets('holds a new one whose answer never came as it was sent, '
        'and tries again under the same key', (tester) async {
      made = (id: null, failure: ScheduleFailure.unanswered);
      await mount(tester);
      await open(tester, 'Schichtart hinzufügen');
      await name(tester, 'Spätschicht');
      await save(tester);

      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Name'))
            .enabled,
        isFalse,
      );

      made = null;
      await save(tester);

      expect(added, hasLength(2));
      expect(added[0].key, added[1].key);
      expect(sheetOpen(), isFalse);
    });

    testWidgets('takes a new key for a new try after a refusal', (
      tester,
    ) async {
      made = (id: null, failure: ScheduleFailure.temporary);
      await mount(tester);
      await open(tester, 'Schichtart hinzufügen');
      await name(tester, 'Spätschicht');
      await save(tester);
      made = null;
      await name(tester, 'Spät');
      await save(tester);

      expect(added[0].key, isNot(added[1].key));
    });
  });

  group('the sheet of an extra field', () {
    testWidgets('files a new one', (tester) async {
      await mount(tester);
      await open(tester, 'Zusatzfeld hinzufügen');

      expect(find.text('Neues Zusatzfeld'), findsOneWidget);
      await name(tester, ' Abteilung ');
      await save(tester);

      expect(addedFields.single.name, 'Abteilung');
      expect(sheetOpen(), isFalse);
    });

    testWidgets('says that the name is missing and sends nothing', (
      tester,
    ) async {
      await mount(tester);
      await open(tester, 'Zusatzfeld hinzufügen');
      await save(tester);

      expect(find.text('Der Name fehlt.'), findsOneWidget);
      expect(addedFields, isEmpty);
    });

    testWidgets('holds a new one whose answer never came, and tries again '
        'under the same key', (tester) async {
      answer = ScheduleFailure.unanswered;
      await mount(tester);
      await open(tester, 'Zusatzfeld hinzufügen');
      await name(tester, 'Abteilung');
      await save(tester);

      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Name'))
            .enabled,
        isFalse,
      );
      answer = null;
      await save(tester);

      expect(addedFields[0].key, addedFields[1].key);
      expect(sheetOpen(), isFalse);
    });

    testWidgets('renames an own one, and sends nothing unchanged', (
      tester,
    ) async {
      await mount(tester);
      await open(tester, 'Station');
      expect(find.text('Zusatzfeld'), findsOneWidget);
      await save(tester);
      expect(renamed, isEmpty);
      expect(sheetOpen(), isFalse);

      await open(tester, 'Station');
      await name(tester, 'Abteilung');
      await save(tester);

      expect(renamed.single, (id: 7, name: 'Abteilung'));
    });

    testWidgets('deletes after saying that what shifts hold for it goes as '
        'well', (tester) async {
      await mount(tester);
      await open(tester, 'Station');
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();

      expect(find.text('Zusatzfeld „Station“ löschen?'), findsOneWidget);
      expect(find.textContaining('wird gelöscht'), findsOneWidget);
      await tester.tap(find.text('Abbrechen').last);
      await tester.pumpAndSettle();
      expect(deletedFields, isEmpty);

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();

      expect(deletedFields, [7]);
      expect(sheetOpen(), isFalse);
    });

    testWidgets('says why the server refused', (tester) async {
      answer = ScheduleFailure.offline;
      await mount(tester);
      await open(tester, 'Station');
      await name(tester, 'Abteilung');
      await save(tester);

      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(sheetOpen(), isTrue);
    });
  });
}
