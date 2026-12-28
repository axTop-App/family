import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/rewards/rewards_reader.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';

import '../support/fake_server.dart';

/// How points, rewards, requests and the history reach the device and stay
/// in line with the server.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late OutboxQueue queue;
  late SyncEngine engine;
  late TasksRepository tasks;
  late DateTime now;

  // Ada is signed in on the device, Ben is somebody else.
  const ada = 1;
  const ben = 2;

  setUp(() {
    now = DateTime.utc(2026, 11, 26, 12);
    server = FakeServer()..clock = () => now;
    db = AppDatabase(NativeDatabase.memory());
    queue = OutboxQueue(db);
    engine = SyncEngine(
      db: db,
      queue: queue,
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
      clock: () => now,
    )..readableModules = const {'shopping', 'tasks', 'calendar', 'rewards'};
    tasks = TasksRepository(db: db, queue: queue, onChanged: () {});
  });

  tearDown(() => db.close());

  void pass(Duration time) => now = now.add(time);

  int reads(String path) =>
      server.requests.where((r) => r == 'GET $path').length;
  Future<List<RewardStandingRow>> standings() => (db.select(
    db.rewardStandings,
  )..orderBy([(s) => OrderingTerm.asc(s.position)])).get();
  Future<int?> balance(int user) async => (await (db.select(
    db.rewardStandings,
  )..where((s) => s.userId.equals(user))).getSingleOrNull())?.balance;
  Future<List<RewardItemRow>> items() => (db.select(
    db.rewardItems,
  )..orderBy([(i) => OrderingTerm.asc(i.position)])).get();
  Future<List<RewardRequestRow>> requests() => (db.select(
    db.rewardRequests,
  )..orderBy([(r) => OrderingTerm.asc(r.position)])).get();
  Future<List<RewardEntryRow>> entries() => (db.select(
    db.rewardEntries,
  )..orderBy([(e) => OrderingTerm.desc(e.id)])).get();

  /// Both take part, Ada has 28 points and Ben 103, and there are rewards
  /// for 20 and 50 points.
  ({int late, int cinema}) household() {
    server
      ..setParticipant(ada, true)
      ..setParticipant(ben, true)
      ..addBonus(ada, 28)
      ..addBonus(ben, 103);
    return (
      late: server.addReward('Länger aufbleiben', 20),
      cinema: server.addReward(
        'Kinoabend',
        50,
        icon: '🎬',
        description: 'Ein Film nach Wahl',
      ),
    );
  }

  group('what the device keeps', () {
    test('the points of everybody who takes part, in the order of the '
        'server', () async {
      household();

      await engine.run();

      expect(
        [for (final s in await standings()) (s.userId, s.name, s.balance)],
        [(ben, 'Ben', 103), (ada, 'Ada', 28)],
      );
      expect((await standings()).first.color, '#0A84FF');
    });

    test('the rewards with price, icon, description and what is '
        'left', () async {
      final rewards = household();
      final ice = server.addReward('Eis essen', 10, icon: '🍦', quantity: 1);
      server
        ..decideRedemption(server.addRedemption(ben, ice), fulfill: true)
        ..addReward('Alte Prämie', 5, active: false);

      await engine.run();

      expect(
        [
          for (final i in await items())
            (i.id, i.name, i.cost, i.icon, i.description, i.remaining),
        ],
        [
          (ice, 'Eis essen', 10, '🍦', null, 0),
          (rewards.late, 'Länger aufbleiben', 20, null, null, null),
          (rewards.cinema, 'Kinoabend', 50, '🎬', 'Ein Film nach Wahl', null),
        ],
      );
    });

    test('the own requests, open ones first, and none of somebody else or '
        'for pocket money', () async {
      final rewards = household();
      final decided = server.addRedemption(ada, rewards.late);
      pass(const Duration(minutes: 1));
      server.decideRedemption(decided, fulfill: false, by: ben);
      final open = server.addRedemption(
        ada,
        rewards.late,
        note: 'Am Samstag bitte',
      );
      server
        ..addRedemption(ben, rewards.late)
        ..addRedemption(ada, rewards.late, kind: 'withdrawal');

      await engine.run();

      final held = await requests();
      expect(
        [for (final r in held) (r.id, r.status)],
        [(open, 'pending'), (decided, 'rejected')],
      );
      expect(
        (
          held.first.itemId,
          held.first.name,
          held.first.cost,
          held.first.note,
          held.first.createdAt,
          held.first.decidedAt,
        ),
        (
          rewards.late,
          'Länger aufbleiben',
          20,
          'Am Samstag bitte',
          '2026-11-26T12:01:00Z',
          null,
        ),
      );
      expect(held.last.decidedByName, 'Ben');
      expect(held.last.decidedAt, '2026-11-26T12:01:00Z');
      // The household has two open requests for rewards.
      expect(await db.readMeta(rewardsPendingCountKey), '2');
    });

    test('the latest 500 entries of the household', () async {
      household();
      for (var i = 0; i < 520; i++) {
        server.addBonus(i.isEven ? ada : ben, 1, reason: 'Nummer $i');
      }

      await engine.run();

      expect(server.queries['GET /rewards/ledger'], {'limit': '500'});
      final held = await entries();
      expect(held, hasLength(500));
      expect(held.first.id, server.ledger.last['id']);
      expect(held.first.reason, 'Nummer 519');
      expect(held.first.userName, 'Ben');
    });

    test('an entry with what the history says about it', () async {
      household();
      server.lateDecay = true;
      final task = server.addTask('Zu spät erledigt');
      server.tasks[task]!.addAll({'points': 5, 'due_date': '2026-11-24'});
      server.setTaskStatus(task, 'done', by: ada);

      await engine.run();

      final entry = (await entries()).first;
      expect(
        (
          entry.userId,
          entry.delta,
          entry.type,
          entry.reason,
          entry.taskId,
          entry.requestId,
          entry.decayDays,
          entry.basePoints,
          entry.createdAt,
        ),
        (
          ada,
          3,
          'earn',
          'Zu spät erledigt',
          task,
          null,
          2,
          5,
          '2026-11-26T12:00:00Z',
        ),
      );
    });

    test('an entry that came from a request names its text, to its member; '
        'a server that does not say leaves it open', () async {
      final rewards = household();
      server
        ..addRedemption(ada, rewards.late, note: 'Am Samstag bitte')
        ..addRedemption(ben, rewards.late, note: 'Für Ben');

      await engine.run();
      expect(
        {
          for (final e in await entries())
            if (e.requestId != null) e.userId: e.note,
        },
        {ada: 'Am Samstag bitte', ben: null},
      );

      server.ledgerNotes = false;
      pass(const Duration(minutes: 3));
      await engine.run();
      expect([for (final e in await entries()) e.note].nonNulls, isEmpty);
    });

    test('an account that does not take part keeps the others and has no '
        'row of its own', () async {
      household();
      server.setParticipant(ada, false);

      await engine.run();

      expect([for (final s in await standings()) s.userId], [ben]);
      expect(await balance(ada), isNull);
      expect(await items(), hasLength(2));
      expect(await entries(), isNotEmpty);
    });
  });

  group('keeping the rewards up to date', () {
    test('on demand they are read at once', () async {
      household();
      await engine.run();
      server.addBonus(ada, 10);

      pass(const Duration(seconds: 5));
      await engine.run(fresh: true);

      expect(reads('/rewards/overview'), 2);
      expect(await balance(ada), 38);
    });

    test('a request an admin agreed to elsewhere shows as fulfilled after '
        'the next read', () async {
      final rewards = household();
      final request = server.addRedemption(ada, rewards.late);
      await engine.run();
      expect((await requests()).single.status, 'pending');

      pass(const Duration(minutes: 3));
      server.decideRedemption(request, fulfill: true, by: ben);
      await engine.run();

      final row = (await requests()).single;
      expect(row.status, 'fulfilled');
      expect(row.decidedByName, 'Ben');
      expect(row.decidedAt, '2026-11-26T12:03:00Z');
      expect(await balance(ada), 8);
      expect(await db.readMeta(rewardsPendingCountKey), '0');
    });

    test('a bonus given elsewhere shows in the balance and in the '
        'history', () async {
      household();
      await engine.run();

      pass(const Duration(minutes: 3));
      final bonus = server.addBonus(ada, 10, reason: 'Fürs Helfen', by: ben);
      await engine.run();

      expect(await balance(ada), 38);
      final entry = (await entries()).first;
      expect(
        (entry.id, entry.delta, entry.type, entry.reason),
        (bonus, 10, 'bonus', 'Fürs Helfen'),
      );
    });

    test('an entry the server no longer keeps goes', () async {
      final rewards = household();
      final request = server.addRedemption(ada, rewards.late);
      server.decideRedemption(request, fulfill: false, by: ben);
      await engine.run();
      expect((await entries()).map((e) => e.type), contains('reversal'));
      expect(await balance(ada), 28);

      // The admin takes the rejection back.
      pass(const Duration(minutes: 3));
      server.reopenRedemption(request);
      await engine.run();

      expect((await entries()).map((e) => e.type), isNot(contains('reversal')));
      expect((await requests()).single.status, 'pending');
      expect(await balance(ada), 8);
    });

    test('a reward that was switched off, a person who no longer takes '
        'part and a request that is gone leave the device', () async {
      final rewards = household();
      final request = server.addRedemption(ada, rewards.late);
      await engine.run();
      expect(await items(), hasLength(2));
      expect(await standings(), hasLength(2));

      pass(const Duration(minutes: 3));
      server
        ..setRewardActive(rewards.cinema, false)
        ..setParticipant(ben, false)
        ..redemptions.remove(request);
      await engine.run();

      expect([for (final i in await items()) i.id], [rewards.late]);
      expect([for (final s in await standings()) s.userId], [ada]);
      expect(await requests(), isEmpty);
    });

    test('when reading them fails, the other areas are up to date and the '
        'rewards show what was read last', () async {
      household();
      await engine.run();
      final readAt = await db.readMeta(rewardsReadAtKey);
      expect(readAt, isNotNull);

      pass(const Duration(minutes: 3));
      server
        ..addBonus(ada, 10)
        ..addTask('Neue Aufgabe')
        ..addEvent('Zahnarzt', '2026-11-27T11:00')
        ..addList('Wocheneinkauf');
      server.failures.add((
        method: 'GET',
        path: RegExp(r'^/rewards/redemptions$'),
        status: 500,
      ));
      final report = await engine.run();

      // The run got through.
      expect(report.busy, isFalse);
      expect(report.forbiddenModules, isEmpty);
      expect((await db.select(db.tasks).get()).single.title, 'Neue Aufgabe');
      expect(
        (await db.select(db.calendarEvents).get()).single.title,
        'Zahnarzt',
      );
      expect(
        (await db.select(db.shoppingLists).get()).single.name,
        'Wocheneinkauf',
      );
      expect(await balance(ada), 28);
      expect(await db.readMeta(rewardsReadAtKey), readAt);

      // The next run tries again, without waiting two minutes.
      pass(const Duration(seconds: 30));
      await engine.run();
      expect(await balance(ada), 38);
      expect(await db.readMeta(rewardsReadAtKey), isNot(readAt));
    });

    test('a read somebody asked for that fails leaves the moment of the '
        'last read, so the screen can say so', () async {
      household();
      await engine.run();
      final readAt = await db.readMeta(rewardsReadAtKey);

      pass(const Duration(seconds: 20));
      server.failures.add((
        method: 'GET',
        path: RegExp(r'^/rewards/overview$'),
        status: 503,
      ));
      await engine.run(fresh: true);

      expect(await db.readMeta(rewardsReadAtKey), readAt);
      expect(await balance(ada), 28);
    });

    test('an answer that is not what the server sends is a failed read '
        'like any other', () async {
      household();
      await engine.run();
      final readAt = await db.readMeta(rewardsReadAtKey);
      server.addBonus(ada, 10);

      pass(const Duration(minutes: 3));
      server.failures.add((
        method: 'GET',
        path: RegExp(r'^/rewards/ledger$'),
        // An answer of success without the list it should carry.
        status: 200,
      ));
      final report = await engine.run();

      expect(report.busy, isFalse);
      expect(await db.readMeta(rewardsReadAtKey), readAt);
      expect(await balance(ada), 28);
    });

    test('a sign-in the server no longer accepts ends the run', () async {
      household();
      await engine.run();

      pass(const Duration(minutes: 3));
      server.failures.add((
        method: 'GET',
        path: RegExp(r'^/rewards/overview$'),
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
  });

  group('how often the rewards are read', () {
    test('two runs within two minutes read once', () async {
      household();
      await engine.run();
      pass(const Duration(seconds: 30));
      await engine.run();
      pass(const Duration(seconds: 80));
      await engine.run();

      expect(reads('/rewards/overview'), 1);
      expect(reads('/rewards/redemptions'), 1);
      expect(reads('/rewards/ledger'), 1);
    });

    test('again once two minutes have passed', () async {
      household();
      await engine.run();
      pass(const Duration(minutes: 3));
      await engine.run();

      expect(reads('/rewards/overview'), 2);
    });

    test('a read that finds nothing new writes no row', () async {
      final rewards = household();
      server.addRedemption(ada, rewards.late, note: 'Am Samstag bitte');
      await engine.run();

      var changes = 0;
      final watching = db
          .tableUpdates(
            TableUpdateQuery.onAllTables([
              db.rewardStandings,
              db.rewardItems,
              db.rewardRequests,
              db.rewardEntries,
            ]),
          )
          .listen((_) => changes++);
      pass(const Duration(seconds: 5));
      await engine.run(fresh: true);
      await pumpEventQueue();
      expect(reads('/rewards/overview'), 2);
      expect(changes, 0);

      // And it does say so when something changed.
      server.addBonus(ada, 1);
      await engine.run(fresh: true);
      await pumpEventQueue();
      expect(changes, greaterThan(0));
      await watching.cancel();
    });

    test('only ever reads', () async {
      household();
      await engine.run();
      await engine.run(fresh: true);

      expect(
        server.requests.where(
          (r) => r.contains('/rewards') && !r.startsWith('GET '),
        ),
        isEmpty,
      );
    });

    test('at once while it is open what became of a request, and that '
        'read answers the question', () async {
      household();
      await engine.run();
      await db.writeMeta(rewardsUnsettledKey, 'key-of-the-try');

      pass(const Duration(seconds: 5));
      await engine.run();

      expect(reads('/rewards/overview'), 2);
      expect(await db.readMeta(rewardsUnsettledKey), isNull);
    });

    test('a read that fails leaves the question open', () async {
      household();
      await engine.run();
      await db.writeMeta(rewardsUnsettledKey, 'key-of-the-try');

      pass(const Duration(seconds: 5));
      server.failures.add((
        method: 'GET',
        path: RegExp(r'^/rewards/overview$'),
        status: 500,
      ));
      await engine.run();

      expect(await db.readMeta(rewardsUnsettledKey), 'key-of-the-try');
    });

    test('a question that was asked anew while the answers were on their '
        'way stays open', () async {
      household();
      await engine.run();
      await db.writeMeta(rewardsUnsettledKey, 'first-try');

      pass(const Duration(seconds: 5));
      server.onRequest = (request) async {
        if (request == 'GET /rewards/ledger') {
          await db.writeMeta(rewardsUnsettledKey, 'second-try');
        }
      };
      await engine.run();

      expect(await db.readMeta(rewardsUnsettledKey), 'second-try');
    });
  });

  group('the right to read the rewards', () {
    test('without it nothing is asked and nothing is kept', () async {
      household();
      engine.readableModules = const {'shopping', 'tasks', 'calendar'};

      await engine.run(fresh: true);

      expect(server.requests.where((r) => r.contains('/rewards')), isEmpty);
      expect(await standings(), isEmpty);
      expect(await db.readMeta(rewardsReadAtKey), isNull);
    });

    test('once the account lost it, what the device held goes', () async {
      final rewards = household();
      server.addRedemption(ada, rewards.late);
      await engine.run();
      expect(await standings(), isNotEmpty);
      await db.writeMeta(rewardsUnsettledKey, 'key-of-the-try');

      engine.readableModules = const {'shopping', 'tasks', 'calendar'};
      server.requests.clear();
      pass(const Duration(minutes: 5));
      await engine.run(fresh: true);

      expect(server.requests.where((r) => r.contains('/rewards')), isEmpty);
      expect(await standings(), isEmpty);
      expect(await items(), isEmpty);
      expect(await requests(), isEmpty);
      expect(await entries(), isEmpty);
      expect(await db.readMeta(rewardsReadAtKey), isNull);
      expect(await db.readMeta(rewardsPendingCountKey), isNull);
      expect(await db.readMeta(rewardsUnsettledKey), isNull);
    });

    test('when the server refuses the read, the rewards go and the other '
        'areas are synced all the same', () async {
      final rewards = household();
      server.addRedemption(ada, rewards.late);
      await engine.run();
      expect(await requests(), hasLength(1));

      // The right was taken away in the web app; the device does not know.
      pass(const Duration(minutes: 3));
      server
        ..rewards = 'none'
        ..addTask('Neue Aufgabe')
        ..addEvent('Zahnarzt', '2026-11-27T11:00');
      final report = await engine.run();

      expect(report.forbiddenModules, {'rewards'});
      expect(await standings(), isEmpty);
      expect(await items(), isEmpty);
      expect(await requests(), isEmpty);
      expect(await entries(), isEmpty);
      expect(await db.readMeta(rewardsReadAtKey), isNull);
      expect((await db.select(db.tasks).get()).single.title, 'Neue Aufgabe');
      expect(
        (await db.select(db.calendarEvents).get()).single.title,
        'Zahnarzt',
      );
    });

    test('with read-only access everything is read', () async {
      final rewards = household();
      server
        ..addRedemption(ada, rewards.late)
        ..rewards = 'read';

      final report = await engine.run();

      expect(report.forbiddenModules, isEmpty);
      expect(await standings(), hasLength(2));
      expect(await items(), hasLength(2));
      expect(await requests(), hasLength(1));
      expect(await entries(), isNotEmpty);
    });
  });

  group('points from tasks', () {
    late int task;

    Future<int> localId() async => (await (db.select(
      db.tasks,
    )..where((t) => t.serverId.equals(task))).getSingle()).id;

    setUp(() {
      household();
      task = server.addTask('Müll rausbringen');
      server.tasks[task]!.addAll({
        'points': 7,
        'assigned_to': ada,
        'assigned_users': [
          {'id': ada},
        ],
      });
    });

    test('ticking off with a connection: balance and history show the '
        'points with the run that sends it, although the rewards were read '
        'a moment ago', () async {
      await engine.run();
      expect(await balance(ada), 28);

      pass(const Duration(seconds: 10));
      await tasks.setStatus(await localId(), TaskStatus.done);
      await engine.run();

      expect(reads('/rewards/overview'), 2);
      expect(await balance(ada), 35);
      final entry = (await entries()).first;
      expect(
        (entry.userId, entry.delta, entry.type, entry.reason, entry.taskId),
        (ada, 7, 'earn', 'Müll rausbringen', task),
      );
      expect(await db.readMeta(rewardsDueKey), isNull);
    });

    test('ticking off without a connection: the balance stays as the '
        'server named it, and shows the points after the sync that sends '
        'the change', () async {
      await engine.run();

      server.offline = true;
      pass(const Duration(seconds: 10));
      await tasks.setStatus(await localId(), TaskStatus.done);
      await expectLater(engine.run(), throwsA(isA<ApiException>()));
      expect(await balance(ada), 28);
      expect(await entries(), hasLength(2));

      server.offline = false;
      pass(const Duration(seconds: 10));
      await engine.run();

      expect(await balance(ada), 35);
      expect((await entries()).first.delta, 7);
    });

    test('reopening: the balance shows the points less after the '
        'sync', () async {
      await engine.run();
      final id = await localId();
      pass(const Duration(seconds: 10));
      await tasks.setStatus(id, TaskStatus.done);
      await engine.run();
      expect(await balance(ada), 35);

      pass(const Duration(seconds: 10));
      await tasks.setStatus(id, TaskStatus.open);
      await engine.run();

      expect(await balance(ada), 28);
      final entry = (await entries()).first;
      expect(
        (entry.delta, entry.type, entry.reason, entry.requestId),
        (-7, 'reversal', 'Müll rausbringen', null),
      );
    });

    test('nobody gets points: a person who does not take part ticks off a '
        'task that is assigned to nobody', () async {
      server
        ..setParticipant(ada, false)
        ..tasks[task]!.addAll({
          'assigned_to': null,
          'assigned_users': <Map<String, dynamic>>[],
        });
      await engine.run();
      final before = [for (final s in await standings()) (s.userId, s.balance)];

      pass(const Duration(seconds: 10));
      await tasks.setStatus(await localId(), TaskStatus.done);
      await engine.run();

      expect(server.tasks[task]!['status'], 'done');
      expect([
        for (final s in await standings()) (s.userId, s.balance),
      ], before);
      expect(await entries(), hasLength(2));
    });

    test('a run that breaks off after it sent the change still reads the '
        'points with the next one', () async {
      await engine.run();
      pass(const Duration(seconds: 10));
      await tasks.setStatus(await localId(), TaskStatus.done);
      server.failures.add((
        method: 'GET',
        path: RegExp(r'^/tasks$'),
        status: 500,
      ));
      await expectLater(engine.run(), throwsA(isA<ApiException>()));
      expect(server.tasks[task]!['status'], 'done');
      expect(await balance(ada), 28);

      pass(const Duration(seconds: 10));
      await engine.run();

      expect(await balance(ada), 35);
    });

    test('a change of anything but the status does not ask for the '
        'rewards', () async {
      await engine.run();
      final row = await (db.select(
        db.tasks,
      )..where((t) => t.serverId.equals(task))).getSingle();

      pass(const Duration(seconds: 10));
      await tasks.updateTask(
        row,
        TaskDraft(
          title: 'Altpapier',
          category: row.category,
          priority: row.priority,
          assigneeIds: decodeIds(row.assigneeIds),
          points: row.points,
        ),
      );
      await engine.run();

      expect(server.tasks[task]!['title'], 'Altpapier');
      expect(server.tasks[task]!['points'], 7);
      expect(server.bodies['PUT /tasks/$task'], {'title': 'Altpapier'});
      expect(reads('/rewards/overview'), 1);
    });
  });

  group('what the household has set', () {
    test('whether somebody has to agree and the default points are on the '
        'device after a run', () async {
      server.defaultPoints = 5;

      await engine.run();

      expect(await db.readMeta(rewardsRequireApprovalKey), '1');
      expect(await db.readMeta(taskDefaultPointsKey), '5');
    });

    test('a value changed in the web app is there after the next '
        'read', () async {
      await engine.run();
      expect(await db.readMeta(rewardsRequireApprovalKey), '1');
      expect(await db.readMeta(taskDefaultPointsKey), '0');

      server
        ..requireApproval = false
        ..defaultPoints = 3;
      // Both are read again after ten minutes.
      pass(const Duration(minutes: 11));
      await engine.run();

      expect(await db.readMeta(rewardsRequireApprovalKey), '0');
      expect(await db.readMeta(taskDefaultPointsKey), '3');
    });

    test('without an answer the entry is missing', () async {
      server.failures.add((
        method: 'GET',
        path: RegExp(r'^/preferences$'),
        status: 500,
      ));
      engine.readableModules = const {'shopping', 'calendar', 'rewards'};

      await engine.run();

      expect(await db.readMeta(rewardsRequireApprovalKey), isNull);
      // The default points come with the tasks, which this account may
      // not read.
      expect(await db.readMeta(taskDefaultPointsKey), isNull);
    });

    test('an account without the rewards knows the approval all the '
        'same: it belongs to no area', () async {
      engine.readableModules = const {'shopping', 'tasks'};

      await engine.run();

      expect(await db.readMeta(rewardsRequireApprovalKey), '1');
    });
  });
}
