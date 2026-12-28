import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/tasks/task_tags.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';

import '../support/fake_server.dart';

/// Tags of a task: kept as the server keeps them, counted for suggestions
/// and the filter, and on their way to the server.
void main() {
  group('as the server keeps them', () {
    test('trimmed, cut, one per spelling, no dots', () {
      expect(
        normalizeTags(['Garten', ' garten ', 'Haus', '.', '..', '', 'x' * 70]),
        ['Garten', 'Haus', 'x' * 64],
      );
    });

    test('at most 32', () {
      expect(
        normalizeTags([for (var i = 0; i < 40; i++) 't$i']),
        hasLength(32),
      );
    });

    test('the same tags in another order or spelling', () {
      expect(sameTags(['Garten', 'Haus'], ['haus', 'GARTEN']), isTrue);
      expect(sameTags(['Garten'], ['Garten', 'Haus']), isFalse);
    });

    test('counted most used first, then by name, in the first spelling', () {
      expect(
        tagCounts([
          ['Haus', 'Garten'],
          ['garten', 'Balkon'],
          ['Wochenende'],
        ]),
        [
          (tag: 'Garten', count: 2),
          (tag: 'Balkon', count: 1),
          (tag: 'Haus', count: 1),
          (tag: 'Wochenende', count: 1),
        ],
      );
    });

    test('all the wanted ones, whatever the spelling', () {
      expect(hasAllTags(['Garten', 'Haus'], ['garten']), isTrue);
      expect(hasAllTags(['Garten', 'Haus'], ['Garten', 'haus']), isTrue);
      expect(hasAllTags(['Garten'], ['Garten', 'Haus']), isFalse);
      expect(hasAllTags(const [], const []), isTrue);
    });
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

    test('read from the server', () async {
      final id = server.addTask('Rasen');
      server.tasks[id]!['tags'] = ['Garten', 'Wochenende'];
      await engine.run();

      expect(TaskDraft.of(await local(id)).tags, ['Garten', 'Wochenende']);
    });

    test('a new task is sent with its tags, kept as the server keeps '
        'them', () async {
      final id = await tasks.createTask(
        const TaskDraft(
          title: 'Rasen',
          tags: ['Wochenende', ' garten', 'Garten'],
        ),
      );
      expect(decodeTags((await byId(id)).tags), ['Wochenende', 'garten']);
      await engine.run();

      expect(server.bodies['POST /tasks']!['tags'], ['Wochenende', 'garten']);
      // What the server answered comes back in its order.
      expect(decodeTags((await byId(id)).tags), ['garten', 'Wochenende']);
    });

    test('a task without says nothing about them', () async {
      await tasks.createTask(const TaskDraft(title: 'Einmal'));
      await engine.run();

      expect(server.bodies['POST /tasks']!.containsKey('tags'), isFalse);
    });

    test('a subtask carries none', () async {
      final parent = server.addTask('Urlaub');
      await engine.run();

      await tasks.createTask(
        const TaskDraft(title: 'Pass', tags: ['Reise']),
        parentId: (await local(parent)).id,
      );
      await engine.run();

      expect(server.bodies['POST /tasks']!.containsKey('tags'), isFalse);
    });

    test('a waiting change does not bring back a tag renamed or removed '
        'elsewhere', () async {
      final id = server.addTask('Rasen');
      server.tasks[id]!['tags'] = ['Garten', 'Haus', 'Alt'];
      await engine.run();
      final task = await local(id);
      await tasks.updateTask(
        task,
        TaskDraft(
          title: task.title,
          tags: const ['Garten', 'Haus', 'Alt', 'Balkon'],
        ),
      );
      server.tasks[id]!['tags'] = ['Grün', 'Haus'];
      await engine.run();
      expect(server.bodies['PUT /tasks/$id'], {
        'tags': ['Grün', 'Haus', 'Balkon'],
      });
    });

    test('a change sends all tags, another order alone nothing', () async {
      final id = server.addTask('Rasen');
      server.tasks[id]!['tags'] = ['Garten', 'Haus'];
      await engine.run();
      var task = await local(id);

      await tasks.updateTask(
        task,
        TaskDraft(title: task.title, tags: const ['haus', 'Garten']),
      );
      await engine.run();
      expect(server.bodies.containsKey('PUT /tasks/$id'), isFalse);

      task = await local(id);
      await tasks.updateTask(
        task,
        TaskDraft(title: task.title, tags: const ['Garten', 'Haus', 'Balkon']),
      );
      await engine.run();
      expect(server.bodies['PUT /tasks/$id'], {
        'tags': ['Garten', 'Haus', 'Balkon'],
      });
      expect(server.tasks[id]!['tags'], ['Balkon', 'Garten', 'Haus']);
    });

    test('all taken away', () async {
      final id = server.addTask('Rasen');
      server.tasks[id]!['tags'] = ['Garten'];
      await engine.run();
      final task = await local(id);

      await tasks.updateTask(
        task,
        TaskDraft(title: task.title, tags: const []),
      );
      await engine.run();

      expect(server.bodies['PUT /tasks/$id'], {'tags': <String>[]});
      expect(server.tasks[id]!['tags'], isEmpty);
    });

    test('a change elsewhere leaves them alone', () async {
      final id = server.addTask('Rasen');
      server.tasks[id]!['tags'] = ['Garten'];
      await engine.run();
      final task = await local(id);

      await tasks.updateTask(task, const TaskDraft(title: 'Rasen mähen'));
      await engine.run();

      expect(server.bodies['PUT /tasks/$id'], {'title': 'Rasen mähen'});
    });

    test('set without a connection, they reach the server later', () async {
      final id = server.addTask('Rasen');
      await engine.run();
      final task = await local(id);
      server.offline = true;

      await tasks.updateTask(
        task,
        TaskDraft(title: task.title, tags: const ['Garten']),
      );
      expect(decodeTags((await local(id)).tags), ['Garten']);
      try {
        await engine.run();
      } on Object {
        // Without a connection the run fails; the change waits.
      }
      expect(server.tasks[id]!['tags'], isEmpty);

      server.offline = false;
      await engine.run();
      expect(server.tasks[id]!['tags'], ['Garten']);
    });
  });
}
