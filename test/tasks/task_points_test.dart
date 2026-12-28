import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';

import '../support/fake_server.dart';

/// The points of a task on their way from the form to the server and back:
/// what is sent, what is not, and what the task shows in between.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late OutboxQueue queue;
  late SyncEngine engine;
  late TasksRepository tasks;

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
    );
    tasks = TasksRepository(db: db, queue: queue, onChanged: () {});
  });

  tearDown(() => db.close());

  Future<TaskRow> local(int serverId) => (db.select(
    db.tasks,
  )..where((t) => t.serverId.equals(serverId))).getSingle();
  Future<TaskRow> byId(int id) =>
      (db.select(db.tasks)..where((t) => t.id.equals(id))).getSingle();
  Future<int> waiting() async => (await db.select(db.outbox).get()).length;

  /// The draft of the form for [task], with other points.
  TaskDraft withPoints(TaskRow task, int points) => TaskDraft(
    title: task.title,
    description: task.description,
    category: task.category,
    priority: task.priority,
    dueDate: task.dueDate,
    dueTime: task.dueTime,
    assigneeIds: decodeIds(task.assigneeIds),
    points: points,
  );

  /// A task on the server and on the device, with [points].
  Future<TaskRow> existing(int points) async {
    final id = server.addTask('Müll rausbringen');
    server.tasks[id]!['points'] = points;
    await engine.run();
    return local(id);
  }

  group('what the field of the form comes to', () {
    test('a whole number from 0 to 10000', () {
      expect(taskPointsOf('5'), 5);
      expect(taskPointsOf('0'), 0);
      expect(taskPointsOf('10000'), 10000);
      expect(taskPointsOf(' 12 '), 12);
    });

    test('an empty field is no points', () {
      expect(taskPointsOf(''), 0);
      expect(taskPointsOf('   '), 0);
    });

    test('more than a task can carry is not taken', () {
      expect(taskPointsOf('10001'), isNull);
      expect(taskPointsOf('20000'), isNull);
      expect(maxTaskPoints, 10000);
    });

    test('anything but digits is not taken', () {
      expect(taskPointsOf('fünf'), isNull);
      expect(taskPointsOf('-3'), isNull);
      expect(taskPointsOf('2.5'), isNull);
    });
  });

  group('setting the points of a task', () {
    test('a task read from the server carries its points', () async {
      final task = await existing(9);

      expect(task.points, 9);
      expect(TaskDraft.of(task).points, 9);
    });

    test('entered at a task without any: on the server after the '
        'sync', () async {
      final task = await existing(0);

      await tasks.updateTask(task, withPoints(task, 5));
      await engine.run();

      expect(server.tasks[task.serverId]!['points'], 5);
      expect((await byId(task.id)).points, 5);
    });

    test('only the points changed: the server gets only the points, and '
        'everything else stays as it is there', () async {
      final task = await existing(5);
      // Somebody else renamed it meanwhile; the device has not read that.
      server.tasks[task.serverId]!['title'] = 'Altpapier rausbringen';

      await tasks.updateTask(task, withPoints(task, 7));
      await engine.run();

      expect(server.bodies['PUT /tasks/${task.serverId}'], {'points': 7});
      expect(server.tasks[task.serverId]!['points'], 7);
      expect(server.tasks[task.serverId]!['title'], 'Altpapier rausbringen');
    });

    test('removed: the task carries none on the server any more', () async {
      final task = await existing(5);

      await tasks.updateTask(task, withPoints(task, taskPointsOf('')!));
      await engine.run();

      expect(server.bodies['PUT /tasks/${task.serverId}'], {'points': 0});
      expect(server.tasks[task.serverId]!['points'], 0);
      expect((await byId(task.id)).points, 0);
    });

    test('points that did not change are not sent', () async {
      final task = await existing(5);

      await tasks.updateTask(
        task,
        TaskDraft(title: 'Altpapier', category: task.category, points: 5),
      );
      await engine.run();

      expect(server.bodies['PUT /tasks/${task.serverId}'], {
        'title': 'Altpapier',
      });
      expect(server.tasks[task.serverId]!['points'], 5);
    });

    test('nothing changed at all: nothing waits and nothing is sent', () async {
      final task = await existing(5);

      await tasks.updateTask(task, withPoints(task, 5));

      expect(await waiting(), 0);
    });

    test('without a connection: the task shows the new value, the change '
        'waits and is on the server after the next sync', () async {
      final task = await existing(5);
      server.offline = true;

      await tasks.updateTask(task, withPoints(task, 8));
      await expectLater(engine.run(), throwsA(isA<ApiException>()));

      expect((await byId(task.id)).points, 8);
      expect(await waiting(), 1);
      expect(server.tasks[task.serverId]!['points'], 5);

      server.offline = false;
      await engine.run();

      expect(await waiting(), 0);
      expect(server.tasks[task.serverId]!['points'], 8);
      expect((await byId(task.id)).points, 8);
    });

    test('a read does not put the server\'s points over a change that '
        'still waits', () async {
      final task = await existing(5);
      await tasks.updateTask(task, withPoints(task, 8));

      // The tasks are read while the change has not been sent.
      await engine.pullTasks();

      expect(await waiting(), 1);
      expect((await byId(task.id)).points, 8);
    });

    test('two changes in a row become one request with the last '
        'value', () async {
      final task = await existing(5);

      await tasks.updateTask(task, withPoints(task, 6));
      await tasks.updateTask(await byId(task.id), withPoints(task, 7));
      await engine.run();

      expect(
        server.requests.where((r) => r == 'PUT /tasks/${task.serverId}'),
        hasLength(1),
      );
      expect(server.tasks[task.serverId]!['points'], 7);
    });
  });

  group('the household\'s default for a new task', () {
    Future<Map<String, dynamic>> created() async =>
        server.bodies['POST /tasks']!;

    test('the proposal is taken as it is: the server gets the task without '
        'points, and the task shows the 5 the server gave it', () async {
      server.defaultPoints = 5;

      final id = await tasks.createTask(
        const TaskDraft(title: 'Müll rausbringen', points: 5),
        suggestedPoints: 5,
      );
      // Until it is synced the task shows what the form proposed.
      expect((await byId(id)).points, 5);
      await engine.run();

      expect((await created()).containsKey('points'), isFalse);
      expect(server.tasks.values.single['points'], 5);
      expect((await byId(id)).points, 5);
    });

    test('the proposal is changed: the server gets the task with the new '
        'points', () async {
      server.defaultPoints = 5;

      final id = await tasks.createTask(
        const TaskDraft(title: 'Müll rausbringen', points: 10),
        suggestedPoints: 5,
      );
      await engine.run();

      expect((await created())['points'], 10);
      expect(server.tasks.values.single['points'], 10);
      expect((await byId(id)).points, 10);
    });

    test('the proposal is deleted: the server gets the task with 0 points '
        'and does not put in its default', () async {
      server.defaultPoints = 5;

      final id = await tasks.createTask(
        const TaskDraft(title: 'Müll rausbringen'),
        suggestedPoints: 5,
      );
      await engine.run();

      expect((await created())['points'], 0);
      expect(server.tasks.values.single['points'], 0);
      expect((await byId(id)).points, 0);
    });

    test('no default: nothing is proposed and nothing is sent', () async {
      final id = await tasks.createTask(
        const TaskDraft(title: 'Müll rausbringen'),
      );
      await engine.run();

      expect((await created()).containsKey('points'), isFalse);
      expect(server.tasks.values.single['points'], 0);
      expect((await byId(id)).points, 0);
    });

    test('the device does not know the default yet: the server puts it in, '
        'and the task shows it after the sync', () async {
      server.defaultPoints = 5;

      final id = await tasks.createTask(
        const TaskDraft(title: 'Müll rausbringen'),
      );
      expect((await byId(id)).points, 0);
      await engine.run();

      expect((await created()).containsKey('points'), isFalse);
      expect((await byId(id)).points, 5);
    });

    test('the default changed meanwhile: the app proposed 5, the household '
        'lowered it to 3, and the task shows 3 after the sync', () async {
      server.defaultPoints = 3;

      final id = await tasks.createTask(
        const TaskDraft(title: 'Müll rausbringen', points: 5),
        suggestedPoints: 5,
      );
      await engine.run();

      expect(server.tasks.values.single['points'], 3);
      expect((await byId(id)).points, 3);
    });

    test('points set on a task that was created without a connection and '
        'changed before it was sent are not replaced by the answer to its '
        'creation', () async {
      server.defaultPoints = 5;
      final id = await tasks.createTask(
        const TaskDraft(title: 'Müll rausbringen', points: 5),
        suggestedPoints: 5,
      );
      final row = await byId(id);
      await tasks.updateTask(row, withPoints(row, 8));
      expect(await waiting(), 2);

      await engine.run();

      expect(server.tasks.values.single['points'], 8);
      expect((await byId(id)).points, 8);
    });

    test('a subtask carries no points and none are sent for it', () async {
      server.defaultPoints = 5;
      final parent = await tasks.createTask(
        const TaskDraft(title: 'Aufräumen', points: 5),
        suggestedPoints: 5,
      );
      final sub = await tasks.createTask(
        const TaskDraft(title: 'Schreibtisch', points: 4),
        parentId: parent,
      );
      await engine.run();

      expect((await byId(sub)).points, 0);
      expect((await created()).containsKey('points'), isFalse);
      final onServer = server.tasks.values.firstWhere(
        (t) => t['title'] == 'Schreibtisch',
      );
      expect(onServer['points'], 0);
    });

    test('the default is on the device after a sync, for the form to '
        'propose', () async {
      server.defaultPoints = 5;

      await engine.run();

      expect(await db.readMeta('task_default_points'), '5');
    });
  });
}
