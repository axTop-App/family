import 'dart:ui';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_answers.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_notifier.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_origins.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_planner.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_service.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/sync/sync_lock.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/events.dart';
import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

void main() {
  late FakeServer server;
  late AppDatabase db;
  late OutboxQueue queue;
  late SyncEngine engine;
  late FakeNotifier notifier;
  late MemorySessionStore store;
  late FakeJobs jobs;
  late ReminderService reminders;
  late TasksRepository tasks;
  late ReminderAnswers answers;
  late DateTime now;
  var language = const Locale('de');

  DateTime clock() => now;
  Duration hours(int n) => Duration(hours: n);

  setUpAll(initializeDateFormatting);

  setUp(() {
    now = DateTime.utc(2026, 11, 25, 12);
    language = const Locale('de');
    server = FakeServer()..clock = clock;
    db = AppDatabase(NativeDatabase.memory());
    queue = OutboxQueue(db, clock: clock);
    notifier = FakeNotifier();
    store = MemorySessionStore();
    jobs = FakeJobs();
    final api = ApiClient(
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
      settings: store,
      api: api,
      lock: SyncLock(db, clock: clock),
      clock: clock,
      texts: () => lookupAppLocalizations(language),
    );
    tasks = TasksRepository(
      db: db,
      queue: queue,
      onChanged: () {},
      reminders: reminders,
    );
    answers = ReminderAnswers(
      db: db,
      reminders: reminders,
      tasks: tasks,
      jobs: jobs,
    );
  });

  tearDown(() => db.close());

  Future<List<PlannedReminderRow>> plan() => db.select(db.reminderPlan).get();
  Future<PlannedReminderRow> row(int id) async =>
      (await plan()).singleWhere((r) => r.id == id);
  Future<List<OutboxRow>> waiting() => db.select(db.outbox).get();
  Future<TaskRow> localTask(int serverId) => (db.select(
    db.tasks,
  )..where((t) => t.serverId.equals(serverId))).getSingle();

  /// A task with a reminder, known to the device and planned.
  Future<(int task, int reminder)> plannedTask({
    Duration at = const Duration(hours: 5),
    String title = 'Müll rausbringen',
  }) async {
    final task = server.addTask(title);
    final reminder = server.addReminder('task', task, now.add(at));
    await engine.run();
    await reminders.refresh();
    return (task, reminder);
  }

  /// The payload the notification of a reminder carries.
  Future<ReminderPayload> payloadOf(int id) async =>
      ReminderPayload.of(await row(id));

  group('Plan nachführen', () {
    test('a new reminder on the server is planned on the device', () async {
      final (_, id) = await plannedTask();

      final planned = notifier.planned[id]!;
      expect(planned.at, now.add(hours(5)));
      expect(planned.exact, isTrue);
      expect(planned.notification.title, 'Aufgaben');
      expect(planned.notification.body, 'Müll rausbringen');
      expect(planned.notification.channel, ReminderChannel.tasks);
      expect(planned.notification.completable, isTrue);
      expect((await row(id)).state, ReminderState.planned);
      expect(notifier.prepared, isTrue);
    });

    test('a moved reminder fires at the new time, not at the old', () async {
      final (task, before) = await plannedTask();

      final after = server.replaceReminders('task', task, [
        now.add(hours(8)),
      ]).single;
      expect(await reminders.refresh(), RefreshOutcome.refreshed);

      expect(notifier.planned.keys, [after]);
      expect(notifier.planned[after]!.at, now.add(hours(8)));
      expect((await plan()).map((r) => r.id), [after]);
      expect(notifier.calls, contains('cancel $before'));
    });

    test('a reminder that fell away on the server does not fire', () async {
      // Somebody else finished the task.
      final (task, id) = await plannedTask();

      server.tasks[task]!['status'] = 'done';
      await reminders.refresh();

      expect(notifier.planned, isEmpty);
      expect(await plan(), isEmpty);
      expect(notifier.calls, contains('cancel $id'));
    });

    test('without a connection the plan stays as it is', () async {
      final (_, id) = await plannedTask();
      final before = await plan();

      server.offline = true;
      await expectLater(
        reminders.refresh(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.network,
          ),
        ),
      );

      expect(notifier.planned.keys, [id]);
      expect(await plan(), before);
      // The lock is free again for the next sync.
      server.offline = false;
      expect((await engine.run()).busy, isFalse);
    });

    test('every kind is planned, an event in its own category', () async {
      final id = server.addReminder('event', 7, now.add(hours(2)), {
        'entity_title': 'Zahnarzt',
      });

      await reminders.refresh();

      final planned = notifier.planned[id]!.notification;
      expect((planned.title, planned.body), ('Kalender', 'Zahnarzt'));
      expect(planned.channel, ReminderChannel.calendar);
      expect(planned.completable, isFalse);
      expect((await row(id)).target, '/calendar');
    });

    test(
      'of more than 50 only the 50 earliest are handed to the system',
      () async {
        for (var i = 1; i <= 60; i++) {
          server.addReminder('event', i, now.add(hours(i)), {
            'entity_title': 'Termin $i',
          });
        }

        await reminders.refresh();
        expect(notifier.planned, hasLength(50));
        final latest = notifier.planned.values
            .map((p) => p.at)
            .reduce((a, b) => a.isAfter(b) ? a : b);
        expect(latest, now.add(hours(50)));

        // Three hours on, three have fired; the next three move up.
        now = now.add(const Duration(hours: 3, minutes: 1));
        notifier.fireDue(now);
        await reminders.refresh();
        expect(notifier.planned, hasLength(50));
        expect(notifier.visible, hasLength(3));
      },
    );

    test(
      'the system may refuse exact timing; it is planned all the same',
      () async {
        notifier.exactTimingAllowed = false;

        final (_, id) = await plannedTask();

        expect(notifier.planned[id]!.exact, isFalse);
      },
    );

    test(
      'once exact timing is allowed, what is planned becomes exact',
      () async {
        notifier.exactTimingAllowed = false;
        final (_, id) = await plannedTask();
        expect(notifier.planned[id]!.exact, isFalse);

        // The person grants the right in the system settings.
        notifier.exactTimingAllowed = true;
        notifier.calls.clear();
        await reminders.refresh();

        expect(notifier.planned[id]!.exact, isTrue);
        expect(
          notifier.planned[id]!.at.isAtSameMomentAs(now.add(hours(5))),
          isTrue,
        );
        expect(notifier.calls, ['schedule $id']);

        // And nothing is handed over again while nothing changes.
        notifier.calls.clear();
        await reminders.refresh();
        expect(notifier.calls, isEmpty);

        // Taken away again: still planned, no longer exact.
        notifier.exactTimingAllowed = false;
        await reminders.refresh();
        expect(notifier.planned[id]!.exact, isFalse);
      },
    );

    test('another app language rewords what is planned', () async {
      final (_, id) = await plannedTask();

      language = const Locale('en');
      await reminders.refresh();

      expect(notifier.planned[id]!.notification.title, 'Tasks');
      expect((await row(id)).locale, 'en');
    });

    test('while a sync holds the database nothing is touched', () async {
      server.addReminder('event', 7, now.add(hours(2)));
      final other = SyncLock(db, owner: 'sync', clock: clock);
      await other.acquire();

      expect(await reminders.refresh(), RefreshOutcome.busy);

      expect(server.requests, isEmpty);
      expect(notifier.planned, isEmpty);
    });
  });

  group('Verpasste Erinnerungen nachholen', () {
    test(
      'what became due before the device knew shows at once, once',
      () async {
        final task = server.addTask('Müll rausbringen');
        final id = server.addReminder('task', task, now.subtract(hours(1)));
        server.addReminder('task', task, now.subtract(hours(30)));
        await engine.run();

        await reminders.refresh();

        expect(notifier.visible.keys, [id]);
        expect((await row(id)).state, ReminderState.shown);

        notifier.calls.clear();
        await reminders.refresh();
        expect(notifier.calls, isEmpty);
      },
    );

    test('a planned reminder that fired is not shown a second time', () async {
      final (_, id) = await plannedTask(at: const Duration(minutes: 10));

      now = now.add(const Duration(minutes: 11));
      notifier.fireDue(now);
      notifier.calls.clear();
      await reminders.refresh();

      expect(notifier.calls, isEmpty);
      expect(notifier.visible.keys, [id]);
      expect((await row(id)).state, ReminderState.shown);
    });
  });

  group('Einstellung je Gerät', () {
    test(
      'turned off: everything planned goes and nothing new is planned',
      () async {
        final (_, id) = await plannedTask();
        server.requests.clear();

        store.enabled = false;
        expect(await reminders.refresh(), RefreshOutcome.inactive);

        expect(notifier.planned, isEmpty);
        expect(await plan(), isEmpty);
        expect(notifier.calls, contains('cancel $id'));
        // The server is not even asked, and nothing there changes.
        expect(server.requests, isEmpty);
        expect(server.reminders[id]!['dismissed'], 0);
      },
    );

    test('turned on again: what is ahead is planned at once', () async {
      final (_, id) = await plannedTask();
      store.enabled = false;
      await reminders.refresh();

      store.enabled = true;
      expect(await reminders.refresh(), RefreshOutcome.refreshed);

      expect(notifier.planned.keys, [id]);
    });

    test('while the system blocks notifications nothing is planned', () async {
      notifier.notificationsAllowed = false;
      final (_, id) = await plannedTask();
      expect(notifier.planned, isEmpty);

      notifier.notificationsAllowed = true;
      await reminders.refresh();
      expect(notifier.planned.keys, [id]);
    });
  });

  group('Kein Zugriff auf Erinnerungen', () {
    test('a refused read removes what is planned and is remembered', () async {
      final (_, id) = await plannedTask();
      expect(await reminders.accessDenied(), isFalse);

      server.failures.add((
        method: 'GET',
        path: '/reminders/upcoming',
        status: 403,
      ));
      expect(await reminders.refresh(), RefreshOutcome.noAccess);

      expect(notifier.planned, isEmpty);
      expect(await plan(), isEmpty);
      expect(await reminders.accessDenied(), isTrue);

      // Once the account may read again, the plan comes back.
      expect(await reminders.refresh(), RefreshOutcome.refreshed);
      expect(notifier.planned.keys, [id]);
      expect(await reminders.accessDenied(), isFalse);
    });

    test('an ended sign-in is passed on and leaves the plan alone', () async {
      final (_, id) = await plannedTask();

      server.credential = 'another';
      await expectLater(
        reminders.refresh(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.unauthorized,
          ),
        ),
      );
      expect(notifier.planned.keys, [id]);

      await reminders.removeAll();
      expect(notifier.planned, isEmpty);
      expect(await plan(), isEmpty);
    });
  });

  group('Verwerfen auf dem Server', () {
    /// A reminder that is due and showing on the device.
    Future<(int task, int reminder)> shownTask() async {
      final task = server.addTask('Müll rausbringen');
      final id = server.addReminder('task', task, now.subtract(hours(1)));
      await engine.run();
      await reminders.refresh();
      expect(notifier.visible.keys, [id]);
      return (task, id);
    }

    test('tapped with a connection: no longer due in the web app', () async {
      final (_, id) = await shownTask();

      await answers.tapped(await payloadOf(id));
      expect(await waiting(), hasLength(1));
      await engine.run();

      expect(server.reminders[id]!['dismissed'], 1);
      expect(await waiting(), isEmpty);
      expect(notifier.visible, isEmpty);
      // The server lists it no longer, so the device forgets it.
      await reminders.refresh();
      expect(await plan(), isEmpty);
    });

    test('tapped without a connection: it waits and arrives later', () async {
      final (_, id) = await shownTask();

      server.offline = true;
      await answers.tapped(await payloadOf(id));
      await expectLater(engine.run(), throwsA(isA<ApiException>()));
      final queued = (await waiting()).single;
      expect(
        (queued.entity, queued.op, queued.localId),
        (OutboxEntity.reminder, OutboxOp.dismiss, id),
      );
      expect(server.reminders[id]!['dismissed'], 0);

      server.offline = false;
      await engine.run();
      expect(server.reminders[id]!['dismissed'], 1);
      expect(await waiting(), isEmpty);
    });

    test('a tap is not caught up again while its dismissal waits', () async {
      final (_, id) = await shownTask();
      await answers.tapped(await payloadOf(id));
      notifier.calls.clear();

      // The server still lists it as due.
      await reminders.refresh();

      expect(notifier.visible, isEmpty);
      expect(notifier.calls, isEmpty);
      expect((await row(id)).state, ReminderState.dismissed);
    });

    test('a reminder the server no longer knows is dropped quietly', () async {
      final (_, id) = await shownTask();
      await answers.tapped(await payloadOf(id));

      server.reminders.remove(id);
      final report = await engine.run();

      expect(report.refused, 0);
      expect(await waiting(), isEmpty);
      expect(await db.select(db.syncIssues).get(), isEmpty);
    });

    test(
      'a refused dismissal is listed and the notification stays away',
      () async {
        // The account may not write in this area.
        final (_, id) = await shownTask();
        await answers.tapped(await payloadOf(id));

        server.failures.add((
          method: 'PATCH',
          path: '/reminders/',
          status: 403,
        ));
        final report = await engine.run();

        expect(report.refused, 1);
        expect(await waiting(), isEmpty);
        final issue = (await db.select(db.syncIssues).get()).single;
        expect(
          (issue.entity, issue.op, issue.subject),
          (OutboxEntity.reminder, OutboxOp.dismiss, 'Müll rausbringen'),
        );
        // Still due in the web app, but not brought back on the device.
        expect(server.reminders[id]!['dismissed'], 0);
        await reminders.refresh();
        expect(notifier.visible, isEmpty);
      },
    );

    test('tapping twice sends one dismissal', () async {
      final (_, id) = await shownTask();
      final payload = await payloadOf(id);

      await answers.tapped(payload);
      await answers.tapped(payload);

      expect(await waiting(), hasLength(1));
    });
  });

  group('Antippen öffnet das Ziel', () {
    ReminderPayload payload(
      String kind, {
      int entity = 4,
      String target = '',
    }) => ReminderPayload(
      id: 9,
      entityType: kind,
      entityId: entity,
      entityTitle: 'x',
      firesAt: now,
      title: 't',
      body: 'b',
      locale: 'de',
      channel: 'household',
      target: target,
    );

    test('a task the device has opens in the app', () async {
      final (task, id) = await plannedTask(at: const Duration(minutes: -5));
      final local = await localTask(task);

      final destination = await answers.tapped(await payloadOf(id));

      expect(destination, '/tasks/${local.id}');
    });

    test('a task the device does not have opens the task list', () async {
      final destination = await answers.tapped(payload('task', entity: 4711));

      expect(destination, '/tasks');
    });

    Future<void> hold(CalendarEventRow row) =>
        db.into(db.calendarEvents).insert(row);

    test('an appointment the device has opens in the app', () async {
      await hold(event('Elternabend', '2026-11-26T19:00', id: 2));

      final destination = await answers.tapped(payload('event', entity: 2));

      expect(destination, '/calendar/event/2');
    });

    test('a reminder of a series opens the occurrence it was about', () async {
      // Tuesdays at 16:00 in Berlin, which is 15:00 UTC; it is Wednesday
      // noon, and the reminder is due at that hour.
      for (final day in ['2026-11-24', '2026-12-01', '2026-12-08']) {
        await hold(
          event(
            'Schwimmen',
            '${day}T16:00',
            end: '${day}T17:00',
            id: 5,
            seriesId: 5,
            occurrence: '${day}T16:00:00',
          ),
        );
      }
      await db.writeMeta(householdTimezoneKey, 'Europe/Berlin');

      final destination = await answers.tapped(payload('event', entity: 5));

      expect(destination, '/calendar/event/5?occ=2026-12-01T16%3A00%3A00');
    });

    test('an occurrence somebody moved is found by its series', () async {
      await hold(
        event(
          'Schwimmen (Halle B)',
          '2026-12-01T17:30',
          id: 8,
          seriesId: 5,
          occurrence: '2026-12-01T16:00:00',
        ),
      );

      final destination = await answers.tapped(payload('event', entity: 5));

      expect(destination, '/calendar/event/8?occ=2026-12-01T16%3A00%3A00');
    });

    test('an appointment the device does not have opens the calendar at '
        'the day of the reminder', () async {
      await hold(event('Etwas anderes', '2026-11-26T19:00', id: 3));

      final destination = await answers.tapped(payload('event', entity: 4711));

      final day = dayOfClock(now.toLocal());
      expect(destination, '/calendar?day=$day');
    });

    test('any other kind opens its area in the app', () {
      for (final (kind, route) in [
        ('waste_pickup', '/more/waste'),
        ('fasting_goal', '/more/health'),
        ('subscription', '/more/budget/subscriptions'),
        ('something_new', '/today'),
      ]) {
        expect(
          reminderDestination(payload(kind, target: '/waste')),
          route,
          reason: kind,
        );
      }
    });

    test('an item of the inventory and a document open themselves', () {
      expect(
        reminderDestination(payload('inventory_item', entity: 12)),
        '/more/inventory/12',
      );
      expect(
        reminderDestination(payload('document_expiry', entity: 3)),
        '/more/documents/3',
      );
    });

    test('a page named by the server does not count', () {
      expect(
        reminderDestination(
          payload('shopping_move_returned', target: '/shopping?list=3'),
        ),
        '/shopping',
      );
      expect(
        reminderDestination(
          payload('waste_pickup', target: '//fremd.example/x'),
        ),
        '/more/waste',
      );
    });

    test('the page of the app is planned with the reminder', () async {
      final id = server.addReminder(
        'shopping_move_returned',
        5,
        now.add(hours(1)),
        {'entity_title': 'Milch', 'target_url': '/shopping?list=3'},
      );
      final foreign = server.addReminder('event', 6, now.add(hours(1)), {
        'entity_title': 'Zahnarzt',
        'target_url': '//fremd.example/x',
      });

      await reminders.refresh();

      expect((await row(id)).target, '/shopping');
      expect((await row(foreign)).target, '/calendar');
    });
  });

  group('Aktion „Erledigt“', () {
    Future<(int task, int reminder)> shownTask() async {
      final (task, id) = await plannedTask(at: const Duration(minutes: 10));
      now = now.add(const Duration(minutes: 10));
      notifier.fireDue(now);
      expect(notifier.visible.keys, [id]);
      return (task, id);
    }

    test(
      'with a connection the task is done on the server soon after',
      () async {
        final (task, id) = await shownTask();

        await answers.done(await payloadOf(id));

        expect(notifier.visible, isEmpty);
        expect((await localTask(task)).status, 'done');
        expect(jobs.soon, 1);
        // What the background run does next, without the app being opened.
        await engine.run();
        expect(server.tasks[task]!['status'], 'done');
        expect(server.reminders[id]!['dismissed'], 1);
        expect(await waiting(), isEmpty);
      },
    );

    test(
      'without a connection it counts on the device and arrives later',
      () async {
        final (task, id) = await shownTask();

        server.offline = true;
        await answers.done(await payloadOf(id));
        await expectLater(engine.run(), throwsA(isA<ApiException>()));

        expect(notifier.visible, isEmpty);
        expect((await localTask(task)).status, 'done');
        expect((await waiting()).map((o) => (o.entity, o.op)), [
          (OutboxEntity.task, OutboxOp.status),
          (OutboxEntity.reminder, OutboxOp.dismiss),
        ]);
        expect(server.tasks[task]!['status'], 'open');

        server.offline = false;
        await engine.run();
        expect(server.tasks[task]!['status'], 'done');
        expect(server.reminders[id]!['dismissed'], 1);
      },
    );

    test('a refused completion puts the task back and is listed', () async {
      final (task, id) = await shownTask();
      await answers.done(await payloadOf(id));

      server.failures.add((method: 'PATCH', path: '/tasks/', status: 403));
      final report = await engine.run();

      expect(report.refused, 1);
      expect((await localTask(task)).status, 'open');
      final issue = (await db.select(db.syncIssues).get()).single;
      expect(
        (issue.entity, issue.op, issue.subject),
        (OutboxEntity.task, OutboxOp.status, 'Müll rausbringen'),
      );
    });

    test('it works for a reminder the device has forgotten', () async {
      final (task, id) = await shownTask();
      final payload = await payloadOf(id);
      await (db.delete(db.reminderPlan)).go();

      await answers.done(payload);
      await engine.run();

      expect(server.tasks[task]!['status'], 'done');
      expect(server.reminders[id]!['dismissed'], 1);
    });

    test('a task the device does not have keeps its notification', () async {
      final payload = ReminderPayload(
        id: 9,
        entityType: 'task',
        entityId: 4711,
        entityTitle: 'Fremd',
        firesAt: now,
        title: 'Aufgaben',
        body: 'Fremd',
        locale: 'de',
        channel: 'tasks',
        target: '/tasks',
      );

      await answers.done(payload);

      expect(notifier.visible.keys, [9]);
      expect(await waiting(), isEmpty);
      expect(jobs.soon, 0);
    });
  });

  group('Aktion „Später“', () {
    test('it comes again an hour later and the server hears nothing', () async {
      final (_, id) = await plannedTask(at: const Duration(minutes: 10));
      now = now.add(const Duration(minutes: 10));
      notifier.fireDue(now);
      final payload = await payloadOf(id);
      // Choosing an action takes the notification out of the tray.
      notifier.visible.remove(id);
      server.requests.clear();
      notifier.calls.clear();

      await answers.later(payload);

      expect(server.requests, isEmpty);
      expect(await waiting(), isEmpty);
      expect(notifier.calls, ['schedule $id']);
      expect(notifier.planned[id]!.at, now.add(hours(1)));
      expect(notifier.planned[id]!.notification.body, 'Müll rausbringen');
      final snoozed = await row(id);
      expect(snoozed.state, ReminderState.snoozed);
      expect(snoozed.snoozedUntil!.isAtSameMomentAs(now.add(hours(1))), isTrue);
      expect(jobs.soon, 0);

      // It stays due in the web app and stays planned across a refresh.
      await reminders.refresh();
      expect(server.reminders[id]!['dismissed'], 0);
      expect(notifier.planned.keys, [id]);

      now = now.add(const Duration(minutes: 61));
      notifier.fireDue(now);
      expect(notifier.visible.keys, [id]);
    });

    test('it does not come back once the task is done elsewhere', () async {
      final (task, id) = await plannedTask(at: const Duration(minutes: 10));
      now = now.add(const Duration(minutes: 10));
      notifier.fireDue(now);
      await answers.later(await payloadOf(id));

      server.tasks[task]!['status'] = 'done';
      await engine.run();
      await reminders.refresh();

      expect(notifier.planned, isEmpty);
      expect(await plan(), isEmpty);
    });

    test('it does not come back once dismissed in the web app', () async {
      final (_, id) = await plannedTask(at: const Duration(minutes: 10));
      now = now.add(const Duration(minutes: 10));
      notifier.fireDue(now);
      await answers.later(await payloadOf(id));

      server.dismissReminder(id);
      await reminders.refresh();

      expect(notifier.planned, isEmpty);
    });

    test('it works for a reminder the device has forgotten', () async {
      final (_, id) = await plannedTask(at: const Duration(minutes: 10));
      final payload = await payloadOf(id);
      await (db.delete(db.reminderPlan)).go();

      await answers.later(payload);

      expect(notifier.planned[id]!.at, now.add(hours(1)));
      expect((await row(id)).state, ReminderState.snoozed);
    });
  });

  group('In der App Erledigtes erinnert nicht', () {
    test('ticking a task off removes its planned reminder', () async {
      final (task, id) = await plannedTask();

      await tasks.setStatus((await localTask(task)).id, TaskStatus.done);

      expect(notifier.planned, isEmpty);
      expect(await plan(), isEmpty);
      // It never appeared, so there is nothing to dismiss.
      expect((await waiting()).map((o) => o.entity), [OutboxEntity.task]);
    });

    test(
      'also without a connection, while the server still lists it',
      () async {
        final (task, id) = await plannedTask();

        server.offline = true;
        await tasks.setStatus((await localTask(task)).id, TaskStatus.done);
        expect(notifier.planned, isEmpty);

        // The reminders can be read again before the change got through.
        server.offline = false;
        await reminders.refresh();
        expect(server.tasks[task]!['status'], 'open');
        expect(notifier.planned, isEmpty);
        expect(notifier.calls.where((c) => c == 'schedule $id'), hasLength(1));
      },
    );

    test(
      'a reminder that already appeared is dismissed on the server',
      () async {
        final (task, id) = await plannedTask(at: const Duration(minutes: 10));
        now = now.add(const Duration(minutes: 10));
        notifier.fireDue(now);

        await tasks.setStatus((await localTask(task)).id, TaskStatus.done);

        expect(notifier.visible, isEmpty);
        expect((await row(id)).state, ReminderState.dismissed);
        await engine.run();
        expect(server.reminders[id]!['dismissed'], 1);
        expect(server.tasks[task]!['status'], 'done');
      },
    );

    test('deleting a task removes its reminders, appeared or not', () async {
      final task = server.addTask('Wohnung putzen');
      final shown = server.addReminder('task', task, now.subtract(hours(1)));
      final ahead = server.addReminder('task', task, now.add(hours(3)));
      await engine.run();
      await reminders.refresh();
      expect(notifier.visible.keys, [shown]);
      expect(notifier.planned.keys, [ahead]);

      server.offline = true;
      await tasks.deleteTask((await localTask(task)).id);

      expect(notifier.visible, isEmpty);
      expect(notifier.planned, isEmpty);
      expect((await waiting()).map((o) => (o.entity, o.op)), [
        (OutboxEntity.reminder, OutboxOp.dismiss),
        (OutboxEntity.task, OutboxOp.delete),
      ]);
    });

    test('a reopened task is planned again by the next refresh', () async {
      final (task, id) = await plannedTask();
      final local = (await localTask(task)).id;
      await tasks.setStatus(local, TaskStatus.done);
      await engine.run();
      await reminders.refresh();
      expect(notifier.planned, isEmpty);

      await tasks.setStatus(local, TaskStatus.open);
      await engine.run();
      await reminders.refresh();

      expect(notifier.planned.keys, [id]);
      expect(notifier.planned[id]!.at, now.add(hours(5)));
    });

    test(
      'a task finished elsewhere takes its visible reminder along',
      () async {
        final (task, id) = await plannedTask(at: const Duration(minutes: 10));
        now = now.add(const Duration(minutes: 10));
        notifier.fireDue(now);

        server.tasks[task]!['status'] = 'done';
        await engine.run();
        await reminders.refresh();

        expect(notifier.visible, isEmpty);
        expect(await plan(), isEmpty);
      },
    );
  });
  group('In der App geänderter Termin', () {
    /// An appointment tomorrow at ten in Berlin with a reminder an hour
    /// before, known to the device and planned.
    Future<(int event, int reminder)> plannedEvent({
      String title = 'Zahnarzt',
      Duration at = const Duration(hours: 20),
    }) async {
      final event = server.addEvent(title, '2026-11-26T10:00');
      final reminder = server.addReminder('event', event, now.add(at), {
        'entity_title': title,
      });
      await reminders.refresh();
      return (event, reminder);
    }

    test('what was planned for a moved appointment no longer fires, also '
        'when the plan cannot be brought in line', () async {
      final (event, id) = await plannedEvent();
      expect(notifier.planned.keys, [id]);

      server.offline = true;
      final stale = await reminders.replaceEventReminders({
        event,
      }, deleted: false);
      await reminders.cancel(stale);

      expect(stale, [id]);
      expect(notifier.planned, isEmpty);
      expect(await plan(), isEmpty);
      await expectLater(reminders.refresh(), throwsA(isA<ApiException>()));
      expect(notifier.planned, isEmpty);
    });

    test('a refresh right after plans what the server keeps now', () async {
      final (event, old) = await plannedEvent();
      // Moved to the afternoon: the reminder keeps its lead time and gets a
      // new id, as when the app saves.
      final fresh = server.replaceReminders('event', event, [
        now.add(hours(24)),
      ]).single;
      server.reminders[fresh]!['entity_title'] = 'Zahnarzt';

      await reminders.cancel(
        await reminders.replaceEventReminders({event}, deleted: false),
      );
      await reminders.refresh();

      expect(notifier.planned.keys, [fresh]);
      expect(notifier.planned[fresh]!.at, now.add(hours(24)));
      expect(notifier.calls, contains('cancel $old'));
    });

    test('what waits on "Later" goes as well', () async {
      final (event, id) = await plannedEvent(at: const Duration(minutes: 10));
      now = now.add(const Duration(minutes: 10));
      notifier.fireDue(now);
      await reminders.snooze(ReminderPayload.of(await row(id)));
      expect(notifier.planned.keys, [id]);

      await reminders.cancel(
        await reminders.replaceEventReminders({event}, deleted: false),
      );

      expect(notifier.planned, isEmpty);
      expect(await plan(), isEmpty);
    });

    test('a reminder that already appeared stays noted when the '
        'appointment is moved, so it does not appear twice', () async {
      final (event, id) = await plannedEvent(at: const Duration(minutes: 10));
      now = now.add(const Duration(minutes: 10));
      notifier.fireDue(now);
      await reminders.refresh();
      expect((await row(id)).state, ReminderState.shown);

      final stale = await reminders.replaceEventReminders({
        event,
      }, deleted: false);
      await reminders.cancel(stale);
      await reminders.refresh();

      expect(stale, isEmpty);
      expect((await row(id)).state, ReminderState.shown);
      expect(notifier.calls.where((c) => c == 'show $id'), isEmpty);
    });

    test('a deleted appointment takes everything along, also what '
        'appeared', () async {
      final event = server.addEvent('Probe', '2026-11-26T10:00');
      final shown = server.addReminder('event', event, now.subtract(hours(1)), {
        'entity_title': 'Probe',
      });
      final ahead = server.addReminder('event', event, now.add(hours(3)), {
        'entity_title': 'Probe',
      });
      await reminders.refresh();
      expect(notifier.visible.keys, [shown]);
      expect(notifier.planned.keys, [ahead]);

      server.removeEvent(event);
      await reminders.cancel(
        await reminders.replaceEventReminders({event}, deleted: true),
      );

      expect(notifier.visible, isEmpty);
      expect(notifier.planned, isEmpty);
      expect(await plan(), isEmpty);
      // Nothing is dismissed on the server: the reminders went with the
      // appointment.
      expect(await waiting(), isEmpty);
    });

    test('reminders of another appointment, of its series and of a task '
        'with the same number stay', () async {
      final (event, id) = await plannedEvent();
      final other = server.addEvent('Elternabend', '2026-11-26T19:00');
      final otherReminder = server.addReminder(
        'event',
        other,
        now.add(hours(6)),
        {'entity_title': 'Elternabend'},
      );
      final task = server.addTask('Müll rausbringen');
      final taskReminder = server.addReminder('task', task, now.add(hours(5)));
      await engine.run();
      await reminders.refresh();
      // A task whose number is that of the appointment.
      await (db.update(db.reminderPlan)
            ..where((r) => r.id.equals(taskReminder)))
          .write(ReminderPlanCompanion(entityId: Value(event)));

      final stale = await reminders.replaceEventReminders({
        event,
      }, deleted: true);

      expect(stale, [id]);
      expect((await plan()).map((r) => r.id).toSet(), {
        otherReminder,
        taskReminder,
      });
    });

    test('a changed occurrence is found under its own id and under that of '
        'its series', () async {
      final series = server.addOccurrence('Schwimmen', '2026-11-26T16:00');
      final own = server.addOccurrence(
        'Schwimmen (Halle B)',
        '2026-11-27T17:30',
        series: series,
        recurrenceId: '2026-11-27T16:00:00',
        moved: true,
      );
      final ofSeries = server.addReminder('event', series, now.add(hours(20)), {
        'entity_title': 'Schwimmen',
      });
      final ofOccurrence = server.addReminder(
        'event',
        own,
        now.add(hours(40)),
        {'entity_title': 'Schwimmen (Halle B)'},
      );
      await reminders.refresh();

      final stale = await reminders.replaceEventReminders({
        own,
        series,
      }, deleted: false);

      expect(stale.toSet(), {ofSeries, ofOccurrence});
      expect(
        await reminders.replaceEventReminders(const [], deleted: true),
        isEmpty,
      );
    });
  });
}
