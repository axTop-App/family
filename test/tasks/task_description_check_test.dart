import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/sync/sync_lock.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';

import '../support/fake_server.dart';

/// A tick in the description of a task: written on the device at once,
/// sent as that one line, also later, and what happens when the server
/// says the line reads differently by now.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late OutboxQueue queue;
  late SyncEngine engine;
  late TasksRepository tasks;

  const list = 'Vor dem Urlaub:\n- [ ] Pass\n- [x] Karte';

  setUp(() {
    server = FakeServer();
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
      lock: SyncLock(db),
    );
    tasks = TasksRepository(db: db, queue: queue, onChanged: () {});
  });

  tearDown(() => db.close());

  /// A task of the server with [description], read onto the device.
  Future<int> served(String? description, {bool locked = false}) async {
    final id = server.addTask('Urlaub');
    server.tasks[id]!['description'] = description;
    if (locked) {
      server.tasks[id]!['locked'] = 1;
      server.tasks[id]!['created_by'] = 2;
    }
    await engine.run();
    return id;
  }

  Future<TaskRow> local() async => (await db.select(db.tasks).get()).single;
  Future<List<List<Object>>> waiting() async => [
    for (final op in await db.select(db.outbox).get())
      [op.op, OutboxQueue.decodePayload(op)],
  ];
  String? onServer(int id) => server.tasks[id]!['description'] as String?;

  test('a tick stands on the device at once and waits as its one line, '
      'named as it read before', () async {
    await served(list);

    expect(await tasks.checkDescription(await local(), 1, true), isTrue);

    expect(
      (await local()).description,
      'Vor dem Urlaub:\n- [x] Pass\n- [x] Karte',
    );
    expect(await waiting(), [
      [
        OutboxOp.check,
        {'line': 1, 'checked': true, 'expect': '- [ ] Pass'},
      ],
    ]);
  });

  test(
    'the sync sends the line and the server keeps the rest as it was',
    () async {
      final id = await served(list);
      await tasks.checkDescription(await local(), 1, true);
      await tasks.checkDescription(await local(), 2, false);

      final report = await engine.run();

      expect(report.refused, 0);
      expect(server.taskChecks, [(id, 1, true), (id, 2, false)]);
      expect(onServer(id), 'Vor dem Urlaub:\n- [x] Pass\n- [ ] Karte');
      expect((await local()).description, onServer(id));
      expect(await waiting(), isEmpty);
    },
  );

  test('a locked task of somebody else is ticked the same way', () async {
    final id = await served(list, locked: true);
    await tasks.checkDescription(await local(), 1, true);

    final report = await engine.run();

    expect(report.refused, 0);
    expect(server.taskChecks, [(id, 1, true)]);
  });

  test('a line that is no entry, and an entry that already stands so, '
      'change nothing and send nothing', () async {
    await served(list);

    expect(await tasks.checkDescription(await local(), 0, true), isFalse);
    expect(await tasks.checkDescription(await local(), 2, true), isFalse);
    expect(await tasks.checkDescription(await local(), 7, true), isFalse);

    expect((await local()).description, list);
    expect(await waiting(), isEmpty);
  });

  test('where the line reads differently by now, the tick is refused, '
      'told, and the device takes the text of the server', () async {
    final id = await served(list);
    await tasks.checkDescription(await local(), 1, true);
    server.tasks[id]!['description'] = 'Vor dem Urlaub:\n- [ ] Reisepass';

    final report = await engine.run();

    expect(report.refused, 1);
    expect(server.taskChecks, isEmpty);
    expect((await local()).description, 'Vor dem Urlaub:\n- [ ] Reisepass');
    final issue = (await db.select(db.syncIssues).get()).single;
    expect(
      (issue.subject, issue.op, issue.reason),
      ('Urlaub: Pass', OutboxOp.check, 'stale'),
    );
    expect(await waiting(), isEmpty);
  });

  test('where the whole text still waits, the tick goes with it', () async {
    final id = await served(list);
    final task = await local();
    await tasks.updateTask(
      task,
      TaskDraft(
        title: task.title,
        description: '$list\n- [ ] Ladekabel',
        category: task.category,
        priority: task.priority,
      ),
    );

    await tasks.checkDescription(await local(), 3, true);

    expect(await waiting(), [
      [
        OutboxOp.update,
        {'description': '$list\n- [x] Ladekabel'},
      ],
    ]);
    final report = await engine.run();
    expect(report.refused, 0);
    expect(server.taskChecks, isEmpty);
    expect(onServer(id), '$list\n- [x] Ladekabel');
  });

  test('a task the server does not know yet takes the tick with its '
      'text', () async {
    await tasks.createTask(
      const TaskDraft(title: 'Neu', description: '- [ ] Pass'),
    );

    await tasks.checkDescription(await local(), 0, true);
    final report = await engine.run();

    expect(report.refused, 0);
    expect(server.taskChecks, isEmpty);
    expect(server.tasks.values.single['description'], '- [x] Pass');
    expect((await local()).description, '- [x] Pass');
  });

  test('a text changed after the tick goes after it', () async {
    final id = await served(list);
    await tasks.checkDescription(await local(), 1, true);
    final task = await local();
    await tasks.updateTask(
      task,
      TaskDraft(
        title: task.title,
        description: '${task.description}\nGute Reise',
        category: task.category,
        priority: task.priority,
      ),
    );

    final report = await engine.run();

    expect(report.refused, 0);
    expect(server.taskChecks, [(id, 1, true)]);
    expect(
      onServer(id),
      'Vor dem Urlaub:\n- [x] Pass\n- [x] Karte\nGute Reise',
    );
  });

  test('a tick that waits goes when the task is deleted', () async {
    final id = await served(list);
    await tasks.checkDescription(await local(), 1, true);

    await tasks.deleteTask((await local()).id);
    final report = await engine.run();

    expect(report.refused, 0);
    expect(server.taskChecks, isEmpty);
    expect(server.tasks.containsKey(id), isFalse);
  });

  test('a task without a description has nothing to tick', () async {
    await served(null);
    final task = await local();

    expect(await tasks.checkDescription(task, 0, true), isFalse);
    expect(
      await tasks.checkDescription(
        task.copyWith(description: const Value('')),
        0,
        true,
      ),
      isFalse,
    );
  });
}
