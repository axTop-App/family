import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/members/member_pictures.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_service.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_controller.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// The app as a paired wall display: what it reads, what it leaves out,
/// and how its pairing ends.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final address = Uri.parse('https://yuvomi.test');

  late FakeServer server;
  late AppDatabase db;
  late String credential;

  setUp(() async {
    server = FakeServer()..displayCodes.add('37NHJ9RNX3');
    db = AppDatabase(NativeDatabase.memory());
    credential = await pairDisplay(
      address,
      code: '37NHJ9RNX3',
      httpClient: server.client,
    );
  });

  tearDown(() => db.close());

  ApiClient display() => ApiClient(
    server: address,
    credential: credential,
    display: true,
    httpClient: server.client,
  );

  Future<Session> session() async {
    final api = display();
    final account = await fetchAccount(api);
    return Session(
      server: address,
      credential: credential,
      account: account,
      display: true,
    );
  }

  test('the sync reads the people the display acts for instead of the '
      'members, and no pocket money', () async {
    server
      ..members.add({
        'id': 3,
        'display_name': 'Clara',
        'avatar_color': '#007AFF',
      })
      ..participants.addAll({1, 2})
      ..displayMayTickOff = {1, 2};
    final api = display();
    final engine = SyncEngine(db: db, queue: OutboxQueue(db), api: api)
      ..readableModules = {'tasks', 'calendar', 'rewards'};
    await engine.run(fresh: true);

    expect(server.requests, contains('GET /displays/people'));
    expect(server.requests, isNot(contains('GET /family/members')));
    expect(server.requests, isNot(contains('GET /rewards/money')));
    final people = await AreaStore(db).read(membersArea);
    expect(
      [for (final p in people) p['id']],
      [for (final m in server.members) m['id']],
    );
    final ada = people.firstWhere((p) => p['id'] == 1);
    expect(ada['can_tick_off'], isTrue);
    expect(ada['can_redeem'], isTrue);
    final third = people.firstWhere((p) => p['id'] != 1 && p['id'] != 2);
    expect(third['can_tick_off'], isFalse);
    expect(third['can_redeem'], isFalse);
    expect(third['sort_order'], isA<int>());
  });

  test('a task ticked off without a connection reaches the server for the '
      'person chosen', () async {
    final task = server.addTask('Geschenk kaufen');
    final queue = OutboxQueue(db);
    final engine = SyncEngine(db: db, queue: queue, api: display())
      ..readableModules = {'tasks'};
    await engine.run();
    final local = (await db.select(db.tasks).get()).single;

    server.offline = true;
    final tasks = TasksRepository(db: db, queue: queue, onChanged: () {});
    await tasks.setStatus(local.id, 'done', doneBy: 2);
    server.offline = false;
    await engine.run();

    expect(server.bodies['PATCH /tasks/$task/status'], {
      'status': 'done',
      'done_by_user_id': 2,
    });
    expect(
      server.headers['PATCH /tasks/$task/status']!['X-CSRF-Token'],
      isNotNull,
    );
  });

  test(
    'a display plans no reminders and runs nothing in the background',
    () async {
      final store = MemorySessionStore(await session());
      final jobs = FakeJobs()..periodic = true;
      final notifier = FakeNotifier();
      final c = ProviderContainer(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          databaseProvider.overrideWithValue(db),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          reminderNotifierProvider.overrideWithValue(notifier),
          backgroundJobsProvider.overrideWithValue(jobs),
        ],
      );
      addTearDown(c.dispose);
      await c.read(authProvider.future);
      expect(c.read(isDisplayProvider), isTrue);
      c.read(syncProvider);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(jobs.periodic, isFalse);
      expect(jobs.cancelled, greaterThan(0));

      final outcome = await c.read(reminderServiceProvider).refresh();
      expect(outcome, RefreshOutcome.inactive);
      expect(server.requests, isNot(contains('GET /reminders/upcoming')));
    },
  );

  test('when the server refuses the display, the device remembers to pair '
      'it again; forgetting it on purpose does not', () async {
    final store = MemorySessionStore(await session());
    final c = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(store),
        databaseProvider.overrideWithValue(db),
        httpClientFactoryProvider.overrideWithValue(() => server.client),
        reminderNotifierProvider.overrideWithValue(FakeNotifier()),
        backgroundJobsProvider.overrideWithValue(FakeJobs()),
      ],
    );
    addTearDown(c.dispose);
    await c.read(authProvider.future);
    await c.read(authProvider.notifier).sessionEnded();

    expect(c.read(authProvider).value, isNull);
    expect(c.read(endedDisplayProvider), address);
    expect(c.read(sessionEndedProvider), isFalse);
    expect(store.endedDisplayServer, '$address');

    // Pairing again clears it.
    await c.read(authProvider.notifier).signIn(await session());
    expect(c.read(endedDisplayProvider), isNull);
    expect(store.endedDisplayServer, isNull);

    server.requests.clear();
    await c.read(authProvider.notifier).signOut();
    // A display cannot end its pairing itself: nothing is asked.
    expect(server.requests, isEmpty);
    expect(c.read(authProvider).value, isNull);
    expect(c.read(endedDisplayProvider), isNull);
    expect(await store.read(), isNull);
  });
}
