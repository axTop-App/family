import 'dart:ui';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_notifier.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_planner.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_service.dart';
import 'package:yuvomi_mobile/core/reminders/task_reminder_notes.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/sync/sync_lock.dart';
import 'package:yuvomi_mobile/features/tasks/task_reminder.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// Setting, changing and removing the reminder of a task in the app: the
/// queue, the way to the server, what happens when the server says no, and
/// what the device has planned meanwhile.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late OutboxQueue queue;
  late ApiClient api;
  late SyncEngine engine;
  late FakeNotifier notifier;
  late ReminderService reminders;
  late TasksRepository tasks;
  late TaskReminderNotes notes;
  late DateTime now;

  DateTime clock() => now;
  DateTime inHours(int n) => now.add(Duration(hours: n));

  setUpAll(initializeDateFormatting);

  setUp(() {
    now = DateTime.utc(2026, 11, 25, 12);
    server = FakeServer()..clock = clock;
    db = AppDatabase(NativeDatabase.memory());
    queue = OutboxQueue(db, clock: clock);
    notifier = FakeNotifier();
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    engine = SyncEngine(
      db: db,
      queue: queue,
      api: api,
      lock: SyncLock(db, clock: clock),
    );
    reminders = ReminderService(
      db: db,
      queue: queue,
      notifier: notifier,
      settings: MemorySessionStore(),
      api: api,
      lock: SyncLock(db, clock: clock),
      clock: clock,
      texts: () => lookupAppLocalizations(const Locale('de')),
    );
    tasks = TasksRepository(
      db: db,
      queue: queue,
      onChanged: () {},
      reminders: reminders,
    );
    notes = TaskReminderNotes(db: db, queue: queue);
  });

  tearDown(() => db.close());

  Future<List<OutboxRow>> waiting() => db.select(db.outbox).get();
  Future<List<(String, String)>> waitingKinds() async => [
    for (final op in await waiting()) (op.entity, op.op),
  ];
  Future<TaskRow> localTask(int serverId) => (db.select(
    db.tasks,
  )..where((t) => t.serverId.equals(serverId))).getSingle();
  Future<List<PlannedReminderRow>> plan() => db.select(db.reminderPlan).get();

  /// The moment the server keeps for the account's reminder of [task].
  DateTime? onServer(int task) {
    final at = server.reminderOfTask(task)?['remind_at'] as String?;
    return at == null ? null : DateTime.parse('${at}Z');
  }

  /// Requests that set or removed a reminder.
  List<String> reminderWrites() => [
    for (final r in server.requests)
      if (r == 'POST /reminders' || r == 'DELETE /reminders') r,
  ];

  const draft = TaskDraft(title: 'Müll rausbringen', dueDate: '2026-11-26');

  /// A task the server and the device both know, without a reminder.
  Future<TaskRow> syncedTask() async {
    final id = server.addTask('Müll rausbringen');
    server.tasks[id]!['due_date'] = '2026-11-26';
    await engine.run();
    return localTask(id);
  }

  /// A task whose reminder the device has planned.
  Future<(TaskRow task, int reminder)> plannedTask({int inHours = 5}) async {
    final id = server.addTask('Müll rausbringen');
    server.tasks[id]!['due_date'] = '2026-11-26';
    final reminder = server.addReminder(
      'task',
      id,
      now.add(Duration(hours: inHours)),
    );
    await engine.run();
    await reminders.refresh();
    return (await localTask(id), reminder);
  }

  Future<void> change(TaskRow task, ReminderChange reminder) =>
      tasks.updateTask(task, TaskDraft.of(task), reminder: reminder);

  group('the queue', () {
    test('setting, removing and setting again leaves one change', () async {
      final task = await syncedTask();

      await change(task, SetReminder(inHours(3)));
      await change(task, const ClearReminder());
      await change(task, SetReminder(inHours(4)));

      final op = (await waiting()).single;
      expect((op.entity, op.op), (OutboxEntity.taskReminder, OutboxOp.set));
      expect(OutboxQueue.decodePayload(op), {
        'remind_at': '2026-11-25T16:00:00Z',
      });
    });

    test('a change on its way is followed, not replaced', () async {
      await queue.replace(OutboxEntity.taskReminder, 7, OutboxOp.set, {
        'remind_at': '2026-11-25T15:00:00Z',
      });
      await queue.markInFlight((await queue.next())!.id);

      await queue.replace(OutboxEntity.taskReminder, 7, OutboxOp.clear);

      expect((await waiting()).map((o) => o.op), [
        OutboxOp.set,
        OutboxOp.clear,
      ]);
    });
  });

  group('saving a task', () {
    test('a new task with a reminder queues the task, then it', () async {
      final id = await tasks.createTask(
        draft,
        reminder: SetReminder(inHours(3)),
      );

      expect(await waitingKinds(), [
        (OutboxEntity.task, OutboxOp.create),
        (OutboxEntity.taskReminder, OutboxOp.set),
      ]);
      expect(
        await tasks.reminderOf(id),
        TaskReminderState(known: true, remindAt: inHours(3), waiting: true),
      );
    });

    test('a task created and deleted before a sync leaves nothing', () async {
      final id = await tasks.createTask(
        draft,
        reminder: SetReminder(inHours(3)),
      );

      await tasks.deleteTask(id);

      expect(await waiting(), isEmpty);
      expect(await db.select(db.taskReminders).get(), isEmpty);
    });

    test('a new title alone queues nothing for the reminder', () async {
      final task = await syncedTask();

      await tasks.updateTask(
        task,
        const TaskDraft(title: 'Papier rausbringen', dueDate: '2026-11-26'),
      );

      expect(await waitingKinds(), [(OutboxEntity.task, OutboxOp.update)]);
    });

    test('a reminder alone is saved without touching the task', () async {
      final task = await syncedTask();

      await change(task, SetReminder(inHours(3)));

      expect(await waitingKinds(), [(OutboxEntity.taskReminder, OutboxOp.set)]);
    });

    test('taking the reminder off a task the server never saw sends '
        'nothing about it', () async {
      final id = await tasks.createTask(
        draft,
        reminder: SetReminder(inHours(3)),
      );
      final task = await (db.select(
        db.tasks,
      )..where((t) => t.id.equals(id))).getSingle();

      await change(task, const ClearReminder());

      expect(await waitingKinds(), [(OutboxEntity.task, OutboxOp.create)]);
      expect(await tasks.reminderOf(id), const TaskReminderState(known: true));
    });

    test('deleting a known task takes its waiting reminder along', () async {
      final task = await syncedTask();
      await change(task, SetReminder(inHours(3)));

      await tasks.deleteTask(task.id);

      expect(await waitingKinds(), [(OutboxEntity.task, OutboxOp.delete)]);
      expect(await db.select(db.taskReminders).get(), isEmpty);
    });
  });

  group('the way to the server', () {
    test('a task created offline arrives before its reminder', () async {
      server.offline = true;
      final id = await tasks.createTask(
        draft,
        reminder: SetReminder(inHours(3)),
      );
      server.offline = false;

      final report = await engine.run();

      final remote = server.tasks.values.single;
      expect(onServer(remote['id'] as int), inHours(3));
      expect(
        server.requests.indexOf('POST /tasks'),
        lessThan(server.requests.indexOf('POST /reminders')),
      );
      expect(report.remindersChanged, isTrue);
      expect(await waiting(), isEmpty);
      expect(
        await tasks.reminderOf(id),
        TaskReminderState(known: true, remindAt: inHours(3)),
      );
    });

    test('several changes before a sync become one request', () async {
      final task = await syncedTask();
      server.offline = true;
      await change(task, SetReminder(inHours(3)));
      await change(task, const ClearReminder());
      await change(task, SetReminder(inHours(4)));
      server.offline = false;

      await engine.run();

      expect(reminderWrites(), ['POST /reminders']);
      expect(onServer(task.serverId!), inHours(4));
    });

    test('removing empties the server', () async {
      final (task, _) = await plannedTask();
      await notes.refresh(api, task.id);
      expect(
        await tasks.reminderOf(task.id),
        TaskReminderState(known: true, remindAt: inHours(5)),
      );

      await change(task, const ClearReminder());
      final report = await engine.run();

      expect(reminderWrites(), ['DELETE /reminders']);
      expect(onServer(task.serverId!), isNull);
      expect(report.remindersChanged, isTrue);
      expect(
        await tasks.reminderOf(task.id),
        const TaskReminderState(known: true),
      );
    });

    test('a server error keeps the change waiting', () async {
      final task = await syncedTask();
      await change(task, SetReminder(inHours(3)));
      server.failures.add((method: 'POST', path: '/reminders', status: 500));

      await expectLater(
        engine.run(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.server,
          ),
        ),
      );

      expect(await waitingKinds(), [(OutboxEntity.taskReminder, OutboxOp.set)]);
      expect(
        await tasks.reminderOf(task.id),
        TaskReminderState(known: true, remindAt: inHours(3), waiting: true),
      );
      await engine.run();
      expect(onServer(task.serverId!), inHours(3));
    });

    test('a run that sent no reminder says so', () async {
      final task = await syncedTask();
      await tasks.setStatus(task.id, TaskStatus.inProgress);

      final report = await engine.run();

      expect(report.remindersChanged, isFalse);
    });

    test('finishing a recurring task has the reminders read again: a server '
        'from 2.98 hangs them onto the next occurrence', () async {
      final id = server.addTask('Blumen gießen', rule: 'FREQ=DAILY');
      server.tasks[id]!['due_date'] = '2026-11-26';
      await engine.run();
      final task = await localTask(id);
      expect(task.isRecurring, isTrue);

      await tasks.setStatus(task.id, TaskStatus.done);
      expect((await engine.run()).remindersChanged, isTrue);

      await tasks.setStatus(task.id, TaskStatus.open);
      expect((await engine.run()).remindersChanged, isTrue);
    });
  });

  group('the server says no', () {
    test('write access withdrawn: the title arrives, the reminder is the '
        "server's again, the refusal is noted", () async {
      final (task, _) = await plannedTask();
      await notes.refresh(api, task.id);
      server.calendar = 'read';

      await tasks.updateTask(
        task,
        const TaskDraft(title: 'Papier rausbringen', dueDate: '2026-11-26'),
        reminder: SetReminder(inHours(8)),
      );
      final report = await engine.run();

      expect(server.tasks[task.serverId]!['title'], 'Papier rausbringen');
      expect(onServer(task.serverId!), inHours(5));
      expect(report.refused, 1);
      expect(report.forbiddenModules, {'calendar'});
      expect(report.remindersChanged, isFalse);
      expect(
        await tasks.reminderOf(task.id),
        TaskReminderState(known: true, remindAt: inHours(5)),
      );
      final issue = await db.select(db.syncIssues).getSingle();
      expect(
        (issue.entity, issue.op, issue.subject, issue.reason),
        (
          OutboxEntity.taskReminder,
          OutboxOp.set,
          'Papier rausbringen',
          'module_read_only',
        ),
      );
      expect(await waiting(), isEmpty);
    });

    test('a task deleted elsewhere goes without a note', () async {
      final task = await syncedTask();
      await change(task, SetReminder(inHours(3)));
      server.removeTask(task.serverId!);

      final report = await engine.run();

      expect(report.refused, 0);
      expect(await db.select(db.tasks).get(), isEmpty);
      expect(await db.select(db.syncIssues).get(), isEmpty);
      expect(await db.select(db.taskReminders).get(), isEmpty);
      expect(await waiting(), isEmpty);
    });

    test('where the server cannot be asked again the reminder counts as '
        'unknown', () async {
      final task = await syncedTask();
      await change(task, SetReminder(inHours(3)));
      server.calendar = 'none';

      final report = await engine.run();

      expect(report.refused, 1);
      expect(report.forbiddenModules, {'calendar'});
      expect(await tasks.reminderOf(task.id), const TaskReminderState());
      expect(await db.select(db.syncIssues).get(), hasLength(1));
    });

    test('a time the server cannot read is refused like any other', () async {
      server.wrongOnPurpose = true;
      final task = await syncedTask();
      await queue.replace(OutboxEntity.taskReminder, task.id, OutboxOp.set, {
        'remind_at': 'morgen',
      });

      final report = await engine.run();

      expect(report.refused, 1);
      expect(report.forbiddenModules, isEmpty);
      expect(
        await tasks.reminderOf(task.id),
        const TaskReminderState(known: true),
      );
    });
  });

  test('the list of refused changes names both kinds, in both languages', () {
    final de = lookupAppLocalizations(const Locale('de'));
    final en = lookupAppLocalizations(const Locale('en'));
    expect(
      de.issueLine('Müll rausbringen', OutboxOp.set),
      '„Müll rausbringen“: Setzen der Erinnerung abgelehnt',
    );
    expect(
      de.issueLine('Müll rausbringen', OutboxOp.clear),
      '„Müll rausbringen“: Entfernen der Erinnerung abgelehnt',
    );
    expect(
      en.issueLine('Take out the bins', OutboxOp.set),
      '"Take out the bins": setting the reminder refused',
    );
    expect(
      en.issueLine('Take out the bins', OutboxOp.clear),
      '"Take out the bins": removing the reminder refused',
    );
  });

  group('what the device has planned', () {
    test('goes when the reminder is changed, also without a connection, '
        'and nothing is dismissed', () async {
      final (task, old) = await plannedTask();
      expect(notifier.planned.keys, [old]);

      server.offline = true;
      await change(task, SetReminder(inHours(8)));

      expect(notifier.planned, isEmpty);
      expect(await plan(), isEmpty);
      expect(await waitingKinds(), [(OutboxEntity.taskReminder, OutboxOp.set)]);
    });

    test('planned, snoozed and shown go, what was answered stays', () async {
      final id = server.addTask('Wohnung putzen');
      final shown = server.addReminder('task', id, inHours(-3));
      final snoozed = server.addReminder('task', id, inHours(-2));
      final answered = server.addReminder('task', id, inHours(-1));
      final ahead = server.addReminder('task', id, inHours(4));
      await engine.run();
      await reminders.refresh();
      Future<ReminderPayload> payload(int reminder) async => ReminderPayload.of(
        (await plan()).singleWhere((r) => r.id == reminder),
      );
      await reminders.snooze(await payload(snoozed));
      await reminders.answered(await payload(answered));
      expect(notifier.visible.keys, [shown]);
      expect(notifier.planned.keys, unorderedEquals([snoozed, ahead]));
      final dismissals = (await waiting()).length;

      await change(await localTask(id), const ClearReminder());

      expect(notifier.visible, isEmpty);
      expect(notifier.planned, isEmpty);
      final left = (await plan()).single;
      expect((left.id, left.state), (answered, ReminderState.dismissed));
      expect(
        (await waiting()).where((o) => o.entity == OutboxEntity.reminder),
        hasLength(dismissals),
      );
    });

    test('is not planned again by a refresh that comes before the change '
        'got through; the new one is planned after', () async {
      final (task, old) = await plannedTask();
      server.offline = true;
      await change(task, SetReminder(inHours(8)));
      server.offline = false;

      // The server still lists the old reminder.
      expect(await reminders.refresh(), RefreshOutcome.refreshed);
      expect(notifier.planned, isEmpty);

      await engine.run();
      await reminders.refresh();
      final fresh = server.reminderOfTask(task.serverId!)!['id'] as int;
      expect(fresh, isNot(old));
      expect(notifier.planned.keys, [fresh]);
      expect(notifier.planned[fresh]!.at, inHours(8));
    });

    test('does not show up late while its removal waits', () async {
      final (task, _) = await plannedTask(inHours: 1);
      server.offline = true;
      await change(task, const ClearReminder());
      now = inHours(1);
      notifier.fireDue(now);
      server.offline = false;

      // Due on the server by now, and never shown here.
      await reminders.refresh();

      expect(notifier.visible, isEmpty);
      expect(notifier.planned, isEmpty);
    });

    test("is the server's again after a refusal", () async {
      final (task, old) = await plannedTask();
      server.calendar = 'read';
      await change(task, SetReminder(inHours(8)));
      expect(notifier.planned, isEmpty);

      await engine.run();
      await reminders.refresh();

      expect(notifier.planned.keys, [old]);
      expect(notifier.planned[old]!.at, inHours(5));
    });
  });

  group('opening a task', () {
    Future<TaskReminderRead> open(TaskRow task, {bool calendar = true}) =>
        notes.refreshOnOpen(api, task.id, calendarReadable: calendar);
    int reads() => server.requests.where((r) => r == 'GET /reminders').length;

    test('reads the reminder the server keeps', () async {
      final task = await syncedTask();
      server.addReminder('task', task.serverId!, inHours(5));

      expect(await open(task), TaskReminderRead.read);

      expect(
        await tasks.reminderOf(task.id),
        TaskReminderState(known: true, remindAt: inHours(5)),
      );
    });

    test('notes that there is none', () async {
      final task = await syncedTask();
      expect(await tasks.reminderOf(task.id), const TaskReminderState());

      expect(await open(task), TaskReminderRead.read);

      expect(
        await tasks.reminderOf(task.id),
        const TaskReminderState(known: true),
      );
    });

    test("does not show somebody else's reminder", () async {
      final task = await syncedTask();
      server.addReminder('task', task.serverId!, inHours(5), {'created_by': 2});

      await open(task);

      expect(
        await tasks.reminderOf(task.id),
        const TaskReminderState(known: true),
      );
    });

    test('does not take the answer while a change waits', () async {
      final task = await syncedTask();
      server.addReminder('task', task.serverId!, inHours(5));
      server.offline = true;
      await change(task, SetReminder(inHours(8)));
      server.offline = false;

      expect(await open(task), TaskReminderRead.read);

      expect(
        await tasks.reminderOf(task.id),
        TaskReminderState(known: true, remindAt: inHours(8), waiting: true),
      );
    });

    test('does not ask without the right to the calendar', () async {
      final task = await syncedTask();

      expect(await open(task, calendar: false), TaskReminderRead.skipped);

      expect(reads(), 0);
      expect(await tasks.reminderOf(task.id), const TaskReminderState());
    });

    test('does not ask about a task the server has not seen', () async {
      server.offline = true;
      final id = await tasks.createTask(draft);
      server.offline = false;
      final task = await (db.select(
        db.tasks,
      )..where((t) => t.id.equals(id))).getSingle();

      expect(await open(task), TaskReminderRead.skipped);

      expect(reads(), 0);
      // A task made here has no reminder, and the device knows that.
      expect(await tasks.reminderOf(id), const TaskReminderState(known: true));
    });

    test('keeps what it knew without a connection', () async {
      final task = await syncedTask();
      server.addReminder('task', task.serverId!, inHours(5));
      await open(task);
      server.replaceReminders('task', task.serverId!, [inHours(9)]);
      server.offline = true;

      expect(await open(task), TaskReminderRead.failed);

      expect(
        await tasks.reminderOf(task.id),
        TaskReminderState(known: true, remindAt: inHours(5)),
      );
    });

    test('stays quiet when the server says no after all', () async {
      final task = await syncedTask();
      server.calendar = 'none';

      expect(await open(task), TaskReminderRead.failed);

      expect(await tasks.reminderOf(task.id), const TaskReminderState());
    });
  });

  group('what a task shows', () {
    test('a reminder the device has planned, without ever asking', () async {
      final (task, _) = await plannedTask();

      expect(
        await tasks.reminderOf(task.id),
        TaskReminderState(known: true, remindAt: inHours(5)),
      );
      expect(server.requests.where((r) => r == 'GET /reminders'), isEmpty);
    });

    test('nothing for a reminder that was answered', () async {
      final (task, reminder) = await plannedTask(inHours: -1);
      await reminders.answered(
        ReminderPayload.of((await plan()).singleWhere((r) => r.id == reminder)),
      );

      expect(await tasks.reminderOf(task.id), const TaskReminderState());
    });

    test('what the server said rather than what is planned', () async {
      final (task, _) = await plannedTask();
      server.replaceReminders('task', task.serverId!, [inHours(9)]);

      await notes.refresh(api, task.id);

      expect(
        await tasks.reminderOf(task.id),
        TaskReminderState(known: true, remindAt: inHours(9)),
      );
    });

    test('each change as it happens', () async {
      final task = await syncedTask();
      final seen = <TaskReminderState>[];
      final listening = tasks.watchReminder(task.id).listen(seen.add);
      await pumpEventQueue();

      await notes.refresh(api, task.id);
      await pumpEventQueue();
      await change(task, SetReminder(inHours(3)));
      await pumpEventQueue();
      await engine.run();
      await pumpEventQueue();
      await listening.cancel();

      expect(seen, [
        const TaskReminderState(),
        const TaskReminderState(known: true),
        TaskReminderState(known: true, remindAt: inHours(3), waiting: true),
        TaskReminderState(known: true, remindAt: inHours(3)),
      ]);
    });
  });
}
