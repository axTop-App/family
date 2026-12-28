import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_patterns.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_writer.dart';

import '../support/fake_server.dart';

/// Filing, changing and deleting the own patterns, what the device holds
/// afterwards, and what every refusal sets in motion.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late AreaStore store;
  late ScheduleWriter writer;
  var refreshed = 0;
  var rights = 0;
  var ended = 0;
  var replanned = 0;
  late int ward;
  final now = DateTime.utc(2026, 12, 10, 12);

  ApiClient api() => ApiClient(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    httpClient: server.client,
  );

  Future<void> pull() async => store.replace(
    scheduleArea,
    await readScheduleRows(api(), now),
    idOf: scheduleRowId,
  );

  Future<List<ShiftPattern>> held() async =>
      shiftPatternsOf(await store.read(scheduleArea));

  /// The patterns the device holds, each with the shifts of its days.
  Future<List<String>> patterns() async => [
    for (final pattern in await held())
      [
        pattern.name,
        '${pattern.cycle}d',
        if (!pattern.active) 'aus',
        for (final position in pattern.days.keys.toList()..sort())
          '$position:${pattern.days[position]!.map((s) => s.typeId).join('+')}',
      ].join(' '),
  ];

  /// What the own days from the 14th to the 20th show.
  Future<List<String>> week() async => [
    for (final entry in ownShiftDays(
      comingShiftDays(
        await store.read(scheduleArea),
        DateTime.utc(2026, 12, 10),
      ),
      1,
    ))
      if (entry.day.day >= 14 && entry.day.day <= 20 && entry.day.month == 12)
        if (entry.name != null)
          [
            '${entry.day.day}.',
            entry.name,
            for (final value in entry.values) '${value.name}=${value.value}',
          ].join(' '),
  ];

  int count(String request) =>
      server.requests.where((r) => r == request).length;

  Future<void> settle() => pumpEventQueue(times: 50);

  PatternDraft late({
    int cycle = 7,
    bool active = true,
    Map<int, List<PatternShift>>? days,
  }) => PatternDraft(
    name: ' Spätdienst ',
    anchor: DateTime.utc(2026, 12, 14),
    cycle: cycle,
    active: active,
    days:
        days ??
        {
          0: [
            PatternShift(typeId: 2, values: {ward: '3B'}),
          ],
          2: [const PatternShift(typeId: 1), const PatternShift(typeId: 3)],
        },
  );

  setUp(() async {
    refreshed = rights = ended = replanned = 0;
    server = FakeServer()..clock = () => now;
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    writer = ScheduleWriter(
      api: api(),
      store: store,
      clock: () => now,
      refresh: () async => refreshed++,
      refreshRights: () async => rights++,
      sessionEnded: () async => ended++,
      replan: () async => replanned++,
    );
    ward = server.addShiftField(2, 'Station');
    server
      ..addScheduleMember(1, 'Dev Admin')
      ..addScheduleMember(4, 'Kind');
    await pull();
    server.requests.clear();
  });

  tearDown(() async {
    await settle();
    await db.close();
  });

  group('a new pattern', () {
    test(
      'is filed under the key of the try and gets the days of its '
      'cycle; the device reads the schedule and its reminders again',
      () async {
        final answer = await writer.addPattern(late(), 'key-1');
        await settle();
        expect(answer.failure, isNull);
        expect(answer.id, isNotNull);
        expect(server.bodies['POST /schedule/patterns'], {
          'name': 'Spätdienst',
          'anchor_date': '2026-12-14',
          'cycle_length': 7,
          'valid_from': null,
          'valid_until': null,
          'is_active': true,
        });
        expect(server.bodies['PUT /schedule/patterns/${answer.id}/days'], {
          'days': [
            {
              'position': 0,
              'shift_type_id': 2,
              'field_values': {'$ward': '3B'},
            },
            {
              'position': 2,
              'shift_type_id': 1,
              'field_values': <String, dynamic>{},
            },
            {
              'position': 2,
              'shift_type_id': 3,
              'field_values': <String, dynamic>{},
            },
          ],
        });
        expect(await patterns(), ['Spätdienst 7d 0:2 2:1+3']);
        expect(await week(), [
          '14. Frühschicht Station=3B',
          '16. Nachtschicht',
          '16. Bereitschaft',
        ]);
        expect(replanned, 1);
        expect(refreshed, 0);
      },
    );

    test('without shifts is filed alone', () async {
      final answer = await writer.addPattern(late(days: {}), 'key-1');
      expect(answer.failure, isNull);
      expect(server.requests.where((r) => r.startsWith('PUT')), isEmpty);
      expect(await patterns(), ['Spätdienst 7d']);
      expect(await week(), isEmpty);
    });

    test('is filed once where the answer got lost and the person tries '
        'again', () async {
      server.unanswered.add((method: 'POST', path: '/schedule/patterns'));
      final first = await writer.addPattern(late(), 'key-1');
      expect(first.failure, ScheduleFailure.unanswered);
      expect(first.id, isNull);
      // The device read again and holds the pattern without its days.
      expect(await patterns(), ['Spätdienst 7d']);

      final second = await writer.addPattern(late(), 'key-1');
      expect(second.failure, isNull);
      expect(server.schedulePatterns, hasLength(1));
      expect(second.id, server.schedulePatterns.single['id']);
      expect(await patterns(), ['Spätdienst 7d 0:2 2:1+3']);
    });

    test(
      'whose days could not be set is there, and the answer names it',
      () async {
        server.failures.add((
          method: 'PUT',
          path: RegExp(r'/schedule/patterns/\d+/days'),
          status: 503,
        ));
        final answer = await writer.addPattern(late(), 'key-1');
        expect(answer.failure, ScheduleFailure.temporary);
        expect(answer.id, server.schedulePatterns.single['id']);
        expect(await patterns(), ['Spätdienst 7d']);

        // What is left to do is a change of it: only the days go.
        server.requests.clear();
        final before = PatternDraft.of((await held()).single);
        expect(await writer.changePattern(answer.id!, before, late()), isNull);
        expect(server.requests.where((r) => !r.startsWith('GET')), [
          'PUT /schedule/patterns/${answer.id}/days',
        ]);
        expect(await patterns(), ['Spätdienst 7d 0:2 2:1+3']);
      },
    );

    test('with a kind of shift that is deleted says so and reads the '
        'schedule again', () async {
      server.scheduleShiftTypes.removeWhere((type) => type['id'] == 3);
      final answer = await writer.addPattern(late(), 'key-1');
      expect(answer.failure, ScheduleFailure.typeGone);
      expect(answer.id, isNotNull);
      expect(await patterns(), ['Spätdienst 7d']);
      expect(
        shiftTypesOf(await store.read(scheduleArea)).map((t) => t.id),
        isNot(contains(3)),
      );
    });

    test('is not filed without network, and nothing waits', () async {
      server.offline = true;
      final answer = await writer.addPattern(late(), 'key-1');
      expect(answer.failure, ScheduleFailure.offline);
      expect(answer.id, isNull);
      server.offline = false;
      await pull();
      expect(await patterns(), isEmpty);
    });
  });

  group('a pattern that is there', () {
    late int id;
    late PatternDraft before;

    setUp(() async {
      id = server.addPattern(
        1,
        'Wechselschicht',
        anchor: '2026-12-14',
        cycle: 14,
        days: {
          0: [2],
          9: [1],
        },
      );
      await pull();
      before = PatternDraft.of((await held()).single);
      server.requests.clear();
    });

    PatternDraft changed({
      String name = 'Wechselschicht',
      int cycle = 14,
      bool active = true,
      DateTime? from,
      Map<int, List<PatternShift>>? days,
    }) => PatternDraft(
      name: name,
      anchor: before.anchor,
      cycle: cycle,
      active: active,
      validFrom: from,
      days: days ?? before.days,
    );

    test('is not sent where nothing differs', () async {
      expect(await writer.changePattern(id, before, changed()), isNull);
      expect(server.requests, isEmpty);
      expect(replanned, 0);
    });

    test('is told the pattern itself alone where only that differs', () async {
      expect(
        await writer.changePattern(
          id,
          before,
          changed(name: 'Neu', from: DateTime.utc(2026, 12, 1)),
        ),
        isNull,
      );
      await settle();
      expect(server.requests.where((r) => !r.startsWith('GET')), [
        'PUT /schedule/patterns/$id',
      ]);
      expect(server.bodies['PUT /schedule/patterns/$id'], {
        'name': 'Neu',
        'anchor_date': '2026-12-14',
        'cycle_length': 14,
        'valid_from': '2026-12-01',
        'valid_until': null,
        'is_active': true,
      });
      expect(await patterns(), ['Neu 14d 0:2 9:1']);
      expect(replanned, 1);
    });

    test('is told its days alone where only they differ', () async {
      expect(
        await writer.changePattern(
          id,
          before,
          changed(
            days: {
              0: [const PatternShift(typeId: 3)],
            },
          ),
        ),
        isNull,
      );
      expect(server.requests.where((r) => !r.startsWith('GET')), [
        'PUT /schedule/patterns/$id/days',
      ]);
      expect(await patterns(), ['Wechselschicht 14d 0:3']);
      expect(await week(), ['14. Bereitschaft']);
    });

    test('that grows is told its length first and its days then', () async {
      expect(
        await writer.changePattern(
          id,
          before,
          changed(
            cycle: 21,
            days: {
              ...before.days,
              20: [const PatternShift(typeId: 3)],
            },
          ),
        ),
        isNull,
      );
      expect(server.requests.where((r) => !r.startsWith('GET')), [
        'PUT /schedule/patterns/$id',
        'PUT /schedule/patterns/$id/days',
      ]);
      expect(await patterns(), ['Wechselschicht 21d 0:2 9:1 20:3']);
    });

    test('that gets shorter is told its days first, without those behind '
        'the new end, and its length then', () async {
      expect(await writer.changePattern(id, before, changed(cycle: 7)), isNull);
      expect(server.requests.where((r) => !r.startsWith('GET')), [
        'PUT /schedule/patterns/$id/days',
        'PUT /schedule/patterns/$id',
      ]);
      expect(await patterns(), ['Wechselschicht 7d 0:2']);
    });

    test(
      'that gets shorter sends its days even where the device sees no '
      'difference: the server may hold days off behind the new end',
      () async {
        // As the web app files a day off.
        server.addPatternDay(id, 12);
        await pull();
        before = PatternDraft.of((await held()).single);
        server.requests.clear();
        final same = changed(
          cycle: 10,
          days: {
            0: [const PatternShift(typeId: 2)],
            9: [const PatternShift(typeId: 1)],
          },
        );
        expect(same.dayRows().toString(), before.dayRows().toString());
        expect(await writer.changePattern(id, before, same), isNull);
        expect(server.requests.where((r) => !r.startsWith('GET')), [
          'PUT /schedule/patterns/$id/days',
          'PUT /schedule/patterns/$id',
        ]);
        expect(await patterns(), ['Wechselschicht 10d 0:2 9:1']);
      },
    );

    test('that is switched off shows no days any more', () async {
      expect(await week(), ['14. Frühschicht']);
      expect(
        await writer.changePattern(id, before, changed(active: false)),
        isNull,
      );
      expect(await patterns(), ['Wechselschicht 14d aus 0:2 9:1']);
      expect(await week(), isEmpty);
    });

    test('whose second half fails keeps the first, and the device shows '
        'it', () async {
      server.failures.add((
        method: 'PUT',
        path: '/schedule/patterns/$id/days',
        status: 503,
      ));
      expect(
        await writer.changePattern(
          id,
          before,
          changed(name: 'Neu', days: const {}),
        ),
        ScheduleFailure.temporary,
      );
      expect(await patterns(), ['Neu 14d 0:2 9:1']);
    });

    test('that was deleted says so and leaves the device', () async {
      server.schedulePatterns.clear();
      expect(
        await writer.changePattern(id, before, changed(name: 'Neu')),
        ScheduleFailure.patternGone,
      );
      expect(await patterns(), isEmpty);
    });

    test('whose length the server refuses for rows behind the end says '
        'so and reads again', () async {
      server.refusals.add((
        method: 'PUT',
        path: RegExp('/schedule/patterns/$id\$'),
        status: 400,
        reason: 'schedule_cycle_length_conflict',
      ));
      server.schedulePatterns.single['name'] = 'Anders';
      expect(
        await writer.changePattern(id, before, changed(cycle: 7)),
        ScheduleFailure.cycleConflict,
      );
      expect(await patterns(), ['Anders 14d 0:2']);
    });

    test('is deleted with its days; one that is gone already counts as '
        'done', () async {
      expect(await writer.deletePattern(id), isNull);
      await settle();
      expect(server.schedulePatterns, isEmpty);
      expect(await patterns(), isEmpty);
      expect(await week(), isEmpty);
      expect(replanned, 1);

      expect(await writer.deletePattern(id), isNull);
      expect(count('DELETE /schedule/patterns/$id'), 2);
    });

    test('of somebody else is refused', () async {
      final other = server.addPattern(4, 'Schule');
      await pull();
      final theirs = PatternDraft.of(
        (await held()).firstWhere((p) => p.id == other),
      );
      expect(
        await writer.changePattern(
          other,
          theirs,
          PatternDraft(name: 'Meins', anchor: theirs.anchor, cycle: 7),
        ),
        ScheduleFailure.refused,
      );
      expect(await writer.deletePattern(other), ScheduleFailure.refused);
      expect(server.schedulePatterns.last['name'], 'Schule');
    });

    test('is not changed where the account may only read, and the device '
        'reads its rights again', () async {
      server.areaAccess['schedule'] = 'read';
      expect(
        await writer.changePattern(id, before, changed(name: 'Neu')),
        ScheduleFailure.readOnly,
      );
      expect(rights, 1);
      expect(await writer.deletePattern(id), ScheduleFailure.readOnly);
      expect(server.schedulePatterns.single['name'], 'Wechselschicht');
    });

    test('is not changed without network or sign-in', () async {
      server.offline = true;
      expect(
        await writer.changePattern(id, before, changed(name: 'Neu')),
        ScheduleFailure.offline,
      );
      expect(await writer.deletePattern(id), ScheduleFailure.offline);
      server.offline = false;
      server.failures.add((
        method: 'PUT',
        path: RegExp('/schedule/patterns/$id\$'),
        status: 401,
      ));
      expect(
        await writer.changePattern(id, before, changed(name: 'Neu')),
        ScheduleFailure.signedOut,
      );
      expect(ended, 1);
      expect(server.schedulePatterns.single['name'], 'Wechselschicht');
    });
  });

  group('the server of the tests', () {
    test('refuses what the real one refuses', () async {
      server.wrongOnPurpose = true;
      final id = server.addPattern(1, 'A', cycle: 3);
      Future<int> put(String path, Map<String, dynamic> body) async {
        try {
          await api().put(path, body: body);
          return 200;
        } on Object catch (error) {
          return (error as dynamic).statusCode as int;
        }
      }

      expect(
        await put('/schedule/patterns/$id/days', {
          'days': [
            {'position': 3, 'shift_type_id': 1},
          ],
        }),
        400,
      );
      expect(
        await put('/schedule/patterns/$id/days', {
          'days': [
            {'position': 0, 'shift_type_id': 99},
          ],
        }),
        400,
      );
      expect(
        await put('/schedule/patterns/$id/days', {
          'days': [
            {'position': 2, 'shift_type_id': null},
          ],
        }),
        200,
      );
      expect(await put('/schedule/patterns/$id', {'cycle_length': 2}), 400);
      expect(await put('/schedule/patterns/$id', {'cycle_length': 367}), 400);
      expect(
        await put('/schedule/patterns/$id', {
          'valid_from': '2027-01-02',
          'valid_until': '2027-01-01',
        }),
        400,
      );
      expect(await put('/schedule/patterns/$id', {'name': ' '}), 400);
      expect(await put('/schedule/patterns/$id', <String, dynamic>{}), 200);
      expect(await put('/schedule/patterns/99', {'name': 'B'}), 404);
      expect(server.schedulePatterns.single['name'], 'A');
      // A kind of shift a pattern uses cannot be deleted.
      server.addPatternDay(id, 0, type: 3);
      expect(await writer.deleteType(3), ScheduleFailure.typeInUse);
    });
  });
}
