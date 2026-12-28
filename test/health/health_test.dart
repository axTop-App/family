import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/health/health.dart';

/// Reading the rows of the health area, what is to be taken on a day,
/// medications taken when needed, measurements by kind, a new measurement
/// and what the account may do.
void main() {
  // A Saturday, a quarter to two in the afternoon.
  final now = DateTime.utc(2026, 11, 28, 13, 54);

  Map<String, dynamic> schedule(
    int id,
    String time, {
    int? mask,
    num? qty,
    String? start,
    String? end,
    bool active = true,
  }) => {
    'id': id,
    'time_of_day': time,
    'days_mask': mask,
    'dose_qty': qty,
    'start_date': start,
    'end_date': end,
    'active': active ? 1 : 0,
  };

  Map<String, dynamic> log(
    int id, {
    int? schedule,
    String? at,
    String status = 'pending',
    String? taken,
  }) => {
    'id': id,
    'schedule_id': schedule,
    'scheduled_at': at,
    'status': status,
    'taken_at': taken,
  };

  Map<String, dynamic> med(
    int id,
    String name, {
    List<Map<String, dynamic>> schedules = const [],
    List<Map<String, dynamic>> logs = const [],
    Map<String, dynamic> more = const {},
  }) => {
    'id': id,
    'user_id': 1,
    'name': name,
    'prn': 0,
    'schedules': schedules,
    'logs': logs,
    ...more,
  };

  Map<String, dynamic> vital(
    int id,
    String type,
    String at,
    num value, {
    Map<String, dynamic> more = const {},
  }) => {
    'id': id,
    'user_id': 1,
    'type': type,
    'measured_at': at,
    'value_num': value,
    ...more,
  };

  List<Dose> doses(List<Map<String, dynamic>> rows, [DateTime? at]) =>
      dosesOn(medicationsOf(rows), at ?? now);

  group('rows', () {
    test('a medication, a measurement and whom the account cares for are '
        'told apart, also where their numbers are the same', () {
      expect(healthRowId(med(1, 'Ibuprofen')), 'medication:1');
      expect(
        healthRowId(vital(1, 'weight', '2026-11-27T07:10', 81.4)),
        'vital:1',
      );
      expect(healthRowId(careRow([4])), 'care');
      expect(Medication.fromRow(vital(1, 'weight', '2026-11-27', 81)), isNull);
      expect(Vital.fromRow(med(1, 'Ibuprofen')), isNull);
    });

    test('whom the account cares for is read from the ids of the '
        'server', () {
      expect(
        caredFor([
          careRow([4, 7]),
          med(1, 'X'),
        ]),
        {4, 7},
      );
      expect(caredFor([careRow(null)]), isEmpty);
      expect(caredFor([med(1, 'X')]), isEmpty);
    });

    test('a time is read as the wall clock shows it and written to the '
        'minute', () {
      expect(parseWallTime('2026-11-28T08:00'), DateTime.utc(2026, 11, 28, 8));
      expect(
        parseWallTime('2026-11-28T13:54:07'),
        DateTime.utc(2026, 11, 28, 13, 54, 7),
      );
      expect(parseWallTime('2026-11-28'), DateTime.utc(2026, 11, 28));
      expect(parseWallTime(null), isNull);
      expect(parseWallTime('morgen'), isNull);
      expect(
        wallTimeText(DateTime.utc(2026, 11, 28, 8, 5, 30)),
        '2026-11-28T08:05',
      );
    });

    test('a medication is read with plan, stock and doses', () {
      final ibu = Medication.fromRow(
        med(
          1,
          'Ibuprofen',
          schedules: [
            schedule(2, '20:00', qty: 1),
            schedule(1, '08:00', qty: 1),
          ],
          logs: [log(9, schedule: 1, at: '2026-11-28T08:00', status: 'taken')],
          more: {
            'dosage_text': '400 mg',
            'stock_qty': 5,
            'stock_unit': 'Tabletten',
            'refill_threshold': 5,
          },
        ),
      )!;

      expect([for (final s in ibu.schedules) s.hour], [8, 20]);
      expect(ibu.logs.single.taken, isTrue);
      expect(ibu.stockLow, isTrue);
      expect(ibu.dosageText, '400 mg');
    });

    test('a medication holds up to its last day', () {
      Medication until(Object? end, {int active = 1}) => Medication.fromRow(
        med(1, 'X', more: {'end_date': end, 'active': active}),
      )!;
      final today = DateTime(2026, 11, 28, 23, 59);
      final tomorrow = DateTime(2026, 11, 29);

      final ending = until('2026-11-28');
      expect(ending.endDate, DateTime.utc(2026, 11, 28));
      expect((ending.endedOn(today), ending.currentOn(today)), (false, true));
      expect(
        (ending.endedOn(tomorrow), ending.currentOn(tomorrow)),
        (true, false),
      );
      // An older server names no end.
      expect(until(null).currentOn(tomorrow), isTrue);
      expect(until('2026-11-29', active: 0).currentOn(today), isFalse);
    });

    test('the medications taken at present come first, in their order', () {
      final all = [
        for (final (id, end) in [
          (1, '2026-11-27'),
          (2, null),
          (3, '2027-01-01'),
        ])
          Medication.fromRow(med(id, 'X', more: {'end_date': end}))!,
      ];
      expect([for (final m in currentFirst(all, now)) m.id], [2, 3, 1]);
    });

    test('stock above the threshold, or without one, is not low', () {
      Medication of(num? stock, num? threshold) => Medication.fromRow(
        med(1, 'X', more: {'stock_qty': stock, 'refill_threshold': threshold}),
      )!;

      expect(of(6, 5).stockLow, isFalse);
      expect(of(3, null).stockLow, isFalse);
      expect(of(null, 5).stockLow, isFalse);
    });
  });

  group('what is to be taken today', () {
    test('a medication that has ended asks for nothing, whatever its plan '
        'says', () {
      List<Dose> until(String end) => doses([
        med(
          1,
          'Antibiotikum',
          schedules: [schedule(1, '08:00', end: '2026-12-31')],
          more: {'end_date': end},
        ),
      ]);
      expect(until('2026-11-28'), hasLength(1));
      expect(until('2026-11-27'), isEmpty);
    });

    test('a daily plan gives every dose of the day: overdue where its time '
        'has passed, else open', () {
      final found = doses([
        med(
          1,
          'Ibuprofen',
          schedules: [schedule(1, '08:00'), schedule(2, '20:00')],
        ),
      ]);

      expect([for (final d in found) d.at.hour], [8, 20]);
      expect(
        [for (final d in found) d.state],
        [DoseState.overdue, DoseState.open],
      );
      expect(found.first.log, isNull);
    });

    test('an entry for one day of the week counts on that day only', () {
      // Bit 5 is Saturday.
      final rows = [
        med(1, 'Ibuprofen', schedules: [schedule(3, '23:30', mask: 32)]),
      ];

      expect(doses(rows), hasLength(1));
      expect(doses(rows, DateTime.utc(2026, 11, 29, 9)), isEmpty);
    });

    test('an entry that starts tomorrow or ended yesterday gives '
        'nothing', () {
      final found = doses([
        med(
          1,
          'Ibuprofen',
          schedules: [
            schedule(1, '08:00', start: '2026-11-29'),
            schedule(2, '09:00', end: '2026-11-27'),
            schedule(3, '10:00', start: '2026-11-28', end: '2026-11-28'),
          ],
        ),
      ]);

      expect([for (final d in found) d.schedule.id], [3]);
    });

    test('an entry that is switched off gives nothing', () {
      expect(
        doses([
          med(1, 'X', schedules: [schedule(1, '08:00', active: false)]),
        ]),
        isEmpty,
      );
    });

    test('what the server holds for the same entry and time says how the '
        'dose stands', () {
      final found = doses([
        med(
          1,
          'Ibuprofen',
          schedules: [
            schedule(1, '08:00'),
            schedule(2, '12:00'),
            schedule(3, '13:00'),
          ],
          logs: [
            log(
              7,
              schedule: 1,
              at: '2026-11-28T08:00',
              status: 'taken',
              taken: '2026-11-28T08:12',
            ),
            log(8, schedule: 2, at: '2026-11-28T12:00', status: 'skipped'),
            log(9, schedule: 3, at: '2026-11-28T13:00'),
            // Yesterday's dose of the same entry is another one.
            log(6, schedule: 3, at: '2026-11-27T13:00', status: 'taken'),
          ],
        ),
      ]);

      expect(
        [for (final d in found) d.state],
        [DoseState.taken, DoseState.skipped, DoseState.overdue],
      );
      expect(found.first.log!.takenAt, DateTime.utc(2026, 11, 28, 8, 12));
      expect(found.last.log!.id, 9);
    });

    test('the doses come by time, then by name; a medication taken when '
        'needed that carries a plan has its doses as well', () {
      final found = doses([
        med(1, 'Zink', schedules: [schedule(1, '08:00')]),
        med(
          2,
          'Aspirin',
          schedules: [schedule(2, '08:00'), schedule(3, '07:00')],
        ),
        med(
          3,
          'Nasenspray',
          schedules: [schedule(4, '06:00')],
          more: {'prn': 1},
        ),
        med(4, 'Tropfen', more: {'prn': 1}),
      ]);

      expect(
        [for (final d in found) '${d.at.hour} ${d.medication.name}'],
        ['6 Nasenspray', '7 Aspirin', '8 Aspirin', '8 Zink'],
      );
    });
  });

  group('not taken at present', () {
    final meds = medicationsOf([
      med(1, 'Zink', schedules: [schedule(1, '08:00')]),
      med(
        2,
        'Altes Antibiotikum',
        schedules: [schedule(2, '09:00')],
        more: {'active': 0, 'form': 'Saft', 'visibility': 'family'},
      ),
      med(3, 'Aspirin', more: {'active': 1}),
    ]);

    test('stands after those that are, and is read with what it comes as '
        'and who sees it', () {
      expect(
        [for (final m in meds) m.name],
        ['Aspirin', 'Zink', 'Altes Antibiotikum'],
      );
      expect([for (final m in meds) m.active], [true, true, false]);
      expect(meds.last.form, 'Saft');
      expect(meds.last.visibility, 'family');
      expect(meds.first.form, isNull);
    });

    test('has no dose on any day', () {
      expect(
        [for (final dose in dosesOn(meds, now)) dose.medication.name],
        ['Zink'],
      );
    });
  });

  group('what was filed', () {
    test('comes with its medication, the latest first: by when it was '
        'taken, else when it was due, else when it was filed', () {
      final history = doseHistory(
        medicationsOf([
          med(
            1,
            'Ibuprofen',
            schedules: [schedule(1, '08:00')],
            logs: [
              log(11, schedule: 1, at: '2026-11-27T08:00'),
              log(
                12,
                schedule: 1,
                at: '2026-11-28T08:00',
                status: 'taken',
                taken: '2026-11-28T13:54',
              ),
              {...log(15), 'created_at': '2026-11-20T10:00:00Z'},
              log(16),
            ],
          ),
          med(
            2,
            'Nasenspray',
            logs: [
              log(13, status: 'taken', taken: '2026-11-28T09:00'),
              log(14, status: 'taken', taken: '2026-11-28T09:00'),
              {...log(17, status: 'skipped'), 'note': ' vergessen '},
            ],
          ),
        ]),
      );

      expect(
        [for (final entry in history) entry.log.id],
        [12, 14, 13, 11, 15, 17, 16],
      );
      expect(history.first.medication.name, 'Ibuprofen');
      expect(history[1].medication.name, 'Nasenspray');
      expect(history.first.log.at, DateTime.utc(2026, 11, 28, 13, 54));
      expect(history[3].log.at, DateTime.utc(2026, 11, 27, 8));
      expect(history[4].log.at, DateTime.utc(2026, 11, 20, 10));
      expect(history[5].log.note, 'vergessen');
      expect(history.last.log.at, isNull);
    });

    test('nothing where nothing is held', () {
      expect(doseHistory(medicationsOf([med(1, 'X')])), isEmpty);
    });
  });

  group('taken when needed', () {
    Medication spray({
      num? hours,
      List<Map<String, dynamic>> logs = const [],
    }) => Medication.fromRow(
      med(
        2,
        'Nasenspray',
        logs: logs,
        more: {'prn': 1, 'min_interval_hours': hours},
      ),
    )!;

    test('taken at 13:54 with six hours between two doses: the next is '
        'possible from 19:54', () {
      final state = prnState(
        spray(
          hours: 6,
          logs: [log(5, status: 'taken', taken: '2026-11-28T13:54')],
        ),
        DateTime.utc(2026, 11, 28, 14, 30),
      );

      expect(state.today.single.id, 5);
      expect(state.nextFrom, DateTime.utc(2026, 11, 28, 19, 54));
    });

    test('once the time has passed, or without an interval, the next is '
        'possible now', () {
      final taken = [log(5, status: 'taken', taken: '2026-11-28T06:00')];

      expect(prnState(spray(hours: 6, logs: taken), now).nextFrom, isNull);
      expect(prnState(spray(logs: taken), now).nextFrom, isNull);
    });

    test('a dose of last night is not of today, and still holds the next '
        'one back', () {
      final state = prnState(
        spray(
          hours: 12,
          logs: [log(5, status: 'taken', taken: '2026-11-27T23:00')],
        ),
        DateTime.utc(2026, 11, 28, 7),
      );

      expect(state.today, isEmpty);
      expect(state.nextFrom, DateTime.utc(2026, 11, 28, 11));
    });
  });

  test('the plan comes in parts: the times that share the same days', () {
    final plan = planOf(
      Medication.fromRow(
        med(
          1,
          'Ibuprofen',
          schedules: [
            schedule(1, '08:00'),
            schedule(2, '20:00', mask: 127),
            schedule(3, '23:30', mask: 32),
            schedule(4, '06:00', active: false),
          ],
        ),
      )!,
    );

    expect(plan, hasLength(2));
    expect(plan.first.daysMask, isNull);
    expect([for (final s in plan.first.times) s.hour], [8, 20]);
    expect(plan.last.daysMask, 32);
  });

  group('measurements', () {
    final rows = [
      vital(2, 'weight', '2026-11-20T07:05', 82.1, more: {'unit': 'kg'}),
      vital(1, 'weight', '2026-11-27T07:10', 81.4, more: {'unit': 'kg'}),
      vital(
        3,
        'bp',
        '2026-11-28T08:15',
        128,
        more: {'value_num2': 82, 'value_num3': 64, 'unit': 'mmHg'},
      ),
      vital(4, 'temp', '2026-11-26T19:00', 38.2, more: {'unit': '°C'}),
      vital(5, 'steps', '2026-11-26T19:00', 9000),
    ];

    test('come by kind in the order of the app, the latest of each '
        'first; a kind the app does not know comes last', () {
      final groups = vitalGroups(vitalsOf(rows));

      expect(
        [for (final g in groups) g.type],
        ['bp', 'weight', 'temp', 'steps'],
      );
      expect([for (final v in groups[1].vitals) v.value], [81.4, 82.1]);
      expect(groups.first.vitals.single.value3, 64);
    });

    test('a new one takes the unit of the latest of its kind, else the '
        'usual one', () {
      final own = vitalsOf([
        vital(1, 'weight', '2026-11-27T07:10', 180, more: {'unit': 'lb'}),
        vital(2, 'weight', '2026-11-20T07:10', 82, more: {'unit': 'kg'}),
        vital(3, 'temp', '2026-11-20T07:10', 37, more: {'unit': 'Kelvin'}),
      ]);

      expect(vitalUnitFor('weight', own), 'lb');
      expect(vitalUnitFor('temp', own), '°C');
      expect(vitalUnitFor('glucose', own), 'mg/dL');
      expect(vitalUnitFor('bp', own), 'mmHg');
      expect(vitalUnitFor('spo2', own), '%');
    });
  });

  group('a new measurement', () {
    VitalDraft draft(
      String type,
      String value, {
      String unit = 'kg',
      String second = '',
      String third = '',
      String note = '',
    }) => VitalDraft(
      type: type,
      unit: unit,
      measuredAt: now,
      value: value,
      value2: second,
      value3: third,
      note: note,
    );

    test('is sent with what was entered, a comma read as a point', () {
      final weight = draft('weight', ' 80,5 ', note: ' nüchtern ');

      expect(weight.fault, isNull);
      expect(weight.toBody(), {
        'type': 'weight',
        'measured_at': '2026-11-28T13:54',
        'value_num': 80.5,
        'unit': 'kg',
        'note': 'nüchtern',
      });
    });

    test('blood pressure carries both values and the pulse where it was '
        'measured', () {
      final with3 = draft('bp', '128', unit: 'mmHg', second: '82', third: '64');
      final without = draft('bp', '128', unit: 'mmHg', second: '82');

      expect(with3.fault, isNull);
      expect(with3.toBody()['value_num2'], 82);
      expect(with3.toBody()['value_num3'], 64);
      expect(without.fault, isNull);
      expect(without.toBody().containsKey('value_num3'), isFalse);
    });

    test('nothing entered, or no number', () {
      expect(draft('weight', ' ').fault, VitalFault.missing);
      expect(draft('bp', '120', unit: 'mmHg').fault, VitalFault.missing);
      expect(draft('weight', 'schwer').fault, VitalFault.notANumber);
      expect(
        draft('bp', '120', unit: 'mmHg', second: '80', third: 'x').fault,
        VitalFault.notANumber,
      );
    });

    test('a value the server would not take, by the unit', () {
      expect(draft('weight', '701').fault, VitalFault.outOfRange);
      expect(draft('weight', '701', unit: 'lb').fault, isNull);
      expect(draft('temp', '47', unit: '°C').fault, VitalFault.outOfRange);
      expect(draft('temp', '98.6', unit: '°F').fault, isNull);
      expect(draft('spo2', '101', unit: '%').fault, VitalFault.outOfRange);
      expect(draft('glucose', '5.5', unit: 'mmol/L').fault, isNull);
      expect(
        draft('glucose', '5.5', unit: 'mg/dL').fault,
        VitalFault.outOfRange,
      );
      expect(
        draft('bp', '120', unit: 'mmHg', second: '10').fault,
        VitalFault.outOfRange,
      );
      expect(
        draft('bp', '120', unit: 'mmHg', second: '80', third: '400').fault,
        VitalFault.outOfRange,
      );
    });

    test('blood pressure with the upper value not above the lower', () {
      expect(
        draft('bp', '80', unit: 'mmHg', second: '120').fault,
        VitalFault.bpOrder,
      );
      expect(
        draft('bp', '90', unit: 'mmHg', second: '90').fault,
        VitalFault.bpOrder,
      );
    });

    test('a note that is too long', () {
      expect(
        draft('weight', '80', note: 'x' * 5001).fault,
        VitalFault.noteTooLong,
      );
    });
  });

  group('the kinds the server does not check', () {
    final at = DateTime.utc(2026, 11, 28, 7);
    VitalDraft draft(
      String type, {
      String unit = '',
      String value = '',
      String value2 = '',
      int? userId,
    }) => VitalDraft(
      type: type,
      unit: unit,
      measuredAt: at,
      value: value,
      value2: value2,
      userId: userId,
    );

    test('every kind the app shows can be entered, each with its units', () {
      expect(enteredVitalTypes.toSet(), vitalTypes.toSet());
      expect(vitalUnits('weight'), ['kg', 'lb']);
      expect(vitalUnits('height'), ['cm', 'in']);
      expect(vitalUnits('head_circumference'), ['cm', 'in']);
      expect(vitalUnits('sleep'), ['h']);
      expect(vitalUnits('bp'), ['mmHg']);
      expect(vitalUnits('mood'), isEmpty);
      expect(vitalUnitFor('mood', const []), '');
      expect(vitalUnitFor('height', const []), 'cm');
      expect(
        vitalUnitFor('height', [
          Vital(id: 1, type: 'height', measuredAt: at, value: 56, unit: 'in'),
        ]),
        'in',
      );
      // A unit the app does not offer is not carried over.
      expect(
        vitalUnitFor('height', [
          Vital(id: 1, type: 'height', measuredAt: at, value: 1.42, unit: 'm'),
        ]),
        'cm',
      );
    });

    test('height and head circumference go with their unit, for the '
        'person they are for', () {
      expect(draft('height', unit: 'cm', value: '142,5', userId: 4).toBody(), {
        'type': 'height',
        'measured_at': '2026-11-28T07:00',
        'value_num': 142.5,
        'unit': 'cm',
        'user_id': 4,
      });
      expect(draft('head_circumference', unit: 'in', value: '14.2').toBody(), {
        'type': 'head_circumference',
        'measured_at': '2026-11-28T07:00',
        'value_num': 14.2,
        'unit': 'in',
      });
      expect(
        draft('height', unit: 'cm', value: '0').fault,
        VitalFault.outOfRange,
      );
      expect(
        draft('height', unit: 'cm', value: '-5').fault,
        VitalFault.outOfRange,
      );
      expect(draft('height', unit: 'cm', value: '999').fault, isNull);
      expect(
        draft('head_circumference', unit: 'cm', value: '').fault,
        VitalFault.missing,
      );
    });

    test('sleep is typed in hours and minutes and sent in hours', () {
      final night = draft('sleep', unit: 'h', value: '7', value2: '30');
      expect(night.fault, isNull);
      expect(night.toBody(), {
        'type': 'sleep',
        'measured_at': '2026-11-28T07:00',
        'value_num': 7.5,
        'unit': 'h',
      });
      expect(
        draft(
          'sleep',
          unit: 'h',
          value: '7',
          value2: '20',
        ).toBody()['value_num'],
        7.3333,
      );
      expect(draft('sleep', unit: 'h', value: '8').toBody()['value_num'], 8);
      expect(draft('sleep', unit: 'h', value: '24').fault, isNull);

      expect(
        draft('sleep', unit: 'h', value: '0').fault,
        VitalFault.outOfRange,
      );
      expect(draft('sleep', unit: 'h', value: '0', value2: '45').fault, isNull);
      expect(
        draft('sleep', unit: 'h', value: '24', value2: '1').fault,
        VitalFault.outOfRange,
      );
      expect(
        draft('sleep', unit: 'h', value: '30').fault,
        VitalFault.outOfRange,
      );
      expect(
        draft('sleep', unit: 'h', value: '7', value2: '60').fault,
        VitalFault.outOfRange,
      );
      expect(
        draft('sleep', unit: 'h', value: '-1', value2: '30').fault,
        VitalFault.outOfRange,
      );
      expect(
        draft('sleep', unit: 'h', value: '7', value2: 'x').fault,
        VitalFault.notANumber,
      );
      expect(
        draft('sleep', unit: 'h', value: '', value2: '30').fault,
        VitalFault.missing,
      );
    });

    test('the mood is one of five steps and goes without a unit', () {
      expect(draft('mood', value: '4').fault, isNull);
      expect(draft('mood', value: '4').toBody(), {
        'type': 'mood',
        'measured_at': '2026-11-28T07:00',
        'value_num': 4,
      });
      for (final wrong in ['0', '6', '2,5']) {
        expect(draft('mood', value: wrong).fault, VitalFault.outOfRange);
      }
      expect(draft('mood').fault, VitalFault.missing);
      expect(moodLevel(4), 4);
      expect(moodLevel(2.5), 3);
      expect(moodLevel(9), 5);
      expect(moodLevel(-1), 1);
    });

    test('hours of sleep are told in hours and minutes', () {
      expect(sleepParts(7.5), (hours: 7, minutes: 30));
      expect(sleepParts(7.3333), (hours: 7, minutes: 20));
      expect(sleepParts(8), (hours: 8, minutes: 0));
      expect(sleepParts(0.75), (hours: 0, minutes: 45));
    });

    test('a unit the app does not offer has no limits of its own', () {
      expect(draft('height', unit: 'm', value: '0').fault, isNull);
      expect(draft('weight', unit: 'stone', value: '900').fault, isNull);
    });
  });

  group('a changed measurement', () {
    final pressure = Vital(
      id: 3,
      userId: 1,
      type: 'bp',
      measuredAt: DateTime.utc(2026, 11, 28, 8, 15),
      value: 182,
      value2: 82,
      value3: 64,
      unit: 'mmHg',
      note: 'morgens',
    );
    VitalDraft like(
      VitalDraft of, {
      String? value,
      String? value2,
      String? value3,
      String? unit,
      DateTime? at,
      String? note,
    }) => VitalDraft(
      type: of.type,
      unit: unit ?? of.unit,
      measuredAt: at ?? of.measuredAt,
      value: value ?? of.value,
      value2: value2 ?? of.value2,
      value3: value3 ?? of.value3,
      note: note ?? of.note,
    );

    test('the sheet shows what the measurement holds', () {
      final draft = VitalDraft.of(pressure);
      expect(
        (draft.type, draft.unit, draft.value, draft.value2, draft.value3),
        ('bp', 'mmHg', '182', '82', '64'),
      );
      expect(draft.note, 'morgens');
      expect(draft.measuredAt, pressure.measuredAt);
      expect(draft.fault, isNull);

      final night = VitalDraft.of(
        Vital(
          id: 9,
          type: 'sleep',
          measuredAt: pressure.measuredAt,
          value: 7.3333,
          unit: 'h',
        ),
      );
      expect((night.value, night.value2), ('7', '20'));
      final whole = VitalDraft.of(
        Vital(id: 9, type: 'sleep', measuredAt: pressure.measuredAt, value: 8),
      );
      expect((whole.value, whole.value2, whole.unit), ('8', '', ''));
      final mood = VitalDraft.of(
        Vital(id: 9, type: 'mood', measuredAt: pressure.measuredAt, value: 2.6),
      );
      expect(mood.value, '3');
      final weight = VitalDraft.of(
        Vital(
          id: 9,
          type: 'weight',
          measuredAt: pressure.measuredAt,
          value: 81.4,
          unit: 'kg',
        ),
      );
      expect(weight.value, '81.4');
    });

    test('nothing changed sends nothing', () {
      final before = VitalDraft.of(pressure);
      expect(vitalPatchBody(VitalDraft.of(pressure), before), isEmpty);
      // The same number written another way is no change.
      expect(vitalPatchBody(like(before, value: '182,0'), before), isEmpty);
    });

    test('only what was changed goes: a pulse that was emptied as null, a '
        'note as an empty text', () {
      final before = VitalDraft.of(pressure);
      expect(vitalPatchBody(like(before, value: '128'), before), {
        'value_num': 128,
      });
      expect(
        vitalPatchBody(
          like(
            before,
            value3: '',
            note: ' ',
            at: DateTime.utc(2026, 11, 28, 8, 30),
          ),
          before,
        ),
        {'measured_at': '2026-11-28T08:30', 'value_num3': null, 'note': ''},
      );
      expect(vitalPatchBody(like(before, value3: '70'), before), {
        'value_num3': 70,
      });
    });

    test('another unit goes without the number being reckoned anew', () {
      final before = VitalDraft.of(
        Vital(
          id: 1,
          type: 'weight',
          measuredAt: pressure.measuredAt,
          value: 180,
          unit: 'kg',
        ),
      );
      final other = like(before, unit: 'lb');
      expect(other.fault, isNull);
      expect(vitalPatchBody(other, before), {'unit': 'lb'});
    });

    test('sleep that was changed goes in hours', () {
      final before = VitalDraft.of(
        Vital(
          id: 9,
          type: 'sleep',
          measuredAt: pressure.measuredAt,
          value: 7.5,
          unit: 'h',
        ),
      );
      expect(vitalPatchBody(like(before, value2: '45'), before), {
        'value_num': 7.75,
      });
    });
  });

  group('rights', () {
    bool may(int? owner, String access, [Set<int> cared = const {}]) =>
        mayWriteHealthOf(owner, userId: 1, access: access, cared: cared);

    test('who may write files what is its own', () {
      expect(may(1, 'write'), isTrue);
    });

    test('and what belongs to a person it cares for, nobody else\'s', () {
      expect(may(4, 'write', {4}), isTrue);
      expect(may(4, 'write'), isFalse);
      expect(may(null, 'write'), isFalse);
    });

    test('who may only read, or not at all, files nothing', () {
      expect(may(1, 'read'), isFalse);
      expect(may(1, 'none'), isFalse);
    });
  });
}
