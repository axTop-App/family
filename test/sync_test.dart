import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/health/cycle.dart' show cycleShownKey;
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_repository.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';

import 'support/fake_server.dart';

void main() {
  late FakeServer server;
  late AppDatabase db;
  late OutboxQueue queue;
  late SyncEngine engine;
  late ShoppingRepository shopping;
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
    shopping = ShoppingRepository(db: db, queue: queue, onChanged: () {});
    tasks = TasksRepository(db: db, queue: queue, onChanged: () {});
  });

  tearDown(() => db.close());

  Future<List<ShoppingItemRow>> localItems() =>
      db.select(db.shoppingItems).get();
  Future<List<TaskRow>> localTasks() => db.select(db.tasks).get();
  Future<int> waiting() async => (await db.select(db.outbox).get()).length;
  Future<int> localListId(int serverId) async => (await (db.select(
    db.shoppingLists,
  )..where((l) => l.serverId.equals(serverId))).getSingle()).id;

  group('shopping', () {
    test('reads lists and items from the server', () async {
      final list = server.addList('Wocheneinkauf');
      server.addItem(list, 'Milch');
      server.addItem(list, 'Brot', checked: true);

      await engine.run();

      final overview = await shopping.watchLists().first;
      expect(overview.single.list.name, 'Wocheneinkauf');
      expect(overview.single.total, 2);
      expect(overview.single.checked, 1);
    });

    test('an item added offline reaches the server later', () async {
      final list = server.addList('Liste');
      await engine.run();
      final localList = await localListId(list);

      server.offline = true;
      await shopping.addItem(localList, name: ' Milch ', quantity: '2 l');
      await expectLater(
        engine.run(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.network,
          ),
        ),
      );
      expect((await localItems()).single.serverId, isNull);
      expect(await waiting(), 1);

      server.offline = false;
      server.requests.clear();
      await engine.run();

      expect(await waiting(), 0);
      expect(server.items.values.single['name'], 'Milch');
      expect(server.items.values.single['quantity'], '2 l');
      expect((await localItems()).single.serverId, server.items.keys.single);
      // The list was not read again: the write was the only change.
      expect(server.requests, isNot(contains('GET /shopping/$list/items')));
    });

    test('a list whose estimates moved along is read again', () async {
      final list = server.addList('Liste');
      await engine.run();
      server.estimatesMoved = true;
      await shopping.addItem(await localListId(list), name: 'Milch');
      server.requests.clear();
      await engine.run();
      expect(server.requests, contains('GET /shopping/$list/items'));
    });

    test('ticking back and forth offline becomes one request', () async {
      final list = server.addList('Liste');
      final item = server.addItem(list, 'Milch');
      await engine.run();
      final local = (await localItems()).single;

      await shopping.setChecked(local.id, true);
      await shopping.setChecked(local.id, false);
      await shopping.setChecked(local.id, true);
      server.requests.clear();
      await engine.run();

      expect(
        server.requests.where((r) => r == 'PATCH /shopping/items/$item'),
        hasLength(1),
      );
      expect(server.items[item]!['is_checked'], 1);
    });

    test('an item added and removed before a sync is never sent', () async {
      final list = server.addList('Liste');
      await engine.run();
      final id = await shopping.addItem(
        await localListId(list),
        name: 'Irrtum',
      );
      await shopping.deleteItem(id);

      expect(await waiting(), 0);
      expect(await localItems(), isEmpty);
    });

    test('what somebody else removed disappears', () async {
      final list = server.addList('Liste');
      final milk = server.addItem(list, 'Milch');
      server.addItem(list, 'Brot');
      await engine.run();

      server.removeItem(milk);
      await engine.run();

      expect((await localItems()).map((i) => i.name), ['Brot']);
    });

    test(
      'a waiting change survives a failed send and merges by field',
      () async {
        final list = server.addList('Liste');
        final item = server.addItem(list, 'Milch');
        await engine.run();
        final local = (await localItems()).single;

        await shopping.setChecked(local.id, true);
        server.editItem(item, {'name': 'Hafermilch'});
        server.failures.add((
          method: 'PATCH',
          path: '/shopping/items/',
          status: 503,
        ));
        await expectLater(engine.run(), throwsA(isA<ApiException>()));

        // Still ticked on the device, and still waiting.
        expect((await localItems()).single.isChecked, isTrue);
        expect(await waiting(), 1);

        await engine.run();

        final merged = (await localItems()).single;
        expect(merged.isChecked, isTrue);
        expect(merged.name, 'Hafermilch');
        expect(server.items[item]!['is_checked'], 1);
        expect(server.items[item]!['name'], 'Hafermilch');
      },
    );

    test('a read leaves a row alone while its change is waiting', () async {
      final list = server.addList('Liste');
      final item = server.addItem(list, 'Milch');
      await engine.run();
      final local = (await localItems()).single;

      await shopping.setChecked(local.id, true);
      server.editItem(item, {'name': 'Hafermilch'});
      await engine.pullShopping();

      // The server still says "not ticked"; the device keeps its own state.
      expect((await localItems()).single.isChecked, isTrue);

      await engine.run();

      final merged = (await localItems()).single;
      expect(merged.isChecked, isTrue);
      expect(merged.name, 'Hafermilch');
    });

    test('a refused item is taken back and reported', () async {
      final list = server.addList('Liste');
      await engine.run();
      await shopping.addItem(await localListId(list), name: 'Seife');
      server.failures.add((
        method: 'POST',
        path: RegExp(r'/items$'),
        status: 400,
      ));

      final report = await engine.run();

      expect(report.refused, 1);
      expect(await localItems(), isEmpty);
      expect(await waiting(), 0);
      final issue = (await db.select(db.syncIssues).get()).single;
      expect(issue.subject, 'Seife');
    });

    test('an item whose category was deleted meanwhile is filed without '
        'it', () async {
      final list = server.addList('Liste');
      await engine.run();
      await shopping.addItem(
        await localListId(list),
        name: 'Seife',
        category: 'Gibt es nicht',
      );

      final report = await engine.run();

      expect(report.refused, 0);
      final held = (await localItems()).single;
      expect(held.name, 'Seife');
      expect(held.category, isNot('Gibt es nicht'));
    });

    test('a change to an item that is gone is dropped quietly', () async {
      final list = server.addList('Liste');
      final item = server.addItem(list, 'Milch');
      await engine.run();
      final local = (await localItems()).single;

      server.removeItem(item);
      await shopping.setChecked(local.id, true);
      final report = await engine.run();

      expect(report.refused, 0);
      expect(await localItems(), isEmpty);
      expect(await db.select(db.syncIssues).get(), isEmpty);
    });

    test('clearing checked items names exactly what was removed', () async {
      final list = server.addList('Liste');
      server.addItem(list, 'Milch', checked: true);
      server.addItem(list, 'Brot', checked: true);
      final open = server.addItem(list, 'Butter');
      await engine.run();

      final removed = await shopping.clearChecked(await localListId(list));
      expect(removed, 2);
      expect(
        (await shopping.watchItems(await localListId(list)).first).single.name,
        'Butter',
      );

      server.requests.clear();
      await engine.run();

      expect(server.items.keys, [open]);
      expect(server.requests.where((r) => r.startsWith('DELETE')), [
        'DELETE /shopping/$list/items/checked',
      ]);
      expect((await localItems()).single.name, 'Butter');
    });

    test('a list created offline is sent before its items', () async {
      server.offline = true;
      final localList = await shopping.createList('Baumarkt');
      await shopping.addItem(localList, name: 'Schrauben');
      await shopping.renameList(localList, 'Baumarkt Samstag');
      server.offline = false;

      await engine.run();

      expect(server.lists.values.single['name'], 'Baumarkt Samstag');
      expect(server.items.values.single['list_id'], server.lists.keys.single);
      expect(await waiting(), 0);
      expect(
        (await db.select(db.shoppingLists).get()).single.serverId,
        isNotNull,
      );
    });

    test('deleting a list removes it and its items on both sides', () async {
      final list = server.addList('Liste');
      server.addItem(list, 'Milch');
      await engine.run();

      await shopping.deleteList(await localListId(list));
      expect(await shopping.watchLists().first, isEmpty);
      await engine.run();

      expect(server.lists, isEmpty);
      expect(await db.select(db.shoppingLists).get(), isEmpty);
      expect(await localItems(), isEmpty);
    });

    test('an ended credential keeps the waiting changes', () async {
      final list = server.addList('Liste');
      await engine.run();
      await shopping.addItem(await localListId(list), name: 'Milch');

      server.credential = 'another';
      await expectLater(
        engine.run(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.unauthorized,
          ),
        ),
      );
      expect(await waiting(), 1);
    });
  });

  group('tasks', () {
    test('reads tasks with their subtasks', () async {
      final parent = server.addTask('Wohnung putzen');
      server.addTask('Bad', parent: parent);
      server.addTask('Küche', parent: parent, status: 'done');

      await engine.run();

      final rows = await localTasks();
      final top = rows.singleWhere((t) => t.parentId == null);
      expect(top.title, 'Wohnung putzen');
      final subs = rows.where((t) => t.parentId == top.id).toList();
      expect(subs.map((s) => s.title), ['Bad', 'Küche']);
      expect(subs.last.status, 'done');
      expect(await tasks.watchMembers().first, hasLength(2));
    });

    test('a task created and finished offline arrives done', () async {
      server.offline = true;
      final id = await tasks.createTask(
        const TaskDraft(
          title: 'Müll rausbringen',
          dueDate: '2026-11-26',
          assigneeIds: [2],
        ),
      );
      await tasks.setStatus(id, TaskStatus.done);
      server.offline = false;

      await engine.run();

      final remote = server.tasks.values.single;
      expect(remote['title'], 'Müll rausbringen');
      expect(remote['due_date'], '2026-11-26');
      expect(remote['status'], 'done');
      expect(
        [
          for (final person in remote['assigned_users'] as List)
            (person as Map)['id'],
        ],
        [2],
      );
      final local = (await localTasks()).single;
      expect(local.serverId, remote['id']);
      expect(local.status, 'done');
      expect(decodeIds(local.assigneeIds), [2]);
    });

    test('an edit sends only the fields that changed', () async {
      final id = server.addTask('Steuer');
      await engine.run();
      final local = (await localTasks()).single;

      // Somebody else raises the priority while the title changes here.
      server.tasks[id]!['priority'] = 'high';
      await tasks.updateTask(
        local,
        TaskDraft(
          title: 'Steuererklärung',
          category: local.category,
          priority: local.priority,
        ),
      );
      await engine.run();

      expect(server.tasks[id]!['title'], 'Steuererklärung');
      expect(server.tasks[id]!['priority'], 'high');
      expect((await localTasks()).single.priority, 'high');
    });

    test('a read leaves a task alone while its change is waiting', () async {
      final id = server.addTask('Steuer');
      await engine.run();
      final local = (await localTasks()).single;

      await tasks.setStatus(local.id, TaskStatus.done);
      server.tasks[id]!['title'] = 'Steuererklärung';
      await engine.pullTasks();

      expect((await localTasks()).single.status, 'done');

      await engine.run();

      expect((await localTasks()).single.title, 'Steuererklärung');
      expect((await localTasks()).single.status, 'done');
      expect(server.tasks[id]!['status'], 'done');
    });

    test('a subtask added offline is created under its parent', () async {
      final parent = server.addTask('Wohnung putzen');
      await engine.run();
      final local = (await localTasks()).single;

      await tasks.createTask(
        const TaskDraft(title: 'Flur'),
        parentId: local.id,
      );
      await engine.run();

      final sub = server.tasks.values.singleWhere((t) => t['title'] == 'Flur');
      expect(sub['parent_task_id'], parent);
      final rows = await localTasks();
      expect(rows.singleWhere((t) => t.title == 'Flur').parentId, local.id);
      expect(rows, hasLength(2));
    });

    test('deleting a task takes its subtasks along', () async {
      final parent = server.addTask('Wohnung putzen');
      server.addTask('Bad', parent: parent);
      await engine.run();
      final top = (await localTasks()).singleWhere((t) => t.parentId == null);

      await tasks.deleteTask(top.id);
      expect(await tasks.watchAll().first, isEmpty);
      await engine.run();

      expect(server.tasks, isEmpty);
      expect(await localTasks(), isEmpty);
    });

    test('a task removed elsewhere goes, also with a change waiting', () async {
      final kept = server.addTask('Bleibt');
      final gone = server.addTask('Geht');
      await engine.run();
      final local = (await localTasks()).singleWhere((t) => t.serverId == gone);

      server.tasks.remove(gone);
      await tasks.setStatus(local.id, TaskStatus.done);
      final report = await engine.run();

      expect(report.refused, 0);
      expect((await localTasks()).single.serverId, kept);
    });

    test('a module the account may not read is reported, not fatal', () async {
      server.addTask('Aufgabe');
      server.failures.add((method: 'GET', path: '/shopping', status: 403));

      final report = await engine.run();

      expect(report.forbiddenModules, {'shopping'});
      expect(await localTasks(), hasLength(1));
    });
  });

  group('household time zone', () {
    test('is read with the tasks and kept', () async {
      server.timezone = 'Europe/Lisbon';

      await engine.run();

      expect(await db.readMeta(householdTimezoneKey), 'Europe/Lisbon');
      // Not asked again with every run.
      await engine.run();
      expect(
        server.requests.where((r) => r == 'GET /preferences'),
        hasLength(1),
      );
    });

    test('the currency of the household comes with it; an answer without '
        'one leaves what the device knew', () async {
      server.currency = 'CHF';

      await engine.run();

      expect(await db.readMeta(householdCurrencyKey), 'CHF');

      server.currency = null;
      await engine.run(fresh: true);

      expect(await db.readMeta(householdCurrencyKey), 'CHF');
    });

    test('whether the cycle is on for the account comes with it', () async {
      await engine.run();
      expect(await db.readMeta(cycleShownKey), '1');

      server.cycleShown = false;
      await engine.run(fresh: true);
      expect(await db.readMeta(cycleShownKey), '0');
    });

    test('a read that fails leaves the run and the known zone alone', () async {
      await db.writeMeta(householdTimezoneKey, 'Europe/Berlin');
      server.timezone = 'Europe/Lisbon';
      server.addTask('Aufgabe');
      server.failures.add((method: 'GET', path: '/preferences', status: 500));

      final report = await engine.run();

      expect(report.busy, isFalse);
      expect(await localTasks(), hasLength(1));
      expect(await db.readMeta(householdTimezoneKey), 'Europe/Berlin');
      // The next run asks again.
      await engine.run();
      expect(await db.readMeta(householdTimezoneKey), 'Europe/Lisbon');
    });
  });
}
