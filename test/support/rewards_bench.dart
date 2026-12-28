import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/rewards/reward_writer.dart';
import 'package:yuvomi_mobile/core/rewards/rewards_reader.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';

import 'fake_server.dart';

/// A device with the rewards of a household on it, and everything a test of
/// redeeming and taking back needs around it.
///
/// Ada is signed in and has 28 points, Ben has 103. The household offers
/// "Länger aufbleiben" for 20 points, "Kinoabend" for 50 and "Eis essen" for
/// 10, of which there is one unit.
class RewardsBench {
  RewardsBench() {
    server = FakeServer()..clock = () => now;
    db = AppDatabase(NativeDatabase.memory());
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    engine = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: api,
      clock: () => now,
    )..readableModules = const {'shopping', 'tasks', 'calendar', 'rewards'};
    writer = newWriter();
    server
      ..setParticipant(ada, true)
      ..setParticipant(ben, true)
      ..addBonus(ada, 28)
      ..addBonus(ben, 103);
    late = server.addReward('Länger aufbleiben', 20);
    cinema = server.addReward('Kinoabend', 50);
    ice = server.addReward('Eis essen', 10, quantity: 1);
  }

  static const ada = 1;
  static const ben = 2;

  DateTime now = DateTime.utc(2026, 11, 26, 12);
  late final FakeServer server;
  late final AppDatabase db;
  late final ApiClient api;
  late final SyncEngine engine;
  late RewardWriter writer;
  late final int late;
  late final int cinema;
  late final int ice;

  /// How often the writer asked for the rewards to be read again, for the
  /// rights to be read again, and said that the sign-in has ended.
  int refreshes = 0;
  int rightsRead = 0;
  int sessionsEnded = 0;

  /// While `false`, asking for a read counts and does nothing, so that a
  /// test sees what the device holds before any read.
  bool reading = true;

  final _running = <Future<void>>[];

  /// A writer on the same database, as after a restart of the app.
  RewardWriter newWriter() => RewardWriter(
    api: api,
    db: db,
    userId: ada,
    refresh: () {
      final run = _refresh();
      _running.add(run);
      return run;
    },
    refreshRights: () async => rightsRead++,
    sessionEnded: () async => sessionsEnded++,
  );

  Future<void> _refresh() async {
    refreshes++;
    if (reading) await read();
  }

  /// A sync somebody asked for. Like the app's, it never throws.
  Future<void> read() async {
    try {
      await engine.run(fresh: true);
    } on ApiException {
      // The status of the sync would say so.
    }
  }

  /// Waits for every read the writer set off without waiting for it.
  Future<void> settled() async {
    while (_running.isNotEmpty) {
      await _running.removeLast();
    }
  }

  void pass(Duration time) => now = now.add(time);

  Future<int?> balance([int user = ada]) async => (await (db.select(
    db.rewardStandings,
  )..where((s) => s.userId.equals(user))).getSingleOrNull())?.balance;

  Future<List<RewardRequestRow>> requests() => (db.select(
    db.rewardRequests,
  )..orderBy([(r) => OrderingTerm.asc(r.position)])).get();

  Future<RewardItemRow?> item(int id) => (db.select(
    db.rewardItems,
  )..where((i) => i.id.equals(id))).getSingleOrNull();

  Future<List<RewardEntryRow>> entries() => (db.select(
    db.rewardEntries,
  )..orderBy([(e) => OrderingTerm.desc(e.id)])).get();

  Future<String?> unsettled() => db.readMeta(rewardsUnsettledKey);

  int sent(String request) => server.requests.where((r) => r == request).length;

  /// The next answer to redeeming or taking back is this status.
  void failNext(String method, int status) => server.failures.add((
    method: method,
    path: RegExp(r'^/rewards/redemptions'),
    status: status,
  ));

  /// The next request of this kind is carried out, and its answer is lost.
  void loseAnswer(String method) => server.unanswered.add((
    method: method,
    path: RegExp(r'^/rewards/redemptions'),
  ));

  /// The next request of this kind never reaches the server.
  void loseRequest(String method) => server.dropped.add((
    method: method,
    path: RegExp(r'^/rewards/redemptions'),
  ));

  /// Ends the test: nothing the writer set off may outlive the database.
  Future<void> close() async {
    await settled();
    await db.close();
  }
}
