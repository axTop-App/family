import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_writer.dart';

import '../support/fake_server.dart';

/// Filing, changing and deleting the kinds of shift and the extra fields
/// of the household, what the device holds afterwards, and what every
/// refusal sets in motion.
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
  late int car;
  final now = DateTime.utc(2026, 12, 10, 12);

  const reads = [
    'GET /schedule/household-members',
    'GET /schedule/entries',
    'GET /schedule/preferences',
    'GET /schedule/shift-types',
    'GET /schedule/custom-fields',
    'GET /schedule/patterns',
  ];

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

  /// The kinds of shift the device holds, each with what it asks for.
  Future<List<String>> kinds() async => [
    for (final type in shiftTypesOf(await store.read(scheduleArea)))
      [
        type.name,
        ?type.shortCode,
        if (type.start != null) '${type.start}-${type.end}',
        ?type.color,
        'by ${type.createdBy}',
        for (final field in type.fields)
          '${field.name}${field.overlay ? '*' : ''}',
      ].join(' '),
  ];

  Future<List<String>> fields() async => [
    for (final field in customFieldsOf(await store.read(scheduleArea)))
      '${field.name} by ${field.createdBy}',
  ];

  /// What the own days show.
  Future<List<String>> days() async => [
    for (final entry in ownShiftDays(
      comingShiftDays(
        await store.read(scheduleArea),
        DateTime.utc(2026, 12, 10),
      ),
      1,
    ))
      [
        '${entry.day.day}.${entry.day.month}.',
        entry.name ?? 'frei',
        if (entry.start != null) '${entry.start}-${entry.end}',
        for (final value in entry.values) '${value.name}=${value.value}',
      ].join(' '),
  ];

  int count(String request) =>
      server.requests.where((r) => r == request).length;

  Future<void> settle() => pumpEventQueue(times: 50);

  const late = ShiftTypeDraft(
    name: ' Spätschicht ',
    shortCode: ' S ',
    start: '14:00',
    end: '22:00',
    color: '#EA580C',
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
    // The early shift asks for the ward; the car hangs nowhere and is
    // somebody else's.
    ward = server.addShiftField(2, 'Station');
    car = server.addCustomField('Fahrzeug', by: 4);
    server
      ..addScheduleMember(1, 'Dev Admin')
      ..addScheduleMember(4, 'Kind')
      ..addShiftDay(1, '2026-12-11', type: 2, values: {ward: '3B'})
      ..addShiftDay(1, '2026-12-12');
    await pull();
    server.requests.clear();
  });

  tearDown(() async {
    await settle();
    await db.close();
  });

  test('the device holds the kinds with colour, who filed them and their '
      'fields, and the extra fields of the household', () async {
    expect(await kinds(), [
      'Bereitschaft B #34C759 by 1',
      'Frühschicht F 06:00-14:00 #FF9500 by 1 Station',
      'Nachtschicht 22:00-06:00 #0A84FF by 1',
    ]);
    expect(await fields(), ['Fahrzeug by 4', 'Station by 1']);
  });

  group('a kind of shift', () {
    test('is filed under the key of the try with what the person entered; '
        'the device reads the schedule and its reminders again', () async {
      final made = await writer.addType(late, 'k1');
      await settle();

      expect(made.failure, isNull);
      expect(made.id, 4);
      expect(server.requests, ['POST /schedule/shift-types', ...reads]);
      expect(server.bodies['POST /schedule/shift-types'], {
        'name': 'Spätschicht',
        'short_code': 'S',
        'start_time': '14:00',
        'end_time': '22:00',
        'color': '#EA580C',
      });
      expect(await kinds(), contains('Spätschicht S 14:00-22:00 #EA580C by 1'));
      expect(replanned, 1);
      expect(refreshed, 0);
    });

    test('without a code and with one time only names neither', () async {
      await writer.addType(
        const ShiftTypeDraft(name: 'Rufdienst', start: '08:00'),
        'k1',
      );

      expect(server.bodies['POST /schedule/shift-types'], {
        'name': 'Rufdienst',
        'short_code': null,
        'start_time': null,
        'end_time': null,
        'color': '#0891B2',
      });
      expect(await kinds(), contains('Rufdienst #0891B2 by 1'));
    });

    test('with fields is filed and then told its fields in their order, '
        'somebody else\'s among them', () async {
      final made = await writer.addType(
        ShiftTypeDraft(
          name: 'Spätschicht',
          fields: [
            ShiftField(id: car, name: 'Fahrzeug', overlay: true),
            ShiftField(id: ward, name: 'Station'),
          ],
        ),
        'k1',
      );

      expect(made.failure, isNull);
      expect(server.requests.take(2), [
        'POST /schedule/shift-types',
        'PUT /schedule/shift-types/4/fields',
      ]);
      expect(server.bodies['PUT /schedule/shift-types/4/fields'], {
        'fields': [
          {'custom_field_id': car, 'position': 0, 'show_in_overlay': true},
          {'custom_field_id': ward, 'position': 1, 'show_in_overlay': false},
        ],
      });
      expect(
        await kinds(),
        contains('Spätschicht #0891B2 by 1 Fahrzeug* Station'),
      );
    });

    test('whose fields could not be attached is there, and changing it '
        'from what it is only attaches', () async {
      final draft = ShiftTypeDraft(
        name: 'Spätschicht',
        fields: [ShiftField(id: ward, name: 'Station')],
      );
      server.failures.add((
        method: 'PUT',
        path: '/schedule/shift-types/4/fields',
        status: 503,
      ));

      final first = await writer.addType(draft, 'k1');
      expect(first.failure, ScheduleFailure.temporary);
      expect(first.id, 4);
      // The kind shows on the device, still without its field.
      expect(await kinds(), contains('Spätschicht #0891B2 by 1'));

      server.requests.clear();
      final second = await writer.changeType(
        first.id!,
        const ShiftTypeDraft(name: 'Spätschicht'),
        draft,
      );

      expect(second, isNull);
      expect(server.requests, ['PUT /schedule/shift-types/4/fields', ...reads]);
      expect(await kinds(), contains('Spätschicht #0891B2 by 1 Station'));
      expect(
        server.scheduleShiftTypes.where((t) => t['name'] == 'Spätschicht'),
        hasLength(1),
      );
    });

    test('whose answer never came is there once after the second try under '
        'the same key', () async {
      server.unanswered.add((method: 'POST', path: '/schedule/shift-types'));

      final first = await writer.addType(late, 'k1');
      expect(first.failure, ScheduleFailure.unanswered);
      expect(first.id, isNull);

      final second = await writer.addType(late, 'k1');
      expect(second.failure, isNull);
      expect(second.id, 4);
      expect(
        server.scheduleShiftTypes.where((t) => t['name'] == 'Spätschicht'),
        hasLength(1),
      );
    });

    group('that is there', () {
      late ShiftTypeDraft early;

      setUp(() async {
        early = ShiftTypeDraft.of(
          shiftTypesOf(await store.read(scheduleArea))
              .firstWhere((type) => type.id == 2),
        );
      });

      test('and did not change sends nothing', () async {
        expect(await writer.changeType(2, early, early), isNull);
        expect(server.requests, isEmpty);
        expect(replanned, 0);
      });

      test('is changed itself, and its days show the new name and '
          'time; its symbol stays', () async {
        server.scheduleShiftTypes.firstWhere((t) => t['id'] == 2)['icon'] =
            'sun';

        final failure = await writer.changeType(
          2,
          early,
          ShiftTypeDraft(
            name: 'Früh',
            start: '05:30',
            end: '13:30',
            color: early.color,
            fields: early.fields,
          ),
        );
        await settle();

        expect(failure, isNull);
        expect(server.requests, ['PUT /schedule/shift-types/2', ...reads]);
        expect(server.bodies['PUT /schedule/shift-types/2'], {
          'name': 'Früh',
          'short_code': null,
          'start_time': '05:30',
          'end_time': '13:30',
          'color': '#FF9500',
        });
        expect(
          server.scheduleShiftTypes.firstWhere((t) => t['id'] == 2)['icon'],
          'sun',
        );
        expect(
          await kinds(),
          contains('Früh 05:30-13:30 #FF9500 by 1 Station'),
        );
        expect((await days()).first, startsWith('11.12. Früh 05:30'));
        expect(replanned, 1);
      });

      test('is told its fields alone where only they differ', () async {
        final failure = await writer.changeType(
          2,
          early,
          ShiftTypeDraft(
            name: early.name,
            shortCode: early.shortCode,
            start: early.start,
            end: early.end,
            color: early.color,
            fields: [
              ShiftField(id: car, name: 'Fahrzeug'),
              ShiftField(id: ward, name: 'Station', overlay: true),
            ],
          ),
        );

        expect(failure, isNull);
        expect(server.requests, [
          'PUT /schedule/shift-types/2/fields',
          ...reads,
        ]);
        expect(
          await kinds(),
          contains('Frühschicht F 06:00-14:00 #FF9500 by 1 Fahrzeug Station*'),
        );
      });

      test('with no field left is told so', () async {
        final failure = await writer.changeType(
          2,
          early,
          ShiftTypeDraft(
            name: early.name,
            shortCode: early.shortCode,
            start: early.start,
            end: early.end,
            color: early.color,
          ),
        );

        expect(failure, isNull);
        expect(server.bodies['PUT /schedule/shift-types/2/fields'], {
          'fields': <Object>[],
        });
        expect((await days()).first, '11.12. Frühschicht 06:00-14:00');
      });

      test('with a field that is deleted meanwhile is refused, and the '
          'schedule is read again', () async {
        final failure = await writer.changeType(
          2,
          early,
          ShiftTypeDraft(
            name: 'Früh',
            fields: [const ShiftField(id: 99, name: 'Weg')],
          ),
        );

        expect(failure, ScheduleFailure.fieldGone);
        // The kind itself went through before.
        expect(await kinds(), contains('Früh #0891B2 by 1 Station'));
        expect(count('GET /schedule/shift-types'), 1);
        expect(replanned, 0);
      });

      test('that is gone says so', () async {
        expect(
          await writer.changeType(99, early, const ShiftTypeDraft(name: 'Weg')),
          ScheduleFailure.typeGone,
        );
        expect(count('GET /schedule/shift-types'), 1);
      });

      test('that is still used stays', () async {
        expect(await writer.deleteType(2), ScheduleFailure.typeInUse);
        expect(await kinds(), hasLength(3));
      });

      test('that nothing uses is deleted; one that is gone already counts '
          'as done', () async {
        expect(await writer.deleteType(3), isNull);
        await settle();

        expect(server.requests, ['DELETE /schedule/shift-types/3', ...reads]);
        expect(await kinds(), hasLength(2));
        expect(replanned, 1);

        expect(await writer.deleteType(3), isNull);
      });

      test('of somebody else is neither changed nor deleted', () async {
        final other = server.addShiftType('Fremd', by: 4);

        expect(
          await writer.changeType(
            other,
            const ShiftTypeDraft(name: 'Fremd'),
            const ShiftTypeDraft(name: 'Meins'),
          ),
          ScheduleFailure.notCreator,
        );
        expect(await writer.deleteType(other), ScheduleFailure.notCreator);
        expect(server.scheduleShiftTypes.last['name'], 'Fremd');
        // The device learns about it.
        expect(await kinds(), contains('Fremd #0891B2 by 4'));
      });
    });
  });

  group('an extra field', () {
    test('is filed under the key of the try', () async {
      expect(await writer.addField(' Abteilung ', 'k1'), isNull);
      await settle();

      expect(server.requests, ['POST /schedule/custom-fields', ...reads]);
      expect(server.bodies['POST /schedule/custom-fields'], {
        'name': 'Abteilung',
      });
      expect(await fields(), [
        'Abteilung by 1',
        'Fahrzeug by 4',
        'Station by 1',
      ]);
    });

    test('whose answer never came is there once after the second '
        'try', () async {
      server.unanswered.add((method: 'POST', path: '/schedule/custom-fields'));

      expect(
        await writer.addField('Abteilung', 'k1'),
        ScheduleFailure.unanswered,
      );
      expect(await writer.addField('Abteilung', 'k1'), isNull);
      expect(
        server.scheduleCustomFields.where((f) => f['name'] == 'Abteilung'),
        hasLength(1),
      );
    });

    test('is renamed at the kinds and the days as well', () async {
      expect(await writer.renameField(ward, ' Abteilung '), isNull);

      expect(server.bodies['PUT /schedule/custom-fields/$ward'], {
        'name': 'Abteilung',
      });
      expect(await fields(), ['Abteilung by 1', 'Fahrzeug by 4']);
      expect(
        await kinds(),
        contains('Frühschicht F 06:00-14:00 #FF9500 by 1 Abteilung'),
      );
      expect((await days()).first, endsWith('Abteilung=3B'));
    });

    test('is deleted with what shifts hold for it; one that is gone '
        'already counts as done', () async {
      expect(await writer.deleteField(ward), isNull);

      expect(await fields(), ['Fahrzeug by 4']);
      expect(await kinds(), contains('Frühschicht F 06:00-14:00 #FF9500 by 1'));
      expect((await days()).first, '11.12. Frühschicht 06:00-14:00');

      expect(await writer.deleteField(ward), isNull);
    });

    test('of somebody else is neither renamed nor deleted', () async {
      expect(await writer.renameField(car, 'Auto'), ScheduleFailure.notCreator);
      expect(await writer.deleteField(car), ScheduleFailure.notCreator);
      expect(await fields(), contains('Fahrzeug by 4'));
    });

    test('that is gone cannot be renamed', () async {
      expect(await writer.renameField(99, 'Weg'), ScheduleFailure.fieldGone);
    });
  });

  group('refused', () {
    test('without a connection nothing is sent and nothing is '
        'read', () async {
      server.offline = true;

      expect(
        (await writer.addType(late, 'k1')).failure,
        ScheduleFailure.offline,
      );
      expect(await writer.deleteType(3), ScheduleFailure.offline);
      expect(await writer.addField('Neu', 'k2'), ScheduleFailure.offline);
      expect(await writer.deleteField(ward), ScheduleFailure.offline);

      server.offline = false;
      expect(await kinds(), hasLength(3));
      expect(replanned, 0);
    });

    test('for an account that may only read the schedule: its rights are '
        'read again', () async {
      server.areaAccess['schedule'] = 'read';

      expect(
        (await writer.addType(late, 'k1')).failure,
        ScheduleFailure.readOnly,
      );
      expect(await writer.renameField(ward, 'Neu'), ScheduleFailure.readOnly);
      expect(rights, 2);
    });

    test('for an account without the schedule', () async {
      server.areaAccess['schedule'] = 'none';

      expect(await writer.deleteType(3), ScheduleFailure.noAccess);
      expect(rights, 1);
    });

    test('a sign-in that ended is passed on', () async {
      server.credential = 'other';

      expect(await writer.addField('Neu', 'k1'), ScheduleFailure.signedOut);
      expect(ended, 1);
    });

    test('a name the server does not take leaves the person to mend '
        'it', () async {
      expect(
        (await writer.addType(const ShiftTypeDraft(name: '  '), 'k1')).failure,
        ScheduleFailure.invalid,
      );
      server.wrongOnPurpose = true;
      expect(await writer.addField('x' * 101, 'k1'), ScheduleFailure.invalid);
    });
  });
}
