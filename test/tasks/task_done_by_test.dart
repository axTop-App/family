import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';

import '../support/fake_server.dart';

/// A task ticked off for somebody else: what reaches the server, who earns
/// the points, and that a later ordinary tick does not keep the choice.
void main() {
  const ada = 1;
  const ben = 2;
  late FakeServer server;
  late AppDatabase db;
  late OutboxQueue queue;
  late SyncEngine engine;
  late TasksRepository tasks;
  late ApiClient api;

  setUp(() {
    server = FakeServer()
      ..setParticipant(ada, true)
      ..setParticipant(ben, true);
    db = AppDatabase(NativeDatabase.memory());
    queue = OutboxQueue(db);
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    engine = SyncEngine(db: db, queue: queue, api: api);
    tasks = TasksRepository(db: db, queue: queue, onChanged: () {});
  });

  tearDown(() => db.close());

  /// „Zimmer aufräumen“ for 5 points, assigned to Ada, on server and device.
  Future<(int, TaskRow)> existing() async {
    final id = server.addTask('Zimmer aufräumen', assignee: ada);
    server.tasks[id]!['points'] = 5;
    await engine.run();
    final row = await (db.select(
      db.tasks,
    )..where((t) => t.serverId.equals(id))).getSingle();
    return (id, row);
  }

  group('finishing for somebody else', () {
    test('names the person; the points go to them', () async {
      final (id, row) = await existing();

      await tasks.setStatus(row.id, TaskStatus.done, doneBy: ben);
      await engine.run();

      expect(server.tasks[id]!['status'], 'done');
      expect(server.bodies['PATCH /tasks/$id/status'], {
        'status': 'done',
        'done_by_user_id': ben,
      });
      expect(server.balanceOf(ben), 5);
      expect(server.balanceOf(ada), 0);
      expect(server.taskCompletions.last['person_user_id'], ben);
      expect(server.taskCompletions.last['user_id'], ada);
    });

    test('an ordinary tick names nobody; the assignee earns', () async {
      final (id, row) = await existing();

      await tasks.setStatus(row.id, TaskStatus.done);
      await engine.run();

      expect(server.bodies['PATCH /tasks/$id/status'], {
        'status': 'done',
        'done_by_user_id': null,
      });
      expect(server.balanceOf(ada), 5);
      expect(server.balanceOf(ben), 0);
    });

    test('reopening sends no person', () async {
      final (id, row) = await existing();
      await tasks.setStatus(row.id, TaskStatus.done, doneBy: ben);
      await engine.run();

      await tasks.setStatus(row.id, TaskStatus.open, doneBy: ben);
      await engine.run();

      expect(server.bodies['PATCH /tasks/$id/status'], {
        'status': 'open',
        'done_by_user_id': null,
      });
      expect(server.balanceOf(ben), 0);
    });
  });

  group('without network', () {
    test('a later ordinary tick drops the person still waiting', () async {
      final (id, row) = await existing();
      server.offline = true;

      await tasks.setStatus(row.id, TaskStatus.done, doneBy: ben);
      await tasks.setStatus(row.id, TaskStatus.open);
      await tasks.setStatus(row.id, TaskStatus.done);
      final waiting = await db.select(db.outbox).get();
      expect(waiting, hasLength(1));
      expect(OutboxQueue.decodePayload(waiting.single), {
        'status': 'done',
        'done_by_user_id': null,
      });

      server.offline = false;
      await engine.run();
      expect(server.tasks[id]!['status'], 'done');
      expect(server.balanceOf(ada), 5);
      expect(server.balanceOf(ben), 0);
    });

    test('a choice made offline reaches the server later', () async {
      final (id, row) = await existing();
      server.offline = true;
      await tasks.setStatus(row.id, TaskStatus.done, doneBy: ben);
      final local = await (db.select(
        db.tasks,
      )..where((t) => t.id.equals(row.id))).getSingle();
      expect(local.status, TaskStatus.done);

      server.offline = false;
      await engine.run();
      expect(server.tasks[id]!['status'], 'done');
      expect(server.balanceOf(ben), 5);
    });
  });

  group('the server refuses', () {
    test('somebody who no longer belongs: the task is open again', () async {
      final (id, row) = await existing();
      await tasks.setStatus(row.id, TaskStatus.done, doneBy: 7);
      await engine.run();

      expect(server.tasks[id]!['status'], 'open');
      final local = await (db.select(
        db.tasks,
      )..where((t) => t.id.equals(row.id))).getSingle();
      expect(local.status, TaskStatus.open);
      expect(await db.select(db.outbox).get(), isEmpty);
    });

    test('as measured: not a member, not a whole number, below 1', () async {
      server.wrongOnPurpose = true;
      final (id, _) = await existing();
      Future<ApiException> refusal(Object? doer) async {
        try {
          await api.patch(
            '/tasks/$id/status',
            body: {'status': 'done', 'done_by_user_id': doer},
          );
        } on ApiException catch (e) {
          return e;
        }
        fail('accepted $doer');
      }

      final stranger = await refusal(999);
      expect(stranger.statusCode, 400);
      expect(stranger.message, contains('not a household member'));
      expect((await refusal('2')).reason, 'validation');
      expect((await refusal(0)).reason, 'validation');
      expect(server.tasks[id]!['status'], 'open');
    });

    test('a person named on the way to open is passed over', () async {
      final (id, _) = await existing();
      await api.patch(
        '/tasks/$id/status',
        body: {'status': 'open', 'done_by_user_id': 999},
      );
      expect(server.tasks[id]!['status'], 'open');
    });
  });
}
