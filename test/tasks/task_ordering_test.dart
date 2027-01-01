import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/tasks/task_ordering.dart';
import 'package:yuvomi_mobile/features/tasks/task_order.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// Runs [then] once a request was answered, before the answer arrives.
class _AfterAnswer extends http.BaseClient {
  _AfterAnswer(this.inner, this.then);

  final http.Client inner;
  final Future<void> Function(http.BaseRequest request) then;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final answer = await inner.send(request);
    final bytes = await answer.stream.toBytes();
    await then(request);
    return http.StreamedResponse(
      Stream.value(bytes),
      answer.statusCode,
      headers: answer.headers,
      request: request,
    );
  }
}

/// The household's own order of tasks: how a category sorts, and how the
/// order reaches the server.
void main() {
  TaskRow row(int id, {int? rank, String? due, String priority = 'none'}) =>
      TaskRow(
        id: id,
        title: 'T$id',
        category: 'misc',
        priority: priority,
        status: 'open',
        dueDate: due,
        assigneeIds: '[]',
        isRecurring: false,
        recurrenceFromCompletion: false,
        rotationPool: '[]',
        points: 0,
        visibility: 'all',
        locked: false,
        countdown: false,
        isRoutine: false,
        sortOrder: rank,
        tags: '[]',
        externalSource: 'local',
        pendingDelete: false,
      );

  group('within a category', () {
    test('by rank first, the ones without behind, then by when due', () {
      final list = [
        row(1, due: '2026-12-01'),
        row(2, rank: 5),
        row(3, rank: 2),
        row(4, due: '2026-11-01'),
      ]..sort(compareTasksByRank);

      expect(list.map((t) => t.id), [3, 2, 4, 1]);
    });

    test('without a date behind those with one, as the web app', () {
      final list = [
        row(1),
        row(2, due: '2026-12-24', priority: 'urgent'),
        row(3, due: '2026-12-17'),
      ]..sort(compareTasksByRank);

      expect(list.map((t) => t.id), [3, 2, 1]);
    });

    test('the same rank twice falls back to when due', () {
      final list = [
        row(1, rank: 1, due: '2026-12-02'),
        row(2, rank: 1, due: '2026-12-01'),
      ]..sort(compareTasksByRank);

      expect(list.map((t) => t.id), [2, 1]);
    });
  });

  group('on the server', () {
    late FakeServer server;
    late AppDatabase db;
    late ProviderContainer c;
    late SyncEngine engine;

    setUp(() async {
      server = FakeServer();
      db = AppDatabase(NativeDatabase.memory());
      final store = MemorySessionStore(
        Session(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          account: const Account(
            user: SessionUser(
              id: 1,
              username: 'ada',
              displayName: 'Ada',
              avatarColor: '#FF2D55',
            ),
            modules: {'tasks': 'write'},
          ),
        ),
      );
      final List<Override> overrides = [
        sessionStoreProvider.overrideWithValue(store),
        databaseProvider.overrideWithValue(db),
        httpClientFactoryProvider.overrideWithValue(() => server.client),
        reminderNotifierProvider.overrideWithValue(FakeNotifier()),
        backgroundJobsProvider.overrideWithValue(FakeJobs()),
      ];
      c = ProviderContainer(overrides: overrides);
      await c.read(authProvider.future);
      engine = SyncEngine(
        db: db,
        queue: OutboxQueue(db),
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
      )..readableModules = const {'tasks'};
    });

    tearDown(() async {
      c.dispose();
      await db.close();
    });

    TaskOrdering ordering() => c.read(taskOrderingProvider);
    Future<int?> rank(int serverId) async => (await (db.select(
      db.tasks,
    )..where((t) => t.serverId.equals(serverId))).getSingle()).sortOrder;

    test('a new order hands out the ranks held and new ones behind, and '
        'the device has them at once', () async {
      final a = server.addTask('A');
      final b = server.addTask('B');
      final d = server.addTask('D');
      server.tasks[b]!['sort_order'] = 7;
      await engine.run();

      await ordering().reorder([a, b, d]);

      expect(server.bodies['PATCH /tasks/reorder'], {
        'order': [a, b, d],
      });
      expect(server.tasks[a]!['sort_order'], 7);
      expect(server.tasks[b]!['sort_order'], 8);
      expect(server.tasks[d]!['sort_order'], 9);
      expect([await rank(a), await rank(b), await rank(d)], [7, 8, 9]);
    });

    test('a list asked for before the change does not put the old order '
        'back', () async {
      final a = server.addTask('A');
      final b = server.addTask('B');
      server.tasks[a]!['sort_order'] = 1;
      server.tasks[b]!['sort_order'] = 2;
      await engine.run();

      // The list is answered, and before it arrives the order changes here.
      var late = true;
      final slow = _AfterAnswer(server.client, (request) async {
        if (!late || request.url.path != '/api/v1/tasks') return;
        late = false;
        await ordering().reorder([b, a]);
      });
      server.tasks[a]!['title'] = 'A neu';
      await (SyncEngine(
        db: db,
        queue: OutboxQueue(db),
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: slow,
        ),
      )..readableModules = const {'tasks'}).run();

      expect(late, isFalse);
      expect([await rank(b), await rank(a)], [1, 2]);
      // What else the list says counts.
      final row = await (db.select(
        db.tasks,
      )..where((t) => t.serverId.equals(a))).getSingle();
      expect(row.title, 'A neu');

      // The next list carries the order again.
      server.tasks[a]!['sort_order'] = 9;
      await engine.run();
      expect(await rank(a), 9);
    });

    test('back to the automatic order', () async {
      final a = server.addTask('A');
      server.tasks[a]!['sort_order'] = 3;
      await engine.run();

      await ordering().reset([a]);

      expect(server.bodies['POST /tasks/reorder/reset'], {
        'ids': [a],
      });
      expect(server.tasks[a]!['sort_order'], isNull);
      expect(await rank(a), isNull);
    });

    test('without the right: told so', () async {
      final a = server.addTask('A');
      server.reorderTasks = false;

      await expectLater(
        ordering().reorder([a]),
        throwsA(
          isA<TaskOrderException>().having(
            (e) => e.failure,
            'failure',
            TaskOrderFailure.notAllowed,
          ),
        ),
      );
    });

    test('a task somebody else keeps private: gone', () async {
      final a = server.addTask('A');
      final hidden = server.addTask('Geheim', visibility: 'private', by: 2);

      await expectLater(
        ordering().reorder([a, hidden]),
        throwsA(
          isA<TaskOrderException>().having(
            (e) => e.failure,
            'failure',
            TaskOrderFailure.taskGone,
          ),
        ),
      );
    });

    test('without a connection: offline', () async {
      final a = server.addTask('A');
      server.offline = true;

      await expectLater(
        ordering().reorder([a]),
        throwsA(
          isA<TaskOrderException>().having(
            (e) => e.failure,
            'failure',
            TaskOrderFailure.offline,
          ),
        ),
      );
    });

    test('another category takes the rank away, on the device too', () async {
      final a = server.addTask('A');
      server.tasks[a]!['sort_order'] = 4;
      await engine.run();
      final task = await (db.select(
        db.tasks,
      )..where((t) => t.serverId.equals(a))).getSingle();
      final tasks = TasksRepository(
        db: db,
        queue: OutboxQueue(db),
        onChanged: () {},
      );

      await tasks.updateTask(task, const TaskDraft(title: 'A'));
      expect(await rank(a), 4);
      await tasks.updateTask(
        task,
        const TaskDraft(title: 'A', category: 'household'),
      );
      expect(await rank(a), isNull);
      await engine.run();
      expect(server.tasks[a]!['sort_order'], isNull);
    });
  });

  test('the right comes with the account', () {
    Session session(Map<String, String> capabilities, String tasks) => Session(
      server: Uri.parse('https://yuvomi.test'),
      credential: 'secret',
      account: Account(
        user: const SessionUser(
          id: 2,
          username: 'ben',
          displayName: 'Ben',
          avatarColor: '#0A84FF',
        ),
        modules: {'tasks': tasks},
        capabilities: capabilities,
      ),
    );

    expect(session(const {}, 'write').mayReorderTasks, isTrue);
    expect(
      session(const {'tasks_reorder_family': 'none'}, 'write').mayReorderTasks,
      isFalse,
    );
    expect(session(const {}, 'read').mayReorderTasks, isFalse);
  });
}
