import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/tasks/task_repeat.dart';
import 'package:yuvomi_mobile/core/tasks/task_rotation.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';

import '../support/fake_server.dart';

/// Who gets the next one of a series: read from the server, set, changed
/// and taken away, also without a connection.
void main() {
  test('a rotation reads from what a task row keeps', () {
    expect(TaskRotation.of(null, '[1,2]'), TaskRotation.none);
    expect(
      TaskRotation.of(roundRobin, '[2,1]'),
      const TaskRotation(mode: roundRobin, pool: [2, 1]),
    );
    expect(
      const TaskRotation(mode: roundRobin, pool: [1, 2]),
      isNot(const TaskRotation(mode: roundRobin, pool: [2, 1])),
    );
  });

  group('on the way to the server', () {
    late FakeServer server;
    late AppDatabase db;
    late SyncEngine engine;
    late TasksRepository tasks;

    setUp(() {
      server = FakeServer();
      db = AppDatabase(NativeDatabase.memory());
      final queue = OutboxQueue(db);
      engine = SyncEngine(
        db: db,
        queue: queue,
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
      )..readableModules = const {'tasks'};
      tasks = TasksRepository(db: db, queue: queue, onChanged: () {});
    });

    tearDown(() => db.close());

    Future<TaskRow> local(int serverId) => (db.select(
      db.tasks,
    )..where((t) => t.serverId.equals(serverId))).getSingle();
    Future<TaskRow> byId(int id) =>
        (db.select(db.tasks)..where((t) => t.id.equals(id))).getSingle();

    const both = TaskRotation(mode: roundRobin, pool: [1, 2]);

    test('a rotation read from the server, with who is next', () async {
      final id = server.addTask(
        'Bad',
        rule: 'FREQ=WEEKLY',
        pool: [1, 2],
        assignee: 1,
      );
      await engine.run();

      final task = await local(id);
      expect(task.rotationMode, roundRobin);
      expect(task.rotationNextUser, 2);
      expect(TaskDraft.of(task).rotation, both);
    });

    test('a task that does not go round', () async {
      final id = server.addTask('Bad', rule: 'FREQ=WEEKLY');
      await engine.run();

      final task = await local(id);
      expect(TaskDraft.of(task).rotation, TaskRotation.none);
      expect(task.rotationPool, '[]');
    });

    test('a new series goes round from the start', () async {
      final id = await tasks.createTask(
        const TaskDraft(
          title: 'Bad',
          assigneeIds: [1],
          repeat: TaskRule(TaskRepeatFreq.weekly),
          rotation: both,
        ),
      );
      expect((await byId(id)).rotationMode, roundRobin);
      await engine.run();

      final body = server.bodies['POST /tasks']!;
      expect(body['rotation_mode'], roundRobin);
      expect(body['rotation_pool'], [1, 2]);
      final sent = await byId(id);
      expect(sent.rotationNextUser, 2);
    });

    test('no rotation without a series', () async {
      final id = await tasks.createTask(
        const TaskDraft(title: 'Einmal', rotation: both),
      );
      await engine.run();

      expect(
        server.bodies['POST /tasks']!.containsKey('rotation_mode'),
        isFalse,
      );
      expect((await byId(id)).rotationMode, isNull);
    });

    test('a new order goes with its mode', () async {
      final id = server.addTask(
        'Bad',
        rule: 'FREQ=WEEKLY',
        pool: [1, 2],
        assignee: 1,
      );
      await engine.run();
      final task = await local(id);

      await tasks.updateTask(
        task,
        TaskDraft(
          title: task.title,
          assigneeIds: const [1],
          rotation: const TaskRotation(mode: roundRobin, pool: [2, 1]),
        ),
      );
      // Who is next is the server's to say again.
      expect((await local(id)).rotationNextUser, isNull);
      await engine.run();

      expect(server.bodies['PUT /tasks/$id'], {
        'rotation_mode': roundRobin,
        'rotation_pool': [2, 1],
      });
      final after = await local(id);
      expect(after.rotationPool, '[2,1]');
      expect(after.rotationNextUser, 2);
    });

    test('a series set to go round sends the mode and the pool', () async {
      final id = server.addTask('Bad', rule: 'FREQ=WEEKLY', assignee: 1);
      await engine.run();
      final task = await local(id);

      await tasks.updateTask(
        task,
        TaskDraft(title: task.title, assigneeIds: const [1], rotation: both),
      );
      await engine.run();

      expect(server.bodies['PUT /tasks/$id'], {
        'rotation_mode': roundRobin,
        'rotation_pool': [1, 2],
      });
      expect(server.tasks[id]!['rotation_next_user'], 2);
    });

    test('taking it away sends the mode alone', () async {
      final id = server.addTask(
        'Bad',
        rule: 'FREQ=WEEKLY',
        pool: [1, 2],
        assignee: 1,
      );
      await engine.run();
      final task = await local(id);

      await tasks.updateTask(
        task,
        TaskDraft(
          title: task.title,
          assigneeIds: const [1],
          rotation: TaskRotation.none,
        ),
      );
      await engine.run();

      expect(server.bodies['PUT /tasks/$id'], {'rotation_mode': null});
      expect(server.tasks[id]!['rotation_pool'], isNull);
      expect((await local(id)).rotationMode, isNull);
    });

    test('ending the series ends the rotation', () async {
      final id = server.addTask(
        'Bad',
        rule: 'FREQ=WEEKLY',
        pool: [1, 2],
        assignee: 1,
      );
      await engine.run();
      final task = await local(id);

      await tasks.updateTask(
        task,
        TaskDraft(
          title: task.title,
          assigneeIds: const [1],
          repeat: const NoTaskRepeat(),
        ),
      );
      await engine.run();

      expect(server.bodies['PUT /tasks/$id'], {
        'is_recurring': false,
        'recurrence_rule': null,
        'rotation_mode': null,
      });
      expect(server.tasks[id]!['rotation_mode'], isNull);
    });

    test('a change elsewhere leaves the rotation alone', () async {
      final id = server.addTask(
        'Bad',
        rule: 'FREQ=WEEKLY',
        pool: [1, 2],
        assignee: 1,
      );
      await engine.run();
      final task = await local(id);

      await tasks.updateTask(
        task,
        TaskDraft(title: 'Bad putzen', assigneeIds: const [1]),
      );
      await engine.run();

      expect(server.bodies['PUT /tasks/$id'], {'title': 'Bad putzen'});
      expect((await local(id)).rotationNextUser, 2);
    });

    test('the server refuses what the form does not send', () async {
      final id = server.addTask('Einmal');
      final refusals = <String>[];
      for (final body in [
        {
          'rotation_mode': roundRobin,
          'rotation_pool': [1, 2],
        },
        {'rotation_mode': roundRobin},
      ]) {
        final answer = await server.client.put(
          Uri.parse('https://yuvomi.test/api/v1/tasks/$id'),
          headers: {
            'Authorization': 'Bearer ${server.credential}',
            'Content-Type': 'application/json',
          },
          body: _json(body),
        );
        refusals.add('${answer.statusCode} ${answer.body}');
      }
      expect(refusals[0], contains('requires a recurring task'));
      server.tasks[id]!['is_recurring'] = 1;
      final answer = await server.client.put(
        Uri.parse('https://yuvomi.test/api/v1/tasks/$id'),
        headers: {
          'Authorization': 'Bearer ${server.credential}',
          'Content-Type': 'application/json',
        },
        body: _json({'rotation_mode': roundRobin}),
      );
      expect(answer.body, contains('at least 2 members'));
    });

    test('a rotation set without a connection reaches the server '
        'later', () async {
      final id = server.addTask('Bad', rule: 'FREQ=WEEKLY', assignee: 2);
      await engine.run();
      final task = await local(id);
      server.offline = true;

      await tasks.updateTask(
        task,
        TaskDraft(title: task.title, assigneeIds: const [2], rotation: both),
      );
      expect((await local(id)).rotationMode, roundRobin);
      try {
        await engine.run();
      } on Object {
        // Without a connection the run fails; the change waits.
      }
      expect(server.tasks[id]!['rotation_mode'], isNull);

      server.offline = false;
      await engine.run();
      expect(server.tasks[id]!['rotation_pool'], [1, 2]);
      expect((await local(id)).rotationNextUser, 1);
    });
  });
}

String _json(Object value) => const JsonEncoder().convert(value);
