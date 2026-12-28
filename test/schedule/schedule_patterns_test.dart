import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_patterns.dart';

import '../support/fake_server.dart';

/// The patterns of the schedule as the device reads and holds them, and
/// the rules the server works the days out with.
void main() {
  DateTime day(int month, int d, [int year = 2026]) =>
      DateTime.utc(year, month, d);

  ShiftPattern pattern(
    int id, {
    DateTime? from,
    DateTime? until,
    bool active = true,
  }) => ShiftPattern(
    id: id,
    userId: 1,
    name: 'Muster $id',
    anchor: day(12, 7),
    cycle: 7,
    validFrom: from,
    validUntil: until,
    active: active,
  );

  group('the place of a day in a cycle', () {
    test('counts from the beginning, also for the days before it', () {
      expect(cyclePosition(day(12, 7), 7, day(12, 7)), 0);
      expect(cyclePosition(day(12, 7), 7, day(12, 10)), 3);
      expect(cyclePosition(day(12, 7), 7, day(12, 14)), 0);
      expect(cyclePosition(day(12, 7), 7, day(12, 6)), 6);
      expect(cyclePosition(day(12, 7), 7, day(11, 23)), 0);
      expect(cyclePosition(day(12, 7), 1, day(12, 25)), 0);
      // A cycle over the change of the clocks in spring.
      expect(cyclePosition(day(3, 27, 2027), 3, day(3, 29, 2027)), 2);
    });

    test('takes the day of a time of the device as it is', () {
      expect(cyclePosition(day(12, 7), 7, DateTime(2026, 12, 10, 23, 30)), 3);
    });

    test('names the next day that has a place, today included', () {
      final today = day(12, 10);
      expect(nextCycleDay(day(12, 7), 7, 2, today), day(12, 16));
      expect(nextCycleDay(day(12, 7), 7, 3, today), day(12, 10));
      expect(nextCycleDay(day(12, 7), 7, 4, today), day(12, 11));
      expect(nextCycleDay(day(12, 7), 7, 0, today), day(12, 14));
      // A cycle that begins later.
      expect(nextCycleDay(day(12, 21), 14, 0, today), day(12, 21));
      expect(nextCycleDay(day(12, 21), 14, 13, today), day(12, 20));
      // Over the end of the year.
      expect(nextCycleDay(day(12, 7), 28, 0, day(12, 30)), day(1, 4, 2027));
    });
  });

  group('the day to name for a place in a cycle', () {
    final today = day(12, 10);

    test('is the next one from today', () {
      expect(cycleDayDate(day(12, 7), 7, 2, today), day(12, 16));
      expect(cycleDayDate(day(12, 7), 7, 3, today), day(12, 10));
    });

    test('is not before the pattern is valid', () {
      // The cycle begins on Monday the 4th of January.
      expect(
        cycleDayDate(day(1, 4, 2027), 7, 0, today, from: day(1, 1, 2027)),
        day(1, 4, 2027),
      );
      expect(
        cycleDayDate(day(1, 4, 2027), 7, 4, today, from: day(1, 1, 2027)),
        day(1, 1, 2027),
      );
      // A beginning that has passed changes nothing.
      expect(
        cycleDayDate(day(12, 7), 7, 2, today, from: day(12, 1)),
        day(12, 16),
      );
    });

    test('is the day of the first cycle where the pattern ends before', () {
      expect(
        cycleDayDate(day(11, 2), 7, 2, today, until: day(11, 30)),
        day(11, 4),
      );
      expect(
        cycleDayDate(day(12, 7), 7, 2, today, until: day(12, 16)),
        day(12, 16),
      );
      expect(
        cycleDayDate(day(12, 7), 7, 2, today, until: day(12, 15)),
        day(12, 9),
      );
    });
  });

  group('which pattern a day follows', () {
    test('only an active one whose time holds the day', () {
      final open = pattern(1);
      final off = pattern(2, active: false);
      final january = pattern(
        3,
        from: day(1, 1, 2027),
        until: day(1, 31, 2027),
      );
      expect(patternsCovering([open, off, january], day(12, 10)), [open]);
      expect(patternsCovering([open, off, january], day(1, 1, 2027)), [
        january,
        open,
      ]);
      expect(patternsCovering([january], day(1, 31, 2027)), [january]);
      expect(patternsCovering([january], day(2, 1, 2027)), isEmpty);
      expect(patternsCovering([off], day(12, 10)), isEmpty);
    });

    test('the one valid from the later day first, one without such a day '
        'last, then the newer one', () {
      final open = pattern(5);
      final older = pattern(1, from: day(11, 1));
      final newer = pattern(2, from: day(12, 1));
      final twin = pattern(3, from: day(12, 1));
      final late = pattern(9);
      expect(
        [
          for (final each in patternsCovering([
            open,
            older,
            newer,
            twin,
            late,
          ], day(12, 10)))
            each.id,
        ],
        [3, 2, 1, 9, 5],
      );
    });
  });

  group('another active pattern at the same time', () {
    test('is found where the times overlap', () {
      final all = [
        pattern(1, until: day(12, 31)),
        pattern(2, from: day(1, 1, 2027), until: day(1, 31, 2027)),
        pattern(3, active: false),
      ];
      expect(overlappingPattern(all)?.id, 1);
      expect(overlappingPattern(all, from: day(12, 31))?.id, 1);
      expect(overlappingPattern(all, from: day(1, 1, 2027))?.id, 2);
      expect(overlappingPattern(all, from: day(2, 1, 2027)), isNull);
      expect(
        overlappingPattern(all, from: day(2, 1, 2027), until: day(3, 1, 2027)),
        isNull,
      );
      expect(overlappingPattern(all, until: day(11, 1))?.id, 1);
      expect(overlappingPattern(all, except: 1)?.id, 2);
      expect(overlappingPattern(all, except: 1, until: day(12, 31)), isNull);
      expect(overlappingPattern([pattern(3, active: false)]), isNull);
    });
  });

  group('a pattern as the device holds it', () {
    test('is told apart from the other rows of the schedule', () {
      expect(
        scheduleRowId({'id': 4, 'name': 'A', 'cycle_length': 7}),
        'pattern:4',
      );
      expect(
        scheduleRowId({'id': 4, 'name': 'A', 'fields': <Object>[]}),
        'type:4',
      );
    });

    test('names its cycle, its time and the shifts of its days; a row '
        'without a kind is a day off', () {
      final read = ShiftPattern.fromRow({
        'id': 4,
        'user_id': 1,
        'name': 'Wechselschicht',
        'anchor_date': '2026-11-23',
        'cycle_length': 7,
        'valid_from': '2026-12-01',
        'valid_until': null,
        'is_active': 1,
        'days': [
          {
            'id': 1,
            'position': 0,
            'shift_type_id': 2,
            'field_values': {'7': '3B'},
          },
          {
            'id': 2,
            'position': 0,
            'shift_type_id': 1,
            'field_values': <String, dynamic>{},
          },
          {
            'id': 3,
            'position': 1,
            'shift_type_id': null,
            'field_values': <String, dynamic>{},
          },
          {'id': 4, 'position': 5, 'shift_type_id': 3},
        ],
      })!;
      expect(read.id, 4);
      expect(read.userId, 1);
      expect(read.name, 'Wechselschicht');
      expect(read.anchor, day(11, 23));
      expect(read.cycle, 7);
      expect(read.validFrom, day(12, 1));
      expect(read.validUntil, isNull);
      expect(read.active, isTrue);
      expect(read.days.keys, [0, 5]);
      expect([for (final shift in read.days[0]!) shift.typeId], [2, 1]);
      expect(read.days[0]!.first.values, {7: '3B'});
      expect(read.days[5]!.single.values, isEmpty);
    });

    test('is none where the row lacks what a pattern needs', () {
      Map<String, dynamic> row() => {
        'id': 4,
        'user_id': 1,
        'name': 'A',
        'anchor_date': '2026-11-23',
        'cycle_length': 7,
        'is_active': 0,
      };
      expect(ShiftPattern.fromRow(row())!.active, isFalse);
      expect(ShiftPattern.fromRow(row())!.days, isEmpty);
      expect(ShiftPattern.fromRow(row()..remove('user_id')), isNull);
      expect(ShiftPattern.fromRow(row()..['anchor_date'] = 'bald'), isNull);
      expect(ShiftPattern.fromRow(row()..remove('cycle_length')), isNull);
      expect(ShiftPattern.fromRow(row()..['name'] = 5), isNull);
      expect(
        shiftPatternsOf([
          row(),
          {'id': 1, 'display_name': 'Dev'},
          {'reminderOffsetMinutes': 30},
        ]).map((p) => p.id),
        [4],
      );
    });
  });

  group('a pattern as the person entered it', () {
    final draft = PatternDraft(
      name: ' Spätdienst ',
      anchor: day(12, 7),
      cycle: 3,
      validFrom: day(12, 1),
      active: false,
      days: {
        2: [const PatternShift(typeId: 1)],
        0: [
          const PatternShift(typeId: 2, values: {7: ' 3B ', 8: '  '}),
          const PatternShift(typeId: 1),
        ],
        // Behind the end of the cycle.
        3: [const PatternShift(typeId: 1)],
      },
    );

    test('names the pattern itself as the server takes it', () {
      expect(draft.details(), {
        'name': 'Spätdienst',
        'anchor_date': '2026-12-07',
        'cycle_length': 3,
        'valid_from': '2026-12-01',
        'valid_until': null,
        'is_active': false,
      });
    });

    test('names the shifts in the order of the cycle, without what lies '
        'behind its end and without empty values', () {
      expect(draft.dayRows(), [
        {
          'position': 0,
          'shift_type_id': 2,
          'field_values': {'7': '3B'},
        },
        {
          'position': 0,
          'shift_type_id': 1,
          'field_values': <String, dynamic>{},
        },
        {
          'position': 2,
          'shift_type_id': 1,
          'field_values': <String, dynamic>{},
        },
      ]);
    });

    test('of a pattern holds what the pattern holds', () {
      final read = ShiftPattern(
        id: 1,
        userId: 1,
        name: 'A',
        anchor: day(12, 7),
        cycle: 2,
        validUntil: day(12, 31),
        days: {
          1: [const PatternShift(typeId: 3)],
        },
      );
      final of = PatternDraft.of(read);
      expect(of.details(), {
        'name': 'A',
        'anchor_date': '2026-12-07',
        'cycle_length': 2,
        'valid_from': null,
        'valid_until': '2026-12-31',
        'is_active': true,
      });
      expect(of.dayRows().single['position'], 1);
    });
  });

  group('reading the schedule', () {
    late FakeServer server;
    late AppDatabase db;
    late AreaStore store;
    final now = DateTime.utc(2026, 12, 10, 12);

    ApiClient api() => ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );

    setUp(() {
      server = FakeServer()..clock = () => now;
      db = AppDatabase(NativeDatabase.memory());
      store = AreaStore(db);
      server
        ..addScheduleMember(1, 'Dev Admin')
        ..addScheduleMember(4, 'Kind');
    });

    tearDown(() => db.close());

    test(
      'brings the patterns of everybody with the days of their cycles',
      () async {
        final own = server.addPattern(
          1,
          'Wechselschicht',
          anchor: '2026-12-07',
          days: {
            0: [2, 1],
            1: [null],
          },
        );
        final other = server.addPattern(4, 'Schule', cycle: 2, active: false);
        await store.replace(
          scheduleArea,
          await readScheduleRows(api(), now),
          idOf: scheduleRowId,
        );
        final held = shiftPatternsOf(await store.read(scheduleArea));
        expect(
          [for (final p in held) '${p.id} ${p.userId} ${p.name}'],
          ['$own 1 Wechselschicht', '$other 4 Schule'],
        );
        expect(held.first.days.keys, [0]);
        expect([for (final s in held.first.days[0]!) s.typeId], [2, 1]);
        expect(held.last.active, isFalse);
        expect(
          server.requests,
          containsAllInOrder([
            'GET /schedule/patterns',
            'GET /schedule/patterns/$own/days',
            'GET /schedule/patterns/$other/days',
          ]),
        );
        // The days of the schedule come out of the pattern.
        final days = ownShiftDays(
          comingShiftDays(
            await store.read(scheduleArea),
            DateTime.utc(2026, 12, 10),
          ),
          1,
        );
        expect(
          [
            for (final entry in days.where(
              (e) => e.day == DateTime.utc(2026, 12, 14),
            ))
              entry.name,
          ],
          ['Frühschicht', 'Nachtschicht'],
        );
        expect(
          days.where((e) => e.day == DateTime.utc(2026, 12, 15)).single.name,
          isNull,
        );
      },
    );

    test('leaves a pattern out that was deleted between the list and its '
        'days, and gives up where the days cannot be read', () async {
      final own = server.addPattern(1, 'Wechselschicht');
      final second = server.addPattern(1, 'Zweites');
      server.refusals.add((
        method: 'GET',
        path: '/schedule/patterns/$own/days',
        status: 404,
        reason: 'schedule_pattern_not_found',
      ));
      final rows = await readScheduleRows(api(), now);
      expect(shiftPatternsOf(rows).map((p) => p.id), [second]);

      server.failures.add((
        method: 'GET',
        path: '/schedule/patterns/$own/days',
        status: 503,
      ));
      await expectLater(
        readScheduleRows(api(), now),
        throwsA(isA<ApiException>()),
      );
    });
  });
}
