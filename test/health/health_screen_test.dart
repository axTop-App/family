import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/health/health.dart';
import 'package:yuvomi_mobile/core/health/health_failure.dart';
import 'package:yuvomi_mobile/features/health/health_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// What the page of the health area shows of medications and measurements,
/// and what its buttons and the sheet for a new value lead to.
void main() {
  setUpAll(initializeDateFormatting);

  // A Saturday.
  final now = DateTime.utc(2026, 11, 28, 13, 54);
  const morning = DoseSchedule(id: 1, hour: 8, minute: 0, doseQty: 1);
  const evening = DoseSchedule(id: 2, hour: 20, minute: 0, doseQty: 2);
  const saturday = DoseSchedule(id: 3, hour: 23, minute: 30, daysMask: 32);
  final ibu = Medication(
    id: 1,
    userId: 1,
    name: 'Ibuprofen',
    dosageText: '400 mg',
    stockQty: 5,
    stockUnit: 'Tabletten',
    refillThreshold: 5,
    note: 'Nach dem Essen',
    schedules: const [morning, evening, saturday],
    logs: [
      DoseLog(
        id: 9,
        status: 'taken',
        scheduleId: 1,
        scheduledAt: DateTime.utc(2026, 11, 28, 8),
        takenAt: DateTime.utc(2026, 11, 28, 8, 12),
      ),
    ],
  );
  final spray = Medication(
    id: 2,
    userId: 1,
    name: 'Nasenspray',
    prn: true,
    minIntervalHours: 6,
    logs: [
      DoseLog(
        id: 5,
        status: 'taken',
        takenAt: DateTime.utc(2026, 11, 28, 13, 30),
      ),
    ],
  );
  const vitaminD = Medication(
    id: 4,
    userId: 4,
    name: 'Vitamin D',
    dosageText: '1000 IE',
    schedules: [DoseSchedule(id: 4, hour: 7, minute: 30)],
  );
  final vitals = [
    Vital(
      id: 3,
      userId: 1,
      type: 'bp',
      measuredAt: DateTime.utc(2026, 11, 28, 8, 15),
      value: 128,
      value2: 82,
      value3: 64,
      unit: 'mmHg',
      note: 'nach dem Aufstehen',
    ),
    Vital(
      id: 1,
      userId: 1,
      type: 'weight',
      measuredAt: DateTime.utc(2026, 11, 27, 7, 10),
      value: 81.4,
      unit: 'kg',
    ),
    Vital(
      id: 2,
      userId: 1,
      type: 'weight',
      measuredAt: DateTime.utc(2026, 11, 20, 7, 5),
      value: 82.1,
      unit: 'kg',
    ),
    Vital(
      id: 5,
      userId: 4,
      type: 'height',
      measuredAt: DateTime.utc(2026, 11, 1, 10),
      value: 142,
      unit: 'cm',
    ),
  ];

  final calls = <String>[];
  final keys = <String>[];

  /// How the entry stood that a correction was asked for.
  final stood = <String>[];
  HealthFailure? answer;
  VitalDraft? saved;

  /// What a changed measurement was, and what it is to be.
  (VitalDraft, VitalDraft)? changed;
  HealthActions actions() => HealthActions(
    record: (dose, taken) async {
      calls.add('${taken ? 'take' : 'skip'} ${dose.schedule.id}');
      return answer;
    },
    undo: (medication, log) async {
      calls.add('undo ${log.id}');
      return answer;
    },
    takeNow: (medication) async {
      calls.add('now ${medication.id}');
      return answer;
    },
    correctDose: (medication, log, status, takenAt) async {
      calls.add('correct ${log.id} $status ${takenAt?.toIso8601String()}');
      stood.add(log.status);
      return answer;
    },
    addDose: (medication, takenAt, qty, key) async {
      calls.add('add ${medication.id} ${takenAt.toIso8601String()} $qty');
      keys.add(key);
      return answer;
    },
    addVital: (draft, key) async {
      saved = draft;
      keys.add(key);
      return answer;
    },
    updateVital: (vital, before, draft) async {
      calls.add('change ${vital.id}');
      changed = (before, draft);
      return answer;
    },
    deleteVital: (vital) async {
      calls.add('delete ${vital.id}');
      return answer;
    },
  );

  setUp(() {
    calls.clear();
    keys.clear();
    stood.clear();
    answer = null;
    saved = null;
    changed = null;
  });

  Future<void> show(
    WidgetTester tester, {
    List<Medication>? medications,
    List<Vital>? measured,
    String access = 'write',
    Set<int> cared = const {},
    String locale = 'de',
    bool values = false,
  }) async {
    tester.view.physicalSize = const Size(1080, 4000);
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
          body: HealthView(
            medications: medications ?? [ibu, spray, vitaminD],
            vitals: measured ?? vitals,
            now: now,
            userId: 1,
            access: access,
            cared: cared,
            names: const {1: 'Dev Admin', 4: 'Kind'},
            actions: actions(),
            onAddMedication: () => calls.add('new'),
            onEditMedication: (medication) =>
                calls.add('edit ${medication.id}'),
          ),
        ),
      ),
    );
    await tester.pump();
    if (values) {
      await tester.tap(find.text(locale == 'de' ? 'Werte' : 'Values'));
      await tester.pump();
    }
  }

  group('medications', () {
    testWidgets('today shows every dose with how it stands, the dose of '
        'somebody else with the name', (tester) async {
      await show(tester);

      expect(find.text('07:30  Vitamin D'), findsOneWidget);
      expect(find.text('1000 IE · Kind'), findsNWidgets(2));
      expect(find.text('08:00  Ibuprofen'), findsOneWidget);
      expect(find.text('genommen um 08:12'), findsOneWidget);
      expect(find.text('20:00  Ibuprofen'), findsOneWidget);
      expect(find.text('2× · 400 mg'), findsOneWidget);
      expect(find.text('23:30  Ibuprofen'), findsOneWidget);
      expect(find.text('überfällig'), findsOneWidget);
      expect(find.text('offen'), findsNWidgets(2));
    });

    testWidgets('offers taking and skipping at an open dose of the '
        'person\'s own, and resetting at one that is filed', (tester) async {
      await show(tester);

      // Two open doses of Ibuprofen; none at the Vitamin D of the child.
      expect(find.text('Genommen'), findsNWidgets(2));
      expect(find.text('Auslassen'), findsNWidgets(2));
      expect(find.text('Zurücksetzen'), findsOneWidget);

      await tester.tap(find.text('Genommen').first);
      await tester.pump();
      await tester.tap(find.text('Auslassen').last);
      await tester.pump();
      await tester.tap(find.text('Zurücksetzen'));
      await tester.pump();

      expect(calls, ['take 2', 'skip 3', 'undo 9']);
    });

    testWidgets('offers the same for a person the account cares '
        'for', (tester) async {
      await show(tester, cared: {4});

      expect(find.text('Genommen'), findsNWidgets(3));
    });

    testWidgets('offers nothing to an account that may only '
        'read', (tester) async {
      await show(tester, access: 'read');

      expect(find.text('Genommen'), findsNothing);
      expect(find.text('Zurücksetzen'), findsNothing);
      expect(find.text('Jetzt genommen'), findsNothing);
      expect(find.text('08:00  Ibuprofen'), findsOneWidget);
    });

    testWidgets('the adherence of the last seven days stands on top, for '
        'each person with a plan, the own first', (tester) async {
      await show(tester);
      final own = find.byKey(const ValueKey('adherence 1'));
      final child = find.byKey(const ValueKey('adherence 4'));
      // Two doses a day and the one on Saturdays: 15, one of them taken.
      expect(
        find.descendant(of: own, matching: find.text('Einnahmetreue')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: own, matching: find.text('7\u00a0%')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: own, matching: find.text('1 von 15 genommen')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: child,
          matching: find.text('Noch keine Einnahme protokolliert'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: child, matching: find.text('Einnahmetreue · Kind')),
        findsOneWidget,
      );
      expect(tester.getTopLeft(own).dy, lessThan(tester.getTopLeft(child).dy));
      expect(
        tester.getTopLeft(child).dy,
        lessThan(tester.getTopLeft(find.text('Heute')).dy),
      );
    });

    testWidgets('a medication taken when needed shows when it was last '
        'taken and from when the next is possible', (tester) async {
      await show(tester);

      expect(find.text('Heute zuletzt um 13:30'), findsOneWidget);
      expect(find.text('Frühestens wieder: Heute 19:30'), findsOneWidget);

      await tester.tap(find.text('Jetzt genommen'));
      await tester.pump();
      await tester.tap(find.byTooltip('Zurücksetzen'));
      await tester.pump();
      expect(calls, ['now 2', 'undo 5']);
    });

    testWidgets('all medications show plan, stock and note, and that the '
        'stock runs low', (tester) async {
      await show(tester);

      expect(find.text('täglich 08:00, 20:00 · Sa 23:30'), findsOneWidget);
      expect(find.text('Vorrat: 5 Tabletten'), findsOneWidget);
      expect(find.text('Vorrat geht zur Neige'), findsOneWidget);
      expect(find.text('Nach dem Essen'), findsOneWidget);
      expect(find.text('täglich 07:30'), findsOneWidget);
    });

    testWidgets('a medication that has ended stands last and says so; '
        'nothing of it is due, and no stock is missed', (tester) async {
      final yesterday = DateTime.utc(2026, 11, 27);
      await show(
        tester,
        medications: [
          Medication(
            id: 7,
            userId: 1,
            name: 'Antibiotikum',
            endDate: yesterday,
            stockQty: 1,
            refillThreshold: 5,
            schedules: const [DoseSchedule(id: 70, hour: 9, minute: 0)],
          ),
          Medication(
            id: 8,
            userId: 1,
            name: 'Hustensaft',
            endDate: yesterday,
            prn: true,
          ),
          vitaminD,
        ],
      );

      expect(find.text('Beendet'), findsNWidgets(2));
      expect(find.text('09:00  Antibiotikum'), findsNothing);
      expect(find.text('Jetzt genommen'), findsNothing);
      expect(find.text('Vorrat geht zur Neige'), findsNothing);
      double top(String name) => tester.getTopLeft(find.text(name).last).dy;
      expect(top('Vitamin D'), lessThan(top('Antibiotikum')));
      expect(top('Antibiotikum'), lessThan(top('Hustensaft')));
    });

    testWidgets('a refusal is said and nothing else '
        'happens', (tester) async {
      answer = HealthFailure.offline;
      await show(tester);

      await tester.tap(find.text('Genommen').first);
      await tester.pumpAndSettle();

      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
    });

    testWidgets('says that nothing is to be taken today, and that there '
        'are no medications', (tester) async {
      await show(tester, medications: [spray]);
      expect(find.text('Heute ist nichts zu nehmen.'), findsOneWidget);

      await show(tester, medications: const []);
      expect(find.text('Keine Medikamente'), findsOneWidget);
    });

    testWidgets('says the same in English', (tester) async {
      await show(tester, locale: 'en');

      expect(find.text('taken at 08:12'), findsOneWidget);
      expect(find.text('overdue'), findsOneWidget);
      expect(find.text('daily 08:00, 20:00 · Sat 23:30'), findsOneWidget);
      expect(find.text('Next possible: Today 19:30'), findsOneWidget);
      expect(find.text('Stock is running low'), findsOneWidget);
    });
  });

  group('changing medications', () {
    testWidgets('adding one is offered to an account that may write, also '
        'where there is none yet, and not to one that may only read', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.text('Medikament hinzufügen'));
      expect(calls, ['new']);

      await show(tester, medications: const []);
      expect(find.text('Medikament hinzufügen'), findsOneWidget);
      expect(find.textContaining('Web-App'), findsNothing);

      await show(tester, access: 'read');
      expect(find.text('Medikament hinzufügen'), findsNothing);
    });

    testWidgets('a medication of the person opens its form, somebody '
        'else\'s only where the account cares for them', (tester) async {
      await show(tester);
      await tester.tap(find.text('Ibuprofen'));
      await tester.tap(find.text('Vitamin D'));
      expect(calls, ['edit 1']);

      calls.clear();
      await show(tester, cared: {4});
      await tester.tap(find.text('Vitamin D'));
      expect(calls, ['edit 4']);

      calls.clear();
      await show(tester, access: 'read');
      await tester.tap(find.text('Ibuprofen'));
      expect(calls, isEmpty);
    });

    testWidgets('one that is not taken at present stands among all '
        'medications only, and says so', (tester) async {
      await show(
        tester,
        medications: [
          const Medication(
            id: 7,
            userId: 1,
            name: 'Altes Antibiotikum',
            active: false,
            prn: true,
            form: 'Saft',
            schedules: [DoseSchedule(id: 70, hour: 9, minute: 0)],
          ),
        ],
      );

      expect(find.text('Altes Antibiotikum'), findsOneWidget);
      expect(find.text('Inaktiv'), findsOneWidget);
      expect(find.text('Saft'), findsOneWidget);
      expect(find.text('Heute ist nichts zu nehmen.'), findsOneWidget);
      expect(find.text('09:00  Altes Antibiotikum'), findsNothing);
      expect(find.text('Jetzt genommen'), findsNothing);
    });
  });

  group('what was filed', () {
    Finder entries() => find.descendant(
      of: find.byType(ExpansionTile),
      matching: find.byType(ListTile),
    );
    Future<void> open(WidgetTester tester) async {
      await tester.tap(find.text('Einnahmeprotokoll'));
      await tester.pumpAndSettle();
    }

    final many = Medication(
      id: 1,
      userId: 1,
      name: 'Ibuprofen',
      schedules: const [morning],
      logs: [
        for (var day = 1; day <= 14; day++)
          DoseLog(
            id: day,
            status: day == 14 ? 'taken' : 'pending',
            scheduleId: 1,
            scheduledAt: DateTime.utc(2026, 11, day + 14, 8),
            takenAt: day == 14 ? DateTime.utc(2026, 11, 28, 8, 12) : null,
          ),
      ],
    );

    testWidgets('the log shows the latest ten entries with how they stand, '
        'and more when asked', (tester) async {
      await show(tester, medications: [many]);
      expect(find.text('Heute 08:12 · genommen'), findsNothing);

      await open(tester);
      // The head of the log and ten entries.
      expect(entries(), findsNWidgets(11));
      expect(find.text('Heute 08:12 · genommen'), findsOneWidget);
      expect(find.text('Gestern 08:00 · steht aus'), findsOneWidget);
      expect(find.text('Mehr anzeigen'), findsOneWidget);

      await tester.tap(find.text('Mehr anzeigen'));
      await tester.pumpAndSettle();
      expect(entries(), findsNWidgets(15));
      expect(find.text('Mehr anzeigen'), findsNothing);
    });

    testWidgets('the log stays open when it comes back into sight', (
      tester,
    ) async {
      // A screen the list does not fit on.
      await show(
        tester,
        medications: [
          many,
          for (var id = 100; id < 115; id++)
            Medication(id: id, userId: 1, name: 'Medikament $id'),
        ],
      );
      tester.view.physicalSize = const Size(1080, 1200);
      await tester.pump();
      final log = find.text('Einnahmeprotokoll');
      final list = find.byType(ListView);
      Future<void> toTheEnd() async {
        await tester.drag(list, const Offset(0, -9000));
        await tester.pumpAndSettle();
      }

      expect(log, findsNothing);
      await toTheEnd();
      await tester.tap(log);
      await tester.pumpAndSettle();
      await toTheEnd();
      expect(find.text('Mehr anzeigen'), findsOneWidget);

      // Up to the top, where the list lets go of the log, and back.
      await tester.drag(list, const Offset(0, 9000));
      await tester.pumpAndSettle();
      expect(log, findsNothing);
      await toTheEnd();
      expect(find.text('Mehr anzeigen'), findsOneWidget);
    });

    testWidgets('an entry of the plan can be set to skipped or open; the '
        'sheet says what became of it', (tester) async {
      await show(tester);
      await open(tester);

      await tester.tap(find.text('Heute 08:12 · genommen'));
      await tester.pumpAndSettle();
      expect(find.text('Eintrag korrigieren'), findsOneWidget);
      expect(find.text('Heute 08:12'), findsOneWidget);
      expect(
        find.text(
          'Eine geplante Einnahme lässt sich zurücknehmen, nicht löschen.',
        ),
        findsOneWidget,
      );
      expect(find.text('Löschen'), findsNothing);

      await tester.tap(find.text('Ausgelassen'));
      await tester.pump();
      // A time belongs to a dose that was taken only.
      expect(find.text('Genommen am'), findsNothing);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(calls, ['correct 9 skipped null']);
      expect(find.text('Eintrag gespeichert.'), findsOneWidget);
      expect(find.text('Eintrag korrigieren'), findsNothing);
    });

    testWidgets('a dose that was taken keeps its time unless another is '
        'chosen', (tester) async {
      await show(tester);

      await tester.tap(find.text('Korrigieren'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Genommen am'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('27'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Gestern 08:12'), findsOneWidget);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(calls, ['correct 9 taken 2026-11-27T08:12:00.000Z']);
    });

    testWidgets('a time that is still to come becomes now', (tester) async {
      await show(tester);

      await tester.tap(find.text('Korrigieren'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Genommen am'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      // The time is typed instead of turned on the dial.
      await tester.tap(find.byIcon(Icons.keyboard_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '23');
      await tester.enterText(find.byType(TextField).last, '59');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('Heute 13:54'), findsOneWidget);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(calls, ['correct 9 taken 2026-11-28T13:54:00.000Z']);
    });

    testWidgets('an entry outside the plan is taken or deleted, nothing '
        'else', (tester) async {
      await show(tester);
      await open(tester);

      await tester.tap(find.text('Heute 13:30 · genommen'));
      await tester.pumpAndSettle();
      expect(find.text('Ausgelassen'), findsNothing);
      expect(find.text('Steht aus'), findsNothing);
      expect(
        find.text(
          'Dieser Eintrag stammt aus keinem Plan und lässt sich löschen.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(calls, ['correct 5 pending null']);
      expect(find.text('Eintrag gelöscht.'), findsOneWidget);
    });

    testWidgets('a refusal stands in the sheet, which stays', (tester) async {
      answer = HealthFailure.offline;
      await show(tester);

      await tester.tap(find.text('Korrigieren'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(find.text('Eintrag korrigieren'), findsOneWidget);
    });

    testWidgets('the entry is set right as it stands when the person '
        'saves, not as it stood when the sheet opened', (tester) async {
      answer = HealthFailure.offline;
      await show(tester);
      await tester.tap(find.text('Korrigieren'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ausgelassen'));
      await tester.pump();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(stood, ['taken']);

      // The try got half way: the entry is open now, and the page knows.
      answer = null;
      await show(
        tester,
        medications: [
          Medication(
            id: 1,
            userId: 1,
            name: 'Ibuprofen',
            schedules: const [morning],
            logs: [
              DoseLog(
                id: 9,
                status: 'pending',
                scheduleId: 1,
                scheduledAt: DateTime.utc(2026, 11, 28, 8),
              ),
            ],
          ),
        ],
      );
      expect(find.text('Eintrag korrigieren'), findsOneWidget);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(stood, ['taken', 'pending']);
      expect(calls.last, 'correct 9 skipped null');
    });

    testWidgets('somebody else\'s entries are shown with the name and '
        'cannot be set right', (tester) async {
      await show(
        tester,
        medications: [
          Medication(
            id: 4,
            userId: 4,
            name: 'Vitamin D',
            logs: [
              DoseLog(
                id: 30,
                status: 'skipped',
                scheduleId: 4,
                scheduledAt: DateTime.utc(2026, 11, 28, 7, 30),
              ),
            ],
          ),
        ],
      );
      await open(tester);

      expect(find.text('Heute 07:30 · ausgelassen · Kind'), findsOneWidget);
      expect(find.text('Einnahme nachtragen'), findsNothing);
      await tester.tap(find.text('Heute 07:30 · ausgelassen · Kind'));
      await tester.pumpAndSettle();
      expect(find.text('Eintrag korrigieren'), findsNothing);
    });

    testWidgets('a dose taken earlier is filed for a medication the '
        'account may write, with the amount that is usual', (tester) async {
      await show(
        tester,
        medications: [
          const Medication(
            id: 8,
            userId: 1,
            name: 'Paracetamol',
            prn: true,
            prnDoseQty: 2,
          ),
          vitaminD,
          const Medication(id: 9, userId: 1, name: 'Zink', active: false),
        ],
      );
      await open(tester);
      expect(find.text('Noch keine Einträge.'), findsOneWidget);

      await tester.tap(find.text('Einnahme nachtragen'));
      await tester.pumpAndSettle();
      expect(find.text('Heute 13:54'), findsOneWidget);
      expect(find.widgetWithText(TextField, '2'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '-1');
      await tester.tap(find.text('Speichern'));
      await tester.pump();
      expect(find.text('Nicht weniger als null.'), findsOneWidget);
      expect(calls, isEmpty);

      // An answer that got lost: the same dose goes again under the same
      // key, another amount under another.
      answer = HealthFailure.unanswered;
      await tester.enterText(find.byType(TextField), '1,5');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '2');
      answer = null;
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(calls, [
        'add 8 2026-11-28T13:54:00.000Z 1.5',
        'add 8 2026-11-28T13:54:00.000Z 1.5',
        'add 8 2026-11-28T13:54:00.000Z 2',
      ]);
      expect(keys[1], keys[0]);
      expect(keys[2], isNot(keys[0]));
      expect(find.text('Einnahme eingetragen.'), findsOneWidget);
    });

    testWidgets('an account that may only read sees the log and nothing to '
        'tap', (tester) async {
      await show(tester, access: 'read');
      await open(tester);

      expect(find.text('Heute 08:12 · genommen'), findsOneWidget);
      expect(find.text('Einnahme nachtragen'), findsNothing);
      expect(find.text('Korrigieren'), findsNothing);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
    });

    testWidgets('speaks English', (tester) async {
      await show(tester, locale: 'en');
      expect(find.text('Add medication'), findsOneWidget);
      await tester.tap(find.text('Dose log'));
      await tester.pumpAndSettle();
      expect(find.text('Add a past dose'), findsOneWidget);

      await tester.tap(find.text('Correct'));
      await tester.pumpAndSettle();
      expect(find.text('Correct entry'), findsOneWidget);
      expect(find.text('Skipped'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Taken on'), findsOneWidget);
    });
  });

  group('values', () {
    testWidgets('show the latest of each kind first, blood pressure with '
        'both values and the pulse, those of others with the '
        'name', (tester) async {
      await show(tester, values: true);

      expect(find.text('Blutdruck'), findsOneWidget);
      expect(find.text('128/82 mmHg'), findsOneWidget);
      expect(
        find.text('Heute 08:15 · Puls 64 · nach dem Aufstehen'),
        findsOneWidget,
      );
      expect(find.text('81,4 kg'), findsOneWidget);
      expect(find.text('Gestern 07:10'), findsOneWidget);
      expect(find.text('82,1 kg'), findsOneWidget);
      expect(find.text('20. Nov. 07:05'), findsOneWidget);
      expect(find.text('142 cm'), findsOneWidget);
      expect(find.text('1. Nov. 10:00 · Kind'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('81,4 kg')).dy,
        lessThan(tester.getTopLeft(find.text('82,1 kg')).dy),
      );
    });

    testWidgets('deleting is offered for the person\'s own only, and asks '
        'first', (tester) async {
      await show(tester, values: true);

      expect(find.byTooltip('Messung löschen'), findsNWidgets(3));

      await tester.tap(find.byTooltip('Messung löschen').at(1));
      await tester.pumpAndSettle();
      expect(find.text('Messung löschen?'), findsOneWidget);
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();

      expect(calls, ['delete 1']);
    });

    testWidgets('an account that may only read sees the values and can '
        'neither add nor delete', (tester) async {
      await show(tester, values: true, access: 'read');

      expect(find.text('81,4 kg'), findsOneWidget);
      expect(find.text('Wert erfassen'), findsNothing);
      expect(find.byTooltip('Messung löschen'), findsNothing);
    });

    testWidgets('each kind offers its course, also to read only', (
      tester,
    ) async {
      await show(tester, values: true, access: 'read');
      for (final type in ['bp', 'weight', 'height']) {
        expect(find.byKey(ValueKey('vital trend open $type')), findsOneWidget);
      }
      expect(find.text('Verlauf'), findsNWidgets(3));
    });

    testWidgets('says that there are no values', (tester) async {
      await show(tester, values: true, measured: const []);

      expect(find.text('Noch keine Werte'), findsOneWidget);
    });
  });

  group('more kinds, units and persons', () {
    final night = Vital(
      id: 20,
      userId: 1,
      type: 'sleep',
      measuredAt: DateTime.utc(2026, 11, 28, 7),
      value: 7.5,
      unit: 'h',
    );
    final mood = Vital(
      id: 21,
      userId: 1,
      type: 'mood',
      measuredAt: DateTime.utc(2026, 11, 28, 7, 5),
      value: 4,
    );
    final fahrenheit = Vital(
      id: 22,
      userId: 1,
      type: 'temp',
      measuredAt: DateTime.utc(2026, 11, 28, 6),
      value: 99.5,
      unit: '°F',
    );
    final childWeight = Vital(
      id: 23,
      userId: 4,
      type: 'weight',
      measuredAt: DateTime.utc(2026, 11, 20, 7),
      value: 60,
      unit: 'lb',
    );
    Future<void> open(
      WidgetTester tester, {
      List<Vital>? measured,
      Set<int> cared = const {},
      String locale = 'de',
    }) async {
      await show(
        tester,
        values: true,
        measured: measured,
        cared: cared,
        locale: locale,
      );
      await tester.tap(
        find.text(locale == 'de' ? 'Wert erfassen' : 'Add value'),
      );
      await tester.pumpAndSettle();
    }

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
    }

    testWidgets('the list tells sleep in hours and minutes and the mood '
        'in words', (tester) async {
      await show(
        tester,
        values: true,
        measured: [
          night,
          mood,
          Vital(
            id: 24,
            userId: 1,
            type: 'sleep',
            measuredAt: DateTime.utc(2026, 11, 27, 7),
            value: 8,
            unit: 'h',
          ),
        ],
      );

      expect(find.text('7 Std. 30 Min.'), findsOneWidget);
      expect(find.text('8 Std.'), findsOneWidget);
      expect(find.text('Gut'), findsOneWidget);
    });

    testWidgets('sleep is entered in hours and minutes', (tester) async {
      await open(tester);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Schlaf'));
      await tester.pump();

      await tester.enterText(find.widgetWithText(TextField, 'Stunden'), '25');
      await save(tester);
      expect(find.text('Dieser Wert ist nicht möglich.'), findsOneWidget);
      expect(saved, isNull);

      await tester.enterText(find.widgetWithText(TextField, 'Stunden'), '7');
      await tester.enterText(find.widgetWithText(TextField, 'Minuten'), '30');
      await save(tester);
      expect(saved!.toBody(), {
        'type': 'sleep',
        'measured_at': '2026-11-28T13:54',
        'value_num': 7.5,
        'unit': 'h',
      });
    });

    testWidgets('the mood is chosen among five steps', (tester) async {
      await open(tester);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Stimmung'));
      await tester.pump();
      for (final word in [
        'Sehr schlecht',
        'Schlecht',
        'Geht so',
        'Gut',
        'Sehr gut',
      ]) {
        expect(find.widgetWithText(ChoiceChip, word), findsOneWidget);
      }

      await save(tester);
      expect(find.text('Bitte einen Wert eintragen.'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Gut'));
      await tester.pump();
      await save(tester);
      expect(saved!.toBody(), {
        'type': 'mood',
        'measured_at': '2026-11-28T13:54',
        'value_num': 4,
      });
    });

    testWidgets('a kind with two units lets one be chosen, the one of the '
        'last measurement first; a kind with one shows no choice', (
      tester,
    ) async {
      await open(tester, measured: [...vitals, fahrenheit]);
      // Weight: the last own one was in kg.
      expect(find.text('Wert (kg)'), findsOneWidget);
      expect(find.byType(SegmentedButton<String>), findsOneWidget);
      await tester.tap(find.text('lb'));
      await tester.pump();
      expect(find.text('Wert (lb)'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '180');
      await save(tester);
      expect(saved!.toBody()['unit'], 'lb');
      expect(saved!.toBody()['value_num'], 180);

      await open(tester, measured: [...vitals, fahrenheit]);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Temperatur'));
      await tester.pump();
      expect(find.text('Wert (°F)'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Blutdruck'));
      await tester.pump();
      expect(find.byType(SegmentedButton<String>), findsNothing);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Größe'));
      await tester.pump();
      expect(find.text('Wert (cm)'), findsOneWidget);
      expect(find.text('in'), findsOneWidget);
    });

    testWidgets('who cares for somebody chooses whom the value is for, and '
        'the unit follows that person; nobody else is asked', (tester) async {
      await open(tester);
      expect(find.text('Für'), findsNothing);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();

      await open(tester, measured: [...vitals, childWeight], cared: {4});
      expect(find.text('Mich'), findsOneWidget);
      expect(find.text('Wert (kg)'), findsOneWidget);
      await tester.tap(find.text('Mich'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kind').last);
      await tester.pumpAndSettle();
      expect(find.text('Wert (lb)'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, '61');
      await save(tester);
      expect(saved!.toBody(), {
        'type': 'weight',
        'measured_at': '2026-11-28T13:54',
        'value_num': 61,
        'unit': 'lb',
        'user_id': 4,
      });
    });

    testWidgets('the same value goes again under the same key, another '
        'under another', (tester) async {
      answer = HealthFailure.unanswered;
      await open(tester);
      await tester.enterText(find.byType(TextField).first, '80');
      await save(tester);
      await save(tester);
      await tester.enterText(find.byType(TextField).first, '81');
      await save(tester);

      expect(keys, hasLength(3));
      expect(keys[1], keys[0]);
      expect(keys[2], isNot(keys[0]));
    });

    testWidgets('speaks English', (tester) async {
      await open(tester, locale: 'en');
      await tester.tap(find.widgetWithText(ChoiceChip, 'Sleep'));
      await tester.pump();
      expect(find.text('Hours'), findsOneWidget);
      expect(find.text('Minutes'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Mood'));
      await tester.pump();
      expect(find.widgetWithText(ChoiceChip, 'Very good'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await show(tester, values: true, measured: [night, mood], locale: 'en');
      expect(find.text('7 h 30 min'), findsOneWidget);
      expect(find.text('Good'), findsOneWidget);
      await tester.tap(find.text('Good'));
      await tester.pumpAndSettle();
      expect(find.text('Edit value'), findsOneWidget);
    });
  });

  group('a changed value', () {
    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
    }

    testWidgets('tapping a measurement of the person opens it with what it '
        'holds; the kind stays', (tester) async {
      await show(tester, values: true);

      await tester.tap(find.text('128/82 mmHg'));
      await tester.pumpAndSettle();

      expect(find.text('Wert ändern'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(ChoiceChip),
        ),
        findsNothing,
      );
      expect(find.widgetWithText(TextField, '128'), findsOneWidget);
      expect(find.widgetWithText(TextField, '82'), findsOneWidget);
      expect(find.widgetWithText(TextField, '64'), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'nach dem Aufstehen'),
        findsOneWidget,
      );
      // The time of the measurement, as the sheet names it.
      expect(find.text('Heute 08:15'), findsOneWidget);
    });

    testWidgets('what the person changes goes with what the sheet opened '
        'with', (tester) async {
      await show(tester, values: true);
      await tester.tap(find.text('128/82 mmHg'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, '128'), '121');
      await tester.enterText(find.widgetWithText(TextField, '64'), '');
      await save(tester);

      expect(calls, ['change 3']);
      final (before, draft) = changed!;
      expect(vitalPatchBody(draft, before), {
        'value_num': 121,
        'value_num3': null,
      });
      expect(saved, isNull);
      expect(find.text('Wert gespeichert.'), findsOneWidget);
    });

    testWidgets('checks before it sends, and keeps the sheet on a '
        'refusal', (tester) async {
      await show(tester, values: true);
      await tester.tap(find.text('128/82 mmHg'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, '128'), '80');
      await save(tester);
      expect(
        find.text('Der obere Wert muss über dem unteren liegen.'),
        findsOneWidget,
      );
      expect(calls, isEmpty);

      answer = HealthFailure.offline;
      await tester.enterText(find.widgetWithText(TextField, '80'), '130');
      await save(tester);
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(find.text('Wert ändern'), findsOneWidget);
    });

    testWidgets('sleep opens in hours and minutes, the mood on its step', (
      tester,
    ) async {
      await show(
        tester,
        values: true,
        measured: [
          Vital(
            id: 20,
            userId: 1,
            type: 'sleep',
            measuredAt: DateTime.utc(2026, 11, 28, 7),
            value: 7.5,
            unit: 'h',
          ),
          Vital(
            id: 21,
            userId: 1,
            type: 'mood',
            measuredAt: DateTime.utc(2026, 11, 28, 7, 5),
            value: 4,
          ),
        ],
      );

      await tester.tap(find.text('7 Std. 30 Min.'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '7'), findsOneWidget);
      expect(find.widgetWithText(TextField, '30'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Gut'));
      await tester.pumpAndSettle();
      final chosen = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Gut'),
      );
      expect(chosen.selected, isTrue);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Sehr gut'));
      await tester.pump();
      await save(tester);
      expect(vitalPatchBody(changed!.$2, changed!.$1), {'value_num': 5});
    });

    testWidgets('somebody else\'s measurement opens nothing, unless the '
        'account cares for them; an account that may only read opens '
        'nothing', (tester) async {
      await show(tester, values: true);
      await tester.tap(find.text('142 cm'));
      await tester.pumpAndSettle();
      expect(find.text('Wert ändern'), findsNothing);

      await show(tester, values: true, cared: {4});
      await tester.tap(find.text('142 cm'));
      await tester.pumpAndSettle();
      expect(find.text('Wert ändern'), findsOneWidget);
      // Whose it is does not change with it.
      expect(find.text('Für'), findsNothing);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();

      await show(tester, values: true, access: 'read');
      await tester.tap(find.text('128/82 mmHg'));
      await tester.pumpAndSettle();
      expect(find.text('Wert ändern'), findsNothing);
    });

    testWidgets('a unit the app does not offer stays as it is', (tester) async {
      await show(
        tester,
        values: true,
        measured: [
          Vital(
            id: 30,
            userId: 1,
            type: 'height',
            measuredAt: DateTime.utc(2026, 11, 28, 7),
            value: 1.76,
            unit: 'm',
          ),
        ],
      );
      await tester.tap(find.text('1,76 m'));
      await tester.pumpAndSettle();

      expect(find.text('Wert (m)'), findsOneWidget);
      expect(find.byType(SegmentedButton<String>), findsNothing);
      await tester.enterText(find.byType(TextField).first, '1,77');
      await save(tester);
      expect(vitalPatchBody(changed!.$2, changed!.$1), {'value_num': 1.77});
    });
  });

  group('a new value', () {
    Future<void> open(WidgetTester tester) async {
      await show(tester, values: true);
      await tester.tap(find.text('Wert erfassen'));
      await tester.pumpAndSettle();
    }

    testWidgets('a weight is saved in the unit of the last one, measured '
        'now', (tester) async {
      await open(tester);

      expect(find.text('Wert (kg)'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '80,5');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(saved!.toBody(), {
        'type': 'weight',
        'measured_at': '2026-11-28T13:54',
        'value_num': 80.5,
        'unit': 'kg',
      });
      expect(find.text('Wert gespeichert.'), findsOneWidget);
    });

    testWidgets('blood pressure asks for both values and the pulse and '
        'checks them before it sends', (tester) async {
      await open(tester);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Blutdruck'));
      await tester.pump();

      await tester.enterText(find.byType(TextField).at(0), '80');
      await tester.enterText(find.byType(TextField).at(1), '120');
      await tester.tap(find.text('Speichern'));
      await tester.pump();
      expect(
        find.text('Der obere Wert muss über dem unteren liegen.'),
        findsOneWidget,
      );
      expect(saved, isNull);

      await tester.enterText(find.byType(TextField).at(0), '128');
      await tester.enterText(find.byType(TextField).at(1), '82');
      await tester.enterText(find.byType(TextField).at(2), '64');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(saved!.toBody()['value_num3'], 64);
    });

    testWidgets('a value that cannot be is not sent', (tester) async {
      await open(tester);

      await tester.enterText(find.byType(TextField).first, '900');
      await tester.tap(find.text('Speichern'));
      await tester.pump();

      expect(find.text('Dieser Wert ist nicht möglich.'), findsOneWidget);
      expect(saved, isNull);
    });

    testWidgets('a refusal stands in the sheet and keeps what was '
        'entered', (tester) async {
      answer = HealthFailure.offline;
      await open(tester);

      await tester.enterText(find.byType(TextField).first, '80');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(find.text('80'), findsOneWidget);
      expect(find.text('Wert gespeichert.'), findsNothing);
    });

    testWidgets('names every failure in English', (tester) async {
      for (final failure in HealthFailure.values) {
        answer = failure;
        await show(tester, values: true, locale: 'en');
        await tester.tap(find.text('Add value'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, '80');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('Add value'), findsNWidgets(2), reason: failure.name);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });
}
