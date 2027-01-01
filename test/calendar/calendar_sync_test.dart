import 'dart:convert';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/calendar/holidays.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/today/day_notes.dart';

import '../support/fake_server.dart';

void main() {
  late FakeServer server;
  late AppDatabase db;
  late SyncEngine engine;
  late DateTime now;

  setUp(() {
    // A device at home, a quarter past one in Berlin.
    now = DateTime(2026, 11, 25, 13, 15);
    server = FakeServer()..clock = () => DateTime.utc(2026, 11, 25, 12, 15);
    db = AppDatabase(NativeDatabase.memory());
    engine = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
      clock: () => now,
    )..readableModules = const {'shopping', 'tasks', 'calendar'};
  });

  tearDown(() => db.close());

  Future<List<CalendarEventRow>> held() =>
      (db.select(db.calendarEvents)..orderBy([
            (e) => OrderingTerm.asc(e.startsAt),
            (e) => OrderingTerm.asc(e.eventId),
          ]))
          .get();
  Future<List<String>> titles() async => [
    for (final e in await held()) e.title,
  ];
  int reads(String path) =>
      server.requests.where((r) => r == 'GET $path').length;
  Future<DayNotes> notes() async =>
      DayNotes.decode(await db.readMeta(dayNotesKey));

  group('what the device needs to know before it offers a change', () {
    test('whether a single occurrence can be changed, and whether the event '
        'is written into a connected calendar', () async {
      final single = server.addEvent('Zahnarzt', '2026-11-25T11:00');
      final series = server.addOccurrence('Schwimmen', '2026-11-24T16:00');
      final birthday = server.addOccurrence(
        'Geburtstag: Oma Hilde',
        '2026-11-26',
        allDay: true,
        fields: {
          'birthday_name': 'Oma Hilde',
          'can_override_occurrence': false,
          'can_detach_occurrence': true,
        },
      );
      final mirrored = server.addEvent(
        'Bei Google',
        '2026-11-27T09:00',
        fields: {'target_google_calendar_id': 'family@group.calendar'},
      );
      final caldav = server.addEvent(
        'Bei Nextcloud',
        '2026-11-28T09:00',
        fields: {'target_caldav_account_id': 3},
      );

      await engine.run();

      final rows = {for (final e in await held()) e.eventId: e};
      expect(rows[single]!.canOverrideOccurrence, isNull);
      expect(rows[single]!.syncTarget, isFalse);
      expect(rows[series]!.canOverrideOccurrence, isTrue);
      expect(rows[series]!.syncTarget, isFalse);
      expect(rows[birthday]!.canOverrideOccurrence, isFalse);
      expect(rows[mirrored]!.syncTarget, isTrue);
      expect(rows[caldav]!.syncTarget, isTrue);
    });

    test(
      'rows the device read before it asked are written once more',
      () async {
        final single = server.addEvent('Zahnarzt', '2026-11-25T11:00');
        await engine.run();
        // As a device held it before this version.
        await db
            .update(db.calendarEvents)
            .write(const CalendarEventsCompanion(syncTarget: Value(null)));

        now = now.add(const Duration(minutes: 3));
        await engine.run();

        final row = (await held()).single;
        expect(row.eventId, single);
        expect(row.syncTarget, isFalse);
      },
    );
  });

  group('reading the appointments', () {
    test('asks for the window the device keeps, and a day more on both '
        'sides', () async {
      await engine.run();

      expect(server.queries['GET /calendar'], {
        'from': '2026-09-30',
        'to': '2027-12-01',
      });
      expect(await db.readMeta(calendarWindowKey), '2026-10-01..2027-11-30');
    });

    test('keeps a series as its occurrences, a moved one with what was '
        'changed and none for one that was taken out', () async {
      final series = server.addOccurrence(
        'Schwimmen',
        '2026-11-24T16:00',
        end: '2026-11-24T17:00',
      );
      // 8 December was taken out of the series: the server lists no row.
      final moved = server.addOccurrence(
        'Schwimmen (Halle B)',
        '2026-12-01T17:30',
        series: series,
        end: '2026-12-01T18:30',
        recurrenceId: '2026-12-01T16:00:00',
        moved: true,
      );
      server.addOccurrence(
        'Schwimmen',
        '2026-12-15T16:00',
        series: series,
        end: '2026-12-15T17:00',
      );

      await engine.run();

      expect(
        [
          for (final e in await held())
            (e.eventId, e.occurrence, e.seriesId, e.title, e.startsAt),
        ],
        [
          (
            series,
            '2026-11-24T16:00:00',
            series,
            'Schwimmen',
            '2026-11-24T16:00',
          ),
          (
            moved,
            '2026-12-01T16:00:00',
            series,
            'Schwimmen (Halle B)',
            '2026-12-01T17:30',
          ),
          (
            series,
            '2026-12-15T16:00:00',
            series,
            'Schwimmen',
            '2026-12-15T16:00',
          ),
        ],
      );
      expect((await held()).every((e) => e.recurrenceRule != null), isTrue);
    });

    test('keeps what the app shows of an appointment', () async {
      server.addEvent(
        'Elternabend',
        '2026-11-26T19:00',
        end: '2026-11-26T20:30',
        fields: {
          'description': 'Bitte Zettel mitbringen',
          'location': 'Schule, Raum 12',
          'color': '#E11D48',
          'cal_color': '#111111',
          'cal_name': 'Schule',
          'visibility': 'assigned',
          'attachment_name': 'Einladung.pdf',
          'assigned_to': 1,
          'assigned_users': [
            {
              'id': 1,
              'display_name': 'Ada',
              'color': '#FF2D55',
              'avatar_data': 'data:image/png;base64,AAAA',
            },
            {'id': 2, 'display_name': 'Ben', 'color': '#0A84FF'},
          ],
        },
      );
      server.addEvent(
        'Geburtstag: Oma Hilde',
        '2026-11-26',
        allDay: true,
        fields: {
          'birthday_name': 'Oma Hilde',
          'birthday_date': '1950-11-26',
          'birthday_event_kind': 'birthday',
        },
      );

      await engine.run();

      final [birthday, evening] = await held();
      expect(
        (
          evening.title,
          evening.startsAt,
          evening.endsAt,
          evening.allDay,
          evening.description,
          evening.location,
          evening.color,
          evening.sourceColor,
          evening.sourceName,
          evening.visibility,
          evening.attachmentName,
          evening.occurrence,
        ),
        (
          'Elternabend',
          '2026-11-26T19:00',
          '2026-11-26T20:30',
          false,
          'Bitte Zettel mitbringen',
          'Schule, Raum 12',
          '#E11D48',
          '#111111',
          'Schule',
          'assigned',
          'Einladung.pdf',
          '',
        ),
      );
      // The people without their pictures.
      expect(jsonDecode(evening.assignees), [
        {'id': 1, 'name': 'Ada', 'color': '#FF2D55'},
        {'id': 2, 'name': 'Ben', 'color': '#0A84FF'},
      ]);
      expect(
        (
          birthday.allDay,
          birthday.birthdayName,
          birthday.birthdayDate,
          birthday.birthdayKind,
        ),
        (true, 'Oma Hilde', '1950-11-26', 'birthday'),
      );
    });

    test('does not keep an earlier event without an end that the server '
        'lists with every window', () async {
      server
        ..addEvent('Lange her', '2025-03-10T09:00')
        ..addEvent('Wandertag vor Jahren', '2024-06-01', allDay: true)
        ..addEvent('Zahnarzt', '2026-11-25T11:00');

      await engine.run();

      expect(await titles(), ['Zahnarzt']);
    });

    test('keeps an appointment a day outside the window for a device in '
        'another time zone, and none further out', () async {
      server
        ..addEvent('Am Vorabend', '2026-09-30T23:30', end: '2026-09-30T23:45')
        ..addEvent(
          'Zwei Tage davor',
          '2026-09-29T23:30',
          end: '2026-09-29T23:45',
        )
        ..addEvent('Zwei Tage davor, ohne Ende', '2026-09-29T23:30')
        ..addEvent('Am Morgen danach', '2027-12-01T00:15')
        ..addEvent('Zwei Tage danach', '2027-12-02T00:15');

      await engine.run();

      expect(await titles(), ['Am Vorabend', 'Am Morgen danach']);
    });

    test('leaves out a row it cannot place', () async {
      server
        ..addEvent('Kaputt', 'irgendwann')
        ..addEvent('Zahnarzt', '2026-11-25T11:00');

      await engine.run();

      expect(await titles(), ['Zahnarzt']);
    });

    test('takes away what was deleted elsewhere', () async {
      final kept = server.addEvent('Bleibt', '2026-11-26T08:00');
      final gone = server.addEvent('Geht', '2026-11-27T08:00');
      await engine.run();
      expect(await titles(), ['Bleibt', 'Geht']);

      server.removeEvent(gone);
      await engine.run(fresh: true);

      expect([for (final e in await held()) e.eventId], [kept]);
    });

    test('shows an appointment that was moved at its new time', () async {
      final id = server.addEvent('Zahnarzt', '2026-11-25T11:00');
      await engine.run();

      server.events.single['start_datetime'] = '2026-12-03T09:30';
      await engine.run(fresh: true);

      final row = (await held()).single;
      expect((row.eventId, row.startsAt), (id, '2026-12-03T09:30'));
    });

    test('writes nothing when the server lists the same again', () async {
      server
        ..addEvent('Zahnarzt', '2026-11-25T11:00')
        ..addOccurrence('Schwimmen', '2026-11-24T16:00');
      await engine.run();

      var changes = 0;
      final watching = db
          .tableUpdates(TableUpdateQuery.onTable(db.calendarEvents))
          .listen((_) => changes++);
      await engine.run(fresh: true);
      await pumpEventQueue();
      expect(reads('/calendar'), 2);
      expect(changes, 0);

      // And it does say so when something changed.
      server.addEvent('Neu', '2026-11-28T10:00');
      await engine.run(fresh: true);
      await pumpEventQueue();
      expect(changes, greaterThan(0));
      await watching.cancel();
    });

    test('only ever reads', () async {
      server.addEvent('Zahnarzt', '2026-11-25T11:00');
      await engine.run();
      await engine.run(fresh: true);

      expect(
        server.requests.where(
          (r) => r.contains('/calendar') && !r.startsWith('GET '),
        ),
        isEmpty,
      );
    });
  });

  group('how often appointments are read', () {
    test('not again within two minutes', () async {
      await engine.run();
      now = now.add(const Duration(seconds: 30));
      await engine.run();
      now = now.add(const Duration(seconds: 80));
      await engine.run();

      expect(reads('/calendar'), 1);
    });

    test('again once two minutes have passed', () async {
      await engine.run();
      now = now.add(const Duration(minutes: 3));
      await engine.run();

      expect(reads('/calendar'), 2);
    });

    test('at once for somebody who asks', () async {
      await engine.run();
      now = now.add(const Duration(seconds: 5));
      await engine.run(fresh: true);

      expect(reads('/calendar'), 2);
    });

    test('at once when a new month moved the window on', () async {
      now = DateTime(2026, 11, 30, 23, 59, 30);
      await engine.run();
      expect(await db.readMeta(calendarWindowKey), '2026-10-01..2027-11-30');

      now = DateTime(2026, 12, 1, 0, 0, 20);
      await engine.run();

      expect(reads('/calendar'), 2);
      expect(server.queries['GET /calendar'], {
        'from': '2026-10-31',
        'to': '2028-01-01',
      });
      expect(await db.readMeta(calendarWindowKey), '2026-11-01..2027-12-31');
    });

    test('again when the clock of the device was set back', () async {
      await engine.run();
      now = now.subtract(const Duration(hours: 3));
      await engine.run();

      expect(reads('/calendar'), 2);
    });
  });

  group('the time zone of the household', () {
    test('is read for an account that may not read the tasks', () async {
      engine.readableModules = const {'calendar'};
      server.timezone = 'Europe/Lisbon';

      await engine.run();

      expect(await db.readMeta(householdTimezoneKey), 'Europe/Lisbon');
      expect(reads('/tasks'), 0);
    });
  });

  group('the right to read the calendar', () {
    test('without it nothing is asked and nothing is kept', () async {
      server.addEvent('Zahnarzt', '2026-11-25T11:00');
      await engine.run();
      expect(await held(), hasLength(1));

      engine.readableModules = const {'shopping', 'tasks'};
      server.requests.clear();
      now = now.add(const Duration(minutes: 5));
      await engine.run(fresh: true);

      expect(reads('/calendar'), 0);
      expect(await held(), isEmpty);
      expect(await db.readMeta(calendarWindowKey), isNull);
    });

    test('a refusal takes the appointments away, is reported and leaves '
        'the other areas alone', () async {
      server
        ..addEvent('Zahnarzt', '2026-11-25T11:00')
        ..addTask('Müll rausbringen');
      await engine.run();
      expect(await held(), hasLength(1));

      server
        ..calendar = 'none'
        ..addTask('Neu vom Server');
      final list = server.addList('Wocheneinkauf');
      final report = await engine.run(fresh: true);

      expect(report.forbiddenModules, {'calendar'});
      expect(await held(), isEmpty);
      expect(await db.select(db.tasks).get(), hasLength(2));
      expect((await db.select(db.shoppingLists).get()).single.serverId, list);

      // With the right back, the next run reads again without waiting.
      server.calendar = 'read';
      await engine.run();
      expect(await titles(), ['Zahnarzt']);
    });

    test('without a connection the appointments stay', () async {
      server.addEvent('Zahnarzt', '2026-11-25T11:00');
      await engine.run();

      server.offline = true;
      await expectLater(
        engine.run(fresh: true),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.network,
          ),
        ),
      );

      expect(await titles(), ['Zahnarzt']);
    });

    test('a server error fails the run and the appointments stay', () async {
      server.addEvent('Zahnarzt', '2026-11-25T11:00');
      await engine.run();

      server
        ..removeEvent(server.events.single['id'] as int)
        ..failures.add((method: 'GET', path: '/calendar', status: 500));
      await expectLater(engine.run(fresh: true), throwsA(isA<ApiException>()));

      expect(await titles(), ['Zahnarzt']);
    });
  });

  group('the holidays of the calendar', () {
    Future<List<String>> kept() async => [
      for (final h in holidaysOfStored(await db.readMeta(calendarHolidaysKey)))
        '${h.school ? 'school' : 'public'} ${h.name}',
    ];

    test('are read for the days of the appointments and kept without the '
        'number of the server', () async {
      server
        ..addHoliday(
          'Weihnachtsferien',
          '2026-12-23',
          to: '2027-01-06',
          school: true,
        )
        ..addHoliday('1. Weihnachtstag', '2026-12-25');
      await engine.run();

      expect(server.queries['GET /calendar/holidays'], {
        'from': '2026-09-30',
        'to': '2027-12-01',
      });
      expect(await kept(), [
        'school Weihnachtsferien',
        'public 1. Weihnachtstag',
      ]);
      expect(await db.readMeta(calendarHolidaysKey), isNot(contains('"id"')));
    });

    test('that cannot be read stay as they were, and the appointments count '
        'all the same', () async {
      server.addHoliday('1. Weihnachtstag', '2026-12-25');
      await engine.run();

      server
        ..addEvent('Zahnarzt', '2026-11-25T11:00')
        ..failures.add((
          method: 'GET',
          path: '/calendar/holidays',
          status: 500,
        ));
      await engine.run(fresh: true);

      expect(await titles(), ['Zahnarzt']);
      expect(await kept(), ['public 1. Weihnachtstag']);
    });

    test('are none where the server refuses them, and go with the '
        'calendar', () async {
      server.addHoliday('1. Weihnachtstag', '2026-12-25');
      await engine.run();
      expect(await kept(), hasLength(1));

      server.failures.add((
        method: 'GET',
        path: '/calendar/holidays',
        status: 403,
      ));
      await engine.run(fresh: true);
      expect(await kept(), isEmpty);

      await engine.run(fresh: true);
      expect(await kept(), hasLength(1));
      server.calendar = 'none';
      await engine.run(fresh: true);
      expect(await db.readMeta(calendarHolidaysKey), isNull);
    });
  });

  group('collections and shifts', () {
    test('are kept with their days after a run', () async {
      server
        ..addWastePickup('2026-11-25', 'Gelbe Tonne', color: '#22C55E')
        ..addWastePickup('2026-11-26', 'Papier', color: '#3B82F6')
        ..addShift(
          '2026-11-25',
          'Nachtschicht',
          start: '22:00',
          end: '06:00',
          crossesMidnight: true,
        );

      await engine.run();

      final kept = await notes();
      expect(
        [for (final p in kept.pickups) (p.day, p.name, p.color)],
        [
          ('2026-11-25', 'Gelbe Tonne', '#22C55E'),
          ('2026-11-26', 'Papier', '#3B82F6'),
        ],
      );
      expect(kept.pickups.first.link, startsWith('?type='));
      final shift = kept.shifts.single;
      expect(
        (shift.day, shift.name, shift.start, shift.end, shift.crossesMidnight),
        ('2026-11-25', 'Nachtschicht', '22:00', '06:00', true),
      );
    });

    test('are read as often as the appointments', () async {
      await engine.run();
      now = now.add(const Duration(seconds: 30));
      await engine.run();
      expect(reads('/dashboard'), 1);

      await engine.run(fresh: true);
      expect(reads('/dashboard'), 2);

      now = now.add(const Duration(minutes: 3));
      await engine.run();
      expect(reads('/dashboard'), 3);
    });

    test('are read for an account without the calendar as well', () async {
      engine.readableModules = const {'shopping'};
      server.addWastePickup('2026-11-25', 'Gelbe Tonne');

      await engine.run();

      expect((await notes()).pickups.single.name, 'Gelbe Tonne');
    });

    test('a server error leaves the run and the last notes alone', () async {
      server.addWastePickup('2026-11-25', 'Gelbe Tonne');
      await engine.run();

      server
        ..wastePickups.clear()
        ..addEvent('Zahnarzt', '2026-11-25T11:00')
        ..addTask('Müll rausbringen')
        ..failures.add((
          method: 'GET',
          path: RegExp(r'^/dashboard$'),
          status: 500,
        ));
      final report = await engine.run(fresh: true);

      expect(report.busy, isFalse);
      expect(await titles(), ['Zahnarzt']);
      expect(await db.select(db.tasks).get(), hasLength(1));
      expect((await notes()).pickups.single.name, 'Gelbe Tonne');

      // The next read that is due brings them in line.
      now = now.add(const Duration(minutes: 3));
      await engine.run();
      expect((await notes()).pickups, isEmpty);
    });

    test('a credential the server no longer accepts ends the run', () async {
      server.failures.add((
        method: 'GET',
        path: RegExp(r'^/dashboard$'),
        status: 401,
      ));

      await expectLater(
        engine.run(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.unauthorized,
          ),
        ),
      );
    });

    test('are empty without the right to their module', () async {
      server
        ..addWastePickup('2026-11-25', 'Gelbe Tonne')
        ..addShift('2026-11-25', 'Frühschicht');
      await engine.run();
      expect((await notes()).pickups, hasLength(1));

      server
        ..wasteReadable = false
        ..scheduleReadable = false;
      await engine.run(fresh: true);

      expect((await notes()).pickups, isEmpty);
      expect((await notes()).shifts, isEmpty);
    });

    test('take only what is documented and readable', () {
      final read = DayNotes.fromOverview({
        'wastePickups': [
          {'date_key': '2026-11-25', 'type_name': 'Gelbe Tonne'},
          {'date_key': 'morgen', 'type_name': 'Papier'},
          {'date_key': '2026-11-26'},
          'Unsinn',
        ],
        'myShiftsToday': [
          {
            'date_key': '2026-11-25',
            'crosses_midnight': false,
            'shift_type': {'name': 'Früh', 'start_time': '06:00:00'},
          },
          {'date_key': '2026-11-25', 'shift_type': null},
        ],
        'health': {'dosesTotal': 2},
      });
      expect([for (final p in read.pickups) p.name], ['Gelbe Tonne']);
      expect(read.pickups.single.color, isNull);
      expect(
        [for (final s in read.shifts) (s.name, s.start, s.end)],
        [('Früh', '06:00', null)],
      );
      expect(DayNotes.fromOverview(null).pickups, isEmpty);
      expect(DayNotes.decode('kaputt').shifts, isEmpty);
      expect(DayNotes.decode(read.encode()).pickups.single.day, '2026-11-25');
    });
  });
}
