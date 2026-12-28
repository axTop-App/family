import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/birthdays/birthday_draft.dart';
import 'package:yuvomi_mobile/core/birthdays/birthday_writer.dart';
import 'package:yuvomi_mobile/core/birthdays/birthdays.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';

import '../support/fake_server.dart';

/// Birthdays: what the device counts from them, what the form sends, and
/// how they reach the device.
void main() {
  Map<String, dynamic> row(
    int id,
    String name,
    String born, {
    Map<String, dynamic> fields = const {},
  }) => {'id': id, 'name': name, 'birth_date': born, ...fields};

  group('counting', () {
    final today = DateTime.utc(2026, 12, 13);

    test('the next birthday, the days to it and the age, as the server '
        'counts', () {
      final oma = Birthday.of(row(1, 'Oma Grete', '1941-12-20'))!;
      expect(oma.nextBirthday(today), DateTime.utc(2026, 12, 20));
      expect(oma.daysUntil(today), 7);
      expect(oma.nextAge(today), 85);

      final today13 = Birthday.of(row(2, 'Ben', '2015-12-13'))!;
      expect(today13.daysUntil(today), 0);
      expect(today13.nextAge(today), 11);

      final past = Birthday.of(row(3, 'Ada', '1988-03-07'))!;
      expect(past.nextBirthday(today), DateTime.utc(2027, 3, 7));
      expect(past.daysUntil(today), 84);
    });

    test('the 29th of February is the 28th in a year without one, and an '
        'unknown year has no age', () {
      final leap = Birthday.of(row(1, 'Lea', '2004-02-29'))!;
      expect(leap.nextBirthday(today), DateTime.utc(2027, 2, 28));
      expect(
        leap.nextBirthday(DateTime.utc(2027, 12, 1)),
        DateTime.utc(2028, 2, 29),
      );
      final ilse = Birthday.of(
        row(2, 'Tante Ilse', '2000-03-07', fields: {'year_unknown': 1}),
      )!;
      expect(ilse.nextAge(today), isNull);
      expect(ilse.daysUntil(today), 84);
    });

    test('the name day and the order of the list', () {
      final rows = [
        row(1, 'Zora', '1990-12-20'),
        row(2, 'anton', '1990-12-20'),
        row(
          3,
          'Ilse',
          '2000-03-07',
          fields: {'name_day': '11-19', 'name_day_calendar_event_id': 9},
        ),
        {'id': 4, 'name': 'kaputt'},
      ];
      final list = birthdaysOf(rows, today);
      expect([for (final b in list) b.name], ['anton', 'Zora', 'Ilse']);
      final ilse = list.last;
      expect(ilse.nameDay, const MonthDay(11, 19));
      expect(ilse.nextNameDay(today), DateTime.utc(2027, 11, 19));
      expect(ilse.nameDayDaysUntil(today), 341);
      expect(birthdayOfEvent(rows, 9)?.id, 3);
    });
  });

  group('the reminder', () {
    test('a stored value stands on what the choice shows', () {
      expect(shownReminderOffset(null), '0');
      expect(shownReminderOffset(''), '');
      expect(shownReminderOffset('1440'), '1440');
      expect(shownReminderOffset('01440'), '1440');
      expect(shownReminderOffset('custom'), 'custom');
      expect(shownReminderOffset('20160'), '20160');
    });
  });

  group('the body', () {
    test('a new birthday sends its photo, none where it has none', () {
      final draft = BirthdayDraft(
        name: 'Oma Grete',
        birthDate: DateTime.utc(1941, 12, 20),
      );
      expect(birthdayBody(draft, null), isNot(contains('photo_data')));
      expect(
        birthdayBody(
          draft.copyWith(photo: () => 'data:image/jpeg;base64,AAAA'),
          null,
        )['photo_data'],
        'data:image/jpeg;base64,AAAA',
      );
      final kept = draft.copyWith(photo: () => 'data:image/jpeg;base64,AAAA');
      expect(birthdayBody(kept.copyWith(notes: 'Tulpen'), kept), {
        'notes': 'Tulpen',
      });
    });

    const before = BirthdayDraft(
      name: 'Oma Grete',
      birthDate: null,
      notes: 'Tulpen',
      reminderOffset: '1440',
    );

    test('a new birthday sends everything but empty notes', () {
      final draft = BirthdayDraft(
        name: ' Tante Ilse ',
        birthDate: DateTime.utc(1961, 3, 7),
        yearUnknown: true,
        nameDay: const MonthDay(11, 19),
      );
      expect(birthdayBody(draft, null), {
        'name': 'Tante Ilse',
        'birth_date': '2000-03-07',
        'year_unknown': true,
        'name_day': '11-19',
        'reminder_offset': '1440',
        'reminder_custom_amount': 1,
        'reminder_custom_unit': 'days',
      });
    });

    test('a change sends only what changed', () {
      final held = before.copyWith(birthDate: DateTime.utc(1941, 12, 20));
      expect(birthdayBody(held, held), isEmpty);
      expect(birthdayBody(held.copyWith(notes: 'Rosen'), held), {
        'notes': 'Rosen',
      });
      expect(birthdayBody(held.copyWith(yearUnknown: true), held), {
        'birth_date': '2000-12-20',
        'year_unknown': true,
      });
      expect(
        birthdayBody(held.copyWith(nameDay: () => const MonthDay(5, 1)), held),
        {'name_day': '05-01'},
      );
      final named = held.copyWith(nameDay: () => const MonthDay(5, 1));
      expect(birthdayBody(held, named), {'name_day': null});
      expect(
        birthdayBody(
          held.copyWith(
            reminderOffset: 'custom',
            reminderAmount: '3',
            reminderUnit: 'weeks',
          ),
          held,
        ),
        {
          'reminder_offset': 'custom',
          'reminder_custom_amount': 3,
          'reminder_custom_unit': 'weeks',
        },
      );
    });

    test('an invalid number of a reminder of its own stops the form; under '
        'a preset it is left out', () {
      final custom = before.copyWith(
        reminderOffset: 'custom',
        reminderAmount: '0',
      );
      expect(custom.amountInvalid, isTrue);
      final preset = custom.copyWith(reminderOffset: '0');
      expect(preset.amountInvalid, isFalse);
      expect(preset.reminderFields, {'reminder_offset': '0'});
    });
  });

  group('on the server', () {
    late FakeServer server;
    late AppDatabase db;
    late AreaStore store;
    late BirthdayWriter writer;
    var refreshed = 0;
    var rights = 0;

    ApiClient api() => ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );

    setUp(() {
      refreshed = rights = 0;
      server = FakeServer()..clock = () => DateTime.utc(2026, 12, 13, 12);
      db = AppDatabase(NativeDatabase.memory());
      store = AreaStore(db);
      writer = BirthdayWriter(
        api: api(),
        store: store,
        refresh: () async => refreshed++,
        refreshRights: () async => rights++,
        sessionEnded: () async {},
      );
    });

    tearDown(() => db.close());

    Future<Birthday?> held(int id) async =>
        birthdayOf(await store.read(birthdaysArea), id);

    test('a sync reads the birthdays with their own photo but without the '
        'member\'s picture, and forgets '
        'them where the household switched them off or the calendar is '
        'closed', () async {
      server.addBirthday(
        'Ada',
        '1988-12-24',
        fields: {
          'family_user_id': 1,
          'family_display_name': 'Ada',
          'family_avatar_data': 'data:image/png;base64,AAAA',
          'photo_data': 'data:image/png;base64,BBBB',
        },
      );
      final engine = SyncEngine(
        db: db,
        queue: OutboxQueue(db),
        api: api(),
        clock: () => DateTime.utc(2026, 12, 13, 12),
      )..readableModules = const {'shopping', 'tasks', 'calendar'};
      await engine.run(fresh: true);
      final rows = await store.read(birthdaysArea);
      expect(rows, hasLength(1));
      expect(rows.single['photo_data'], 'data:image/png;base64,BBBB');
      expect(rows.single.containsKey('family_avatar_data'), isFalse);
      expect(rows.single['days_until'], 11);

      server.disabledModules = ['birthdays'];
      await engine.run(fresh: true);
      expect(await store.read(birthdaysArea), isEmpty);

      server.disabledModules = [];
      await engine.run(fresh: true);
      expect(await store.read(birthdaysArea), hasLength(1));
      engine.readableModules = const {'shopping', 'tasks'};
      await engine.run(fresh: true);
      expect(await store.read(birthdaysArea), isEmpty);
    });

    test('files a new birthday and keeps the answer', () async {
      int? filed;
      final failure = await writer.create(
        BirthdayDraft(name: 'Oma Grete', birthDate: DateTime.utc(1941, 12, 20)),
        key: 'k1',
        filed: (id) => filed = id,
      );
      expect(failure, isNull);
      expect(server.bodies['POST /birthdays'], {
        'name': 'Oma Grete',
        'birth_date': '1941-12-20',
        'year_unknown': false,
        'reminder_offset': '1440',
        'reminder_custom_amount': 1,
        'reminder_custom_unit': 'days',
      });
      final kept = (await held(filed!))!;
      expect(kept.eventId, isNotNull);
      expect(kept.reminderOffset, '1440');
      expect(refreshed, 1);
    });

    test('changes only what changed, and deletes', () async {
      final id = server.addBirthday(
        'Oma Grete',
        '1941-12-20',
        fields: {'notes': 'Tulpen', 'reminder_offset': '1440'},
      );
      await store.put(
        birthdaysArea,
        '$id',
        birthdayRow(server.birthdays.single),
      );
      final before = BirthdayDraft.of((await held(id))!);
      expect(
        await writer.update(id, before.copyWith(notes: 'Rosen'), before),
        isNull,
      );
      expect(server.bodies['PUT /birthdays/$id'], {'notes': 'Rosen'});
      expect((await held(id))!.notes, 'Rosen');

      expect(
        await writer.update(id, before.copyWith(reminderOffset: ''), before),
        isNull,
      );
      expect((await held(id))!.eventId, isNull);

      expect(await writer.delete(id), isNull);
      expect(server.birthdays, isEmpty);
      expect(await held(id), isNull);
    });

    test('a refusal says why and sets in motion what it needs', () async {
      final id = server.addBirthday('Oma Grete', '1941-12-20');
      await store.put(
        birthdaysArea,
        '$id',
        birthdayRow(server.birthdays.single),
      );
      final before = BirthdayDraft.of((await held(id))!);

      server.calendar = 'read';
      expect(
        await writer.update(id, before.copyWith(notes: 'x'), before),
        BirthdayFailure.readOnly,
      );
      expect(rights, 1);

      server.calendar = 'write';
      server.birthdays.clear();
      expect(
        await writer.update(id, before.copyWith(notes: 'x'), before),
        BirthdayFailure.gone,
      );
      expect(await held(id), isNull);

      server.offline = true;
      expect(
        await writer.create(
          BirthdayDraft(name: 'Neu', birthDate: DateTime.utc(2000, 1, 1)),
          key: 'k2',
        ),
        BirthdayFailure.offline,
      );
    });
  });
}
