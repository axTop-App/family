import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_statistics.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_writer.dart';

import '../support/fake_server.dart';

ShiftDay shift(
  int day, {
  String? name = 'Früh',
  int? type = 1,
  String? start = '06:00',
  String? end = '14:00',
  ShiftSource source = ShiftSource.pattern,
  int month = 11,
}) => ShiftDay(
  userId: 1,
  day: DateTime.utc(2026, month, day),
  source: source,
  name: name,
  typeId: name == null ? null : type,
  start: name == null ? null : start,
  end: name == null ? null : end,
);

ShiftDay free(int day) => shift(day, name: null);

/// Counting the shifts of a range, the overtime of seven days in a row,
/// the limits of a range, and reading and keeping the days of the server.
void main() {
  group('minutes of a shift', () {
    test('a shift lasts from its start to its end', () {
      expect(shiftMinutes('06:00', '14:00'), 480);
      expect(shiftMinutes('08:15', '12:45'), 270);
    });

    test('a shift that does not end after it begins runs into the next '
        'day', () {
      expect(shiftMinutes('22:00', '06:00'), 480);
      expect(shiftMinutes('08:00', '08:00'), 1440);
    });

    test('a kind without times has no minutes', () {
      expect(shiftMinutes(null, null), isNull);
      expect(shiftMinutes('06:00', null), isNull);
      expect(shiftMinutes('früh', '14:00'), isNull);
    });
  });

  group('counting', () {
    test('counts shifts and hours by kind, and the days off', () {
      final result = statisticsOf([
        for (var day = 2; day <= 10; day++) shift(day),
        free(11),
        free(12),
      ]);
      expect(result.totalCount, 9);
      expect(result.freeDays, 2);
      expect(result.totalMinutes, 72 * 60);
      expect(result.types.single.name, 'Früh');
      expect(result.types.single.count, 9);
      expect(result.isEmpty, isFalse);
    });

    test('a kind without times is counted and has no hours', () {
      final result = statisticsOf([
        shift(2, name: 'Bereitschaft', type: 3, start: null, end: null),
        shift(3, name: 'Bereitschaft', type: 3, start: null, end: null),
        shift(4),
      ]);
      expect(
        [for (final t in result.types) '${t.name} ${t.count}'],
        ['Bereitschaft 2', 'Früh 1'],
      );
      expect([for (final t in result.timed) t.name], ['Früh']);
      expect(result.totalMinutes, 480);
    });

    test('two shifts on one day both count', () {
      final result = statisticsOf([
        shift(7),
        shift(
          7,
          name: 'Nacht',
          type: 2,
          start: '22:00',
          end: '06:00',
          source: ShiftSource.extra,
        ),
      ]);
      expect(result.totalCount, 2);
      expect(result.totalMinutes, 960);
    });

    test('the most frequent kind comes first, then the name decides', () {
      final result = statisticsOf([
        for (var day = 1; day <= 5; day++) shift(day, name: 'spät', type: 4),
        for (var day = 6; day <= 14; day++) shift(day),
        for (var day = 15; day <= 19; day++) shift(day, name: 'Nacht', type: 2),
      ]);
      expect([for (final t in result.types) t.name], ['Früh', 'Nacht', 'spät']);
    });

    test('nothing in the range is empty', () {
      final result = statisticsOf(const []);
      expect(result.isEmpty, isTrue);
      expect(result.totalCount, 0);
    });
  });

  group('overtime', () {
    test('six days of eight hours in a row are eight hours over forty', () {
      expect(
        overtimeMinutes([for (var day = 2; day <= 7; day++) shift(day)], 40),
        480,
      );
    });

    test('five days a week are not over', () {
      expect(
        overtimeMinutes([
          for (final day in [2, 3, 4, 5, 6, 9, 10, 11, 12, 13]) shift(day),
        ], 40),
        0,
      );
    });

    test('the window is seven days, wherever it begins', () {
      // Thursday to Wednesday: six shifts across two calendar weeks.
      final days = [
        for (final day in [5, 6, 7, 9, 10, 11]) shift(day),
      ];
      expect(overtimeMinutes(days, 40), 480);
      // The eighth day is outside.
      expect(
        overtimeMinutes([
          for (final day in [2, 3, 4, 5, 6, 9]) shift(day),
        ], 40),
        0,
      );
    });

    test('an own number of weekly hours is what it is compared with', () {
      final days = [for (var day = 2; day <= 6; day++) shift(day)];
      expect(overtimeMinutes(days, 30), 600);
      expect(overtimeMinutes(days, 40), 0);
    });

    test('days off and kinds without times add nothing, the order does '
        'not matter', () {
      expect(
        overtimeMinutes([
          shift(7),
          free(8),
          shift(3, name: 'Bereitschaft', type: 3, start: null, end: null),
          for (var day = 2; day <= 6; day++) shift(day),
        ], 40),
        480,
      );
    });
  });

  group('ranges', () {
    test('a month runs from its first to its last day', () {
      expect(monthRange(2026, 12), (
        from: DateTime.utc(2026, 12),
        to: DateTime.utc(2026, 12, 31),
      ));
      expect(monthRange(2028, 2).to, DateTime.utc(2028, 2, 29));
    });

    test('an end before the start is reversed, more than 731 days too '
        'long', () {
      final start = DateTime.utc(2025);
      expect(rangeFault(start, start), isNull);
      expect(
        rangeFault(start, DateTime.utc(2024, 12, 31)),
        RangeFault.reversed,
      );
      expect(rangeFault(start, DateTime.utc(2027)), isNull);
      expect(rangeFault(start, DateTime.utc(2027, 1, 2)), RangeFault.tooLong);
    });
  });

  group('settings', () {
    test('an account that has set nothing has overtime marked against '
        'forty hours', () {
      final setting = overtimeSettingOf([
        {'reminderOffsetMinutes': null, 'weeklyHours': null},
      ]);
      expect(setting.weeklyHours, isNull);
      expect(setting.hours, 40);
      expect(setting.enabled, isTrue);
      expect(overtimeSettingOf(const []).hours, 40);
    });

    test('reads what the account has set', () {
      final setting = overtimeSettingOf([
        {'id': 1, 'name': 'Früh'},
        {
          'reminderOffsetMinutes': 30,
          'weeklyHours': 35,
          'overtimeEnabled': false,
        },
      ]);
      expect(setting.hours, 35);
      expect(setting.enabled, isFalse);
    });

    test('weekly hours are a whole number from 1 to 168', () {
      expect(parseWeeklyHours(' 35 '), 35);
      expect(parseWeeklyHours('1'), 1);
      expect(parseWeeklyHours('168'), 168);
      for (final text in ['0', '169', '38,5', '38.5', '', 'viel', '-3']) {
        expect(parseWeeklyHours(text), isNull, reason: text);
      }
    });
  });

  group('reading', () {
    late FakeServer server;
    late AppDatabase db;
    late AreaStore store;
    late ScheduleStatisticsReader reader;
    var rights = 0;
    var ended = 0;
    final now = DateTime.utc(2026, 12, 10, 12);
    final from = DateTime.utc(2026, 11);
    final to = DateTime.utc(2026, 11, 30);
    const entries = '/schedule/entries';

    setUp(() {
      rights = ended = 0;
      server = FakeServer()..clock = () => now;
      db = AppDatabase(NativeDatabase.memory());
      store = AreaStore(db);
      reader = ScheduleStatisticsReader(
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
        store: store,
        userId: 1,
        clock: () => now,
        refreshRights: () async => rights++,
        sessionEnded: () async => ended++,
      );
      final early = server.addShiftType('Früh', start: '06:00', end: '14:00');
      final night = server.addShiftType('Nacht', start: '22:00', end: '06:00');
      server
        ..addScheduleMember(1, 'Dev')
        ..addScheduleMember(4, 'Kind')
        ..addShiftDay(1, '2026-10-31', type: early)
        ..addShiftDay(1, '2026-11-02', type: early)
        ..addShiftDay(1, '2026-11-03', type: night)
        ..addShiftDay(1, '2026-11-04')
        ..addShiftDay(4, '2026-11-05', type: early)
        ..addShiftDay(1, '2026-11-30', type: early, source: 'extra')
        ..addShiftDay(1, '2026-12-01', type: early);
    });

    tearDown(() => db.close());

    test('reads the own days of the range and nothing else', () async {
      final answer = await reader.read(from, to);
      expect(answer.failure, isNull);
      final snapshot = answer.snapshot!;
      expect(snapshot.from, from);
      expect(snapshot.to, to);
      expect(snapshot.loadedAt, now);
      expect([
        for (final day in snapshot.days)
          '${day.day.day}. ${day.name ?? 'frei'}',
      ], unorderedEquals(['2. Früh', '3. Nacht', '4. frei', '30. Früh']));
      final result = statisticsOf(snapshot.days);
      expect(result.totalCount, 3);
      expect(result.freeDays, 1);
      expect(result.totalMinutes, 1440);
      expect(server.requests.last, 'GET $entries');
    });

    test('keeps what was read last, and a later reading replaces it', () async {
      expect(await reader.held(), isNull);
      await reader.read(from, to);
      final held = (await reader.held())!;
      expect(held.from, from);
      expect(held.days, hasLength(4));
      expect(held.loadedAt, now);

      await reader.read(DateTime.utc(2026, 12), DateTime.utc(2026, 12, 31));
      final later = (await reader.held())!;
      expect(later.from, DateTime.utc(2026, 12));
      expect(later.days, hasLength(1));
      expect(await store.read(scheduleStatisticsArea), hasLength(1));
    });

    test('reads the days of another member, and keeps them apart from the '
        'own', () async {
      await reader.read(from, to);
      final answer = await reader.read(from, to, 4);
      expect(answer.failure, isNull);
      expect(
        [
          for (final day in answer.snapshot!.days)
            '${day.day.day}. ${day.name}',
        ],
        ['5. Früh'],
      );
      expect((await reader.held(4))!.days, hasLength(1));
      expect((await reader.held())!.days, hasLength(4));
      expect(await reader.held(1), isNotNull);
      expect(await reader.held(7), isNull);
      expect(await store.read(scheduleStatisticsArea), hasLength(2));

      server.offline = true;
      final offline = await reader.read(from, to, 4);
      expect(offline.failure, ScheduleFailure.offline);
      expect((await reader.held(4))!.days.single.day.day, 5);
    });

    test('a row kept before it named the person is the own', () async {
      await store.put(scheduleStatisticsArea, scheduleStatisticsRowId, {
        'from': '2026-11-01',
        'to': '2026-11-30',
        'loaded_at': now.toIso8601String(),
        'entries': const [],
      });
      expect(await reader.held(), isNotNull);
      expect(await reader.held(4), isNull);
    });

    test('without a connection nothing is read and what is held '
        'stays', () async {
      await reader.read(from, to);
      server.offline = true;
      final answer = await reader.read(
        DateTime.utc(2026, 12),
        DateTime.utc(2026, 12, 31),
      );
      expect(answer.failure, ScheduleFailure.offline);
      expect(answer.snapshot, isNull);
      expect((await reader.held())!.from, from);
    });

    test('a server that cannot is temporary, one that does not answer '
        'unanswered', () async {
      server.failures.add((method: 'GET', path: entries, status: 503));
      expect((await reader.read(from, to)).failure, ScheduleFailure.temporary);
      server.unanswered.add((method: 'GET', path: entries));
      expect((await reader.read(from, to)).failure, ScheduleFailure.unanswered);
      expect(await reader.held(), isNull);
    });

    test('no access reads the rights again, an ended sign-in is '
        'reported', () async {
      await reader.read(from, to);
      expect(await reader.held(), isNotNull);
      server.areaAccess['schedule'] = 'none';
      expect((await reader.read(from, to)).failure, ScheduleFailure.noAccess);
      expect(rights, 1);
      // What was read while the account had the schedule goes at once.
      expect(await reader.held(), isNull);
      server
        ..areaAccess['schedule'] = 'write'
        ..credential = 'eine-andere';
      expect((await reader.read(from, to)).failure, ScheduleFailure.signedOut);
      expect(ended, 1);
    });

    test('read access is enough', () async {
      server.areaAccess['schedule'] = 'read';
      expect((await reader.read(from, to)).failure, isNull);
    });

    test('the server refuses a range that is reversed or too long', () async {
      expect((await reader.read(to, from)).failure, ScheduleFailure.reversed);
      expect(
        (await reader.read(
          DateTime.utc(2025),
          DateTime.utc(2027, 1, 2),
        )).failure,
        ScheduleFailure.invalid,
      );
    });
  });
}
