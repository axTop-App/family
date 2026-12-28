import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/health/activities.dart';
import 'package:yuvomi_mobile/core/health/cycle.dart';
import 'package:yuvomi_mobile/core/health/cycle_forecast.dart';
import 'package:yuvomi_mobile/core/health/fasting.dart';
import 'package:yuvomi_mobile/core/health/health.dart';
import 'package:yuvomi_mobile/core/health/health_failure.dart';
import 'package:yuvomi_mobile/core/health/health_overview.dart';
import 'package:yuvomi_mobile/core/health/labs.dart';
import 'package:yuvomi_mobile/core/health/nutrition.dart';
import 'package:yuvomi_mobile/core/health/prevention.dart';
import 'package:yuvomi_mobile/features/health/cycle_hero.dart';
import 'package:yuvomi_mobile/features/health/health_overview.dart';
import 'package:yuvomi_mobile/features/health/health_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/l10n/app_localizations_de.dart';

import '../support/fake_server.dart';

/// The part "Übersicht" of the health page: the row of days, how every
/// part stands, and what its buttons lead to.
void main() {
  setUpAll(() => initializeDateFormatting('de'));
  final l = AppLocalizationsDe();

  // A Sunday.
  final now = DateTime.utc(2026, 12, 20, 13, 54);
  DateTime day(int back, [int hour = 8]) =>
      DateTime.utc(2026, 12, 20 - back, hour);

  const morning = DoseSchedule(id: 1, hour: 8, minute: 0);
  const evening = DoseSchedule(id: 2, hour: 20, minute: 0);
  DoseLog log(
    int id,
    DateTime at, {
    int schedule = 1,
    String status = 'taken',
  }) => DoseLog(
    id: id,
    status: status,
    scheduleId: schedule,
    scheduledAt: at,
    takenAt: status == 'taken' ? at : null,
  );
  Medication med({
    int id = 1,
    int user = 1,
    String name = 'Ibuprofen',
    List<DoseSchedule> schedules = const [morning],
    List<DoseLog> logs = const [],
    bool active = true,
    bool prn = false,
    DateTime? endDate,
  }) => Medication(
    id: id,
    userId: user,
    name: name,
    endDate: endDate,
    schedules: schedules,
    logs: logs,
    active: active,
    prn: prn,
  );

  group('the row of days', () {
    test('counts back from today; an open today neither counts nor ends '
        'it', () {
      final three = [log(1, day(1)), log(2, day(2)), log(3, day(3))];
      expect(doseStreak([med(logs: three)], now), 3);
      expect(
        doseStreak([
          med(logs: [...three, log(4, day(0))]),
        ], now),
        4,
      );
    });

    test('a medication that has ended leaves its days open no more, and '
        'counts up to its last one', () {
      final other = [log(1, day(1)), log(2, day(2)), log(3, day(3))];
      Medication ended([List<DoseLog> logs = const []]) =>
          med(id: 2, endDate: day(2, 0), logs: logs);
      // Its last day was open.
      expect(doseStreak([med(logs: other), ended()], now), 1);
      expect(
        doseStreak([
          med(logs: other),
          ended([log(4, day(2)), log(5, day(3))]),
        ], now),
        3,
      );
      // What was filed after the end does not stand in for a dose of
      // another medication.
      expect(
        doseStreak([
          med(logs: [log(2, day(2))]),
          ended([log(4, day(1)), log(5, day(2))]),
        ], now),
        0,
      );
    });

    test('a day in the past with an open dose ends it', () {
      // Yesterday is missing.
      final logs = [log(2, day(2)), log(3, day(3))];
      expect(doseStreak([med(logs: logs)], now), 0);
      expect(
        doseStreak([
          med(logs: [...logs, log(4, day(0))]),
        ], now),
        1,
      );
      // Skipped is not taken.
      expect(
        doseStreak([
          med(
            logs: [
              ...logs,
              log(5, day(1), status: 'skipped'),
            ],
          ),
        ], now),
        0,
      );
    });

    test('every dose of a day has to be taken', () {
      final twice = med(
        schedules: const [morning, evening],
        logs: [
          log(1, day(1)),
          log(2, day(1, 20), schedule: 2),
          log(3, day(2)),
          // The evening of the day before yesterday is missing.
          log(4, day(3)),
          log(5, day(3, 20), schedule: 2),
        ],
      );
      expect(doseStreak([twice], now), 1);
    });

    test('a day without a plan is skipped', () {
      // Monday to Friday; today is Sunday.
      const weekdays = DoseSchedule(id: 1, hour: 8, minute: 0, daysMask: 31);
      final logs = [
        log(1, day(2)), // Friday
        log(2, day(3)), // Thursday
      ];
      expect(
        doseStreak([
          med(schedules: const [weekdays], logs: logs),
        ], now),
        2,
      );
    });

    test('only what is planned and taken at present counts', () {
      final logs = [log(1, day(1)), log(2, day(2))];
      // Taken when needed: no planned time.
      final needed = med(
        id: 2,
        prn: true,
        schedules: const [],
        logs: [
          DoseLog(id: 9, status: 'taken', takenAt: day(3)),
          DoseLog(id: 10, status: 'taken', takenAt: day(4)),
        ],
      );
      expect(doseStreak([med(logs: logs), needed], now), 2);
      // Not taken at present: neither its plan nor its doses.
      final paused = med(
        id: 3,
        active: false,
        schedules: const [evening],
        logs: [log(11, day(3, 20), schedule: 2)],
      );
      expect(doseStreak([med(logs: logs), paused], now), 2);
      expect(doseStreak([paused], now), 0);
      expect(doseStreak(const [], now), 0);
    });

    test('no further back than the device holds doses', () {
      final logs = [for (var back = 0; back < 45; back++) log(back, day(back))];
      expect(doseStreak([med(logs: logs)], now), healthDoseDays + 1);
    });
  });

  test('the latest measurement, whatever its kind', () {
    final weight = Vital(
      id: 1,
      userId: 1,
      type: 'weight',
      measuredAt: DateTime.utc(2026, 12, 19, 7),
      value: 81.4,
      unit: 'kg',
    );
    final pressure = Vital(
      id: 2,
      userId: 1,
      type: 'bp',
      measuredAt: DateTime.utc(2026, 12, 20, 8, 15),
      value: 128,
      value2: 82,
      unit: 'mmHg',
    );
    expect(latestVital([weight, pressure]), pressure);
    expect(latestVital([pressure, weight]), pressure);
    expect(latestVital(const []), isNull);
  });

  group('what the lines say', () {
    test('medications and measurements of the person alone', () {
      final meds = [
        med(name: 'Ibuprofen'),
        med(id: 2, name: 'Nasenspray', prn: true, schedules: const []),
        med(id: 3, name: 'Alt', active: false),
        med(id: 4, name: 'Vitamin D', user: 4),
      ];
      expect(healthMedsStatus(meds, 1, now), 'Ibuprofen, Nasenspray');
      expect(healthMedsStatus(meds, 4, now), 'Vitamin D');
      expect(healthMedsStatus(meds, 9, now), isNull);
      final ending = [med(endDate: DateTime.utc(2026, 12, 20))];
      expect(healthMedsStatus(ending, 1, now), 'Ibuprofen');
      expect(
        healthMedsStatus(ending, 1, now.add(const Duration(days: 1))),
        isNull,
      );

      final vitals = [
        Vital(
          id: 1,
          userId: 1,
          type: 'bp',
          measuredAt: DateTime.utc(2026, 12, 20, 8),
          value: 128,
          value2: 82,
          unit: 'mmHg',
        ),
        Vital(
          id: 2,
          userId: 4,
          type: 'height',
          measuredAt: DateTime.utc(2026, 12, 20, 9),
          value: 142,
          unit: 'cm',
        ),
      ];
      expect(healthVitalsStatus(l, vitals, 1), 'Blutdruck 128/82 mmHg');
      expect(healthVitalsStatus(l, vitals, 4), 'Größe 142 cm');
      expect(healthVitalsStatus(l, vitals, 9), isNull);
    });

    test('prevention, labs, activity, nutrition and fasting', () {
      PreventionDue due(int left) => PreventionDue(
        typeName: 'Tetanus',
        dueOn: '2027-01-01',
        daysLeft: left,
      );
      expect(
        healthPreventionStatus(l, due(12)),
        'Tetanus · Fällig in 12 Tagen',
      );
      expect(healthPreventionStatus(l, due(0)), 'Tetanus · Heute fällig');
      expect(
        healthPreventionStatus(l, due(-3)),
        'Tetanus · Seit 3 Tagen überfällig',
      );
      expect(healthPreventionStatus(l, null), isNull);

      LabReport report(String date, List<String?> flags) => LabReport.of({
        'id': 1,
        'user_id': 1,
        'report_date': date,
        'results': [
          for (final (index, flag) in flags.indexed)
            {
              'id': index + 1,
              'report_id': 1,
              'analyte': 'A$index',
              'flag': flag,
            },
        ],
      })!;
      expect(
        healthLabStatus(l, report('2026-11-20', ['high', null, 'low']), now),
        '20.11. · 2 auffällig',
      );
      expect(
        healthLabStatus(l, report('2025-03-02', [null]), now),
        '02.03.2025',
      );
      expect(healthLabStatus(l, null, now), isNull);

      final run = Activity.of({
        'id': 1,
        'user_id': 1,
        'type': 'running',
        'performed_at': '2026-12-18T07:30',
      });
      expect(healthActivityStatus(l, run, now), 'Laufen · 18.12.');
      expect(healthActivityStatus(l, null, now), isNull);

      expect(healthNutritionStatus(l, 1250.4), 'Heute: 1.250 kcal');
      expect(healthNutritionStatus(l, null), isNull);

      expect(healthFastingStatus(l, 312), 'Fastenzeit: 5 Std. 12 Min.');
      expect(healthFastingStatus(l, null), isNull);
    });

    test('the cycle: day and phase, a pregnancy, nothing without data', () {
      final forecast = cycleForecast(
        [
          CyclePeriod.of({
            'id': 1,
            'user_id': 1,
            'start_date': '2026-12-09',
            'end_date': '2026-12-13',
          })!,
        ],
        const CycleSettings(),
        '2026-12-20',
      );
      expect(forecast.cycleDay, 12);
      expect(
        healthCycleStatus(l, forecast),
        'Zyklustag 12 · ${cyclePhaseText(l, forecast.phase!)}',
      );
      expect(
        healthCycleStatus(
          l,
          cycleForecast(const [], const CycleSettings(), '2026-12-20'),
        ),
        isNull,
      );
      expect(healthCycleStatus(l, null), isNull);
    });
  });

  group('read from the server', () {
    late FakeServer server;

    ApiClient api() => ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    Future<void> nothing() async {}

    Future<HealthStatuses> read({bool cycle = true, bool fasting = true}) =>
        readHealthStatuses(
          userId: 2,
          today: DateTime.utc(2026, 12, 20),
          prevention: PreventionClient(
            api: api(),
            sessionEnded: nothing,
            refreshRights: nothing,
          ),
          labs: LabClient(
            api: api(),
            sessionEnded: nothing,
            refreshRights: nothing,
          ),
          activities: ActivityClient(
            api: api(),
            sessionEnded: nothing,
            refreshRights: nothing,
          ),
          nutrition: NutritionClient(
            api: api(),
            sessionEnded: nothing,
            refreshRights: nothing,
          ),
          fasting: !fasting
              ? null
              : FastingClient(
                  api: api(),
                  sessionEnded: nothing,
                  refreshRights: nothing,
                ),
          cycle: !cycle
              ? null
              : CycleClient(
                  api: api(),
                  sessionEnded: nothing,
                  refreshRights: nothing,
                ),
        );

    void fill() {
      server.preventionTypes.addAll([
        {
          'id': 1,
          'name': 'Tetanus',
          'kind': 'vaccination',
          'default_interval_months': 120,
          'icon': 'syringe',
          'sort_order': 0,
        },
        {
          'id': 2,
          'name': 'Zahnarzt-Kontrolle',
          'kind': 'checkup',
          'default_interval_months': 6,
          'icon': 'tooth',
          'sort_order': 1,
        },
      ]);
      Map<String, dynamic> given(int id, int type, String on) => {
        'id': id,
        'user_id': 2,
        'type_id': type,
        'name': null,
        'given_on': on,
        'interval_months': null,
        'next_due_on': null,
        'reminder_offset_days': null,
        'visibility': 'private',
        'created_by': 2,
      };
      server.preventionRecords.addAll([
        given(1, 1, '2017-01-10'),
        given(2, 2, '2026-06-01'),
      ]);
      Map<String, dynamic> report(int id, String on, List<String?> flags) => {
        'id': id,
        'user_id': 2,
        'report_date': on,
        'lab_name': null,
        'note': null,
        'visibility': 'private',
        'results': [
          for (final (index, flag) in flags.indexed)
            {
              'id': id * 10 + index,
              'report_id': id,
              'analyte': 'A$index',
              'value_num': 1,
              'flag': flag,
            },
        ],
      };
      server.labReports.addAll([
        report(1, '2026-05-02', [null]),
        report(2, '2026-11-20', ['high', 'low', null]),
      ]);
      Map<String, dynamic> activity(int id, String type, String at) => {
        'id': id,
        'user_id': 2,
        'type': type,
        'duration_min': 30,
        'distance_km': null,
        'intensity': null,
        'calories': null,
        'performed_at': at,
        'note': null,
        'visibility': 'private',
      };
      server.healthActivities.addAll([
        activity(1, 'yoga', '2026-12-10T19:00'),
        activity(2, 'running', '2026-12-18T07:30'),
        // Too long ago to be asked for.
        activity(3, 'swimming', '2025-06-01T10:00'),
      ]);
      Map<String, dynamic> meal(int id, String at, num kcal) => {
        'id': id,
        'user_id': 2,
        'title': 'Essen $id',
        'consumed_at': at,
        'visibility': 'private',
        'energy_kcal': kcal,
      };
      server.nutritionEntries.addAll([
        meal(1, '2026-12-20T08:00', 350),
        meal(2, '2026-12-20T12:30', 900.4),
        meal(3, '2026-12-19T12:30', 5000),
      ]);
      server.fasts.add({
        'id': 5,
        'user_id': 2,
        'start_at': '2026-12-20T07:00:00.000Z',
        'end_at': null,
        'start_tzid': 'Europe/Berlin',
        'goal_minutes': 960,
        'rating': null,
        'note': null,
        'visibility': 'private',
        'revision': 1,
      });
      server.cyclePeriods.add({
        'id': 1,
        'user_id': 2,
        'start_date': '2026-12-09',
        'end_date': '2026-12-13',
        'note': null,
        'visibility': 'private',
      });
    }

    setUp(() {
      server = FakeServer()
        ..userId = 2
        ..clock = (() => DateTime.utc(2026, 12, 20, 12, 12));
    });

    test('every part says how it stands', () async {
      fill();
      final statuses = await read();

      // The check-up was due in the first days of December: it comes
      // before the vaccination of January.
      expect(statuses.due?.typeName, 'Zahnarzt-Kontrolle');
      expect(statuses.due!.daysLeft, lessThan(0));
      expect(statuses.lab?.reportDate, '2026-11-20');
      expect(statuses.lab?.outsideCount, 2);
      expect(statuses.activity?.type, 'running');
      expect(statuses.kcal, closeTo(1250.4, 0.001));
      expect(statuses.fastMinutes, 312);
      expect(statuses.cycle?.cycleDay, 12);
      // A year back, to the end of today.
      expect(server.activityQueries.single, {
        'user_id': '2',
        'from': '2025-12-20',
        'to': '2026-12-20T23:59:59',
      });
    });

    test('nothing there, nothing said', () async {
      final statuses = await read();

      expect(statuses.due, isNull);
      expect(statuses.lab, isNull);
      expect(statuses.activity, isNull);
      expect(statuses.kcal, isNull);
      expect(statuses.fastMinutes, isNull);
      expect(statuses.cycle?.hasData, isFalse);
      expect(healthCycleStatus(l, statuses.cycle), isNull);
    });

    test('parts the account does not have are not asked for', () async {
      fill();
      final statuses = await read(cycle: false, fasting: false);

      expect(statuses.fastMinutes, isNull);
      expect(statuses.cycle, isNull);
      expect(statuses.activity, isNotNull);
      expect(
        server.requests.where(
          (r) => r.contains('/cycle/') || r.contains('/fasting/'),
        ),
        isEmpty,
      );
    });

    test('without a connection every line stays silent', () async {
      fill();
      server.offline = true;
      final statuses = await read();

      expect(statuses.due, isNull);
      expect(statuses.lab, isNull);
      expect(statuses.activity, isNull);
      expect(statuses.kcal, isNull);
      expect(statuses.fastMinutes, isNull);
      expect(statuses.cycle, isNull);
    });

    test('a part that is refused leaves the others', () async {
      fill();
      server.fastingAllowed = false;
      final statuses = await read();

      expect(statuses.fastMinutes, isNull);
      expect(statuses.activity?.type, 'running');
      expect(statuses.lab, isNotNull);
    });
  });

  group('the page', () {
    final calls = <String>[];
    HealthFailure? answer;
    var shown = 0;

    HealthActions actions() => HealthActions(
      record: (dose, taken) async {
        calls.add('${taken ? 'take' : 'skip'} ${dose.schedule.id}');
        return answer;
      },
      undo: (medication, log) async => answer,
      takeNow: (medication) async {
        calls.add('now ${medication.id}');
        return answer;
      },
      correctDose: (medication, log, status, takenAt) async => answer,
      addDose: (medication, takenAt, qty, key) async => answer,
      addVital: (draft, key) async => answer,
      updateVital: (vital, before, draft) async => answer,
      deleteVital: (vital) async => answer,
    );

    final ibu = med(
      schedules: const [morning, evening],
      logs: [
        log(1, day(1)),
        log(2, day(1, 20), schedule: 2),
        log(3, day(2)),
        log(4, day(2, 20), schedule: 2),
        log(5, day(0)),
      ],
    );
    final spray = med(
      id: 2,
      name: 'Nasenspray',
      prn: true,
      schedules: const [],
    );
    final theirs = med(id: 4, user: 4, name: 'Vitamin D');
    final weight = Vital(
      id: 1,
      userId: 1,
      type: 'weight',
      measuredAt: DateTime.utc(2026, 12, 19, 7, 10),
      value: 81.4,
      unit: 'kg',
    );

    setUp(() {
      calls.clear();
      answer = null;
      shown = 0;
    });

    Future<void> show(
      WidgetTester tester, {
      List<Medication>? medications,
      List<Vital>? vitals,
      String access = 'write',
      bool overview = true,
      HealthStatuses? statuses,
      bool cycle = false,
      bool activity = true,
    }) async {
      tester.view.physicalSize = const Size(1080, 4400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: HealthView(
              medications: medications ?? [ibu, spray, theirs],
              vitals: vitals ?? [weight],
              now: now,
              userId: 1,
              access: access,
              cared: const {4},
              names: const {1: 'Dev Admin', 4: 'Kind'},
              actions: actions(),
              onAddMedication: () => calls.add('new'),
              overview: !overview
                  ? null
                  : HealthOverview(
                      statuses: statuses,
                      onAddActivity: () => calls.add('activity'),
                      onShown: () => shown++,
                    ),
              cycle: cycle ? const Text('Teil Zyklus') : null,
              fasting: const Text('Teil Fasten'),
              prevention: const Text('Teil Vorsorge'),
              labs: const Text('Teil Labor'),
              activity: activity ? const Text('Teil Aktivität') : null,
              nutrition: const Text('Teil Nährwerte'),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    Finder area(String part) => find.byKey(ValueKey('health area $part'));
    String? statusOf(WidgetTester tester, String part) =>
        ((tester.widget<ListTile>(area(part)).subtitle) as Text?)?.data;

    testWidgets('opens with the overview: what is due today, the row of '
        'days, every part', (tester) async {
      await show(tester);

      final chip = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Übersicht'),
      );
      expect(chip.selected, isTrue);
      expect(find.text('Heute fällig'), findsOneWidget);
      expect(find.text('08:00  Ibuprofen'), findsOneWidget);
      expect(find.text('20:00  Ibuprofen'), findsOneWidget);
      // Somebody else's dose stands there with the name, as under
      // "Medikamente".
      expect(find.text('08:00  Vitamin D'), findsOneWidget);
      expect(find.text('Nach Bedarf'), findsOneWidget);
      // Two full days and today's morning; the evening is still open.
      expect(find.text('2 Tage in Folge'), findsOneWidget);
      expect(find.text('Einnahmetreue'), findsOneWidget);
      expect(find.text('Alle Bereiche'), findsOneWidget);
      // What belongs to "Medikamente" alone is not here.
      expect(find.text('Medikament hinzufügen'), findsNothing);
    });

    testWidgets('a dose is ticked off right there', (tester) async {
      await show(tester);

      await tester.tap(find.text('Genommen').first);
      await tester.pump();

      expect(calls, isNotEmpty);
      expect(calls.single, startsWith('take '));
    });

    testWidgets('every part has a line; the device knows medications and '
        'measurements, the rest waits for the server', (tester) async {
      await show(tester);

      expect(statusOf(tester, 'medications'), 'Ibuprofen, Nasenspray');
      expect(statusOf(tester, 'vitals'), 'Gewicht 81,4 kg');
      for (final part in [
        'fasting',
        'prevention',
        'labs',
        'activity',
        'nutrition',
      ]) {
        expect(area(part), findsOneWidget);
        expect(statusOf(tester, part), isNull);
      }
      // The cycle is off for this account.
      expect(area('cycle'), findsNothing);
    });

    testWidgets('what the server said stands under the part', (tester) async {
      await show(
        tester,
        cycle: true,
        statuses: HealthStatuses(
          due: const PreventionDue(
            typeName: 'Tetanus',
            dueOn: '2027-01-01',
            daysLeft: 12,
          ),
          lab: LabReport.of({
            'id': 1,
            'user_id': 1,
            'report_date': '2026-11-20',
            'results': [
              {'id': 1, 'report_id': 1, 'analyte': 'LDL', 'flag': 'high'},
            ],
          }),
          activity: Activity.of({
            'id': 1,
            'user_id': 1,
            'type': 'running',
            'performed_at': '2026-12-18T07:30',
          }),
          kcal: 1250,
          fastMinutes: 312,
          cycle: cycleForecast(
            [
              CyclePeriod.of({
                'id': 1,
                'user_id': 1,
                'start_date': '2026-12-09',
                'end_date': '2026-12-13',
              })!,
            ],
            const CycleSettings(),
            '2026-12-20',
          ),
        ),
      );

      expect(statusOf(tester, 'prevention'), 'Tetanus · Fällig in 12 Tagen');
      expect(statusOf(tester, 'labs'), '20.11. · 1 auffällig');
      expect(statusOf(tester, 'activity'), 'Laufen · 18.12.');
      expect(statusOf(tester, 'nutrition'), 'Heute: 1.250 kcal');
      expect(statusOf(tester, 'fasting'), 'Fastenzeit: 5 Std. 12 Min.');
      expect(statusOf(tester, 'cycle'), startsWith('Zyklustag 12 · '));
    });

    testWidgets('a line opens its part, and coming back asks for the '
        'statuses again', (tester) async {
      await show(tester);

      await tester.tap(area('vitals'));
      await tester.pump();
      expect(find.text('Wert erfassen'), findsOneWidget);
      expect(find.text('Alle Bereiche'), findsNothing);
      expect(shown, 0);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Übersicht'));
      await tester.pump();
      expect(find.text('Alle Bereiche'), findsOneWidget);
      expect(shown, 1);

      await tester.tap(area('prevention'));
      await tester.pump();
      expect(find.text('Teil Vorsorge'), findsOneWidget);
    });

    testWidgets('"Schnell erfassen": the sheet, the form, the parts', (
      tester,
    ) async {
      await show(tester, cycle: true);
      expect(find.text('Schnell erfassen'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('quick activity')));
      await tester.pump();
      expect(calls, ['activity']);

      await tester.tap(find.byKey(const ValueKey('quick vital')));
      await tester.pumpAndSettle();
      expect(find.text('Wert erfassen'), findsOneWidget);
      expect(find.text('Sichtbarkeit'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('quick dose')));
      await tester.pump();
      expect(find.text('Medikament hinzufügen'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Übersicht'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('quick cycle')));
      await tester.pump();
      expect(find.text('Teil Zyklus'), findsOneWidget);
    });

    testWidgets('what the account does not have is not offered', (
      tester,
    ) async {
      await show(tester, activity: false);

      expect(find.byKey(const ValueKey('quick vital')), findsOneWidget);
      expect(find.byKey(const ValueKey('quick activity')), findsNothing);
      expect(find.byKey(const ValueKey('quick cycle')), findsNothing);
      expect(area('activity'), findsNothing);
    });

    testWidgets('with the right to read there is nothing to file', (
      tester,
    ) async {
      await show(tester, access: 'read');

      expect(find.text('Schnell erfassen'), findsNothing);
      expect(find.text('Genommen'), findsNothing);
      expect(find.text('Heute fällig'), findsOneWidget);
      expect(find.text('Alle Bereiche'), findsOneWidget);
    });

    testWidgets('no row of days, no line about it', (tester) async {
      await show(
        tester,
        medications: [
          med(logs: [log(1, day(3))]),
        ],
      );

      expect(find.text('Einnahmetreue'), findsOneWidget);
      expect(find.byKey(const ValueKey('dose streak')), findsNothing);
    });

    testWidgets('without own medications with a plan there is no card', (
      tester,
    ) async {
      await show(tester, medications: [spray, theirs]);

      expect(find.byKey(const ValueKey('overview adherence')), findsNothing);
      expect(statusOf(tester, 'medications'), 'Nasenspray');
    });

    testWidgets('nothing due: the page says so', (tester) async {
      await show(tester, medications: const [], vitals: const []);

      expect(find.text('Heute ist nichts zu nehmen.'), findsOneWidget);
      expect(statusOf(tester, 'medications'), isNull);
      expect(statusOf(tester, 'vitals'), isNull);
    });

    testWidgets('a page without the overview starts with the medications', (
      tester,
    ) async {
      await show(tester, overview: false);

      expect(find.widgetWithText(ChoiceChip, 'Übersicht'), findsNothing);
      expect(find.text('Medikament hinzufügen'), findsOneWidget);
      expect(find.text('Alle Bereiche'), findsNothing);
    });
  });
}
