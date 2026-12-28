import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/tasks/task_repeat.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';

import '../support/fake_server.dart';

/// How a task repeats: the rules of the web app's form, read and written,
/// and on their way to the server and back.
void main() {
  group('reading and writing a rule', () {
    test('the rules of the web app read back as they were written', () {
      for (final rule in const [
        'FREQ=DAILY',
        'FREQ=DAILY;INTERVAL=3',
        'FREQ=WEEKLY;BYDAY=MO,TH',
        'FREQ=WEEKLY;INTERVAL=2;BYDAY=MO;UNTIL=20270301',
        'FREQ=MONTHLY;BYMONTHDAY=-1',
        'FREQ=MONTHLY;INTERVAL=3',
        'FREQ=YEARLY;UNTIL=20301231',
      ]) {
        final repeat = taskRepeatOf(rule);
        expect(repeat, isA<TaskRule>(), reason: rule);
        expect(ruleOf(repeat), rule);
      }
    });

    test('reads the parts', () {
      expect(
        taskRepeatOf(
          'FREQ=WEEKLY;INTERVAL=2;BYDAY=TH,MO;UNTIL=20270301T000000Z',
        ),
        const TaskRule(
          TaskRepeatFreq.weekly,
          interval: 2,
          days: ['MO', 'TH'],
          until: '2027-03-01',
        ),
      );
    });

    test('no rule is no repetition', () {
      expect(taskRepeatOf(null), const NoTaskRepeat());
      expect(taskRepeatOf(''), const NoTaskRepeat());
      expect(ruleOf(const NoTaskRepeat()), isNull);
    });

    test('writes as the web app builds: no interval of 1, days from '
        'Monday, the end as a plain day', () {
      expect(
        ruleOf(
          const TaskRule(
            TaskRepeatFreq.weekly,
            days: ['MO', 'TH'],
            until: '2027-03-01',
          ),
        ),
        'FREQ=WEEKLY;BYDAY=MO,TH;UNTIL=20270301',
      );
      // Days and the month end belong to their frequency only.
      expect(
        ruleOf(
          const TaskRule(TaskRepeatFreq.daily, days: ['MO'], lastDay: true),
        ),
        'FREQ=DAILY',
      );
    });

    test('anything else stays as it came', () {
      for (final rule in const [
        'FREQ=WEEKLY;COUNT=5',
        'FREQ=MONTHLY;BYMONTHDAY=15',
        'FREQ=WEEKLY;WKST=MO;BYDAY=MO',
        'RRULE:FREQ=DAILY',
        'FREQ=HOURLY',
        'FREQ=DAILY;BYDAY=MO',
        'FREQ=WEEKLY;BYMONTHDAY=-1',
        'FREQ=DAILY;INTERVAL=0',
      ]) {
        final repeat = taskRepeatOf(rule);
        expect(repeat, ForeignTaskRule(rule), reason: rule);
        expect(ruleOf(repeat), rule);
      }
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

    test('a series read from the server', () async {
      final id = server.addTask(
        'Gießen',
        rule: 'FREQ=DAILY;INTERVAL=3',
        fromCompletion: true,
      );
      await engine.run();

      final task = await local(id);
      expect(task.isRecurring, isTrue);
      expect(task.recurrenceFromCompletion, isTrue);
      final draft = TaskDraft.of(task);
      expect(draft.repeat, const TaskRule(TaskRepeatFreq.daily, interval: 3));
      expect(draft.fromCompletion, isTrue);
    });

    test('a rule without the flag does not repeat', () async {
      final id = server.addTask('Y');
      server.tasks[id]!['recurrence_rule'] = 'FREQ=DAILY';
      await engine.run();

      expect(TaskDraft.of(await local(id)).repeat, const NoTaskRepeat());
    });

    test('a new series is sent with its rule and shown before', () async {
      final id = await tasks.createTask(
        const TaskDraft(
          title: 'Müll',
          dueDate: '2026-12-10',
          repeat: TaskRule(TaskRepeatFreq.weekly, days: ['MO', 'TH']),
          fromCompletion: false,
        ),
      );
      final before = await byId(id);
      expect(before.isRecurring, isTrue);
      expect(before.recurrenceRule, 'FREQ=WEEKLY;BYDAY=MO,TH');

      await engine.run();

      final body = server.bodies['POST /tasks']!;
      expect(body['is_recurring'], true);
      expect(body['recurrence_rule'], 'FREQ=WEEKLY;BYDAY=MO,TH');
      expect(body['recurrence_from_completion'], false);
      final sent = server.tasks[(await byId(id)).serverId]!;
      expect(sent['is_recurring'], 1);
    });

    test('a task without one says nothing about it', () async {
      await tasks.createTask(const TaskDraft(title: 'Einmal'));
      await engine.run();

      final body = server.bodies['POST /tasks']!;
      expect(body.containsKey('is_recurring'), isFalse);
      expect(body.containsKey('recurrence_rule'), isFalse);
    });

    test('a subtask does not repeat', () async {
      final parent = server.addTask('Urlaub');
      await engine.run();

      await tasks.createTask(
        const TaskDraft(title: 'Pass', repeat: TaskRule(TaskRepeatFreq.daily)),
        parentId: (await local(parent)).id,
      );
      await engine.run();

      expect(
        server.bodies['POST /tasks']!.containsKey('recurrence_rule'),
        isFalse,
      );
    });

    test('changing the rule sends only the rule', () async {
      final id = server.addTask('Müll', rule: 'FREQ=WEEKLY');
      await engine.run();
      final task = await local(id);

      await tasks.updateTask(
        task,
        TaskDraft(
          title: task.title,
          repeat: const TaskRule(TaskRepeatFreq.daily, interval: 3),
          fromCompletion: true,
        ),
      );
      await engine.run();

      expect(server.bodies['PUT /tasks/$id'], {
        'recurrence_rule': 'FREQ=DAILY;INTERVAL=3',
        'recurrence_from_completion': true,
      });
      final after = await local(id);
      expect(after.recurrenceRule, 'FREQ=DAILY;INTERVAL=3');
      expect(after.recurrenceFromCompletion, isTrue);
    });

    test('taking it away sends the flag and no rule', () async {
      final id = server.addTask('Müll', rule: 'FREQ=WEEKLY');
      await engine.run();
      final task = await local(id);

      await tasks.updateTask(
        task,
        TaskDraft(title: task.title, repeat: const NoTaskRepeat()),
      );
      expect((await local(id)).isRecurring, isFalse);
      await engine.run();

      expect(server.bodies['PUT /tasks/$id'], {
        'is_recurring': false,
        'recurrence_rule': null,
      });
      expect(server.tasks[id]!['is_recurring'], 0);
    });

    test('a change elsewhere leaves a foreign rule alone', () async {
      final id = server.addTask('Liste', rule: 'FREQ=WEEKLY;COUNT=5');
      await engine.run();
      final task = await local(id);
      expect(
        TaskDraft.of(task).repeat,
        const ForeignTaskRule('FREQ=WEEKLY;COUNT=5'),
      );

      await tasks.updateTask(task, const TaskDraft(title: 'Liste neu'));
      await engine.run();

      expect(server.bodies['PUT /tasks/$id'], {'title': 'Liste neu'});
      expect((await local(id)).recurrenceRule, 'FREQ=WEEKLY;COUNT=5');
    });

    test('a series set without a connection reaches the server '
        'later', () async {
      final id = server.addTask('Müll');
      await engine.run();
      final task = await local(id);
      server.offline = true;

      await tasks.updateTask(
        task,
        TaskDraft(
          title: task.title,
          repeat: const TaskRule(TaskRepeatFreq.monthly, lastDay: true),
        ),
      );
      expect((await local(id)).recurrenceRule, 'FREQ=MONTHLY;BYMONTHDAY=-1');
      try {
        await engine.run();
      } on Object {
        // Without a connection the run fails; the change waits.
      }
      expect(server.tasks[id]!['is_recurring'], 0);

      server.offline = false;
      await engine.run();
      expect(
        server.tasks[id]!['recurrence_rule'],
        'FREQ=MONTHLY;BYMONTHDAY=-1',
      );
      expect(server.tasks[id]!['is_recurring'], 1);
    });
  });
}
