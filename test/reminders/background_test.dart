import 'dart:ui';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_planner.dart';
import 'package:yuvomi_mobile/core/reminders/reminders_controller.dart';
import 'package:yuvomi_mobile/core/sync/background_sync.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/sync/sync_lock.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/fake_vault.dart';
import '../support/memory_session_store.dart';

void main() {
  late FakeServer server;
  late AppDatabase db;
  late FakeNotifier notifier;
  late MemorySessionStore store;
  late FakeJobs jobs;
  late DateTime now;

  DateTime clock() => now;
  final german = lookupAppLocalizations(const Locale('de'));

  Session session() => Session(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    account: const Account(
      user: SessionUser(
        id: 1,
        username: 'ada',
        displayName: 'Ada',
        avatarColor: '#FF2D55',
      ),
      modules: {'shopping': 'write', 'tasks': 'write', 'calendar': 'write'},
    ),
  );

  setUpAll(initializeDateFormatting);

  setUp(() {
    now = DateTime.utc(2026, 11, 25, 12);
    server = FakeServer()..clock = clock;
    db = AppDatabase(NativeDatabase.memory());
    notifier = FakeNotifier();
    jobs = FakeJobs();
    store = MemorySessionStore(session());
  });

  tearDown(() => db.close());

  Future<BackgroundOutcome> runInBackground() => runBackgroundSync(
    store: store,
    db: db,
    notifier: notifier,
    jobs: jobs,
    httpClient: server.client,
    clock: clock,
    texts: () => german,
  );

  /// What the open app does, on the same database.
  SyncEngine appEngine() => SyncEngine(
    db: db,
    queue: OutboxQueue(db, clock: clock),
    api: ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    ),
    lock: SyncLock(db, clock: clock),
  );

  group('a run without the app', () {
    test(
      'sends what waits, reads the server and plans the reminders',
      () async {
        final task = server.addTask('Müll rausbringen');
        await appEngine().run();
        final local = (await db.select(db.tasks).get()).single;
        await TasksRepository(
          db: db,
          queue: OutboxQueue(db, clock: clock),
          onChanged: () {},
        ).updateTask(local, const TaskDraft(title: 'Biomüll rausbringen'));
        // Somebody set a reminder since the app was last open.
        final reminder = server.addReminder(
          'task',
          task,
          now.add(const Duration(hours: 6)),
        );
        final other = server.addTask('Neu vom Server');

        expect(await runInBackground(), BackgroundOutcome.synced);

        expect(server.tasks[task]!['title'], 'Biomüll rausbringen');
        expect(await db.select(db.outbox).get(), isEmpty);
        expect((await db.select(db.tasks).get()).map((t) => t.serverId), [
          task,
          other,
        ]);
        expect(notifier.planned.keys, [reminder]);
        expect(
          notifier.planned[reminder]!.notification.body,
          'Biomüll rausbringen',
        );
        expect(
          notifier.planned[reminder]!.at,
          now.add(const Duration(hours: 6)),
        );
        // The lock is free again for the app.
        expect((await appEngine().run()).busy, isFalse);
      },
    );

    test('does nothing while the app holds the lock', () async {
      server.addTask('Aufgabe');
      await OutboxQueue(
        db,
        clock: clock,
      ).add(OutboxEntity.reminder, 9, OutboxOp.dismiss);
      final app = SyncLock(db, owner: 'app', clock: clock);
      expect(await app.acquire(), isTrue);

      expect(await runInBackground(), BackgroundOutcome.busy);

      expect(server.requests, isEmpty);
      expect(await db.select(db.outbox).get(), hasLength(1));
      expect(notifier.calls, isEmpty);
      // The app's lock is untouched.
      expect(await app.renew(), isTrue);
    });

    test('does nothing when nobody is signed in', () async {
      store.session = null;

      expect(await runInBackground(), BackgroundOutcome.signedOut);

      expect(server.requests, isEmpty);
    });

    test(
      'without a connection everything stays and it asks to be retried',
      () async {
        final task = server.addTask('Müll rausbringen');
        final reminder = server.addReminder(
          'task',
          task,
          now.add(const Duration(hours: 6)),
        );
        await runInBackground();

        server.offline = true;
        expect(await runInBackground(), BackgroundOutcome.unreachable);

        expect(notifier.planned.keys, [reminder]);
        expect(await db.select(db.reminderPlan).get(), hasLength(1));
      },
    );

    test('reads only what the account may read', () async {
      store.session = Session(
        server: session().server,
        credential: server.credential,
        account: const Account(
          user: SessionUser(
            id: 1,
            username: 'ada',
            displayName: 'Ada',
            avatarColor: '#FF2D55',
          ),
          modules: {'shopping': 'none', 'tasks': 'read'},
        ),
      );

      await runInBackground();

      expect(
        server.requests.where((r) => r.startsWith('GET /shopping')),
        isEmpty,
      );
      expect(server.requests, contains('GET /tasks'));
    });

    test('goes round again for a change queued while it was reading', () async {
      final task = server.addTask('Müll rausbringen');
      await appEngine().run();
      final local = (await db.select(db.tasks).get()).single;
      var queued = false;
      server.onRequest = (request) async {
        // "Done" on a notification arrives while the run reads the tasks.
        if (request == 'GET /tasks' && !queued) {
          queued = true;
          await TasksRepository(
            db: db,
            queue: OutboxQueue(db, clock: clock),
            onChanged: () {},
          ).setStatus(local.id, TaskStatus.done);
        }
      };

      expect(await runInBackground(), BackgroundOutcome.synced);

      expect(server.tasks[task]!['status'], 'done');
      expect(await db.select(db.outbox).get(), isEmpty);
    });
  });

  group('the server ended the sign-in', () {
    test('in the background: reminders go and the app will say why', () async {
      final task = server.addTask('Müll rausbringen');
      server.addReminder('task', task, now.add(const Duration(hours: 6)));
      await runInBackground();
      jobs.periodic = true;
      expect(notifier.planned, hasLength(1));

      // The device was signed out in the web app.
      server.credential = 'another';
      expect(await runInBackground(), BackgroundOutcome.sessionEnded);

      expect(notifier.planned, isEmpty);
      expect(notifier.calls, contains('cancelAll'));
      expect(await db.select(db.reminderPlan).get(), isEmpty);
      expect(jobs.periodic, isFalse);
      expect(store.session, isNull);
      // The data stays for the next sign-in of the same person.
      expect(await db.select(db.tasks).get(), hasLength(1));

      // When the app is opened next, it shows the sign-in and the notice.
      final container = ProviderContainer(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          databaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);
      expect(await container.read(authProvider.future), isNull);
      expect(container.read(sessionEndedProvider), isTrue);
      expect(store.endedByServer, isFalse);
    });
  });

  group('in the open app', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          databaseProvider.overrideWithValue(db),
          reminderNotifierProvider.overrideWithValue(notifier),
          backgroundJobsProvider.overrideWithValue(jobs),
          adminVaultProvider.overrideWithValue(FakeVault()),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
        ],
      );
      addTearDown(container.dispose);
    });

    /// A signed-in app with one reminder planned and one already showing.
    Future<(int planned, int shown)> remindersInPlace() async {
      await container.read(authProvider.future);
      final task = server.addTask('Müll rausbringen');
      final shown = server.addReminder(
        'task',
        task,
        DateTime.now().subtract(const Duration(hours: 1)),
      );
      final planned = server.addReminder(
        'task',
        task,
        DateTime.now().add(const Duration(hours: 6)),
      );
      server.clock = DateTime.now;
      await container.read(remindersControllerProvider).refreshNow();
      expect(notifier.planned.keys, [planned]);
      expect(notifier.visible.keys, [shown]);
      jobs.periodic = true;
      return (planned, shown);
    }

    test(
      'signing out removes every notification and the background jobs',
      () async {
        await remindersInPlace();

        await container.read(authProvider.notifier).signOut();

        expect(notifier.planned, isEmpty);
        expect(notifier.visible, isEmpty);
        expect(jobs.periodic, isFalse);
        expect(jobs.cancelled, 1);
        expect(store.session, isNull);
        expect(await db.select(db.reminderPlan).get(), isEmpty);
        expect(server.requests, contains('DELETE /auth/devices/current'));
      },
    );

    test(
      'a sign-in ended by the server does the same and keeps the data',
      () async {
        final (_, shown) = await remindersInPlace();

        await container.read(authProvider.notifier).sessionEnded();

        expect(notifier.planned, isEmpty);
        expect(notifier.visible, isEmpty);
        expect(jobs.periodic, isFalse);
        expect(container.read(sessionEndedProvider), isTrue);
        // What already appeared is remembered, so it does not appear again
        // when the same person signs in.
        final kept = await db.select(db.reminderPlan).get();
        expect(kept.map((r) => (r.id, r.state)), [
          (shown, ReminderState.shown),
        ]);
      },
    );

    test(
      'turning reminders off removes everything, on plans at once',
      () async {
        final (planned, _) = await remindersInPlace();
        final controller = container.read(remindersControllerProvider);

        await controller.setEnabled(false);

        expect(notifier.planned, isEmpty);
        expect(store.enabled, isFalse);
        expect(
          await container.read(reminderStatusProvider.future),
          ReminderStatus.off,
        );
        // Nothing changed on the server.
        expect(server.reminders.values.map((r) => r['dismissed']), [0, 0]);

        await controller.setEnabled(true);

        expect(notifier.planned.keys, [planned]);
        expect(
          await container.read(reminderStatusProvider.future),
          ReminderStatus.active,
        );
      },
    );

    test('turning off does not wait for a sync that is running', () async {
      await remindersInPlace();
      await SyncLock(db, owner: 'background').acquire();

      await container.read(remindersControllerProvider).setEnabled(false);

      expect(notifier.planned, isEmpty);
    });

    test('the section names each state', () async {
      await container.read(authProvider.future);
      Future<ReminderStatus> status() {
        container.invalidate(reminderStatusProvider);
        return container.read(reminderStatusProvider.future);
      }

      expect(await status(), ReminderStatus.active);

      notifier.exactTimingAllowed = false;
      expect(await status(), ReminderStatus.inexact);

      notifier.notificationsAllowed = false;
      expect(await status(), ReminderStatus.blocked);

      notifier.notificationsAllowed = true;
      notifier.exactTimingAllowed = true;
      server.failures.add((
        method: 'GET',
        path: '/reminders/upcoming',
        status: 403,
      ));
      await container.read(remindersControllerProvider).refreshNow();
      expect(await status(), ReminderStatus.noAccess);

      store.enabled = false;
      expect(await status(), ReminderStatus.off);
    });

    test('the permission is explained once, also across a sign-out', () async {
      await container.read(authProvider.future);
      notifier.notificationsAllowed = false;
      notifier.grantsWhenAsked = false;
      var controller = container.read(remindersControllerProvider);

      expect(await controller.shouldExplainPermission(), isTrue);
      await controller.permissionExplained(proceed: true);

      expect(notifier.permissionRequests, 1);
      expect(await controller.shouldExplainPermission(), isFalse);
      expect(
        await container.read(reminderStatusProvider.future),
        ReminderStatus.blocked,
      );

      await container.read(authProvider.notifier).signOut();
      await container.read(authProvider.notifier).signIn(session());
      controller = container.read(remindersControllerProvider);
      expect(await controller.shouldExplainPermission(), isFalse);
      expect(notifier.permissionRequests, 1);
    });

    test('allowing notifications plans what is ahead', () async {
      await container.read(authProvider.future);
      notifier.notificationsAllowed = false;
      final id = server.addReminder(
        'event',
        7,
        DateTime.now().add(const Duration(hours: 2)),
        {'entity_title': 'Zahnarzt'},
      );
      server.clock = DateTime.now;
      final controller = container.read(remindersControllerProvider);
      await controller.refreshNow();
      expect(notifier.planned, isEmpty);

      await controller.permissionExplained(proceed: true);

      expect(notifier.planned.keys, [id]);
    });

    test(
      '"not now" asks the system nothing and is not brought up again',
      () async {
        await container.read(authProvider.future);
        notifier.notificationsAllowed = false;
        final controller = container.read(remindersControllerProvider);

        await controller.permissionExplained(proceed: false);

        expect(notifier.permissionRequests, 0);
        expect(await controller.shouldExplainPermission(), isFalse);
      },
    );

    test(
      'where notifications are allowed from the start nothing is asked',
      () async {
        await container.read(authProvider.future);

        expect(
          await container
              .read(remindersControllerProvider)
              .shouldExplainPermission(),
          isFalse,
        );
        expect(notifier.permissionRequests, 0);
      },
    );
  });

  group('what belongs to the device', () {
    setUp(() => FlutterSecureStorage.setMockInitialValues({}));

    test('the switch and "was asked" survive a sign-out', () async {
      final secure = SecureSessionStore();
      await secure.write(session());
      expect(await secure.remindersEnabled(), isTrue);
      expect(await secure.notificationPermissionAsked(), isFalse);

      await secure.setRemindersEnabled(false);
      await secure.markNotificationPermissionAsked();
      final device = await secure.deviceId();
      await secure.clear();

      expect(await secure.read(), isNull);
      expect(await secure.remindersEnabled(), isFalse);
      expect(await secure.notificationPermissionAsked(), isTrue);
      expect(await secure.deviceId(), device);

      await secure.setRemindersEnabled(true);
      expect(await secure.remindersEnabled(), isTrue);
    });

    test('the mark of an ended sign-in is read once', () async {
      final secure = SecureSessionStore();
      expect(await secure.takeEndedByServer(), isFalse);

      await secure.markEndedByServer();

      expect(await secure.takeEndedByServer(), isTrue);
      expect(await secure.takeEndedByServer(), isFalse);
    });
  });
}
