import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_writer.dart';
import 'package:yuvomi_mobile/features/schedule/schedule_sheets.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// What the sheets of the schedule ask, check and hand on.
void main() {
  setUpAll(initializeDateFormatting);

  // A Thursday.
  final today = DateTime.utc(2026, 12, 10);
  DateTime day(int d, [int month = 12, int year = 2026]) =>
      DateTime.utc(year, month, d);

  const station = ShiftField(id: 7, name: 'Station');
  const early = ShiftType(
    id: 2,
    name: 'Frühschicht',
    shortCode: 'F',
    start: '06:00',
    end: '14:00',
    fields: [station],
  );
  const night = ShiftType(
    id: 1,
    name: 'Nachtschicht',
    start: '22:00',
    end: '06:00',
  );
  const onCall = ShiftType(id: 3, name: 'Bereitschaft', shortCode: 'B');
  const types = [onCall, early, night];

  /// Opens the sheet [build] gives and collects what it closes with.
  Future<List<DateTime?>> open(
    WidgetTester tester,
    Widget Function() build, {
    String locale = 'de',
  }) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final closed = <DateTime?>[];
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
                final answer = await showModalBottomSheet<DateTime>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => build(),
                );
                closed.add(answer);
              },
              child: const Text('auf'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('auf'));
    await tester.pumpAndSettle();
    return closed;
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

  /// Chooses [choice] in the field that shows [shown].
  Future<void> choose(WidgetTester tester, String shown, String choice) async {
    await tester.tap(find.text(shown));
    await tester.pumpAndSettle();
    await tester.tap(find.text(choice).last);
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
  }

  TextField field(WidgetTester tester, String label) =>
      tester.widget(find.widgetWithText(TextField, label));

  test('a kind of shift says its name and its times', () {
    final german = lookupAppLocalizations(const Locale('de'));

    expect(shiftTypeText(german, onCall), 'Bereitschaft');
    expect(shiftTypeText(german, early), 'Frühschicht · 06:00 – 14:00');
    expect(shiftTypeText(german, night), 'Nachtschicht · 22:00 – morgen 06:00');
    expect(
      shiftTypeText(
        german,
        const ShiftType(id: 9, name: 'Spät', start: '14:00'),
      ),
      'Spät · ab 14:00',
    );
  });

  test('every failure has its words, in both languages', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l = lookupAppLocalizations(locale);
      final said = {
        for (final failure in ScheduleFailure.values)
          scheduleFailureText(l, failure),
      };
      expect(said, hasLength(ScheduleFailure.values.length));
    }
  });

  testWidgets('the choice of what to add closes with the kind', (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final chosen = <ShiftSource?>[];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                final answer = await showModalBottomSheet<ShiftSource>(
                  context: context,
                  builder: (_) => const ScheduleAddSheet(),
                );
                chosen.add(answer);
              },
              child: const Text('auf'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('auf'));
    await tester.pumpAndSettle();
    expect(find.text('Eintrag hinzufügen'), findsOneWidget);
    await tester.tap(find.text('Zusatzschicht'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('auf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ausnahme'));
    await tester.pumpAndSettle();

    expect(chosen, [ShiftSource.extra, ShiftSource.override]);
  });

  group('the sheet of an exception', () {
    late List<(OverrideDraft, String)> saved;
    late List<(DateTime, DateTime)> cleared;
    ScheduleFailure? answer;

    setUp(() {
      saved = [];
      cleared = [];
      answer = null;
    });

    Widget sheet({
      ShiftDay? of,
      bool clears = false,
      List<ShiftType> kinds = types,
      DateTime? earliest,
      DateTime? start,
    }) => ShiftOverrideSheet(
      today: today,
      types: kinds,
      day: of,
      earliest: earliest,
      start: start,
      save: (draft, key) async {
        saved.add((draft, key));
        return answer;
      },
      clear: clears
          ? (from, to) async {
              cleared.add((from, to));
              return answer;
            }
          : null,
    );

    final shift = ShiftDay(
      userId: 1,
      day: day(11),
      source: ShiftSource.pattern,
      name: 'Frühschicht',
      typeId: 2,
    );
    final holiday = ShiftDay(
      userId: 1,
      day: day(14),
      source: ShiftSource.override,
      overrideId: 4,
      note: 'Urlaub',
    );

    testWidgets('opens new with today as both days and a day off, and '
        'enters it', (tester) async {
      final closed = await open(tester, sheet);

      expect(find.text('Ausnahme'), findsOneWidget);
      expect(find.text('Do., 10. Dez. 2026'), findsNWidgets(2));
      expect(find.text('Frei'), findsOneWidget);
      expect(find.text('Ausnahme entfernen'), findsNothing);

      await tester.enterText(find.widgetWithText(TextField, 'Notiz'), 'Arzt');
      await save(tester);

      final (draft, _) = saved.single;
      expect(draft.dayBody(), {
        'shift_type_id': null,
        'note': 'Arzt',
        'field_values': <String, String>{},
      });
      expect((draft.from, draft.to), (today, today));
      expect(closed, [today]);
    });

    testWidgets('opens a day that was tapped with what it has, and makes '
        'it a day off', (tester) async {
      final closed = await open(tester, () => sheet(of: shift));

      expect(find.text('Fr., 11. Dez. 2026'), findsNWidgets(2));
      // A day of the pattern has no exception to take away.
      expect(find.text('Ausnahme entfernen'), findsNothing);

      await choose(tester, 'Frühschicht · 06:00 – 14:00', 'Frei');
      await tester.enterText(find.widgetWithText(TextField, 'Notiz'), 'Arzt');
      await save(tester);

      final (draft, _) = saved.single;
      expect(draft.typeId, isNull);
      expect(draft.note, 'Arzt');
      expect((draft.from, draft.to), (day(11), day(11)));
      expect(closed, [day(11)]);
    });

    testWidgets('sends nothing where nothing was changed, also on a day '
        'of the pattern', (tester) async {
      final closed = await open(tester, () => sheet(of: shift));
      await save(tester);

      expect(saved, isEmpty);
      expect(closed, [null]);
    });

    testWidgets('asks for what the chosen kind asks for, and no longer '
        'after another kind was chosen', (tester) async {
      await open(tester, sheet);
      expect(find.widgetWithText(TextField, 'Station'), findsNothing);

      await choose(tester, 'Frei', 'Frühschicht · 06:00 – 14:00');
      await tester.enterText(find.widgetWithText(TextField, 'Station'), '3B');
      await save(tester);
      expect(saved.single.$1.dayBody()['field_values'], {'7': '3B'});

      await tester.tap(find.text('auf'));
      await tester.pumpAndSettle();
      await choose(tester, 'Frei', 'Frühschicht · 06:00 – 14:00');
      await tester.enterText(find.widgetWithText(TextField, 'Station'), '3B');
      await choose(tester, 'Frühschicht · 06:00 – 14:00', 'Bereitschaft');
      expect(find.widgetWithText(TextField, 'Station'), findsNothing);
      await save(tester);
      expect(saved.last.$1.typeId, 3);
      expect(saved.last.$1.dayBody()['field_values'], isEmpty);
    });

    testWidgets('shows what the fields of the day hold', (tester) async {
      await open(
        tester,
        () => sheet(
          of: ShiftDay(
            userId: 1,
            day: day(12),
            source: ShiftSource.override,
            name: 'Frühschicht',
            typeId: 2,
            overrideId: 9,
            values: const [(id: 7, name: 'Station', value: '4A')],
          ),
          clears: true,
        ),
      );

      expect(field(tester, 'Station').controller!.text, '4A');
      await save(tester);
      expect(saved, isEmpty);
    });

    testWidgets('lets the end follow where the start overtakes it', (
      tester,
    ) async {
      await open(tester, sheet);
      await pick(tester, 'Von', '20.12.2026');

      expect(find.text('So., 20. Dez. 2026'), findsNWidgets(2));
    });

    testWidgets('takes no day before today where none is named', (
      tester,
    ) async {
      await open(tester, sheet);
      await pick(tester, 'Von', '09.12.2026');

      // The choice of the day refuses it and stays open.
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tester.tap(find.text('Abbrechen').last);
      await tester.pumpAndSettle();
      expect(find.text('Do., 10. Dez. 2026'), findsNWidgets(2));
    });

    group('for the days gone by', () {
      Widget past() => sheet(earliest: day(9, 9), start: day(9));

      testWidgets('opens new with the day that is named, and enters a day '
          'back to the earliest', (tester) async {
        final closed = await open(tester, past);
        expect(find.text('Mi., 9. Dez. 2026'), findsNWidgets(2));

        await pick(tester, 'Von', '09.09.2026');
        expect(find.text('Mi., 9. Sept. 2026'), findsOneWidget);
        await pick(tester, 'Bis', '09.09.2026');
        await choose(tester, 'Frei', 'Nachtschicht · 22:00 – morgen 06:00');
        await save(tester);

        final (draft, _) = saved.single;
        expect(draft.oneDay, isTrue);
        expect((draft.from, draft.to), (day(9, 9), day(9, 9)));
        expect(draft.dayBody()['shift_type_id'], 1);
        expect(closed, [day(9, 9)]);
      });

      testWidgets('takes no day before the earliest', (tester) async {
        await open(tester, past);
        await pick(tester, 'Von', '08.09.2026');

        expect(find.byType(DatePickerDialog), findsOneWidget);
        await tester.tap(find.text('Abbrechen').last);
        await tester.pumpAndSettle();
        expect(find.text('Mi., 9. Dez. 2026'), findsNWidgets(2));
      });

      testWidgets('fills a span that lies behind', (tester) async {
        await open(tester, past);
        await pick(tester, 'Von', '02.11.2026');
        await pick(tester, 'Bis', '04.11.2026');
        await tester.tap(find.text('Speichern'));
        await tester.pumpAndSettle();
        expect(find.text('3 Tage eintragen?'), findsOneWidget);
        await tester.tap(find.text('Eintragen'));
        await tester.pumpAndSettle();

        final (draft, _) = saved.single;
        expect(draft.spanBody()['from'], '2026-11-02');
        expect(draft.spanBody()['to'], '2026-11-04');
      });

      testWidgets('opens a day gone by that was tapped with what it has', (
        tester,
      ) async {
        final before = ShiftDay(
          userId: 1,
          day: day(3),
          source: ShiftSource.override,
          overrideId: 9,
          note: 'getauscht',
          name: 'Frühschicht',
          typeId: 2,
        );
        await open(tester, () => sheet(of: before, clears: true));

        expect(find.text('Do., 3. Dez. 2026'), findsNWidgets(2));
        expect(field(tester, 'Notiz').controller!.text, 'getauscht');
        expect(find.text('Ausnahme entfernen'), findsOneWidget);
      });
    });

    testWidgets('asks before it fills a span, and sends nothing where the '
        'person says no', (tester) async {
      final closed = await open(tester, sheet);
      await pick(tester, 'Von', '20.12.2026');
      await pick(tester, 'Bis', '24.12.2026');
      await tester.enterText(find.widgetWithText(TextField, 'Notiz'), 'Urlaub');

      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.text('5 Tage eintragen?'), findsOneWidget);
      expect(find.textContaining('werden ersetzt'), findsOneWidget);
      await tester.tap(find.text('Abbrechen').last);
      await tester.pumpAndSettle();

      expect(saved, isEmpty);
      expect(closed, isEmpty);
      expect(field(tester, 'Notiz').controller!.text, 'Urlaub');

      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eintragen'));
      await tester.pumpAndSettle();

      final (draft, _) = saved.single;
      expect(draft.spanBody(), {
        'from': '2026-12-20',
        'to': '2026-12-24',
        'shift_type_id': null,
        'note': 'Urlaub',
        'field_values': <String, String>{},
      });
      expect(closed, [day(24)]);
    });

    testWidgets('fills no more than a hundred days at once', (tester) async {
      await open(tester, sheet);
      await pick(tester, 'Bis', '20.03.2027');
      await save(tester);

      expect(find.text('Höchstens 100 Tage auf einmal.'), findsOneWidget);
      expect(saved, isEmpty);

      // The hundredth day is still in.
      await pick(tester, 'Bis', '19.03.2027');
      expect(find.text('Höchstens 100 Tage auf einmal.'), findsNothing);
      await save(tester);
      expect(find.text('100 Tage eintragen?'), findsOneWidget);
    });

    testWidgets('says why it did not go through and keeps what was '
        'entered; the same again goes under the same key, something else '
        'under a new one', (tester) async {
      answer = ScheduleFailure.offline;
      final closed = await open(tester, sheet);
      await tester.enterText(find.widgetWithText(TextField, 'Notiz'), 'Arzt');
      await save(tester);

      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(field(tester, 'Notiz').controller!.text, 'Arzt');
      expect(closed, isEmpty);

      await save(tester);
      expect(saved[1].$2, saved[0].$2);

      await tester.enterText(find.widgetWithText(TextField, 'Notiz'), 'Zahn');
      answer = null;
      await save(tester);
      expect(saved[2].$2, isNot(saved[0].$2));
      expect(closed, [today]);
    });

    testWidgets('wants a kind chosen once the one of the day is gone', (
      tester,
    ) async {
      final kinds = ValueNotifier<List<ShiftType>>(types);
      addTearDown(kinds.dispose);
      await open(
        tester,
        () => ValueListenableBuilder(
          valueListenable: kinds,
          builder: (context, value, _) => sheet(of: shift, kinds: value),
        ),
      );
      answer = ScheduleFailure.typeGone;
      await tester.enterText(find.widgetWithText(TextField, 'Notiz'), 'x');
      await save(tester);
      expect(find.textContaining('Schichtart gibt es nicht mehr'), findsOne);

      // The schedule was read again: the kind is no longer among them.
      kinds.value = const [onCall, night];
      await tester.pumpAndSettle();
      expect(find.text('Frühschicht · 06:00 – 14:00'), findsNothing);
      expect(find.widgetWithText(TextField, 'Station'), findsNothing);

      await save(tester);
      expect(find.text('Wähle eine Schichtart.'), findsOneWidget);
      expect(saved, hasLength(1));
    });

    group('of a day that has one', () {
      testWidgets('takes it away after asking', (tester) async {
        final closed = await open(
          tester,
          () => sheet(of: holiday, clears: true),
        );

        await tester.tap(find.text('Ausnahme entfernen'));
        await tester.pumpAndSettle();
        expect(find.text('Ausnahme entfernen?'), findsOneWidget);
        await tester.tap(find.text('Abbrechen').last);
        await tester.pumpAndSettle();
        expect(cleared, isEmpty);
        expect(closed, isEmpty);

        await tester.tap(find.text('Ausnahme entfernen'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Entfernen'));
        await tester.pumpAndSettle();

        expect(cleared, [(day(14), day(14))]);
        expect(saved, isEmpty);
        expect(closed, [null]);
      });

      testWidgets('takes those of the chosen span away', (tester) async {
        await open(tester, () => sheet(of: holiday, clears: true));
        await pick(tester, 'Bis', '18.12.2026');

        await tester.tap(find.text('Ausnahme entfernen'));
        await tester.pumpAndSettle();
        expect(find.text('Ausnahmen von 5 Tagen entfernen?'), findsOneWidget);
        await tester.tap(find.text('Entfernen'));
        await tester.pumpAndSettle();

        expect(cleared, [(day(14), day(18))]);
      });

      testWidgets('says why taking it away did not go through', (tester) async {
        answer = ScheduleFailure.readOnly;
        final closed = await open(
          tester,
          () => sheet(of: holiday, clears: true),
        );

        await tester.tap(find.text('Ausnahme entfernen'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Entfernen'));
        await tester.pumpAndSettle();

        expect(
          find.text('Du darfst den Schichtplan nur lesen.'),
          findsOneWidget,
        );
        expect(closed, isEmpty);
      });
    });
  });

  group('the sheet of an extra shift', () {
    late List<(ExtraDraft, String)> saved;
    var deleted = 0;
    ScheduleFailure? answer;

    setUp(() {
      saved = [];
      deleted = 0;
      answer = null;
    });

    Widget sheet({
      ShiftDay? of,
      List<ShiftType> kinds = types,
      DateTime? earliest,
      DateTime? start,
    }) => ExtraShiftSheet(
      today: today,
      types: kinds,
      extra: of,
      earliest: earliest,
      start: start,
      save: (draft, key) async {
        saved.add((draft, key));
        return answer;
      },
      onDelete: of == null
          ? null
          : () async {
              deleted++;
              return answer;
            },
    );

    final standby = ShiftDay(
      userId: 1,
      day: day(12),
      source: ShiftSource.extra,
      name: 'Frühschicht',
      typeId: 2,
      extraId: 31,
      note: 'Vertretung',
      ownLead: 45,
      values: const [(id: 7, name: 'Station', value: '4A')],
    );

    testWidgets('wants a kind of shift, and files what was chosen', (
      tester,
    ) async {
      final closed = await open(tester, sheet);

      expect(find.text('Löschen'), findsNothing);
      expect(find.text('Wie für alle Schichten'), findsOneWidget);
      await save(tester);
      expect(find.text('Wähle eine Schichtart.'), findsOneWidget);
      expect(saved, isEmpty);

      await choose(tester, 'Schichtart', 'Bereitschaft');
      expect(find.text('Wähle eine Schichtart.'), findsNothing);
      await pick(tester, 'Von', '12.12.2026');
      await save(tester);

      final (draft, _) = saved.single;
      expect(draft.dayBody(), {
        'date_key': '2026-12-12',
        'shift_type_id': 3,
        'note': null,
        'reminder_offset_minutes': null,
        'field_values': <String, String>{},
      });
      expect(closed, [day(12)]);
    });

    testWidgets('for the days gone by opens with the day that is named and '
        'files one on a day back to the earliest', (tester) async {
      final closed = await open(
        tester,
        () => sheet(earliest: day(9, 9), start: day(9)),
      );
      expect(find.text('Mi., 9. Dez. 2026'), findsNWidgets(2));

      await choose(tester, 'Schichtart', 'Bereitschaft');
      await pick(tester, 'Von', '10.09.2026');
      await pick(tester, 'Bis', '10.09.2026');
      await save(tester);

      final (draft, _) = saved.single;
      expect(draft.dayBody()['date_key'], '2026-09-10');
      expect(closed, [day(10, 9)]);
    });

    testWidgets('takes a lead of its own and what the fields of the kind '
        'hold', (tester) async {
      await open(tester, sheet);
      await choose(tester, 'Schichtart', 'Frühschicht · 06:00 – 14:00');
      await tester.enterText(find.widgetWithText(TextField, 'Station'), '4A');
      await choose(tester, 'Wie für alle Schichten', '30 Minuten vorher');
      await save(tester);

      final (draft, _) = saved.single;
      expect(draft.lead, 30);
      expect(draft.dayBody()['field_values'], {'7': '4A'});
    });

    testWidgets('asks before it files one on each day of a span', (
      tester,
    ) async {
      final closed = await open(tester, sheet);
      await choose(tester, 'Schichtart', 'Bereitschaft');
      await pick(tester, 'Von', '12.12.2026');
      await pick(tester, 'Bis', '15.12.2026');
      await save(tester);

      expect(find.text('4 Tage eintragen?'), findsOneWidget);
      expect(
        find.text('Jeder dieser Tage bekommt eine Zusatzschicht.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Eintragen'));
      await tester.pumpAndSettle();

      expect(saved.single.$1.spanBody()['to'], '2026-12-15');
      expect(closed, [day(15)]);
    });

    testWidgets('says where the household has no kind of shift, and saves '
        'nothing', (tester) async {
      await open(tester, () => sheet(kinds: const []));

      expect(
        find.textContaining('unter „Schichtarten und Zusatzfelder“'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Speichern'),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets('holds a new one whose answer never came as it was sent, '
        'and tries again under the same key', (tester) async {
      answer = ScheduleFailure.unanswered;
      final closed = await open(tester, sheet);
      await choose(tester, 'Schichtart', 'Bereitschaft');
      await pick(tester, 'Bis', '11.12.2026');
      await save(tester);
      await tester.tap(find.text('Eintragen'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Es kam keine Antwort'), findsOneWidget);
      expect(field(tester, 'Notiz').enabled, isFalse);

      answer = null;
      await save(tester);
      // Not asked a second time.
      expect(find.text('2 Tage eintragen?'), findsNothing);
      expect(saved, hasLength(2));
      expect(saved[1].$2, saved[0].$2);
      expect(closed, [day(11)]);
    });

    group('that is there', () {
      testWidgets('opens with its day, kind, note, values and lead, and '
          'sends nothing unchanged', (tester) async {
        final closed = await open(tester, () => sheet(of: standby));

        expect(find.text('Tag'), findsOneWidget);
        expect(find.text('Von'), findsNothing);
        expect(find.text('Sa., 12. Dez. 2026'), findsOneWidget);
        expect(find.text('Frühschicht · 06:00 – 14:00'), findsOneWidget);
        expect(field(tester, 'Notiz').controller!.text, 'Vertretung');
        expect(field(tester, 'Station').controller!.text, '4A');
        // A lead the app does not offer itself stands among the choices.
        expect(find.text('45 Minuten vorher'), findsOneWidget);

        await save(tester);
        expect(saved, isEmpty);
        expect(closed, [null]);
      });

      testWidgets('is changed: another day, another kind, and the value of '
          'the old kind goes', (tester) async {
        final closed = await open(tester, () => sheet(of: standby));
        await pick(tester, 'Tag', '13.12.2026');
        await choose(tester, 'Frühschicht · 06:00 – 14:00', 'Bereitschaft');
        await choose(tester, '45 Minuten vorher', 'Wie für alle Schichten');
        await save(tester);

        expect(saved.single.$1.dayBody(), {
          'date_key': '2026-12-13',
          'shift_type_id': 3,
          'note': 'Vertretung',
          'reminder_offset_minutes': null,
          'field_values': <String, String>{},
        });
        expect(closed, [day(13)]);
      });

      testWidgets('that is gone says so and stays open', (tester) async {
        answer = ScheduleFailure.extraGone;
        final closed = await open(tester, () => sheet(of: standby));
        await tester.enterText(find.widgetWithText(TextField, 'Notiz'), 'neu');
        await save(tester);

        expect(
          find.text('Die Zusatzschicht gibt es nicht mehr.'),
          findsOneWidget,
        );
        // A change may be sent again as it is or otherwise.
        expect(field(tester, 'Notiz').enabled, isTrue);
        expect(closed, isEmpty);
      });

      testWidgets('is deleted after asking', (tester) async {
        final closed = await open(tester, () => sheet(of: standby));

        await tester.tap(find.text('Löschen'));
        await tester.pumpAndSettle();
        expect(find.text('Zusatzschicht löschen?'), findsOneWidget);
        expect(find.text('Frühschicht · Sa., 12. Dez. 2026'), findsOneWidget);
        await tester.tap(find.text('Abbrechen').last);
        await tester.pumpAndSettle();
        expect(deleted, 0);

        await tester.tap(find.text('Löschen'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Löschen').last);
        await tester.pumpAndSettle();

        expect(deleted, 1);
        expect(closed, [null]);
      });
    });
  });

  testWidgets('the sheets speak English as well', (tester) async {
    await open(
      tester,
      () => ShiftOverrideSheet(
        today: today,
        types: types,
        save: (_, _) async => null,
        clear: (_, _) async => null,
      ),
      locale: 'en',
    );

    expect(find.text('Exception'), findsOneWidget);
    expect(find.text('From'), findsOneWidget);
    expect(find.text('To'), findsOneWidget);
    expect(find.text('Off'), findsOneWidget);
    expect(find.text('Remove exception'), findsOneWidget);
  });
}
