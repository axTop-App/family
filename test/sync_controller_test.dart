import 'package:drift/native.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/sync_controller.dart';
import 'package:yuvomi_mobile/features/tasks/task_reminder.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';

import 'support/fake_jobs.dart';
import 'support/fake_notifier.dart';
import 'support/fake_server.dart';
import 'support/memory_session_store.dart';

/// The open app, with everything outside it replaced: when a sync brings
/// the reminders on the device in line.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeServer server;
  late AppDatabase db;
  late FakeNotifier notifier;
  late ProviderContainer app;
  late FakeJobs jobs;
  late SyncController sync;

  setUpAll(initializeDateFormatting);

  setUp(() async {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
    notifier = FakeNotifier();
    jobs = FakeJobs();
    final session = Session(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      account: const Account(
        user: SessionUser(
          id: 1,
          username: 'ada',
          displayName: 'Ada',
          avatarColor: '#FF2D55',
        ),
        modules: {'tasks': 'write', 'shopping': 'write', 'calendar': 'write'},
      ),
    );
    app = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
        databaseProvider.overrideWithValue(db),
        httpClientFactoryProvider.overrideWithValue(() => server.client),
        reminderNotifierProvider.overrideWithValue(notifier),
        backgroundJobsProvider.overrideWithValue(jobs),
      ],
    );
    await app.read(authProvider.future);
    app.listen(syncProvider, (_, _) {});
    sync = app.read(syncProvider.notifier);
  });

  tearDown(() async {
    app.dispose();
    await db.close();
  });

  test('a reminder changed in the app is planned by the sync that sends it, '
      'although the plan was brought in line a moment ago', () async {
    final now = DateTime.now().toUtc();
    DateTime inHours(int n) => now.add(Duration(hours: n));
    final id = server.addTask('Müll rausbringen');
    final first = server.addReminder('task', id, inHours(5));

    await sync.syncNow();
    expect(notifier.planned.keys, [first]);

    // What changes on the server meanwhile waits for its turn: the plan was
    // brought in line less than five minutes ago.
    final moved = server.replaceReminders('task', id, [inHours(6)]).single;
    await sync.syncNow();
    expect(notifier.planned.keys, [first]);

    final task = await (db.select(
      db.tasks,
    )..where((t) => t.serverId.equals(id))).getSingle();
    await app
        .read(tasksRepositoryProvider)
        .updateTask(
          task,
          TaskDraft.of(task),
          reminder: SetReminder(inHours(8)),
        );
    expect(notifier.planned, isEmpty);

    await sync.syncNow();

    final fresh = server.reminderOfTask(id)!['id'] as int;
    expect(fresh, isNot(moved));
    expect(notifier.planned.keys, [fresh]);
    expect(
      notifier.planned[fresh]!.at.difference(inHours(8)).inSeconds.abs(),
      lessThan(2),
    );
  });

  group('the app goes away with something not sent yet', () {
    Future<void> leaveWithATask() async {
      await sync.syncNow();
      await app
          .read(tasksRepositoryProvider)
          .createTask(const TaskDraft(title: 'Brot kaufen'));
      final binding = TestWidgetsFlutterBinding.ensureInitialized();
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]) {
        binding.handleAppLifecycleStateChanged(state);
      }
      addTearDown(() {
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          binding.handleAppLifecycleStateChanged(state);
        }
      });
      await pumpEventQueue(times: 200);
    }

    bool sent() => server.tasks.values.any((t) => t['title'] == 'Brot kaufen');

    test(
      'where the system starts a sync by itself, that one sends it',
      () async {
        await leaveWithATask();
        expect(jobs.soon, 1);
        expect(sent(), isFalse);
      },
    );

    test(
      'where it does not, the app sends it before it falls asleep',
      () async {
        jobs.prompt = false;
        await leaveWithATask();
        expect(sent(), isTrue);
        expect(jobs.soon, 0);
      },
    );

    test(
      'and leaves it to the system when the server is out of reach',
      () async {
        jobs.prompt = false;
        await sync.syncNow();
        server.offline = true;
        await leaveWithATask();
        expect(sent(), isFalse);
        expect(jobs.soon, 1);
      },
    );
  });

  test('after a restart without a network it still says when the data was '
      'last read', () async {
    await sync.syncNow();
    final at = app.read(syncProvider).lastSuccess!;

    server.offline = true;
    app.invalidate(syncProvider);
    app.read(syncProvider);
    await app.read(syncProvider.notifier).syncNow();
    final status = app.read(syncProvider);
    expect(status.phase, SyncPhase.offline);
    expect(status.lastSuccess!.difference(at).inSeconds, 0);
  });

  test('a sync somebody asked for reads the appointments although they '
      'were read a moment ago, one that comes round on its own does '
      'not', () async {
    final today = dayOfClock(DateTime.now());
    int reads(String path) =>
        server.requests.where((r) => r == 'GET $path').length;
    server.addEvent('Zahnarzt', '${today}T11:00');

    await sync.syncNow();
    expect(reads('/calendar'), 1);
    expect(reads('/dashboard'), 1);
    expect(await db.select(db.calendarEvents).get(), hasLength(1));

    server.addEvent('Elternabend', '${today}T19:00');
    await sync.syncNow();
    expect(reads('/calendar'), 2);
    expect(reads('/dashboard'), 2);
    expect(await db.select(db.calendarEvents).get(), hasLength(2));

    // The sync after a change, or every thirty seconds.
    final tasksRead = reads('/tasks');
    sync.request();
    for (var i = 0; i < 60 && reads('/tasks') == tasksRead; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(reads('/tasks'), tasksRead + 1);
    expect(reads('/calendar'), 2);
    expect(reads('/dashboard'), 2);
  });

  group('what another device changed', () {
    int reads(String path) =>
        server.requests.where((r) => r == 'GET $path').length;

    // The first run learns the account's rights, the second reads by them.
    Future<void> begin() async {
      await sync.syncNow();
      await sync.syncNow();
      server.requests.clear();
    }

    // Asks as the timer does, and waits for the sync that may follow.
    Future<void> look() async {
      await sync.lookForChanges();
      await Future<void>.delayed(const Duration(milliseconds: 500));
      for (
        var i = 0;
        i < 60 && app.read(syncProvider).phase == SyncPhase.syncing;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }

    test('shows once the server counted it: the appointments are read '
        'although they were read a moment ago', () async {
      await begin();
      final today = dayOfClock(DateTime.now());
      server.addEvent('Elternabend', '${today}T19:00');
      await look();
      expect(await db.select(db.calendarEvents).get(), isEmpty);

      server.liveVersions['calendar'] = 1;
      await look();
      expect(reads('/calendar'), 1);
      expect(await db.select(db.calendarEvents).get(), hasLength(1));

      // Known now: nothing is read again.
      final tasksRead = reads('/tasks');
      await look();
      expect(reads('/tasks'), tasksRead);
      expect(reads('/calendar'), 1);
    });

    test('a task and a new name of a member come along; the appointments '
        'are left alone', () async {
      await begin();
      server.addTask('Müll rausbringen');
      final options = reads('/tasks/meta/options');
      server.liveVersions['tasks'] = 1;
      await look();
      expect(await db.select(db.tasks).get(), hasLength(1));
      expect(reads('/tasks/meta/options'), options + 1);
      expect(reads('/calendar'), 0);
    });

    test('what the device sent itself is no news', () async {
      await begin();
      await app
          .read(tasksRepositoryProvider)
          .createTask(const TaskDraft(title: 'Brot kaufen'));
      await sync.syncNow();
      expect(server.liveVersions['tasks'], 1);
      final tasksRead = reads('/tasks');
      await look();
      expect(reads('/tasks'), tasksRead);
    });

    test('the points are read again once they moved', () async {
      await begin();
      final points = reads('/rewards/overview');
      sync.request();
      await look();
      expect(reads('/rewards/overview'), points);
      server.liveVersions['rewards'] = 1;
      await look();
      expect(reads('/rewards/overview'), points + 1);
    });

    test('is asked for by itself while the app is open', () async {
      await begin();
      final asked = reads('/dashboard/versions');
      await Future<void>.delayed(const Duration(seconds: 11));
      expect(reads('/dashboard/versions'), greaterThan(asked));
      expect(reads('/tasks'), 0);
    });

    test('finds out that the sign-in ended', () async {
      await begin();
      server.failures.add((
        method: 'GET',
        path: RegExp(r'^/dashboard/versions$'),
        status: 401,
      ));
      final tasks = reads('/tasks');
      await look();
      expect(reads('/tasks'), greaterThan(tasks));
    });

    test('a run that failed leaves the change for the next one', () async {
      await begin();
      server.liveVersions['calendar'] = 1;
      server.failures.add((
        method: 'GET',
        path: RegExp(r'^/calendar$'),
        status: 500,
      ));
      await look();
      sync.request();
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(app.read(syncProvider).phase, SyncPhase.idle);
      expect(reads('/calendar'), 2);
    });

    test('a server before 2.104 is not asked every time', () async {
      server.version = '2.95.0';
      await sync.syncNow();
      await look();
      await sync.syncNow();
      expect(reads('/dashboard/versions'), 1);
      expect(app.read(syncProvider).phase, SyncPhase.idle);
    });
  });

  test(
    'a sync somebody asked for reads what the account may do although '
    'that was read a moment ago: who was just made an admin sees it',
    () async {
      int reads(String path) =>
          server.requests.where((r) => r == 'GET $path').length;
      bool admin() => app.read(authProvider).value!.account.user.isAdmin;

      await sync.syncNow();
      expect(admin(), isFalse);
      final before = reads('/auth/me');

      // A sync that comes round on its own leaves the account its ten
      // minutes.
      server.role = 'admin';
      final tasksRead = reads('/tasks');
      sync.request();
      for (var i = 0; i < 60 && reads('/tasks') == tasksRead; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(reads('/tasks'), tasksRead + 1);
      expect(reads('/auth/me'), before);
      expect(admin(), isFalse);

      await sync.syncNow();
      expect(reads('/auth/me'), before + 1);
      expect(admin(), isTrue);
    },
  );
}
