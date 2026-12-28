import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';

/// How the rows of the schedule are read and ordered.
void main() {
  final today = DateTime.utc(2026, 11, 28);

  const early = {
    'name': 'Frühschicht',
    'short_code': 'F',
    'start_time': '06:00',
    'end_time': '14:00',
    'color': '#FF9500',
  };
  const night = {
    'name': 'Nachtschicht',
    'short_code': null,
    'start_time': '22:00',
    'end_time': '06:00',
    'color': '#0A84FF',
  };

  Map<String, dynamic> entry(
    int user,
    String day, {
    Map<String, dynamic>? type,
    String source = 'pattern',
    int ref = 1,
    String? note,
  }) => {
    'user_id': user,
    'date_key': day,
    'source': source,
    if (source == 'pattern') 'pattern_day_id': ref,
    if (source == 'override') 'override_id': ref,
    if (source == 'extra') 'extra_id': ref,
    'note': note,
    'is_free': type == null,
    'shift_type': type,
    'crosses_midnight': identical(type, night),
  };

  Map<String, dynamic> member(int id, String name) => {
    'id': id,
    'display_name': name,
    'avatar_color': '#FF2D55',
    'avatar_data': 'data:image/png;base64,AAAA',
  };

  test('a row gets a key from whose day it is and the row behind it', () {
    expect(
      scheduleRowId(entry(1, '2026-12-01', ref: 7)),
      '1|2026-12-01|pattern|7',
    );
    expect(
      scheduleRowId(entry(1, '2026-12-01', source: 'override', ref: 2)),
      '1|2026-12-01|override|2',
    );
    expect(
      scheduleRowId(entry(4, '2026-12-01', source: 'extra', ref: 3)),
      '4|2026-12-01|extra|3',
    );
    // A day off the pattern holds no row for.
    expect(
      scheduleRowId({
        'user_id': 1,
        'date_key': '2026-11-29',
        'source': 'pattern',
        'position': 6,
        'pattern_day_id': null,
      }),
      '1|2026-11-29|pattern|p6',
    );
    expect(scheduleRowId(member(4, 'Kind')), 'member:4');
    expect(scheduleRowId({'date_key': '2026-12-01'}), isNull);
    expect(scheduleRowId({'id': 4}), isNull);
  });

  test('a holiday gets a key from its kind, its days and its name, not '
      'from the number of the server', () {
    Map<String, dynamic> holiday(int id) => {
      'id': id,
      'type': 'school',
      'start_date': '2026-12-23',
      'end_date': '2027-01-06',
      'name': 'Weihnachtsferien',
      'color': '#34C759',
    };

    expect(
      scheduleRowId(holiday(34)),
      'holiday:school|2026-12-23|2027-01-06|Weihnachtsferien',
    );
    expect(scheduleRowId(holiday(101)), scheduleRowId(holiday(34)));
    // None of the lists of the schedule takes it for one of theirs.
    expect(ScheduleMember.fromRow(holiday(34)), isNull);
    expect(ShiftType.fromRow(holiday(34)), isNull);
    expect(CustomField.fromRow(holiday(34)), isNull);
    expect(comingShiftDays([holiday(34)], today), isEmpty);
  });

  test('a member is kept without the picture', () {
    final kept = scheduleMemberRow(member(4, 'Kind'));
    expect(kept.containsKey('avatar_data'), isFalse);
    final read = scheduleMembers([kept, entry(4, '2026-12-01', type: early)]);
    expect([for (final m in read) (m.id, m.name)], [(4, 'Kind')]);
  });

  test('a shift carries its kind, its times and its note; a day off has '
      'none', () {
    final shift = ShiftDay.fromRow(
      entry(1, '2026-12-03', type: night, note: ' Tausch '),
    )!;
    expect(shift.name, 'Nachtschicht');
    expect((shift.start, shift.end), ('22:00', '06:00'));
    expect(shift.crossesMidnight, isTrue);
    expect(shift.note, 'Tausch');
    expect(shift.isFree, isFalse);

    final free = ShiftDay.fromRow(
      entry(1, '2026-12-02', source: 'override', note: 'Urlaub'),
    )!;
    expect(free.isFree, isTrue);
    expect(free.source, ShiftSource.override);
    expect(free.note, 'Urlaub');
  });

  test('rows the app cannot read are left out', () {
    final rows = [
      entry(1, '2026-02-31', type: early),
      {...entry(1, '2026-12-01', type: early), 'source': 'swap'},
      {...entry(1, '2026-12-01'), 'is_free': false},
      {...entry(1, '2026-12-01', type: early), 'user_id': 'one'},
      entry(1, '2026-12-04', type: early),
    ];
    expect([for (final e in comingShiftDays(rows, today)) e.day.day], [4]);
  });

  test('days gone by are left out, today stays', () {
    final rows = [
      entry(1, '2026-11-27', type: night),
      entry(1, '2026-11-28', type: early),
    ];
    expect(comingShiftDays(rows, today), hasLength(1));
  });

  test('the own days come by date, an extra shift after what the day has '
      'anyway', () {
    // As the server sends them: the extra shifts of a person after the rest.
    final rows = [
      entry(1, '2026-11-29'),
      entry(1, '2026-11-30', type: early, ref: 2),
      entry(1, '2026-11-29', type: early, source: 'extra', ref: 1),
      entry(4, '2026-11-28', type: early, source: 'override', ref: 3),
    ];
    final own = ownShiftDays(comingShiftDays(rows, today), 1);
    expect(
      [for (final e in own) (e.day.day, e.source, e.isFree)],
      [(29, ShiftSource.extra, false), (30, ShiftSource.pattern, false)],
    );
  });

  test('beside an extra shift the free day of a pattern is no news, one '
      'somebody entered stays', () {
    final rows = [
      entry(1, '2026-11-29'),
      entry(1, '2026-11-29', type: early, source: 'extra', ref: 1),
      entry(1, '2026-11-30', source: 'override', ref: 2),
      entry(1, '2026-11-30', type: early, source: 'extra', ref: 3),
    ];
    expect(
      [
        for (final e in ownShiftDays(comingShiftDays(rows, today), 1))
          (e.day.day, e.source),
      ],
      [
        (29, ShiftSource.extra),
        (30, ShiftSource.override),
        (30, ShiftSource.extra),
      ],
    );
  });

  test('the next own shift skips days off and other people', () {
    final rows = [
      entry(1, '2026-11-28'),
      entry(1, '2026-11-30', type: early, ref: 2),
      entry(4, '2026-11-29', type: night, ref: 3),
    ];
    final coming = comingShiftDays(rows, today);
    expect(nextOwnShift(coming, 1)?.day.day, 30);
    expect(nextOwnShift(coming, 4)?.daysFrom(today), 1);
    expect(nextOwnShift(coming, 3), isNull);
  });

  test('everybody: shifts by day in the order of the household, without '
      'days off and without who is no member', () {
    final rows = [
      member(4, 'Kind'),
      member(1, 'Dev Admin'),
      entry(1, '2026-11-30', type: early),
      entry(1, '2026-12-01'),
      entry(4, '2026-11-30', type: night, ref: 2),
      entry(4, '2026-11-29', type: early, source: 'extra', ref: 3),
      entry(9, '2026-11-29', type: early, ref: 4),
    ];
    final shifts = householdShifts(
      comingShiftDays(rows, today),
      scheduleMembers(rows),
    );
    expect(
      [for (final e in shifts) (e.day.day, e.userId)],
      [(29, 4), (30, 4), (30, 1)],
    );
  });

  test('the window reaches three months back, a day more for the calendar '
      'of the household, and three months ahead', () {
    final window = scheduleWindow(DateTime.utc(2026, 11, 28, 12));
    expect(window.from, '2026-08-27');
    expect(window.to, '2027-02-28');
  });

  group('the days gone by', () {
    test('are the own ones before today, the latest first, an extra shift '
        'after what the day has anyway', () {
      final rows = [
        {'id': 1, 'display_name': 'Dev Admin'},
        entry(1, '2026-11-25', type: early),
        entry(1, '2026-11-27', type: early, source: 'extra', ref: 7),
        entry(1, '2026-11-27', type: night),
        entry(4, '2026-11-27', type: early),
        entry(1, '2026-11-26'),
        entry(1, '2026-11-28', type: early),
        entry(1, '2026-11-29', type: night),
      ];
      final past = pastOwnShiftDays(rows, today, 1);
      expect(
        [for (final e in past) (e.day.day, e.source, e.isFree)],
        [
          (27, ShiftSource.pattern, false),
          (27, ShiftSource.extra, false),
          (26, ShiftSource.pattern, true),
          (25, ShiftSource.pattern, false),
        ],
      );
    });

    test('reach as far back as the page says, not the day more that is '
        'read', () {
      final rows = [
        entry(1, '2026-08-27', type: early),
        entry(1, '2026-08-28', type: night),
      ];
      expect(scheduleEarliestDay(today), DateTime.utc(2026, 8, 28));
      expect(
        [for (final e in pastOwnShiftDays(rows, today, 1)) e.day],
        [DateTime.utc(2026, 8, 28)],
      );
    });

    test('leave out rows the app cannot read, and are none where nothing '
        'is planned', () {
      expect(
        pastOwnShiftDays(
          [
            {'user_id': 1, 'date_key': 'gestern', 'source': 'pattern'},
            {'user_id': 1, 'date_key': '2026-11-27', 'source': 'unbekannt'},
          ],
          today,
          1,
        ),
        isEmpty,
      );
      expect(pastOwnShiftDays(const [], today, 1), isEmpty);
    });
  });

  group('kinds of shift and their fields', () {
    const ward = {
      'id': 5,
      'name': 'Frühschicht',
      'short_code': 'F',
      'start_time': '06:00:00',
      'end_time': '14:00',
      'color': '#FF9500',
      'icon': null,
      'fields': [
        {'id': 2, 'name': 'Station', 'position': 0, 'show_in_overlay': true},
        {'id': 1, 'name': 'Fahrzeug', 'position': 1, 'show_in_overlay': false},
        {'id': 9, 'name': ' ', 'position': 2},
      ],
    };

    test('a kind of shift gets a key of its own, and is no member', () {
      expect(scheduleRowId(ward), 'type:5');
      expect(ScheduleMember.fromRow(ward), isNull);
      expect(ShiftType.fromRow(member(1, 'Dev Admin')), isNull);
      expect(ShiftType.fromRow(entry(1, '2026-12-01', type: early)), isNull);
    });

    test('is read with its times and its fields in their order; a field '
        'without a name is left out', () {
      final type = ShiftType.fromRow(ward)!;

      expect(type.id, 5);
      expect(type.name, 'Frühschicht');
      expect(type.shortCode, 'F');
      expect(type.start, '06:00');
      expect(type.end, '14:00');
      expect(
        [for (final field in type.fields) '${field.id} ${field.name}'],
        ['2 Station', '1 Fahrzeug'],
      );
    });

    test('is read with its colour, who filed it, and which of its fields '
        'the overview shows', () {
      final type = ShiftType.fromRow({...ward, 'created_by': 4})!;

      expect(type.color, '#FF9500');
      expect(type.createdBy, 4);
      expect([for (final field in type.fields) field.overlay], [true, false]);
      // Filed by an account that is gone.
      expect(ShiftType.fromRow({...ward, 'created_by': null})!.createdBy, null);
    });

    test('an extra field of the household gets a key of its own, and is '
        'neither a kind nor a member', () {
      const field = {
        'id': 2,
        'name': 'Station',
        'created_by': 1,
        'created_at': '2026-12-10T09:00:00Z',
        'updated_at': '2026-12-10T09:00:00Z',
      };

      expect(scheduleRowId(field), 'field:2');
      expect(ShiftType.fromRow(field), isNull);
      expect(ScheduleMember.fromRow(field), isNull);
      expect(CustomField.fromRow(ward), isNull);
      expect(CustomField.fromRow(member(1, 'Dev Admin')), isNull);

      final read = CustomField.fromRow(field)!;
      expect((read.id, read.name, read.createdBy), (2, 'Station', 1));
      expect(
        CustomField.fromRow({...field, 'created_by': null})!.createdBy,
        null,
      );
      expect(
        [
          for (final each in customFieldsOf([
            member(1, 'Dev Admin'),
            {...field, 'id': 6, 'name': 'Fahrzeug'},
            ward,
            field,
          ]))
            each.id,
        ],
        [6, 2],
      );
    });

    test('the kinds stand among the rows as the server ordered them', () {
      final rows = [
        member(1, 'Dev Admin'),
        {...ward, 'id': 3, 'name': 'Bereitschaft'},
        entry(1, '2026-12-01', type: early),
        ward,
      ];

      expect([for (final type in shiftTypesOf(rows)) type.id], [3, 5]);
    });

    test('a day names its kind, the row behind it, the lead of an extra '
        'shift and what its fields hold, in the order of the kind', () {
      final day = ShiftDay.fromRow({
        ...entry(1, '2026-12-01', type: ward, source: 'extra', ref: 12),
        'shift_type_id': 5,
        'reminder_offset_minutes': 30,
        'field_values': {'1': 'RTW 2', '2': ' 3B ', '9': 'x', '7': 'fremd'},
      })!;

      expect(day.typeId, 5);
      expect(day.extraId, 12);
      expect(day.overrideId, isNull);
      expect(day.ownLead, 30);
      expect(
        [for (final v in day.values) '${v.id} ${v.name}: ${v.value}'],
        ['2 Station: 3B', '1 Fahrzeug: RTW 2'],
      );
    });

    test('a day off by an exception names the exception and no kind', () {
      final day = ShiftDay.fromRow({
        ...entry(1, '2026-12-02', source: 'override', ref: 4, note: 'Urlaub'),
        'shift_type_id': null,
        'field_values': <String, dynamic>{},
      })!;

      expect(day.isFree, isTrue);
      expect(day.typeId, isNull);
      expect(day.overrideId, 4);
      expect(day.values, isEmpty);
    });
  });
}
