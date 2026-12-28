import 'dart:ui';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/background_sync.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/waste/waste_pickups.dart';
import 'package:yuvomi_mobile/core/waste/waste_schedules.dart';
import 'package:yuvomi_mobile/core/waste/waste_sources.dart';
import 'package:yuvomi_mobile/core/waste/waste_types.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// How the collections of the waste module reach the device and stay in
/// line with the server.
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
    )..readableModules = const {'shopping', 'tasks', 'waste'};
    server
      ..addWasteOccurrence('2026-11-29', 1, 'Gelbe Tonne')
      ..addWasteOccurrence('2026-12-01', 2, 'Papier', color: '#0A84FF')
      ..addWasteOccurrence(
        '2026-12-16',
        1,
        'Gelbe Tonne',
        movedFrom: '2026-12-15',
      );
  });

  tearDown(() => db.close());

  int reads() =>
      server.requests.where((r) => r.startsWith('GET /waste/occ')).length;
  Future<List<String>> held() async => [
    for (final row in await store.read(wasteArea)) row['key'] as String,
  ];

  group('the server', () {
    test('lists the collections of the days asked for, by day and '
        'kind', () async {
      server.addWasteOccurrence('2026-12-01', 1, 'Gelbe Tonne');
      final answer = await api().get(
        '/waste/occurrences',
        query: {'from': '2026-11-30', 'to': '2026-12-10'},
      ) as Map;
      expect(
        [for (final row in answer['data'] as List) (row as Map)['key']],
        ['1:2026-12-01', '2:2026-12-01'],
      );
    });

    test('wants both days and no more than 731 of them, and refuses an '
        'account without the module', () async {
      server.wrongOnPurpose = true;
      Future<int?> status(Map<String, String> query) async {
        try {
          await api().get('/waste/occurrences', query: query);
          return 200;
        } on ApiException catch (e) {
          return e.statusCode;
        }
      }

      expect(await status({'from': '2026-11-30'}), 400);
      expect(await status({'from': '2026-11-30', 'to': '2028-12-01'}), 400);
      server.areaAccess['waste'] = 'none';
      expect(await status({'from': '2026-11-30', 'to': '2026-12-01'}), 403);
    });
  });

  test('a run reads the collections of the coming months', () async {
    server.addWasteOccurrence('2027-08-01', 1, 'Gelbe Tonne');

    await engine.run();

    expect(await held(), ['1:2026-11-29', '2:2026-12-01', '1:2026-12-16']);
    expect(await store.watchLoaded(wasteArea).first, isTrue);
  });

  test('a run reads the kinds of waste beside the collections, the '
      'archived ones too; one that was deleted goes', () async {
    server
      ..addWasteType(1, 'Gelbe Tonne', color: '#3B82F6', sortOrder: 2)
      ..addWasteType(2, 'Papier', sortOrder: 1)
      ..addWasteType(3, 'Glas', archived: true, sortOrder: 0)
      ..addWasteSource(4, 'Abfuhr 2027', from: '2026-11-29', to: '2027-01-20')
      ..addWasteSchedule(1, 1, anchor: '2026-11-29', weekdays: 'SU')
      ..addWasteSchedule(
        2,
        2,
        kind: 'monthly_fixed_day',
        anchor: '2026-12-01',
        monthDay: 1,
        active: false,
      );

    await engine.run();

    final rows = await store.read(wasteArea);
    expect(
      [
        for (final kind in wasteKindsOf(rows))
          '${kind.name}${kind.archived ? ' (archived)' : ''}',
      ],
      ['Glas (archived)', 'Papier', 'Gelbe Tonne'],
    );
    expect(comingPickups(rows, DateTime.utc(2026, 11, 28)), hasLength(3));
    // The calendar that was read in.
    expect(wasteSourcesOf(rows).single.name, 'Abfuhr 2027');
    // The rhythms, the paused one too.
    expect(
      [
        for (final rhythm in wasteSchedulesOf(rows))
          '${rhythm.typeId} ${rhythm.active ? 'active' : 'paused'}',
      ],
      ['1 active', '2 paused'],
    );
    // A setting for every kind that is not archived.
    expect(wasteTypesOf(rows), hasLength(2));

    server.wasteKinds.remove(3);
    await engine.run(fresh: true);

    expect(
      [for (final kind in wasteKindsOf(await store.read(wasteArea))) kind.name],
      ['Papier', 'Gelbe Tonne'],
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

  test('a new collection comes, one that was skipped goes', () async {
    await engine.run();
    server
      ..wasteOccurrences.removeWhere((row) => row['key'] == '2:2026-12-01')
      ..addWasteOccurrence('2026-12-03', 2, 'Papier');

    await engine.run(fresh: true);

    expect(await held(), ['1:2026-11-29', '2:2026-12-03', '1:2026-12-16']);
  });

  test('without a connection the last state stays', () async {
    await engine.run();
    server.offline = true;

    await expectLater(engine.run(fresh: true), throwsA(isA<ApiException>()));

    expect(await held(), hasLength(3));
  });

  test('an error of the server keeps the last state and lets the run get '
      'through', () async {
    await engine.run();
    final readAt = await db.readMeta(AreaStore.readAtKey(wasteArea));
    server
      ..areaBroken.add('waste')
      ..wasteOccurrences.clear();
    now = now.add(const Duration(minutes: 11));

    final report = await engine.run();

    expect(report.busy, isFalse);
    expect(await held(), hasLength(3));
    expect(await db.readMeta(AreaStore.readAtKey(wasteArea)), readAt);
  });

  test('a refusal takes the collections off the device and is '
      'reported', () async {
    await engine.run();
    server.areaAccess['waste'] = 'none';

    final report = await engine.run(fresh: true);

    expect(report.forbiddenModules, contains('waste'));
    expect(await held(), isEmpty);
    expect(await store.watchLoaded(wasteArea).first, isFalse);
  });

  test('an account without the right reads nothing and keeps '
      'nothing', () async {
    await engine.run();
    engine.readableModules = const {'shopping', 'tasks'};

    await engine.run(fresh: true);

    expect(reads(), 1);
    expect(await held(), isEmpty);
  });

  test('a run in the background reads the collections as well', () async {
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
          modules: {'tasks': 'write', 'shopping': 'write', 'waste': 'read'},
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
    expect(await held(), hasLength(3));
  });
}
