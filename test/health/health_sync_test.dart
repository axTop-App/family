import 'dart:ui';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/health/health.dart';
import 'package:yuvomi_mobile/core/sync/background_sync.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// How medications and measurements reach the device and stay in line with
/// the server.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late SyncEngine engine;
  late AreaStore store;
  late DateTime now;
  late int ibu;

  setUpAll(initializeDateFormatting);

  setUp(() {
    now = DateTime.utc(2026, 11, 28, 12);
    server = FakeServer()..clock = () => now;
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    engine = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
      clock: () => now,
    )..readableModules = const {'shopping', 'tasks', 'health'};
    ibu = server.addMedication('Ibuprofen', times: [('08:00', null, 1)]);
    server
      ..addMedication('Vitamin D', by: 4, family: true)
      ..addMedication('Kind privat', by: 4)
      ..addMedication('Altes Antibiotikum', active: false)
      ..addVital('weight', '2026-11-27T07:10', 81.4, unit: 'kg')
      ..addVital('weight', '2026-07-01T07:10', 85, unit: 'kg')
      ..addVital('height', '2026-11-01T10:00', 142, by: 4, family: true)
      ..addVital('weight', '2026-11-01T10:00', 40, by: 4)
      ..healthCared.add(7);
  });

  tearDown(() => db.close());

  int reads() =>
      server.requests.where((r) => r == 'GET /health/medications').length;
  Future<List<String>> names() async => [
    for (final m in medicationsOf(await store.read(healthArea))) m.name,
  ];
  Future<List<Vital>> vitals() async => vitalsOf(await store.read(healthArea));

  test('a run reads the medications the account sees with plan and doses, '
      'those not taken at present as well, the measurements of the last '
      'ninety days and whom it cares for', () async {
    await engine.run();

    final rows = await store.read(healthArea);
    expect(await names(), ['Ibuprofen', 'Vitamin D', 'Altes Antibiotikum']);
    expect(medicationsOf(rows).last.active, isFalse);
    expect(medicationsOf(rows).first.schedules.single.hour, 8);
    expect([for (final v in await vitals()) v.value], [81.4, 142]);
    expect(caredFor(rows), {7});
    expect(server.queries['GET /health/medications'], {
      'include': 'schedules,logs',
      'logs_from': '2026-10-29',
    });
    expect(server.queries['GET /health/vitals'], {'from': '2026-08-29'});
    expect(await store.watchLoaded(healthArea).first, isTrue);
  });

  test('a dose filed in the web app shows after the next read', () async {
    await engine.run();
    server.addDoseLog(ibu, time: '08:00', day: '2026-11-28', status: 'taken');

    await engine.run(fresh: true);

    final doses = dosesOn(
      medicationsOf(await store.read(healthArea)),
      DateTime.utc(2026, 11, 28, 12),
    );
    expect(doses.single.state, DoseState.taken);
  });

  test('the health area is read again after ten minutes, or when asked '
      'for', () async {
    await engine.run();
    now = now.add(const Duration(minutes: 9));
    await engine.run();
    expect(reads(), 1);

    now = now.add(const Duration(minutes: 2));
    await engine.run();
    expect(reads(), 2);

    await engine.run(fresh: true);
    expect(reads(), 3);
  });

  test('what the server no longer names leaves the device', () async {
    await engine.run();
    server.healthMedications.removeWhere((m) => m['name'] == 'Ibuprofen');
    server.healthVitals.clear();

    await engine.run(fresh: true);

    expect(await names(), ['Vitamin D', 'Altes Antibiotikum']);
    expect(await vitals(), isEmpty);
  });

  test('an error in one of the calls keeps the whole of what the device '
      'holds and lets the run go on', () async {
    await engine.run();
    server.healthMedications.clear();
    server.failures.add((method: 'GET', path: '/health/vitals', status: 500));

    final report = await engine.run(fresh: true);

    expect(report.busy, isFalse);
    expect(await names(), ['Ibuprofen', 'Vitamin D', 'Altes Antibiotikum']);
    expect(await vitals(), hasLength(2));
  });

  test('a refusal removes the health area from the device', () async {
    await engine.run();
    server.areaAccess['health'] = 'none';

    final report = await engine.run(fresh: true);

    expect(report.forbiddenModules, contains('health'));
    expect(await store.read(healthArea), isEmpty);
    expect(await store.watchLoaded(healthArea).first, isFalse);
  });

  test('an account without the right reads nothing and keeps '
      'nothing', () async {
    await engine.run();
    engine.readableModules = const {'shopping', 'tasks'};

    await engine.run(fresh: true);

    expect(reads(), 1);
    expect(await store.read(healthArea), isEmpty);
  });

  test('a run in the background reads the health area as well', () async {
    final sessions = MemorySessionStore(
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
          modules: {'tasks': 'write', 'shopping': 'write', 'health': 'read'},
        ),
      ),
    );

    final outcome = await runBackgroundSync(
      store: sessions,
      db: db,
      notifier: FakeNotifier(),
      jobs: FakeJobs(),
      httpClient: server.client,
      clock: () => now,
      texts: () => lookupAppLocalizations(const Locale('de')),
    );

    expect(outcome, BackgroundOutcome.synced);
    expect(await names(), ['Ibuprofen', 'Vitamin D', 'Altes Antibiotikum']);
  });
}
