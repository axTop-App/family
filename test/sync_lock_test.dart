import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/sync/sync_lock.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';

import 'support/fake_server.dart';

/// The app and a background run are two isolates with one database. Here
/// they are two queues and two engines on one database, which is all they
/// share.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late DateTime now;

  DateTime clock() => now;

  SyncEngine engine({String? owner}) => SyncEngine(
    db: db,
    queue: OutboxQueue(db, clock: clock),
    api: ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    ),
    lock: SyncLock(db, owner: owner, clock: clock),
  );

  setUp(() {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
    now = DateTime(2026, 11, 25, 8);
  });

  tearDown(() => db.close());

  group('the mark on a change that is being sent', () {
    test('a second queue does not merge into it', () async {
      final sending = OutboxQueue(db, clock: clock);
      final editing = OutboxQueue(db, clock: clock);
      await sending.addMerged(OutboxEntity.task, 1, OutboxOp.status, {
        'status': 'done',
      });
      final op = (await sending.next())!;

      await sending.markInFlight(op.id);
      await editing.addMerged(OutboxEntity.task, 1, OutboxOp.status, {
        'status': 'open',
      });

      final waiting = await db.select(db.outbox).get();
      expect(waiting, hasLength(2));
      expect(OutboxQueue.decodePayload(waiting.first), {'status': 'done'});
      expect(OutboxQueue.decodePayload(waiting.last), {'status': 'open'});
      // A row whose creation is on its way cannot be forgotten either.
      expect(await editing.cancelUnsent(OutboxEntity.task, 1), isFalse);
    });

    test('merging works again once the send is over', () async {
      final sending = OutboxQueue(db, clock: clock);
      final editing = OutboxQueue(db, clock: clock);
      await sending.addMerged(OutboxEntity.task, 1, OutboxOp.status, {
        'status': 'done',
      });
      final op = (await sending.next())!;
      await sending.markInFlight(op.id);
      await sending.clearInFlight(op.id);

      await editing.addMerged(OutboxEntity.task, 1, OutboxOp.status, {
        'status': 'open',
      });

      final waiting = await db.select(db.outbox).get();
      expect(OutboxQueue.decodePayload(waiting.single), {'status': 'open'});
    });

    test('a mark left behind expires after 90 seconds', () async {
      final sending = OutboxQueue(db, clock: clock);
      final editing = OutboxQueue(db, clock: clock);
      await sending.addMerged(OutboxEntity.task, 1, OutboxOp.status, {
        'status': 'done',
      });
      await sending.markInFlight((await sending.next())!.id);

      now = now.add(const Duration(seconds: 89));
      await editing.addMerged(OutboxEntity.task, 1, OutboxOp.status, {
        'status': 'open',
      });
      expect(await db.select(db.outbox).get(), hasLength(2));

      now = now.add(const Duration(seconds: 2));
      await editing.addMerged(OutboxEntity.task, 1, OutboxOp.status, {
        'status': 'in_progress',
      });
      final waiting = await db.select(db.outbox).get();
      expect(waiting, hasLength(2));
      expect(OutboxQueue.decodePayload(waiting.last), {
        'status': 'in_progress',
      });
    });
  });

  group('the lock around a sync', () {
    test('two runs at once send a waiting change exactly once', () async {
      final id = server.addTask('Müll rausbringen');
      final app = engine();
      final background = engine();
      await app.run();
      final local = (await db.select(db.tasks).get()).single;
      await TasksRepository(
        db: db,
        queue: OutboxQueue(db, clock: clock),
        onChanged: () {},
      ).setStatus(local.id, TaskStatus.done);
      server.requests.clear();

      final reports = await Future.wait([app.run(), background.run()]);

      expect(reports.where((r) => r.busy), hasLength(1));
      expect(
        server.requests.where((r) => r == 'PATCH /tasks/$id/status'),
        hasLength(1),
      );
      expect(server.tasks[id]!['status'], 'done');
      expect(await db.select(db.outbox).get(), isEmpty);
      // The lock is free again for whoever comes next.
      expect((await background.run()).busy, isFalse);
    });

    test('a run that finds the lock taken sends and reads nothing', () async {
      server.addTask('Aufgabe');
      final other = SyncLock(db, owner: 'app', clock: clock);
      expect(await other.acquire(), isTrue);

      final report = await engine().run();

      expect(report.busy, isTrue);
      expect(server.requests, isEmpty);
      expect(await db.select(db.tasks).get(), isEmpty);
    });

    test('an abandoned lock gives way after 90 seconds', () async {
      server.addTask('Aufgabe');
      final abandoned = SyncLock(db, owner: 'killed run', clock: clock);
      expect(await abandoned.acquire(), isTrue);
      final next = engine();

      now = now.add(const Duration(seconds: 89));
      expect((await next.run()).busy, isTrue);

      now = now.add(const Duration(seconds: 2));
      final report = await next.run();
      expect(report.busy, isFalse);
      expect(await db.select(db.tasks).get(), hasLength(1));
      // Whoever was killed cannot come back and claim the lock is its own.
      expect(await abandoned.renew(), isFalse);
    });

    test('a lock that is renewed does not go stale', () async {
      final holder = SyncLock(db, owner: 'long run', clock: clock);
      expect(await holder.acquire(), isTrue);
      now = now.add(const Duration(seconds: 60));
      expect(await holder.renew(), isTrue);
      now = now.add(const Duration(seconds: 60));

      expect(await SyncLock(db, clock: clock).acquire(), isFalse);

      await holder.release();
      expect(await SyncLock(db, clock: clock).acquire(), isTrue);
    });

    test('a failed run releases the lock', () async {
      server.offline = true;
      final first = engine();
      await expectLater(first.run(), throwsA(anything));
      server.offline = false;

      expect((await engine().run()).busy, isFalse);
    });

    test('a run stops when the database is emptied under it', () async {
      // A sign-out wipes the database while a background run is at work.
      for (var i = 0; i < 3; i++) {
        server.addList('Liste $i');
      }
      final running = engine();
      await running.run();
      final lists = await db.select(db.shoppingLists).get();
      final queue = OutboxQueue(db, clock: clock);
      for (final list in lists) {
        await queue.addMerged(
          OutboxEntity.shoppingList,
          list.id,
          OutboxOp.update,
          {'name': 'Neu'},
        );
      }
      server.requests.clear();
      server.onRequest = (request) async {
        if (request.startsWith('PUT /shopping/')) await db.wipe();
      };

      final report = await running.run();

      expect(report.busy, isTrue);
      expect(server.requests.where((r) => r.startsWith('PUT')), hasLength(1));
    });
  });
}
