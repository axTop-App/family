import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/calendar/holidays.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_writer.dart';

import '../support/fake_server.dart';

/// Entering exceptions and extra shifts into the own schedule, what the
/// device holds afterwards, and what every refusal sets in motion.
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

  DateTime day(int d, [int month = 12, int year = 2026]) =>
      DateTime.utc(year, month, d);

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

  /// What the device shows for the person [user]: each day with its kind,
  /// where it comes from, its note and what its fields hold.
  Future<List<String>> held([int user = 1]) async {
    final rows = await store.read(scheduleArea);
    final own = ownShiftDays(comingShiftDays(rows, day(10)), user);
    return [
      for (final entry in own)
        [
          '${entry.day.day}.${entry.day.month}.',
          entry.name ?? 'frei',
          entry.source.name,
          ?entry.note,
          for (final value in entry.values) '${value.name}=${value.value}',
          if (entry.ownLead case final lead?) 'lead $lead',
        ].join(' '),
    ];
  }

  int count(String request) =>
      server.requests.where((r) => r == request).length;

  /// Lets what nobody waits for come to its end.
  Future<void> settle() => pumpEventQueue(times: 50);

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
    // The early shift asks for the ward.
    ward = server.addShiftField(2, 'Station');
    server
      ..addScheduleMember(1, 'Dev Admin')
      ..addScheduleMember(4, 'Kind')
      ..addShiftDay(1, '2026-12-11', type: 2)
      ..addShiftDay(1, '2026-12-12')
      ..addShiftDay(1, '2026-12-13', type: 1)
      ..addShiftDay(1, '2026-12-14', type: 2)
      ..addShiftDay(4, '2026-12-11', type: 2, source: 'override', note: 'P');
    await pull();
    server.requests.clear();
  });

  tearDown(() async {
    await settle();
    await db.close();
  });

  group('an exception', () {
    test('for one day is put in its place with everything the server asks '
        'for; the device reads the schedule and its reminders '
        'again', () async {
      final failure = await writer.setOverride(
        OverrideDraft(from: day(11), to: day(11), note: ' Arzt '),
        'k1',
      );
      await settle();

      expect(failure, isNull);
      expect(server.requests, [
        'PUT /schedule/overrides/2026-12-11',
        'GET /schedule/household-members',
        'GET /schedule/entries',
        'GET /schedule/preferences',
        'GET /schedule/shift-types',
        'GET /schedule/custom-fields',
        'GET /schedule/patterns',
      ]);
      expect(server.bodies['PUT /schedule/overrides/2026-12-11'], {
        'shift_type_id': null,
        'note': 'Arzt',
        'field_values': <String, dynamic>{},
      });
      expect(await held(), [
        '11.12. frei override Arzt',
        '12.12. frei pattern',
        '13.12. Nachtschicht pattern',
        '14.12. Frühschicht pattern',
      ]);
      expect(replanned, 1);
      expect(refreshed, 0);
    });

    test('leaves the holidays the device holds where they are and does '
        'not ask for them', () async {
      server.addHoliday('Feiertag', '2026-12-11');
      final rows = await readScheduleRows(api(), now);
      final holidays = await readScheduleHolidays(api(), now);
      await store.replace(scheduleArea, [
        ...rows,
        ...?holidays,
      ], idOf: scheduleRowId);
      server.requests.clear();

      final failure = await writer.setOverride(
        OverrideDraft(from: day(11), to: day(11), note: 'Arzt'),
        'k1',
      );
      await settle();

      expect(failure, isNull);
      expect(server.requests, isNot(contains('GET /calendar/holidays')));
      expect((await held()).first, '11.12. frei override Arzt');
      final kept = holidaysOf(await store.read(scheduleArea));
      expect(kept.single.name, 'Feiertag');
      expect(
        (await store.read(scheduleArea)).last['name'],
        'Feiertag',
        reason: 'after the rows the server just named',
      );
    });

    test('names the kind and what its fields hold; an empty value and an '
        'empty note are left out', () async {
      final failure = await writer.setOverride(
        OverrideDraft(
          from: day(12),
          to: day(12),
          typeId: 2,
          note: '  ',
          values: {ward: ' 3B ', 99: ''},
        ),
        'k1',
      );

      expect(failure, isNull);
      expect(server.bodies['PUT /schedule/overrides/2026-12-12'], {
        'shift_type_id': 2,
        'note': null,
        'field_values': {'$ward': '3B'},
      });
      expect((await held())[1], '12.12. Frühschicht override Station=3B');
    });

    test('for a day off sends no values, whatever the sheet still '
        'held', () async {
      await writer.setOverride(
        OverrideDraft(from: day(11), to: day(11), values: {ward: '3B'}),
        'k1',
      );

      expect(
        server.bodies['PUT /schedule/overrides/2026-12-11']!['field_values'],
        isEmpty,
      );
    });

    test('over the one a day has replaces it', () async {
      await writer.setOverride(
        OverrideDraft(from: day(11), to: day(11), note: 'Arzt'),
        'k1',
      );
      await writer.setOverride(
        OverrideDraft(from: day(11), to: day(11), typeId: 3),
        'k2',
      );

      expect((await held()).first, '11.12. Bereitschaft override');
    });

    test('for a span is filled in one go under the key of the try, and '
        'replaces the exceptions in it with their notes', () async {
      await writer.setOverride(
        OverrideDraft(from: day(12), to: day(12), typeId: 3, note: 'alt'),
        'k0',
      );

      final failure = await writer.setOverride(
        OverrideDraft(from: day(11), to: day(13), note: 'Urlaub'),
        'k1',
      );

      expect(failure, isNull);
      expect(server.bodies['POST /schedule/overrides/fill'], {
        'from': '2026-12-11',
        'to': '2026-12-13',
        'shift_type_id': null,
        'note': 'Urlaub',
        'field_values': <String, dynamic>{},
      });
      expect(await held(), [
        '11.12. frei override Urlaub',
        '12.12. frei override Urlaub',
        '13.12. frei override Urlaub',
        '14.12. Frühschicht pattern',
      ]);
      // Those of somebody else stay.
      expect(await held(4), ['11.12. Frühschicht override P']);
    });

    test('for a span whose answer never came is there, and the second try '
        'under the same key fills nothing twice', () async {
      server.unanswered.add((method: 'POST', path: '/schedule/overrides/fill'));
      final draft = OverrideDraft(from: day(20), to: day(21), typeId: 3);

      expect(await writer.setOverride(draft, 'k1'), ScheduleFailure.unanswered);
      // Read again: it was carried out.
      expect((await held()).skip(4), [
        '20.12. Bereitschaft override',
        '21.12. Bereitschaft override',
      ]);

      expect(await writer.setOverride(draft, 'k1'), isNull);
      expect(
        server.scheduleEntries.where((row) => row['source'] == 'override'),
        hasLength(3),
      );
    });

    test('with a kind that is deleted is refused, and the kinds are read '
        'again', () async {
      server.scheduleShiftTypes.removeWhere((type) => type['id'] == 3);

      final failure = await writer.setOverride(
        OverrideDraft(from: day(11), to: day(11), typeId: 3),
        'k1',
      );

      expect(failure, ScheduleFailure.typeGone);
      final types = shiftTypesOf(await store.read(scheduleArea));
      expect([for (final type in types) type.id], [2, 1]);
      expect((await held()).first, '11.12. Frühschicht pattern');
    });

    test('with a value for a field the kind no longer has is refused, and '
        'the kinds are read again', () async {
      (server.scheduleShiftTypes.firstWhere((t) => t['id'] == 2)['fields']
              as List)
          .clear();

      final failure = await writer.setOverride(
        OverrideDraft(
          from: day(12),
          to: day(12),
          typeId: 2,
          values: {ward: '3B'},
        ),
        'k1',
      );

      expect(failure, ScheduleFailure.invalid);
      expect(count('GET /schedule/shift-types'), 1);
      final types = shiftTypesOf(await store.read(scheduleArea));
      expect(types.firstWhere((type) => type.id == 2).fields, isEmpty);
    });

    test('whose span ends before it begins is refused', () async {
      expect(
        await writer.setOverride(
          OverrideDraft(from: day(13), to: day(11)),
          'k1',
        ),
        ScheduleFailure.reversed,
      );
    });
  });

  group('taking an exception away', () {
    setUp(() async {
      await writer.setOverride(
        OverrideDraft(from: day(11), to: day(13), note: 'Urlaub'),
        'k0',
      );
      server.requests.clear();
      replanned = 0;
    });

    test('of one day lets the pattern hold again', () async {
      expect(await writer.clearOverride(day(12), day(12)), isNull);
      await settle();

      expect(server.requests.first, 'DELETE /schedule/overrides/2026-12-12');
      expect(await held(), [
        '11.12. frei override Urlaub',
        '12.12. frei pattern',
        '13.12. frei override Urlaub',
        '14.12. Frühschicht pattern',
      ]);
      expect(replanned, 1);
    });

    test('of a span takes every exception in it, and no one of somebody '
        'else', () async {
      expect(await writer.clearOverride(day(11), day(14)), isNull);

      expect(server.requests.first, 'DELETE /schedule/overrides');
      expect(server.queries['DELETE /schedule/overrides'], {
        'from': '2026-12-11',
        'to': '2026-12-14',
      });
      expect(await held(), [
        '11.12. Frühschicht pattern',
        '12.12. frei pattern',
        '13.12. Nachtschicht pattern',
        '14.12. Frühschicht pattern',
      ]);
      expect(await held(4), ['11.12. Frühschicht override P']);
    });

    test('that is gone already counts as done, and the day is read '
        'again', () async {
      server.scheduleEntries.removeWhere(
        (row) => row['source'] == 'override' && row['date_key'] == '2026-12-12',
      );

      expect(await writer.clearOverride(day(12), day(12)), isNull);

      expect((await held())[1], '12.12. frei pattern');
    });
  });

  group('an extra shift', () {
    test('comes on top of what the day has, with its own lead and what its '
        'fields hold', () async {
      final failure = await writer.addExtra(
        ExtraDraft(
          from: day(11),
          to: day(11),
          typeId: 2,
          note: 'Vertretung',
          lead: 30,
          values: {ward: '4A'},
        ),
        'k1',
      );
      await settle();

      expect(failure, isNull);
      expect(server.bodies['POST /schedule/extras'], {
        'date_key': '2026-12-11',
        'shift_type_id': 2,
        'note': 'Vertretung',
        'reminder_offset_minutes': 30,
        'field_values': {'$ward': '4A'},
      });
      expect((await held()).take(2), [
        '11.12. Frühschicht pattern',
        '11.12. Frühschicht extra Vertretung Station=4A lead 30',
      ]);
      expect(replanned, 1);
    });

    test('without a lead of its own says so', () async {
      await writer.addExtra(
        ExtraDraft(from: day(12), to: day(12), typeId: 3),
        'k1',
      );

      final sent = server.bodies['POST /schedule/extras']!;
      expect(sent.containsKey('reminder_offset_minutes'), isTrue);
      expect(sent['reminder_offset_minutes'], isNull);
      expect(sent['note'], isNull);
    });

    test('for a span is filed on each of its days', () async {
      final failure = await writer.addExtra(
        ExtraDraft(from: day(12), to: day(14), typeId: 3, note: 'Dienst'),
        'k1',
      );

      expect(failure, isNull);
      expect(server.bodies['POST /schedule/extras/fill'], {
        'from': '2026-12-12',
        'to': '2026-12-14',
        'shift_type_id': 3,
        'note': 'Dienst',
        'reminder_offset_minutes': null,
        'field_values': <String, dynamic>{},
      });
      expect(
        (await held()).where((line) => line.contains('extra')),
        hasLength(3),
      );
    });

    test('whose answer never came is there once after the second try under '
        'the same key', () async {
      server.unanswered.add((method: 'POST', path: '/schedule/extras'));
      final draft = ExtraDraft(from: day(12), to: day(12), typeId: 3);

      expect(await writer.addExtra(draft, 'k1'), ScheduleFailure.unanswered);
      expect(await writer.addExtra(draft, 'k1'), isNull);

      expect(
        (await held()).where((line) => line.contains('extra')),
        hasLength(1),
      );
    });

    group('that is there', () {
      late int extra;

      setUp(() async {
        await writer.addExtra(
          ExtraDraft(
            from: day(11),
            to: day(11),
            typeId: 2,
            note: 'Vertretung',
            lead: 30,
            values: {ward: '4A'},
          ),
          'k0',
        );
        extra =
            server.scheduleEntries.firstWhere(
                  (row) => row['source'] == 'extra',
                )['extra_id']
                as int;
        server.requests.clear();
        replanned = 0;
      });

      test('is changed with everything it has: the day, the kind, the '
          'note, the lead, and the values of the kind it has now', () async {
        final failure = await writer.changeExtra(
          extra,
          ExtraDraft(from: day(13), to: day(13), typeId: 3, note: 'Rufdienst'),
        );
        await settle();

        expect(failure, isNull);
        expect(server.bodies['PUT /schedule/extras/$extra'], {
          'date_key': '2026-12-13',
          'shift_type_id': 3,
          'note': 'Rufdienst',
          'reminder_offset_minutes': null,
          // Sent also where it is empty: the old value goes.
          'field_values': <String, dynamic>{},
        });
        expect(await held(), [
          '11.12. Frühschicht pattern',
          '12.12. frei pattern',
          '13.12. Nachtschicht pattern',
          '13.12. Bereitschaft extra Rufdienst',
          '14.12. Frühschicht pattern',
        ]);
        expect(replanned, 1);
      });

      test('and is deleted meanwhile cannot be changed: it is said, and '
          'the device no longer shows it', () async {
        server.scheduleEntries.removeWhere((row) => row['source'] == 'extra');

        final failure = await writer.changeExtra(
          extra,
          ExtraDraft(from: day(11), to: day(11), typeId: 2),
        );

        expect(failure, ScheduleFailure.extraGone);
        expect((await held()).where((l) => l.contains('extra')), isEmpty);
      });

      test('is deleted', () async {
        expect(await writer.deleteExtra(extra), isNull);
        await settle();

        expect(server.requests.first, 'DELETE /schedule/extras/$extra');
        expect((await held()).where((l) => l.contains('extra')), isEmpty);
        expect(replanned, 1);
      });

      test('and is deleted meanwhile counts as deleted', () async {
        server.scheduleEntries.removeWhere((row) => row['source'] == 'extra');

        expect(await writer.deleteExtra(extra), isNull);
        expect((await held()).where((l) => l.contains('extra')), isEmpty);
      });
    });

    test('of somebody else is neither changed nor deleted', () async {
      server.addShiftDay(4, '2026-12-12', type: 3, source: 'extra');
      final theirs = server.scheduleEntries.last['extra_id'] as int;

      expect(
        await writer.changeExtra(
          theirs,
          ExtraDraft(from: day(12), to: day(12), typeId: 3, note: 'x'),
        ),
        ScheduleFailure.refused,
      );
      expect(await writer.deleteExtra(theirs), ScheduleFailure.refused);
      expect(server.scheduleEntries.last['note'], isNull);
    });
  });

  group('refused', () {
    final free = OverrideDraft(from: day(11), to: day(11));

    test('without a connection nothing is sent, nothing changes and '
        'nothing is read', () async {
      server.offline = true;

      expect(await writer.setOverride(free, 'k1'), ScheduleFailure.offline);
      expect(
        await writer.addExtra(
          ExtraDraft(from: day(11), to: day(11), typeId: 3),
          'k2',
        ),
        ScheduleFailure.offline,
      );
      expect(
        await writer.clearOverride(day(11), day(11)),
        ScheduleFailure.offline,
      );

      server.offline = false;
      expect((await held()).first, '11.12. Frühschicht pattern');
      expect(replanned, 0);
    });

    test('for an account that may only read the schedule: its rights are '
        'read again', () async {
      server.areaAccess['schedule'] = 'read';

      expect(await writer.setOverride(free, 'k1'), ScheduleFailure.readOnly);
      expect(await writer.deleteExtra(1), ScheduleFailure.readOnly);

      expect(rights, 2);
      expect(replanned, 0);
    });

    test('for an account without the schedule', () async {
      server.areaAccess['schedule'] = 'none';

      expect(await writer.setOverride(free, 'k1'), ScheduleFailure.noAccess);
      expect(rights, 1);
    });

    test('a sign-in that ended is passed on', () async {
      server.credential = 'other';

      expect(await writer.setOverride(free, 'k1'), ScheduleFailure.signedOut);
      expect(ended, 1);
    });

    test('a server that cannot right now leaves everything as it '
        'is', () async {
      server.failures.add((
        method: 'PUT',
        path: '/schedule/overrides/2026-12-11',
        status: 503,
      ));

      expect(await writer.setOverride(free, 'k1'), ScheduleFailure.temporary);
      expect(server.requests, ['PUT /schedule/overrides/2026-12-11']);
    });

    test('where the schedule cannot be read again after a change, the '
        'change holds and all areas are read when they can be', () async {
      server.failures.add((
        method: 'GET',
        path: '/schedule/entries',
        status: 503,
      ));

      expect(await writer.setOverride(free, 'k1'), isNull);
      await settle();

      expect(refreshed, 1);
      // What the device held stays until then.
      expect((await held()).first, '11.12. Frühschicht pattern');
    });
  });
}
