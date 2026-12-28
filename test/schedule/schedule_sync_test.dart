import 'dart:ui';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/calendar/holidays.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/background_sync.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_statistics.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// How the schedule reaches the device and stays in line with the server.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late SyncEngine engine;
  late AreaStore store;
  late DateTime now;

  ApiClient api() => ApiClient(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    httpClient: server.client,
  );

  setUpAll(initializeDateFormatting);

  setUp(() {
    now = DateTime.utc(2026, 11, 28, 12);
    server = FakeServer()..clock = () => now;
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    engine = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: api(),
      clock: () => now,
    )..readableModules = const {'shopping', 'tasks', 'schedule'};
    server
      ..addScheduleMember(1, 'Dev Admin')
      ..addScheduleMember(4, 'Kind', color: '#34C759')
      ..addShiftDay(1, '2026-11-29')
      ..addShiftDay(1, '2026-11-30', type: 2)
      ..addShiftDay(1, '2026-11-29', type: 3, source: 'extra')
      ..addShiftDay(4, '2026-11-30', type: 2, source: 'override');
  });

  tearDown(() => db.close());

  int reads() => server.requests
      .where((r) => r.startsWith('GET /schedule/entries'))
      .length;
  Future<List<String>> held() async => [
    for (final row in await store.read(scheduleArea)) scheduleRowId(row)!,
  ];

  const all = [
    'member:1',
    'member:4',
    '1|2026-11-29|pattern|1',
    '1|2026-11-30|pattern|2',
    '1|2026-11-29|extra|3',
    '4|2026-11-30|override|4',
    // What the account has set for its schedule.
    'preferences',
    // The kinds of shift, by name.
    'type:3',
    'type:2',
    'type:1',
  ];

  group('the server', () {
    test('lists the days asked for per person, the extra shifts of a person '
        'after the rest', () async {
      final answer = await api().get(
        '/schedule/entries',
        query: {'from': '2026-11-29', 'to': '2026-11-29'},
      ) as Map;
      final data = answer['data'] as Map;
      expect(data['warnings'], isEmpty);
      expect(
        [for (final row in data['entries'] as List) (row as Map)['source']],
        ['pattern', 'extra'],
      );
    });

    test('wants both days and no more than 731 of them, and refuses an '
        'account without the module', () async {
      server.wrongOnPurpose = true;
      Future<int?> status(String path, [Map<String, String>? query]) async {
        try {
          await api().get(path, query: query);
          return 200;
        } on ApiException catch (e) {
          return e.statusCode;
        }
      }

      const entries = '/schedule/entries';
      expect(await status(entries, {'from': '2026-11-30'}), 400);
      expect(
        await status(entries, {'from': '2026-11-30', 'to': '2028-12-01'}),
        400,
      );
      expect(await status('/schedule/household-members'), 200);
      server.areaAccess['schedule'] = 'none';
      expect(
        await status(entries, {'from': '2026-11-30', 'to': '2026-12-01'}),
        403,
      );
      expect(await status('/schedule/household-members'), 403);
    });
  });

  test('a run reads the members and the days of the coming months', () async {
    server.addShiftDay(1, '2027-08-01', type: 2);

    await engine.run();

    expect(await held(), all);
    expect(await store.watchLoaded(scheduleArea).first, isTrue);
  });

  test('a run reads the days of the last three months as well, and none '
      'before', () async {
    server
      ..addShiftDay(1, '2026-08-27', type: 2)
      ..addShiftDay(1, '2026-08-26', type: 2);

    await engine.run();

    final rows = await store.read(scheduleArea);
    expect(
      [
        for (final day in pastOwnShiftDays(rows, DateTime.utc(2026, 11, 28), 1))
          day.day,
      ],
      isEmpty,
      reason: 'the day more that is read is not one of the page',
    );
    expect((await held()).where((id) => id.contains('2026-08')), [
      startsWith('1|2026-08-27|pattern|'),
    ]);
    expect(server.queries['GET /schedule/entries'], {
      'from': '2026-08-27',
      'to': '2027-02-28',
    });
  });

  test('a run reads the extra fields of the household, by name, after the '
      'kinds of shift', () async {
    final ward = server.addShiftField(2, 'Station');
    final car = server.addCustomField('Fahrzeug', by: 4);

    await engine.run();

    expect(await held(), [...all, 'field:$car', 'field:$ward']);
    final rows = await store.read(scheduleArea);
    expect(
      [for (final field in customFieldsOf(rows)) field.name],
      ['Fahrzeug', 'Station'],
    );
    expect(
      shiftTypesOf(rows).firstWhere((type) => type.id == 2).fields.single.id,
      ward,
    );
  });

  test('two runs within ten minutes read once, one somebody asked for '
      'reads at once', () async {
    await engine.run();
    now = now.add(const Duration(minutes: 5));
    await engine.run();
    expect(reads(), 1);

    await engine.run(fresh: true);
    expect(reads(), 2);

    now = now.add(const Duration(minutes: 11));
    await engine.run();
    expect(reads(), 3);
  });

  test('a day somebody changed comes, one that is gone goes', () async {
    await engine.run();
    server
      ..scheduleEntries.removeWhere((row) => row['source'] == 'extra')
      ..addShiftDay(1, '2026-12-02', source: 'override', note: 'Urlaub');

    await engine.run(fresh: true);

    final rows = await store.read(scheduleArea);
    expect(rows.where((row) => row['source'] == 'extra'), isEmpty);
    expect(rows.where((row) => row['note'] == 'Urlaub'), hasLength(1));
  });

  test('without a connection the last state stays', () async {
    await engine.run();
    server.offline = true;

    await expectLater(engine.run(fresh: true), throwsA(isA<ApiException>()));

    expect(await held(), all);
  });

  test('an error of the server keeps the last state and lets the run get '
      'through', () async {
    await engine.run();
    final readAt = await db.readMeta(AreaStore.readAtKey(scheduleArea));
    server
      ..areaBroken.add('schedule')
      ..scheduleEntries.clear();
    now = now.add(const Duration(minutes: 11));

    final report = await engine.run();

    expect(report.busy, isFalse);
    expect(await held(), all);
    expect(await db.readMeta(AreaStore.readAtKey(scheduleArea)), readAt);
  });

  test('a refusal takes the days off the device and is '
      'reported', () async {
    await engine.run();
    server.areaAccess['schedule'] = 'none';

    final report = await engine.run(fresh: true);

    expect(report.forbiddenModules, contains('schedule'));
    expect(await held(), isEmpty);
    expect(await store.watchLoaded(scheduleArea).first, isFalse);
  });

  test('the evaluation read last stays through a run and goes with the '
      'right', () async {
    Future<int> kept() async =>
        (await store.read(scheduleStatisticsArea)).length;
    await store.put(scheduleStatisticsArea, scheduleStatisticsRowId, {
      'from': '2026-11-01',
      'to': '2026-11-30',
      'loaded_at': '2026-11-30T12:00:00.000Z',
      'entries': <Object>[],
    });

    await engine.run(fresh: true);
    expect(await kept(), 1);

    server.areaAccess['schedule'] = 'none';
    await engine.run(fresh: true);
    expect(await kept(), 0);

    await store.put(scheduleStatisticsArea, scheduleStatisticsRowId, {
      'from': '2026-11-01',
    });
    server.areaAccess['schedule'] = 'write';
    engine.readableModules = const {'shopping', 'tasks'};
    await engine.run(fresh: true);
    expect(await kept(), 0);
  });

  test('an account without the right reads nothing and keeps '
      'nothing', () async {
    await engine.run();
    engine.readableModules = const {'shopping', 'tasks'};

    await engine.run(fresh: true);

    expect(reads(), 1);
    expect(await held(), isEmpty);
  });

  test('where the days cannot be read, the members stay as they '
      'were', () async {
    await engine.run();
    server
      ..scheduleMembers.clear()
      ..addScheduleMember(7, 'Neu')
      ..failures.add((method: 'GET', path: '/schedule/entries', status: 500));

    await engine.run(fresh: true);

    expect(await held(), all);
  });

  group('the holidays of the household', () {
    const christmas =
        'holiday:public|2026-12-25|2026-12-25|1. Weihnachtsfeiertag';
    const winter = 'holiday:school|2026-12-23|2027-01-06|Weihnachtsferien';

    setUp(() {
      server
        ..addHoliday(
          'Weihnachtsferien',
          '2026-12-23',
          to: '2027-01-06',
          school: true,
        )
        ..addHoliday('1. Weihnachtsfeiertag', '2026-12-25')
        // Outside the days the schedule reads.
        ..addHoliday('Ostermontag', '2027-03-29');
    });

    int asked() =>
        server.requests.where((r) => r == 'GET /calendar/holidays').length;
    Future<List<String>> names() async => [
      for (final holiday in holidaysOf(await store.read(scheduleArea)))
        holiday.name,
    ];

    test('the server lists what reaches into the days asked for, by first '
        'day, and wants both days', () async {
      server.wrongOnPurpose = true;
      Future<Object?> list(Map<String, String> query) async {
        try {
          final answer =
              await api().get('/calendar/holidays', query: query) as Map;
          return [
            for (final row in answer['data'] as List) (row as Map)['name'],
          ];
        } on ApiException catch (e) {
          return '${e.statusCode} ${e.reason}';
        }
      }

      expect(await list({'from': '2026-12-25', 'to': '2026-12-31'}), [
        'Weihnachtsferien',
        '1. Weihnachtsfeiertag',
      ]);
      expect(await list({'from': '2027-01-07', 'to': '2027-03-28'}), isEmpty);
      expect(await list({'from': '2026-12-25'}), '400 validation');
      expect(
        await list({'from': '25.12.2026', 'to': '2026-12-31'}),
        '400 validation',
      );
      server.calendar = 'none';
      expect(
        await list({'from': '2026-12-25', 'to': '2026-12-31'}),
        '403 module_access_denied',
      );
    });

    test('come with a run, for the days the schedule reads, after the '
        'rest and without the number of the server', () async {
      await engine.run();

      expect(await held(), [...all, winter, christmas]);
      expect(server.queries['GET /calendar/holidays'], {
        'from': '2026-08-27',
        'to': '2027-02-28',
      });
      final rows = await store.read(scheduleArea);
      expect(rows.where((row) => row['type'] == 'school').single, {
        'type': 'school',
        'start_date': '2026-12-23',
        'end_date': '2027-01-06',
        'name': 'Weihnachtsferien',
        'color': '#34C759',
      });
    });

    test('a kind the household switched off goes, a new colour '
        'comes', () async {
      await engine.run();
      server.holidays
        ..removeWhere((row) => row['type'] == 'school')
        ..first['color'] = '#0A84FF';

      await engine.run(fresh: true);

      expect(await held(), [...all, christmas]);
      expect(
        holidaysOf(await store.read(scheduleArea)).single.color,
        '#0A84FF',
      );
    });

    test('the same holidays under new numbers stay once each', () async {
      await engine.run();
      server.renumberHolidays();

      await engine.run(fresh: true);

      expect(await held(), [...all, winter, christmas]);
    });

    test('an account without the calendar reads the schedule and keeps no '
        'holidays', () async {
      await engine.run();
      server
        ..calendar = 'none'
        ..addShiftDay(1, '2026-12-02', source: 'override', note: 'Urlaub');

      final report = await engine.run(fresh: true);

      expect(report.forbiddenModules, isNot(contains('schedule')));
      expect(await names(), isEmpty);
      final rows = await store.read(scheduleArea);
      expect(rows.where((row) => row['note'] == 'Urlaub'), hasLength(1));
      expect(await store.watchLoaded(scheduleArea).first, isTrue);
    });

    test('where only the holidays cannot be read, the days are brought up '
        'to date and the holidays stay as they were', () async {
      await engine.run();
      final readAt = await db.readMeta(AreaStore.readAtKey(scheduleArea));
      server
        ..holidays.clear()
        ..addShiftDay(1, '2026-12-02', source: 'override', note: 'Urlaub')
        ..failures.add((
          method: 'GET',
          path: '/calendar/holidays',
          status: 500,
        ));
      now = now.add(const Duration(minutes: 11));

      final report = await engine.run();

      expect(report.busy, isFalse);
      expect(await names(), ['Weihnachtsferien', '1. Weihnachtsfeiertag']);
      final rows = await store.read(scheduleArea);
      expect(rows.where((row) => row['note'] == 'Urlaub'), hasLength(1));
      expect(
        await db.readMeta(AreaStore.readAtKey(scheduleArea)),
        isNot(readAt),
      );

      // The next run that reads them takes off what is gone.
      await engine.run(fresh: true);
      expect(await names(), isEmpty);
    });

    test('any other refusal keeps them as well', () async {
      await engine.run();
      server.failures.add((
        method: 'GET',
        path: '/calendar/holidays',
        status: 404,
      ));

      await engine.run(fresh: true);

      expect(await names(), ['Weihnachtsferien', '1. Weihnachtsfeiertag']);
    });

    test('where the days cannot be read, the holidays are not asked '
        'for', () async {
      await engine.run();
      server.failures.add((
        method: 'GET',
        path: '/schedule/entries',
        status: 500,
      ));

      await engine.run(fresh: true);

      expect(asked(), 1);
      expect(await held(), [...all, winter, christmas]);
    });

    test('a credential the server takes no more ends the run', () async {
      await engine.run();
      server.failures.add((
        method: 'GET',
        path: '/calendar/holidays',
        status: 401,
      ));

      await expectLater(
        engine.run(fresh: true),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.unauthorized,
          ),
        ),
      );
    });

    test('go with the right to read the schedule', () async {
      await engine.run();
      server.areaAccess['schedule'] = 'none';

      await engine.run(fresh: true);

      expect(await held(), isEmpty);
    });
  });

  test('a run in the background reads the schedule as well', () async {
    final store = MemorySessionStore(
      Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        account: const Account(
          user: SessionUser(
            id: 1,
            username: 'ada',
            displayName: 'Ada',
            avatarColor: '#FF2D55',
          ),
          modules: {'tasks': 'write', 'shopping': 'write', 'schedule': 'read'},
        ),
      ),
    );

    final outcome = await runBackgroundSync(
      store: store,
      db: db,
      notifier: FakeNotifier(),
      jobs: FakeJobs(),
      httpClient: server.client,
      clock: () => now,
      texts: () => lookupAppLocalizations(const Locale('de')),
    );

    expect(outcome, BackgroundOutcome.synced);
    expect(await held(), all);
  });
}
