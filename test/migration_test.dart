import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';

import 'generated_migrations/schema.dart';
import 'generated_migrations/schema_v1.dart' as v1;
import 'generated_migrations/schema_v2.dart' as v2;
import 'generated_migrations/schema_v3.dart' as v3;
import 'generated_migrations/schema_v4.dart' as v4;
import 'generated_migrations/schema_v5.dart' as v5;
import 'generated_migrations/schema_v6.dart' as v6;
import 'generated_migrations/schema_v7.dart' as v7;
import 'generated_migrations/schema_v8.dart' as v8;
import 'generated_migrations/schema_v9.dart' as v9;
import 'generated_migrations/schema_v10.dart' as v10;
import 'generated_migrations/schema_v11.dart' as v11;
import 'generated_migrations/schema_v12.dart' as v12;
import 'generated_migrations/schema_v13.dart' as v13;
import 'generated_migrations/schema_v14.dart' as v14;
import 'generated_migrations/schema_v15.dart' as v15;
import 'generated_migrations/schema_v16.dart' as v16;
import 'generated_migrations/schema_v17.dart' as v17;
import 'generated_migrations/schema_v18.dart' as v18;
import 'generated_migrations/schema_v19.dart' as v19;
import 'generated_migrations/schema_v20.dart' as v20;
import 'generated_migrations/schema_v21.dart' as v21;
import 'generated_migrations/schema_v22.dart' as v22;

void main() {
  late SchemaVerifier verifier;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    verifier = SchemaVerifier(GeneratedHelper());
  });

  /// What a database that never read the rewards holds of them.
  Future<void> expectNoRewards(AppDatabase db) async {
    expect(await db.select(db.rewardStandings).get(), isEmpty);
    expect(await db.select(db.rewardItems).get(), isEmpty);
    expect(await db.select(db.rewardRequests).get(), isEmpty);
    expect(await db.select(db.rewardEntries).get(), isEmpty);
    // Nor of the areas it only reads.
    expect(await db.select(db.areaRows).get(), isEmpty);
  }

  test(
    'version 1 becomes version 23 and keeps tasks and waiting changes',
    () async {
      final schema = await verifier.schemaAt(1);

      final old = v1.DatabaseAtV1(schema.newConnection());
      await old.customStatement(
        "INSERT INTO tasks (id, server_id, title, status) "
        "VALUES (1, 77, 'Müll rausbringen', 'open')",
      );
      await old.customStatement(
        "INSERT INTO tasks (id, title, status) VALUES (2, 'Nur lokal', 'done')",
      );
      await old.customStatement(
        "INSERT INTO outbox (id, entity, local_id, op, payload, attempts) "
        "VALUES (5, 'task', 2, 'create', '{\"title\":\"Nur lokal\"}', 2)",
      );
      await old.customStatement(
        "INSERT INTO outbox (id, entity, local_id, op, payload) "
        "VALUES (6, 'task', 1, 'status', '{\"status\":\"done\"}')",
      );
      await old.close();

      final db = AppDatabase(schema.newConnection());
      // Also compares the migrated schema with a freshly created version 6.
      await verifier.migrateAndValidate(db, 23);

      final tasks = await (db.select(
        db.tasks,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
      expect(tasks.map((t) => (t.id, t.serverId, t.title, t.status)), [
        (1, 77, 'Müll rausbringen', 'open'),
        (2, null, 'Nur lokal', 'done'),
      ]);

      final waiting = await (db.select(
        db.outbox,
      )..orderBy([(o) => OrderingTerm.asc(o.id)])).get();
      expect(
        waiting.map((o) => (o.id, o.entity, o.localId, o.op, o.attempts)),
        [(5, 'task', 2, 'create', 2), (6, 'task', 1, 'status', 0)],
      );
      expect(waiting.map((o) => o.sendingSince), [null, null]);
      expect(await db.select(db.reminderPlan).get(), isEmpty);
      expect(await db.select(db.taskReminders).get(), isEmpty);
      expect(await db.select(db.calendarEvents).get(), isEmpty);

      // The migrated database goes on working: another change of the same
      // task merges into the one that was waiting.
      final queue = OutboxQueue(db);
      final repository = TasksRepository(
        db: db,
        queue: queue,
        onChanged: () {},
      );
      await repository.setStatus(1, TaskStatus.open);
      final after = await db.select(db.outbox).get();
      expect(after, hasLength(2));
      expect(OutboxQueue.decodePayload(after.last), {
        'status': 'open',
        'done_by_user_id': null,
      });
      await expectNoRewards(db);

      await db.close();
    },
  );

  test('version 2 becomes version 23 and keeps tasks, plan and waiting '
      'changes', () async {
    final schema = await verifier.schemaAt(2);

    final old = v2.DatabaseAtV2(schema.newConnection());
    await old.customStatement(
      "INSERT INTO tasks (id, server_id, title, status) "
      "VALUES (1, 77, 'Müll rausbringen', 'open')",
    );
    await old.customStatement(
      "INSERT INTO reminder_plan (id, entity_type, entity_id, fires_at, "
      "title, body, locale, channel, target, state) VALUES (40, 'task', 77, "
      "1795712400, 'Aufgaben', 'Müll rausbringen', 'de', 'tasks', '/tasks', "
      "'scheduled')",
    );
    await old.customStatement(
      "INSERT INTO outbox (id, entity, local_id, op, payload, attempts) "
      "VALUES (5, 'task', 1, 'status', '{\"status\":\"done\"}', 1)",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final task = await db.select(db.tasks).getSingle();
    expect((task.id, task.serverId, task.title), (1, 77, 'Müll rausbringen'));
    final planned = await db.select(db.reminderPlan).getSingle();
    expect(
      (planned.id, planned.entityId, planned.state),
      (40, 77, 'scheduled'),
    );
    expect(
      planned.firesAt.isAtSameMomentAs(
        DateTime.fromMillisecondsSinceEpoch(1795712400 * 1000),
      ),
      isTrue,
    );
    final waiting = await db.select(db.outbox).getSingle();
    expect((waiting.id, waiting.op, waiting.attempts), (5, 'status', 1));
    expect(await db.select(db.taskReminders).get(), isEmpty);
    expect(await db.select(db.calendarEvents).get(), isEmpty);
    await expectNoRewards(db);

    await db.close();
  });

  test('version 3 becomes version 23 and keeps tasks, their reminders, the '
      'plan and waiting changes', () async {
    final schema = await verifier.schemaAt(3);

    final old = v3.DatabaseAtV3(schema.newConnection());
    await old.customStatement(
      "INSERT INTO tasks (id, server_id, title, status) "
      "VALUES (1, 77, 'Müll rausbringen', 'open')",
    );
    await old.customStatement(
      "INSERT INTO task_reminders (task_id, remind_at) VALUES (1, 1795712400)",
    );
    await old.customStatement(
      "INSERT INTO reminder_plan (id, entity_type, entity_id, fires_at, "
      "title, body, locale, channel, target, state) VALUES (40, 'task', 77, "
      "1795712400, 'Aufgaben', 'Müll rausbringen', 'de', 'tasks', '/tasks', "
      "'scheduled')",
    );
    await old.customStatement(
      "INSERT INTO outbox (id, entity, local_id, op, payload, attempts) "
      "VALUES (5, 'task_reminder', 1, 'clear', '{}', 1)",
    );
    await old.customStatement(
      "INSERT INTO meta (key, value) VALUES ('household_timezone', "
      "'Europe/Berlin')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final task = await db.select(db.tasks).getSingle();
    expect((task.id, task.serverId, task.title), (1, 77, 'Müll rausbringen'));
    final reminder = await db.select(db.taskReminders).getSingle();
    expect(reminder.taskId, 1);
    expect(
      reminder.remindAt!.isAtSameMomentAs(
        DateTime.fromMillisecondsSinceEpoch(1795712400 * 1000),
      ),
      isTrue,
    );
    final planned = await db.select(db.reminderPlan).getSingle();
    expect(
      (planned.id, planned.entityId, planned.state),
      (40, 77, 'scheduled'),
    );
    final waiting = await db.select(db.outbox).getSingle();
    expect(
      (waiting.id, waiting.entity, waiting.op, waiting.attempts),
      (5, 'task_reminder', 'clear', 1),
    );
    expect(await db.readMeta('household_timezone'), 'Europe/Berlin');
    expect(await db.select(db.calendarEvents).get(), isEmpty);
    await expectNoRewards(db);

    await db.close();
  });

  test('version 4 becomes version 23 and keeps appointments, tasks, the plan '
      'and waiting changes; what is new about an appointment is not known '
      'yet', () async {
    final schema = await verifier.schemaAt(4);

    final old = v4.DatabaseAtV4(schema.newConnection());
    await old.customStatement(
      "INSERT INTO calendar_events (event_id, occurrence, series_id, title, "
      "location, starts_at, ends_at, all_day, recurrence_rule, created_by, "
      "assignees) VALUES (5, '2026-11-24T16:00:00', 5, 'Schwimmen', "
      "'Hallenbad', '2026-11-24T16:00', '2026-11-24T17:00', 0, "
      "'FREQ=WEEKLY', 1, '[{\"id\":1,\"name\":\"Ada\",\"color\":null}]')",
    );
    await old.customStatement(
      "INSERT INTO calendar_events (event_id, title, starts_at, all_day) "
      "VALUES (3, 'Wandertag', '2026-11-27', 1)",
    );
    await old.customStatement(
      "INSERT INTO tasks (id, server_id, title, status) "
      "VALUES (1, 77, 'Müll rausbringen', 'open')",
    );
    await old.customStatement(
      "INSERT INTO task_reminders (task_id, remind_at) VALUES (1, 1795712400)",
    );
    await old.customStatement(
      "INSERT INTO reminder_plan (id, entity_type, entity_id, fires_at, "
      "title, body, locale, channel, target, state) VALUES (41, 'event', 5, "
      "1795712400, 'Kalender', 'Schwimmen', 'de', 'calendar', '/calendar', "
      "'scheduled')",
    );
    await old.customStatement(
      "INSERT INTO outbox (id, entity, local_id, op, payload, attempts) "
      "VALUES (5, 'task', 1, 'status', '{\"status\":\"done\"}', 1)",
    );
    await old.customStatement(
      "INSERT INTO meta (key, value) VALUES ('calendar_window', "
      "'2026-10-01..2027-11-30')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final events = await (db.select(
      db.calendarEvents,
    )..orderBy([(e) => OrderingTerm.asc(e.eventId)])).get();
    expect(events.map((e) => (e.eventId, e.occurrence, e.title, e.startsAt)), [
      (3, '', 'Wandertag', '2026-11-27'),
      (5, '2026-11-24T16:00:00', 'Schwimmen', '2026-11-24T16:00'),
    ]);
    expect(events.last.location, 'Hallenbad');
    expect(events.last.endsAt, '2026-11-24T17:00');
    expect(events.last.recurrenceRule, 'FREQ=WEEKLY');
    expect(events.last.assignees, contains('Ada'));
    expect(events.first.allDay, isTrue);
    expect(events.map((e) => e.canOverrideOccurrence), [null, null]);
    expect(events.map((e) => e.syncTarget), [null, null]);

    final task = await db.select(db.tasks).getSingle();
    expect((task.id, task.serverId, task.title), (1, 77, 'Müll rausbringen'));
    expect((await db.select(db.taskReminders).getSingle()).taskId, 1);
    final planned = await db.select(db.reminderPlan).getSingle();
    expect(
      (planned.id, planned.entityType, planned.entityId),
      (41, 'event', 5),
    );
    final waiting = await db.select(db.outbox).getSingle();
    expect((waiting.id, waiting.op, waiting.attempts), (5, 'status', 1));
    expect(await db.readMeta('calendar_window'), '2026-10-01..2027-11-30');
    await expectNoRewards(db);

    await db.close();
  });

  test('version 5 becomes version 23 and keeps appointments with what the '
      'device knew about them, tasks with their points, the plan and waiting '
      'changes; of the rewards nothing is there yet', () async {
    final schema = await verifier.schemaAt(5);

    final old = v5.DatabaseAtV5(schema.newConnection());
    await old.customStatement(
      "INSERT INTO calendar_events (event_id, occurrence, series_id, title, "
      "starts_at, ends_at, all_day, recurrence_rule, created_by, assignees, "
      "can_override_occurrence, sync_target) VALUES (5, "
      "'2026-11-24T16:00:00', 5, 'Schwimmen', '2026-11-24T16:00', "
      "'2026-11-24T17:00', 0, 'FREQ=WEEKLY', 1, '[]', 1, 0)",
    );
    await old.customStatement(
      "INSERT INTO calendar_events (event_id, title, starts_at, all_day, "
      "sync_target) VALUES (3, 'Wandertag', '2026-11-27', 1, 1)",
    );
    await old.customStatement(
      "INSERT INTO tasks (id, server_id, title, status, points) "
      "VALUES (1, 77, 'Müll rausbringen', 'open', 9)",
    );
    await old.customStatement(
      "INSERT INTO tasks (id, title, status) VALUES (2, 'Nur lokal', 'open')",
    );
    await old.customStatement(
      "INSERT INTO task_reminders (task_id, remind_at) VALUES (1, 1795712400)",
    );
    await old.customStatement(
      "INSERT INTO reminder_plan (id, entity_type, entity_id, fires_at, "
      "title, body, locale, channel, target, state) VALUES (41, 'event', 5, "
      "1795712400, 'Kalender', 'Schwimmen', 'de', 'calendar', '/calendar', "
      "'scheduled')",
    );
    await old.customStatement(
      "INSERT INTO outbox (id, entity, local_id, op, payload, attempts) "
      "VALUES (5, 'task', 2, 'create', '{\"title\":\"Nur lokal\"}', 1)",
    );
    await old.customStatement(
      "INSERT INTO outbox (id, entity, local_id, op, payload) "
      "VALUES (6, 'task', 1, 'status', '{\"status\":\"done\"}')",
    );
    await old.customStatement(
      "INSERT INTO meta (key, value) VALUES ('calendar_window', "
      "'2026-10-01..2027-11-30')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final events = await (db.select(
      db.calendarEvents,
    )..orderBy([(e) => OrderingTerm.asc(e.eventId)])).get();
    expect(
      [
        for (final e in events)
          (e.eventId, e.title, e.canOverrideOccurrence, e.syncTarget),
      ],
      [(3, 'Wandertag', null, true), (5, 'Schwimmen', true, false)],
    );
    final tasks = await (db.select(
      db.tasks,
    )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
    expect(tasks.map((t) => (t.id, t.serverId, t.title, t.points)), [
      (1, 77, 'Müll rausbringen', 9),
      (2, null, 'Nur lokal', 0),
    ]);
    expect((await db.select(db.taskReminders).getSingle()).taskId, 1);
    expect((await db.select(db.reminderPlan).getSingle()).id, 41);
    final waiting = await (db.select(
      db.outbox,
    )..orderBy([(o) => OrderingTerm.asc(o.id)])).get();
    expect(waiting.map((o) => (o.id, o.entity, o.op, o.attempts)), [
      (5, 'task', 'create', 1),
      (6, 'task', 'status', 0),
    ]);
    expect(await db.readMeta('calendar_window'), '2026-10-01..2027-11-30');
    await expectNoRewards(db);

    // The new tables take what a sync reads.
    await db
        .into(db.rewardStandings)
        .insert(
          RewardStandingsCompanion.insert(
            userId: const Value(4),
            name: 'Kind',
            color: '#34C759',
            balance: 28,
            position: 0,
          ),
        );
    expect((await db.select(db.rewardStandings).getSingle()).balance, 28);

    await db.close();
  });

  test('signing out takes the rewards off the device', () async {
    final schema = await verifier.schemaAt(6);
    final db = AppDatabase(schema.newConnection());
    await db
        .into(db.rewardStandings)
        .insert(
          RewardStandingsCompanion.insert(
            userId: const Value(4),
            name: 'Kind',
            color: '#34C759',
            balance: 28,
            position: 0,
          ),
        );
    await db
        .into(db.rewardItems)
        .insert(
          RewardItemsCompanion.insert(
            id: const Value(3),
            name: 'Länger aufbleiben',
            cost: 20,
            position: 0,
          ),
        );
    await db
        .into(db.rewardRequests)
        .insert(
          RewardRequestsCompanion.insert(
            id: const Value(8),
            name: 'Länger aufbleiben',
            cost: 20,
            status: 'pending',
            createdAt: '2026-11-26T20:06:34Z',
            position: 0,
          ),
        );
    await db
        .into(db.rewardEntries)
        .insert(
          RewardEntriesCompanion.insert(
            id: const Value(22),
            userId: 4,
            userName: 'Kind',
            delta: -20,
            type: 'redeem',
            createdAt: '2026-11-26T20:06:34Z',
          ),
        );

    await db.wipe();

    await expectNoRewards(db);
    await db.close();
  });

  test('signing out takes the appointments off the device', () async {
    final schema = await verifier.schemaAt(4);
    final db = AppDatabase(schema.newConnection());
    await db
        .into(db.calendarEvents)
        .insert(
          CalendarEventsCompanion.insert(
            eventId: 5,
            occurrence: const Value('2026-11-24T16:00:00'),
            title: 'Schwimmen',
            startsAt: '2026-11-24T16:00',
          ),
        );
    await db
        .into(db.calendarEvents)
        .insert(
          CalendarEventsCompanion.insert(
            eventId: 5,
            occurrence: const Value('2026-12-01T16:00:00'),
            title: 'Schwimmen',
            startsAt: '2026-12-01T16:00',
          ),
        );
    expect(await db.select(db.calendarEvents).get(), hasLength(2));

    await db.wipe();

    expect(await db.select(db.calendarEvents).get(), isEmpty);
    await db.close();
  });

  test('the reminder of a task goes with the task', () async {
    final schema = await verifier.schemaAt(3);
    final db = AppDatabase(schema.newConnection());
    final kept = await db
        .into(db.tasks)
        .insert(TasksCompanion.insert(title: 'Bleibt'));
    final gone = await db
        .into(db.tasks)
        .insert(TasksCompanion.insert(title: 'Geht'));
    final at = DateTime.utc(2026, 11, 27, 17);
    for (final id in [kept, gone]) {
      await db
          .into(db.taskReminders)
          .insert(
            TaskRemindersCompanion.insert(
              taskId: Value(id),
              remindAt: Value(at),
            ),
          );
    }

    await (db.delete(db.tasks)..where((t) => t.id.equals(gone))).go();

    final left = await db.select(db.taskReminders).getSingle();
    expect(left.taskId, kept);
    expect(left.remindAt!.isAtSameMomentAs(at), isTrue);

    await db.close();
  });

  test('version 6 becomes version 23 and keeps the rewards', () async {
    final schema = await verifier.schemaAt(6);

    final old = v6.DatabaseAtV6(schema.newConnection());
    await old.customStatement(
      "INSERT INTO reward_standings (user_id, name, color, balance, "
      "position) VALUES (4, 'Kind', '#34C759', 28, 0)",
    );
    await old.customStatement(
      "INSERT INTO meta (key, value) VALUES ('rewards_read_at', "
      "'2026-11-28T10:00:00.000Z')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final standing = await db.select(db.rewardStandings).getSingle();
    expect((standing.userId, standing.balance), (4, 28));
    expect(await db.readMeta('rewards_read_at'), '2026-11-28T10:00:00.000Z');
    expect(await db.select(db.areaRows).get(), isEmpty);
    await db.close();
  });

  test('version 7 becomes version 23 and keeps a series, which counts from '
      'its due date', () async {
    final schema = await verifier.schemaAt(7);

    final old = v7.DatabaseAtV7(schema.newConnection());
    await old.customStatement(
      "INSERT INTO tasks (id, server_id, title, status, is_recurring, "
      "recurrence_rule) VALUES (1, 77, 'Müll', 'open', 1, "
      "'FREQ=WEEKLY;BYDAY=MO,TH')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final task = await db.select(db.tasks).getSingle();
    expect(task.recurrenceRule, 'FREQ=WEEKLY;BYDAY=MO,TH');
    expect(task.isRecurring, isTrue);
    expect(task.recurrenceFromCompletion, isFalse);
    await db.close();
  });

  test('version 8 becomes version 23 and keeps a series, which does not go '
      'round', () async {
    final schema = await verifier.schemaAt(8);

    final old = v8.DatabaseAtV8(schema.newConnection());
    await old.customStatement(
      "INSERT INTO tasks (id, server_id, title, status, is_recurring, "
      "recurrence_rule, recurrence_from_completion) VALUES (1, 77, 'Bad', "
      "'open', 1, 'FREQ=WEEKLY', 1)",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final task = await db.select(db.tasks).getSingle();
    expect(task.recurrenceRule, 'FREQ=WEEKLY');
    expect(task.recurrenceFromCompletion, isTrue);
    expect(task.rotationMode, null);
    expect(task.rotationPool, '[]');
    expect(task.rotationNextUser, null);
    await db.close();
  });

  test('version 9 becomes version 23 and keeps the tasks, which wait for no '
      'reminder list', () async {
    final schema = await verifier.schemaAt(9);

    final old = v9.DatabaseAtV9(schema.newConnection());
    await old.customStatement(
      "INSERT INTO tasks (id, server_id, title, status, tags) "
      "VALUES (1, 77, 'Bad', 'open', '[\"Haus\"]')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final task = await db.select(db.tasks).getSingle();
    expect(task.title, 'Bad');
    expect(task.tags, '["Haus"]');
    expect(task.syncTarget, null);
    await db.close();
  });

  test('version 10 becomes version 23 and keeps the items, which are bought '
      'at no store yet', () async {
    final schema = await verifier.schemaAt(10);

    final old = v10.DatabaseAtV10(schema.newConnection());
    await old.customStatement(
      "INSERT INTO shopping_lists (id, server_id, name) "
      "VALUES (1, 5, 'Wocheneinkauf')",
    );
    await old.customStatement(
      "INSERT INTO shopping_items (id, server_id, list_id, name, category, "
      "price_cents) VALUES (1, 9, 1, 'Brot', 'Backwaren', 249)",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final item = await db.select(db.shoppingItems).getSingle();
    expect(item.name, 'Brot');
    expect(item.priceCents, 249);
    expect(item.storeId, null);
    expect(await db.select(db.shoppingStores).get(), isEmpty);
    await db.close();
  });

  test('version 11 becomes version 23 and keeps the appointments, which '
      'count down to nothing yet', () async {
    final schema = await verifier.schemaAt(11);

    final old = v11.DatabaseAtV11(schema.newConnection());
    await old.customStatement(
      "INSERT INTO calendar_events (event_id, title, starts_at, all_day, icon, "
      "color) VALUES (3, 'Zahnarzt', '2026-12-20T10:00', 0, 'tooth', "
      "'#CE5053')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final event = await db.select(db.calendarEvents).getSingle();
    expect(event.title, 'Zahnarzt');
    expect(event.icon, 'tooth');
    expect(event.color, '#CE5053');
    expect(event.countdown, isFalse);
    await db.close();
  });

  test('version 12 becomes version 23 and keeps the appointments, whose '
      'attachment names no document yet', () async {
    final schema = await verifier.schemaAt(12);

    final old = v12.DatabaseAtV12(schema.newConnection());
    await old.customStatement(
      "INSERT INTO calendar_events (event_id, title, starts_at, all_day, icon, "
      "countdown, attachment_name) VALUES (3, 'Zahnarzt', "
      "'2026-12-20T10:00', 0, 'tooth', 1, 'brief.pdf')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final event = await db.select(db.calendarEvents).getSingle();
    expect(event.title, 'Zahnarzt');
    expect(event.countdown, isTrue);
    expect(event.attachmentName, 'brief.pdf');
    expect(event.attachmentDocumentId, null);
    await db.close();
  });

  test('version 13 becomes version 23 and keeps the appointments, of which '
      'none is known to be changed here yet', () async {
    final schema = await verifier.schemaAt(13);

    final old = v13.DatabaseAtV13(schema.newConnection());
    await old.customStatement(
      "INSERT INTO calendar_events (event_id, title, starts_at, all_day, icon, "
      "countdown, external_source) VALUES (4, 'Sommerfest', "
      "'2026-12-19T15:00', 0, 'calendar', 0, 'ics')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final event = await db.select(db.calendarEvents).getSingle();
    expect(event.title, 'Sommerfest');
    expect(event.externalSource, 'ics');
    expect(event.userModified, null);
    await db.close();
  });

  test('version 14 becomes version 23 and keeps the tasks, which count '
      'down to nothing yet', () async {
    final schema = await verifier.schemaAt(14);

    final old = v14.DatabaseAtV14(schema.newConnection());
    await old.customStatement(
      "INSERT INTO tasks (id, server_id, title, status, due_date, locked) "
      "VALUES (1, 77, 'Steuer abgeben', 'open', '2027-01-10', 1)",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final task = await db.select(db.tasks).getSingle();
    expect(task.title, 'Steuer abgeben');
    expect(task.dueDate, '2027-01-10');
    expect(task.locked, isTrue);
    expect(task.countdown, isFalse);
    await db.close();
  });

  test('version 15 becomes version 23 and keeps the appointments, of which '
      'the device does not know the calendar yet', () async {
    final schema = await verifier.schemaAt(15);

    final old = v15.DatabaseAtV15(schema.newConnection());
    await old.customStatement(
      "INSERT INTO calendar_events (event_id, occurrence, title, starts_at, "
      "external_source, source_name) "
      "VALUES (7, '', 'Chorprobe', '2026-12-23T19:00', 'caldav', 'Familie')",
    );
    await old.customStatement(
      "INSERT INTO meta (key, value) VALUES "
      "('calendar_read_at', '2026-12-20T12:00:00.000'), "
      "('calendar_window', '2026-11-01..2027-06-30')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final event = await db.select(db.calendarEvents).getSingle();
    expect(event.title, 'Chorprobe');
    expect(event.sourceName, 'Familie');
    expect(event.sourceKey, null);
    // The next sync reads the appointments again, for their calendars.
    expect(await db.readMeta('calendar_read_at'), null);
    expect(await db.readMeta('calendar_window'), '2026-11-01..2027-06-30');
    await db.close();
  });

  test('version 16 becomes version 23 and keeps tasks and appointments, of '
      'which the device does not know the bell yet', () async {
    final schema = await verifier.schemaAt(16);

    final old = v16.DatabaseAtV16(schema.newConnection());
    await old.customStatement(
      "INSERT INTO tasks (server_id, title) VALUES (7, 'Geschenk kaufen')",
    );
    await old.customStatement(
      "INSERT INTO calendar_events (event_id, occurrence, title, starts_at) "
      "VALUES (13, '', 'Kinderturnen', '2026-12-22T18:30')",
    );
    await old.customStatement(
      "INSERT INTO meta (key, value) VALUES "
      "('calendar_read_at', '2026-12-20T12:00:00.000'), "
      "('calendar_window', '2026-11-01..2027-06-30')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final task = await db.select(db.tasks).getSingle();
    expect(task.title, 'Geschenk kaufen');
    expect(task.hasReminder, null);
    final event = await db.select(db.calendarEvents).getSingle();
    expect(event.title, 'Kinderturnen');
    expect(event.hasReminder, null);
    // The next sync reads the appointments again, with the bell.
    expect(await db.readMeta('calendar_read_at'), null);
    expect(await db.readMeta('calendar_window'), '2026-11-01..2027-06-30');
    await db.close();
  });

  test('version 17 becomes version 23 and keeps the shopping items, of which '
      'the device does not know an estimate yet', () async {
    final schema = await verifier.schemaAt(17);

    final old = v17.DatabaseAtV17(schema.newConnection());
    await old.customStatement(
      "INSERT INTO shopping_lists (id, server_id, name) "
      "VALUES (1, 3, 'Wocheneinkauf')",
    );
    await old.customStatement(
      "INSERT INTO shopping_items (server_id, list_id, name, category, "
      "price_cents) VALUES (9, 1, 'Milch', 'Milchprodukte', 129)",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final item = await db.select(db.shoppingItems).getSingle();
    expect((item.name, item.priceCents), ('Milch', 129));
    expect(item.estimatedPriceCents, null);
    await db.close();
  });

  test('version 18 becomes version 23 and keeps the bookings of points, of '
      'which the device does not know the request text yet', () async {
    final schema = await verifier.schemaAt(18);

    final old = v18.DatabaseAtV18(schema.newConnection());
    await old.customStatement(
      "INSERT INTO reward_entries (id, user_id, user_name, delta, type, "
      "reason, created_at) VALUES (5, 4, 'Kind', -10, 'redeem', 'Kino', "
      "'2026-12-20T10:00:00Z')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final entry = await db.select(db.rewardEntries).getSingle();
    expect((entry.reason, entry.delta, entry.note), ('Kino', -10, null));
    await db.close();
  });

  test('version 19 becomes version 23 and keeps the appointments, of which '
      'the device does not know the thin bands yet', () async {
    final schema = await verifier.schemaAt(19);

    final old = v19.DatabaseAtV19(schema.newConnection());
    await old.customStatement(
      "INSERT INTO calendar_events (event_id, occurrence, title, starts_at) "
      "VALUES (13, '', 'Ferienwoche', '2026-12-22')",
    );
    await old.customStatement(
      "INSERT INTO meta (key, value) VALUES "
      "('calendar_read_at', '2026-12-20T12:00:00.000'), "
      "('calendar_window', '2026-11-01..2027-06-30')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final event = await db.select(db.calendarEvents).getSingle();
    expect(event.title, 'Ferienwoche');
    expect((event.isMarker, event.birthdayPeople), (false, null));
    // The next sync reads the appointments again, with the bands.
    expect(await db.readMeta('calendar_read_at'), null);
    expect(await db.readMeta('calendar_window'), '2026-11-01..2027-06-30');
    await db.close();
  });

  test('version 20 becomes version 23 and keeps the tasks, of which the '
      'device does not know the reminder list yet', () async {
    final schema = await verifier.schemaAt(20);

    final old = v20.DatabaseAtV20(schema.newConnection());
    await old.customStatement(
      "INSERT INTO tasks (id, server_id, title, external_source) "
      "VALUES (1, 7, 'Milch', 'caldav')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final task = await db.select(db.tasks).getSingle();
    expect((task.title, task.externalSource), ('Milch', 'caldav'));
    expect(
      (task.syncedListId, task.syncedListName, task.syncedListAccount),
      (null, null, null),
    );
    await db.close();
  });

  test('version 21 becomes version 23 and keeps the tasks, of which none is '
      'a routine', () async {
    final schema = await verifier.schemaAt(21);

    final old = v21.DatabaseAtV21(schema.newConnection());
    await old.customStatement(
      "INSERT INTO tasks (id, server_id, title, due_date, recurrence_rule) "
      "VALUES (1, 7, 'Lüften', '2026-12-30', 'FREQ=DAILY')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final task = await db.select(db.tasks).getSingle();
    expect(
      (task.title, task.dueDate, task.recurrenceRule),
      ('Lüften', '2026-12-30', 'FREQ=DAILY'),
    );
    expect(
      (task.isRoutine, task.lastDoneAt, task.lastDoneBy),
      (false, null, null),
    );
    await db.close();
  });

  test('version 22 becomes version 23 and reads the shopping lists again, to '
      'know where each item is to be bought', () async {
    final schema = await verifier.schemaAt(22);

    final old = v22.DatabaseAtV22(schema.newConnection());
    await old.customStatement(
      "INSERT INTO shopping_lists (id, server_id, name, held_version) "
      "VALUES (1, 3, 'Wocheneinkauf', 5)",
    );
    await old.customStatement(
      "INSERT INTO shopping_items (server_id, list_id, name, category, "
      "store_id) VALUES (9, 1, 'Milch', 'Milchprodukte', 4)",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final item = await db.select(db.shoppingItems).getSingle();
    expect((item.name, item.storeId, item.plannedStoreId), ('Milch', 4, null));
    expect((await db.select(db.shoppingLists).getSingle()).heldVersion, null);
    await db.close();
  });
}
