import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/health/health_failure.dart';
import 'package:yuvomi_mobile/core/health/medication_draft.dart';
import 'package:yuvomi_mobile/features/health/medication_form_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// What the form of a medication checks, sends and says, and the sheet for
/// one time of its plan.
void main() {
  setUpAll(initializeDateFormatting);

  final sent = <MedicationDraft>[];
  final calls = <String>[];
  HealthFailure? answer;

  setUp(() {
    sent.clear();
    calls.clear();
    answer = null;
  });

  Future<void> show(
    WidgetTester tester, {
    MedicationDraft initial = const MedicationDraft(),
    bool existing = false,
    List<MedicationPerson> persons = const [],
    String? ownerName,
    String locale = 'de',
  }) async {
    tester.view.physicalSize = const Size(1080, 4200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: MedicationForm(
          title: existing ? 'Medikament ändern' : 'Neues Medikament',
          initial: initial,
          existing: existing,
          persons: persons,
          ownerName: ownerName,
          onSave: (draft) async {
            sent.add(draft);
            return answer;
          },
          onDelete: existing
              ? () async {
                  calls.add('delete');
                  return answer;
                }
              : null,
          onSaved: () => calls.add('saved'),
          onDeleted: () => calls.add('deleted'),
          onGone: () => calls.add('gone'),
          onLeave: () => calls.add('left'),
        ),
      ),
    );
    await tester.pump();
  }

  Finder field(String label) => find.widgetWithText(TextField, label);
  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Speichern'));
    await tester.pump();
    await tester.pump();
  }

  /// Fills the sheet for one time of the plan and closes it.
  Future<void> sheet(
    WidgetTester tester, {
    List<String> days = const [],
    String? dose,
  }) async {
    await tester.pumpAndSettle();
    for (final day in days) {
      await tester.tap(find.text(day));
      await tester.pump();
    }
    if (dose != null) await tester.enterText(field('Menge'), dose);
    // The sheet lies over the form: its button is the later one.
    await tester.tap(find.text('Speichern').last);
    await tester.pumpAndSettle();
  }

  const ibu = MedicationDraft(
    name: 'Ibuprofen',
    dosageText: '400 mg',
    form: 'Tablette',
    visibility: 'family',
    stockQty: '20',
    stockUnit: 'Tabletten',
    refillThreshold: '5',
    note: 'nach dem Essen',
    schedules: [
      ScheduleDraft(id: 1, hour: 8, minute: 0, doseQty: '1'),
      ScheduleDraft(id: 2, hour: 20, minute: 0, daysMask: 96, doseQty: '2'),
    ],
  );

  testWidgets('sends what was entered, with the times of the plan', (
    tester,
  ) async {
    await show(tester);
    expect(find.text('Noch keine Zeiten.'), findsOneWidget);

    await tester.enterText(field('Name'), 'Zink');
    await tester.enterText(field('Dosis'), '25 mg');
    await tester.enterText(field('Vorrat'), '30');
    await tester.tap(find.text('Zeit hinzufügen'));
    await sheet(tester, days: ['Mo', 'Fr'], dose: '0,5');
    await tester.tap(find.text('Zeit hinzufügen'));
    await sheet(tester);
    expect(find.text('Mo, Fr · 0,5×'), findsOneWidget);
    expect(find.text('täglich'), findsOneWidget);
    await save(tester);

    final draft = sent.single;
    expect(draft.name, 'Zink');
    expect(draft.faults, isEmpty);
    expect(medicationCreateBody(draft), {
      'name': 'Zink',
      'dosage_text': '25 mg',
      'active': true,
      'prn': false,
      'stock_qty': 30,
      'schedules': [
        {'time_of_day': '08:00', 'days_mask': 17, 'dose_qty': 0.5},
        {'time_of_day': '08:00'},
      ],
    });
    expect(calls, ['saved']);
  });

  testWidgets('says what is wrong at its field and sends nothing', (
    tester,
  ) async {
    await show(tester);

    await tester.enterText(field('Vorrat'), '-1');
    await tester.enterText(field('Nachkaufen ab'), 'bald');
    await save(tester);

    expect(sent, isEmpty);
    expect(find.text('Name fehlt.'), findsOneWidget);
    expect(find.text('Nicht weniger als null.'), findsOneWidget);
    expect(find.text('Das ist keine Zahl.'), findsOneWidget);

    await tester.enterText(field('Name'), 'Zink');
    await tester.enterText(field('Vorrat'), '10');
    await tester.enterText(field('Nachkaufen ab'), '2');
    await save(tester);
    expect(sent.single.name, 'Zink');
  });

  testWidgets('a medication taken when needed asks for the wait and the '
      'amount, and checks the wait', (tester) async {
    await show(tester);
    expect(find.text('Mindestabstand (Stunden)'), findsNothing);

    await tester.enterText(field('Name'), 'Paracetamol');
    await tester.tap(find.text('Nach Bedarf'));
    await tester.pump();
    await tester.enterText(field('Mindestabstand (Stunden)'), '0');
    await tester.enterText(field('Menge je Einnahme'), '1');
    await save(tester);
    expect(
      find.text('Mehr als 0 und höchstens 672 Stunden (28 Tage).'),
      findsOneWidget,
    );
    expect(sent, isEmpty);

    await tester.enterText(field('Mindestabstand (Stunden)'), '6');
    await save(tester);
    expect(medicationCreateBody(sent.single), {
      'name': 'Paracetamol',
      'active': true,
      'prn': true,
      'min_interval_hours': 6,
      'prn_dose_qty': 1,
      'schedules': <Object>[],
    });
  });

  testWidgets('a time of the plan is changed and removed; where it starts '
      'and ends is shown and kept', (tester) async {
    await show(
      tester,
      existing: true,
      initial: MedicationDraft(
        name: 'Ibuprofen',
        schedules: [
          const ScheduleDraft(id: 1, hour: 8, minute: 0, doseQty: '1'),
          ScheduleDraft(
            id: 2,
            hour: 20,
            minute: 0,
            daysMask: 96,
            doseQty: '2',
            startDate: DateTime.utc(2026, 12, 1),
            endDate: DateTime.utc(2026, 12, 31),
          ),
          const ScheduleDraft(id: 3, hour: 23, minute: 30, active: false),
        ],
      ),
    );

    expect(find.text('täglich · 1×'), findsOneWidget);
    expect(
      find.text('Sa, So · 2× · ab 01.12.2026 · bis 31.12.2026'),
      findsOneWidget,
    );
    expect(find.text('täglich · ausgeschaltet'), findsOneWidget);

    await tester.tap(find.byTooltip('Zeit entfernen').first);
    await tester.pump();
    await tester.tap(find.text('20:00'));
    await sheet(tester, days: ['Sa'], dose: '1,5');
    expect(
      find.text('So · 1,5× · ab 01.12.2026 · bis 31.12.2026'),
      findsOneWidget,
    );
    await save(tester);

    final rows = sent.single.schedules;
    expect(rows.map((row) => row.id), [2, 3]);
    expect(rows.first.daysMask, 64);
    expect(rows.first.doseQty, '1,5');
    expect(rows.first.startDate, DateTime.utc(2026, 12, 1));
    expect(rows.first.endDate, DateTime.utc(2026, 12, 31));
    expect(rows.last.active, isFalse);
  });

  testWidgets('an amount in the sheet that is none is said there', (
    tester,
  ) async {
    await show(tester);

    await tester.tap(find.text('Zeit hinzufügen'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Menge'), 'zwei');
    await tester.tap(find.text('Speichern').last);
    await tester.pump();

    expect(find.text('Das ist keine Zahl.'), findsOneWidget);
    expect(find.text('Zeit des Plans'), findsOneWidget);
  });

  testWidgets('who cares for somebody chooses whom a new medication is '
      'for; nobody else is asked', (tester) async {
    await show(tester);
    expect(find.text('Für'), findsNothing);

    await show(tester, persons: const [(id: 4, name: 'Kind')]);
    expect(find.text('Mich'), findsOneWidget);
    await tester.enterText(field('Name'), 'Hustensaft');
    await tester.tap(find.text('Mich'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kind').last);
    await tester.pumpAndSettle();
    await save(tester);
    expect(sent.single.userId, 4);

    // A medication that is somebody else's says whose.
    await show(tester, existing: true, initial: ibu, ownerName: 'Kind');
    expect(find.text('Für Kind'), findsOneWidget);
    expect(find.text('Mich'), findsNothing);
  });

  testWidgets('who sees it: left to what the person has set, or chosen', (
    tester,
  ) async {
    await show(tester);
    expect(find.text('Voreinstellung'), findsOneWidget);
    await tester.enterText(field('Name'), 'Zink');
    await tester.tap(find.text('Voreinstellung'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Familie').last);
    await tester.pumpAndSettle();
    await save(tester);
    expect(sent.single.visibility, 'family');

    // One that has a choice already is not offered to give it up.
    await show(tester, existing: true, initial: ibu);
    await tester.tap(find.text('Familie'));
    await tester.pumpAndSettle();
    expect(find.text('Voreinstellung'), findsNothing);
    expect(find.text('Privat'), findsOneWidget);
  });

  testWidgets('a refusal stands above the form, which keeps what was '
      'entered', (tester) async {
    answer = HealthFailure.offline;
    await show(tester, existing: true, initial: ibu);

    await tester.enterText(field('Name'), 'Ibuprofen akut');
    await save(tester);

    expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
    expect(find.text('Ibuprofen akut'), findsOneWidget);
    expect(calls, isEmpty);

    answer = null;
    await save(tester);
    expect(sent, hasLength(2));
    expect(calls, ['saved']);
  });

  testWidgets('a medication that is gone closes the form', (tester) async {
    answer = HealthFailure.gone;
    await show(tester, existing: true, initial: ibu);

    await tester.enterText(field('Name'), 'Neu');
    await save(tester);

    expect(calls, ['gone']);
  });

  testWidgets('deleting asks first and says what goes with it', (tester) async {
    await show(tester, existing: true, initial: ibu);

    await tester.tap(find.byTooltip('Löschen'));
    await tester.pumpAndSettle();
    expect(find.text('Medikament löschen?'), findsOneWidget);
    expect(
      find.text('Einnahmeplan und Verlauf werden mitgelöscht.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);

    await tester.tap(find.byTooltip('Löschen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();
    expect(calls, ['delete', 'deleted']);
  });

  testWidgets('a new medication cannot be deleted', (tester) async {
    await show(tester);
    expect(find.byTooltip('Löschen'), findsNothing);
  });

  testWidgets('leaving with something typed asks first', (tester) async {
    await show(tester, existing: true, initial: ibu);

    await tester.enterText(field('Name'), 'Anders');
    await tester.pump();
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    await navigator.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('Eingaben verwerfen?'), findsOneWidget);

    await tester.tap(find.text('Verwerfen'));
    await tester.pumpAndSettle();
    expect(calls, ['left']);
  });

  testWidgets('speaks English', (tester) async {
    await show(tester, existing: true, initial: ibu, locale: 'en');

    expect(find.text('Schedule'), findsOneWidget);
    expect(find.text('daily · 1×'), findsOneWidget);
    expect(find.text('Sat, Sun · 2×'), findsOneWidget);
    expect(find.text('When needed'), findsOneWidget);
    expect(find.text('Refill at'), findsOneWidget);

    await tester.tap(find.text('Add a time'));
    await tester.pumpAndSettle();
    expect(find.text('Time of the schedule'), findsOneWidget);
    expect(
      find.text('Without a choice the time holds every day.'),
      findsOneWidget,
    );
  });
}
