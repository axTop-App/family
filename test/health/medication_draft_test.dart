import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/health/health.dart';
import 'package:yuvomi_mobile/core/health/medication_draft.dart';

/// What the form of a medication checks, what it sends for a new one, and
/// what for a changed one.
void main() {
  Medication held({
    Map<String, dynamic> more = const {},
    List<Map<String, dynamic>> schedules = const [],
  }) => Medication.fromRow({
    'id': 1,
    'user_id': 1,
    'name': 'Ibuprofen',
    'dosage_text': '400 mg',
    'form': 'Tablette',
    'active': 1,
    'prn': 0,
    'stock_qty': 20,
    'stock_unit': 'Tabletten',
    'refill_threshold': 5,
    'note': 'nach dem Essen',
    'visibility': 'family',
    'min_interval_hours': null,
    'prn_dose_qty': null,
    'schedules': schedules,
    'logs': const <Object>[],
    ...more,
  })!;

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

  test('a number is read with a comma or a point, and shown without '
      'digits it does not need', () {
    expect(parseAmount(' 0,5 '), 0.5);
    expect(parseAmount('2'), 2);
    expect(parseAmount('1.25'), 1.25);
    expect(parseAmount(''), isNull);
    expect(parseAmount('zwei'), isNull);
    expect(parseAmount('NaN'), isNull);
    expect(amountText(null), '');
    expect(amountText(20), '20');
    expect(amountText(20.0), '20');
    expect(amountText(0.5), '0.5');
  });

  group('what the app does not send', () {
    test('a draft that is fine has no fault', () {
      expect(
        const MedicationDraft(
          name: 'Ibuprofen',
          stockQty: '20',
          refillThreshold: '0',
          prn: true,
          minIntervalHours: '0,25',
          prnDoseQty: '1',
          schedules: [ScheduleDraft(hour: 8, minute: 0, doseQty: '0,5')],
        ).faults,
        isEmpty,
      );
      expect(const MedicationDraft(name: 'X').faults, isEmpty);
    });

    test('a name that is missing or too long, and every text that is too '
        'long', () {
      expect(const MedicationDraft(name: '  ').faults, {
        MedicationField.name: MedicationFault.missing,
      });
      expect(
        MedicationDraft(
          name: 'n' * 201,
          dosageText: 'd' * 101,
          form: 'f' * 31,
          stockUnit: 'u' * 31,
          note: 'n' * 5001,
        ).faults,
        {
          MedicationField.name: MedicationFault.tooLong,
          MedicationField.dosage: MedicationFault.tooLong,
          MedicationField.form: MedicationFault.tooLong,
          MedicationField.unit: MedicationFault.tooLong,
          MedicationField.note: MedicationFault.tooLong,
        },
      );
      expect(
        MedicationDraft(
          name: 'n' * 200,
          dosageText: 'd' * 100,
          form: 'f' * 30,
          stockUnit: 'u' * 30,
          note: 'n' * 5000,
        ).faults,
        isEmpty,
      );
    });

    test('what is no number, and less than nothing', () {
      expect(
        const MedicationDraft(
          name: 'X',
          stockQty: 'viel',
          refillThreshold: '-1',
        ).faults,
        {
          MedicationField.stock: MedicationFault.notANumber,
          MedicationField.threshold: MedicationFault.negative,
        },
      );
    });

    test('the wait and the amount of a medication taken when needed, and '
        'only of such a one', () {
      MedicationDraft with_(
        String hours, {
        String dose = '',
        bool prn = true,
      }) => MedicationDraft(
        name: 'X',
        prn: prn,
        minIntervalHours: hours,
        prnDoseQty: dose,
      );
      expect(with_('0').faults, {
        MedicationField.interval: MedicationFault.intervalRange,
      });
      expect(with_('672,5').faults, {
        MedicationField.interval: MedicationFault.intervalRange,
      });
      expect(with_('672').faults, isEmpty);
      expect(with_('bald', dose: '-2').faults, {
        MedicationField.interval: MedicationFault.notANumber,
        MedicationField.prnDose: MedicationFault.negative,
      });
      expect(with_('bald', dose: '-2', prn: false).faults, isEmpty);
    });

    test('an amount in the plan that is none, and more times than the '
        'server takes', () {
      expect(
        const MedicationDraft(
          name: 'X',
          schedules: [
            ScheduleDraft(hour: 8, minute: 0),
            ScheduleDraft(hour: 9, minute: 0, doseQty: 'x'),
          ],
        ).faults,
        {MedicationField.schedules: MedicationFault.notANumber},
      );
      expect(
        const MedicationDraft(
          name: 'X',
          schedules: [ScheduleDraft(hour: 9, minute: 0, doseQty: '-1')],
        ).faults,
        {MedicationField.schedules: MedicationFault.negative},
      );
      expect(
        MedicationDraft(
          name: 'X',
          schedules: [
            for (var i = 0; i < 49; i++) ScheduleDraft(hour: i % 24, minute: i),
          ],
        ).faults,
        {MedicationField.schedules: MedicationFault.tooMany},
      );
    });
  });

  group('a new medication', () {
    test('goes with all it has and its plan, in one body', () {
      expect(
        medicationCreateBody(
          const MedicationDraft(
            name: ' Ibuprofen ',
            dosageText: '400 mg',
            form: 'Tablette',
            visibility: 'family',
            stockQty: '20',
            stockUnit: 'Tabletten',
            refillThreshold: '5',
            note: ' nach dem Essen ',
            userId: 4,
            schedules: [
              ScheduleDraft(hour: 8, minute: 0, doseQty: '1'),
              ScheduleDraft(hour: 20, minute: 5, daysMask: 96, doseQty: '0,5'),
              ScheduleDraft(hour: 13, minute: 0, daysMask: 127),
            ],
          ),
        ),
        {
          'name': 'Ibuprofen',
          'dosage_text': '400 mg',
          'form': 'Tablette',
          'active': true,
          'prn': false,
          'visibility': 'family',
          'stock_qty': 20,
          'stock_unit': 'Tabletten',
          'refill_threshold': 5,
          'note': 'nach dem Essen',
          'schedules': [
            {'time_of_day': '08:00', 'dose_qty': 1},
            {'time_of_day': '20:05', 'days_mask': 96, 'dose_qty': 0.5},
            {'time_of_day': '13:00'},
          ],
          'user_id': 4,
        },
      );
    });

    test('what is empty does not go along; the wait only with a '
        'medication taken when needed', () {
      expect(medicationCreateBody(const MedicationDraft(name: 'Nasenspray')), {
        'name': 'Nasenspray',
        'active': true,
        'prn': false,
        'schedules': <Object>[],
      });
      expect(
        medicationCreateBody(
          const MedicationDraft(
            name: 'Paracetamol',
            active: false,
            prn: true,
            minIntervalHours: '6',
            prnDoseQty: '1',
          ),
        ),
        {
          'name': 'Paracetamol',
          'active': false,
          'prn': true,
          'min_interval_hours': 6,
          'prn_dose_qty': 1,
          'schedules': <Object>[],
        },
      );
      expect(
        medicationCreateBody(
          const MedicationDraft(name: 'X', minIntervalHours: '6'),
        ).containsKey('min_interval_hours'),
        isFalse,
      );
    });
  });

  group('a changed medication', () {
    test('what the form shows of it sends nothing', () {
      final over = held(schedules: [schedule(1, '08:00', qty: 1)]);
      final draft = MedicationDraft.of(over);

      expect(draft.name, 'Ibuprofen');
      expect(draft.stockQty, '20');
      expect(draft.visibility, 'family');
      expect(draft.schedules.single.id, 1);
      expect(draft.schedules.single.doseQty, '1');
      expect(medicationPatchBody(draft, MedicationDraft.of(over)), isEmpty);
      final changes = scheduleChanges(
        draft.schedules,
        MedicationDraft.of(over).schedules,
      );
      expect(changes.removed, isEmpty);
      expect(changes.changed, isEmpty);
      expect(changes.added, isEmpty);
    });

    test('only what was changed goes: a text that was emptied as an '
        'empty one, a number as null', () {
      expect(
        medicationPatchBody(
          const MedicationDraft(
            name: 'Ibuprofen akut',
            dosageText: '400 mg',
            form: '',
            active: false,
            visibility: 'private',
            stockQty: '',
            stockUnit: 'Tabletten',
            refillThreshold: '5,0',
            note: ' ',
          ),
          MedicationDraft.of(held()),
        ),
        {
          'name': 'Ibuprofen akut',
          'form': '',
          'active': false,
          'visibility': 'private',
          'stock_qty': null,
          'note': '',
        },
      );
    });

    test('what the person left alone does not go, whatever the server '
        'holds by now', () {
      // The form opened with a stock of 20; a dose taken elsewhere made it
      // 19 since. Only the name was touched.
      final opened = MedicationDraft.of(held());
      final body = medicationPatchBody(
        MedicationDraft(
          name: 'Ibuprofen akut',
          dosageText: opened.dosageText,
          form: opened.form,
          visibility: opened.visibility,
          stockQty: opened.stockQty,
          stockUnit: opened.stockUnit,
          refillThreshold: opened.refillThreshold,
          note: opened.note,
        ),
        opened,
      );
      expect(body, {'name': 'Ibuprofen akut'});
    });

    test('taken when needed, with its wait and amount; switched off again '
        'both are emptied', () {
      final plain = MedicationDraft.of(held());
      expect(
        medicationPatchBody(
          MedicationDraft(
            name: plain.name,
            dosageText: plain.dosageText,
            form: plain.form,
            visibility: null,
            stockQty: plain.stockQty,
            stockUnit: plain.stockUnit,
            refillThreshold: plain.refillThreshold,
            note: plain.note,
            prn: true,
            minIntervalHours: '6',
            prnDoseQty: '2',
          ),
          plain,
        ),
        {'prn': true, 'min_interval_hours': 6, 'prn_dose_qty': 2},
      );

      final needed = MedicationDraft.of(
        held(more: {'prn': 1, 'min_interval_hours': 6, 'prn_dose_qty': 2}),
      );
      expect(needed.minIntervalHours, '6');
      MedicationDraft like(MedicationDraft of, {required bool prn}) =>
          MedicationDraft(
            name: of.name,
            dosageText: of.dosageText,
            form: of.form,
            visibility: of.visibility,
            stockQty: of.stockQty,
            stockUnit: of.stockUnit,
            refillThreshold: of.refillThreshold,
            note: of.note,
            prn: prn,
            minIntervalHours: of.minIntervalHours,
            prnDoseQty: of.prnDoseQty,
          );
      expect(medicationPatchBody(like(needed, prn: false), needed), {
        'prn': false,
        'min_interval_hours': null,
        'prn_dose_qty': null,
      });

      // A wait that is kept at a medication with a plan, from elsewhere,
      // stays where the form is left alone.
      final stray = MedicationDraft.of(
        held(more: {'prn': 0, 'min_interval_hours': 6}),
      );
      expect(medicationPatchBody(like(stray, prn: false), stray), isEmpty);
    });
  });

  group('the plan', () {
    final over = held(
      schedules: [
        schedule(1, '08:00', qty: 1),
        schedule(2, '20:00', mask: 96, qty: 2, start: '2026-12-01'),
        schedule(3, '13:00', end: '2026-12-31'),
        schedule(4, '23:30', mask: 127),
      ],
    );
    // In the order of their ids; the medication holds them by time of day.
    List<ScheduleDraft> rows() =>
        MedicationDraft.of(over).schedules..sort((a, b) => a.id! - b.id!);
    ScheduleDraft like(
      ScheduleDraft row, {
      int? hour,
      int? minute,
      int? Function()? days,
      String? dose,
    }) => ScheduleDraft(
      id: row.id,
      key: row.key,
      hour: hour ?? row.hour,
      minute: minute ?? row.minute,
      daysMask: days == null ? row.daysMask : days(),
      doseQty: dose ?? row.doseQty,
      startDate: row.startDate,
      endDate: row.endDate,
      active: row.active,
    );

    test('a time keeps where it starts and ends; neither is ever sent', () {
      final read = rows();
      expect(read[1].startDate, DateTime.utc(2026, 12, 1));
      expect(read[2].endDate, DateTime.utc(2026, 12, 31));
      expect(read[1].toBody().keys, isNot(contains('start_date')));
      expect(
        like(read[2], hour: 14).changesOver(read[2]).keys,
        isNot(contains('end_date')),
      );
      final keyed = read[1].keyed('k');
      expect(keyed.key, 'k');
      expect(keyed.startDate, read[1].startDate);
      expect(keyed.id, 2);
    });

    test('a time that is gone is removed, a changed one sent with what '
        'changed, a new one whole under its key', () {
      final read = rows();
      final changes = scheduleChanges([
        like(read[0], hour: 7, minute: 30).keyed('key-1'),
        like(read[1], days: () => null, dose: ''),
        read[3],
        const ScheduleDraft(
          key: 'key-new',
          hour: 12,
          minute: 0,
          daysMask: 31,
          doseQty: '0,5',
        ),
      ], read);

      expect(changes.removed, [3]);
      expect([for (final change in changes.changed) change.id], [1, 2]);
      expect(
        [for (final change in changes.changed) change.body],
        [
          {'time_of_day': '07:30'},
          {'days_mask': null, 'dose_qty': null},
        ],
      );
      // The time as a whole, should the server no longer know it.
      expect(changes.changed.first.whole, {
        'time_of_day': '07:30',
        'dose_qty': 1,
      });
      expect(changes.changed.first.key, 'key-1');
      expect(changes.added.single.key, 'key-new');
      expect(changes.added.single.body, {
        'time_of_day': '12:00',
        'days_mask': 31,
        'dose_qty': 0.5,
      });
    });

    test('every day of the week is the same as no choice of days', () {
      final read = rows();
      final changes = scheduleChanges([
        like(read[0], days: () => 127),
        read[1],
        read[2],
        like(read[3], days: () => null),
      ], read);
      expect(changes.changed, isEmpty);
      expect(const ScheduleDraft(hour: 8, minute: 0, daysMask: 127).toBody(), {
        'time_of_day': '08:00',
      });
    });

    test('a time that was taken away and entered again like before is a '
        'new one', () {
      final read = rows();
      final changes = scheduleChanges([
        read[0],
        read[1],
        read[3],
        const ScheduleDraft(key: 'again', hour: 13, minute: 0),
      ], read);

      // The old one may have been switched off or have ended.
      expect(changes.removed, [3]);
      expect(changes.added.single.body, {'time_of_day': '13:00'});
    });

    test('the same steps come out however often they are asked for', () {
      final read = rows();
      final wanted = [
        like(read[0], hour: 9),
        const ScheduleDraft(key: 'key-new', hour: 6, minute: 0, doseQty: '1'),
      ];
      final first = scheduleChanges(wanted, read);
      final again = scheduleChanges(wanted, read);

      expect(again.removed, first.removed);
      expect(again.added.single.key, 'key-new');
      expect(again.added.single.body, first.added.single.body);
      expect(again.changed.single.body, first.changed.single.body);
    });

    test('two drafts that would be sent differently are told apart, the '
        'key of a time aside', () {
      final draft = MedicationDraft.of(over);
      expect(MedicationDraft.of(over).print, draft.print);
      expect(
        MedicationDraft(
          name: draft.name,
          schedules: [like(rows()[0], hour: 9), ...rows().skip(1)],
        ).print,
        isNot(MedicationDraft(name: draft.name, schedules: rows()).print),
      );
      expect(
        MedicationDraft(
          name: draft.name,
          schedules: [for (final row in rows()) row.keyed('k${row.id}')],
        ).print,
        MedicationDraft(name: draft.name, schedules: rows()).print,
      );
    });
  });
}
