import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/inventory/inventory.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_failure.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_writer.dart';

import '../support/fake_server.dart';

/// Reading the history of a thing, writing into its service log, what the
/// device holds of both afterwards, and what every refusal sets in motion.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late AreaStore store;
  late InventoryWriter writer;
  var refreshed = 0;
  var rights = 0;
  var ended = 0;
  late int car;
  late int headphones;

  ApiClient api() => ApiClient(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    httpClient: server.client,
  );

  Future<List<Map<String, dynamic>>> list(String path) async => [
    for (final row in ((await api().get(path)) as Map)['data'] as List)
      row as Map<String, dynamic>,
  ];

  /// Brings the things on the device in line with the server, as a sync
  /// does: what was read of their histories stays.
  Future<void> pull() async {
    final items = await list('/inventory/items');
    final things = {for (final item in items) item['id']};
    await store.replace(
      inventoryArea,
      [
        ...await list('/inventory/categories'),
        for (final row in items) inventoryItemRow(row),
      ],
      idOf: inventoryRowId,
      keep: (id) => things.contains(inventoryHistoryItem(id)),
    );
  }

  Future<List<Map<String, dynamic>>> rows() => store.read(inventoryArea);

  /// The history the device holds of the thing [id], each line by the
  /// first letter of its kind and its number; `null` where it holds none.
  Future<String?> held(int id) async {
    final history = inventoryHistoryOf(await rows(), id);
    if (history == null) return null;
    return [
      for (final entry in history.entries)
        switch (entry) {
          HistoryLog() => 's${entry.id}',
          HistoryBooking() => 'b${entry.id}',
          HistoryDocument() => 'd${entry.id}',
        },
    ].join(' ');
  }

  Future<HistoryLog> logOf(int item, int id) async => inventoryHistoryOf(
    await rows(),
    item,
  )!.entries.whereType<HistoryLog>().firstWhere((entry) => entry.id == id);

  /// What the server would answer for the history of [id] right now.
  Future<String> onServer(int id) async {
    final answer = await api().get('/inventory/items/$id/history') as Map;
    final timeline = (answer['data'] as Map)['timeline'] as List;
    return [
      for (final row in timeline.cast<Map<String, dynamic>>())
        '${(row['type'] as String)[0]}${row['id']}',
    ].join(' ');
  }

  CompletionDraft entry(
    String label,
    String day, {
    String km = '',
    String vendor = '',
    String note = '',
  }) => CompletionDraft(
    performedOn: DateTime.parse('${day}T00:00:00Z'),
    label: label,
    odometer: km,
    vendor: vendor,
    note: note,
  );

  /// Lets what nobody waits for come to its end.
  Future<void> settle() => pumpEventQueue(times: 50);

  setUp(() async {
    refreshed = rights = ended = 0;
    server = FakeServer()..clock = () => DateTime.utc(2026, 12, 10, 13);
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    writer = InventoryWriter(
      api: api(),
      store: store,
      refresh: () async => refreshed++,
      refreshRights: () async => rights++,
      sessionEnded: () async => ended++,
    );
    // Its reading is of 2026-11-01.
    car = server.addInventoryItem(
      'Auto',
      category: 'vehicles',
      odometer: 84500,
      dates: [('TÜV', '2026-12-10', 24)],
    );
    headphones = server.addInventoryItem(
      'Kopfhörer',
      category: 'electronics',
      by: 4,
    );
    server
      ..addInventoryLog(car, 'Inspektion', '2026-12-05', vendor: 'Werkstatt')
      ..addInventoryLog(car, 'Reifen', '2026-11-01', odometer: 84500)
      ..addInventoryBooking(car, 11, 'Wartung', -120.5, '2026-12-03')
      ..addInventoryBooking(
        car,
        12,
        'Dachbox',
        -30,
        '2026-12-05',
        role: 'accessory',
      )
      ..addInventoryBooking(
        car,
        13,
        'Kauf',
        -9000,
        '2026-11-15',
        role: 'purchase',
      )
      ..addInventoryReceipt(car, 7, 'KFZ Schein', at: '2026-12-05T09:00:00Z');
    await pull();
  });

  tearDown(() async {
    await settle();
    await db.close();
  });

  group('the history', () {
    test('is read and kept as the server names it: the newest first, on '
        'one day the service log, then bookings, then documents; a '
        'purchase is no part of it', () async {
      expect(await held(car), isNull);

      expect(await writer.readHistory(car), isNull);

      expect(await held(car), 's1 b12 d7 b11 s2');
      expect(await held(car), await onServer(car));
      final history = inventoryHistoryOf(await rows(), car)!;
      expect(history.total, -150.5);
      final first = history.entries.first as HistoryLog;
      expect('${first.label} ${first.vendor}', 'Inspektion Werkstatt');
      // The thing is still a thing, with what hangs on it.
      final thing = inventoryItemsOf(await rows())
          .firstWhere((i) => i.id == car);
      expect(thing.receipts!.single.name, 'KFZ Schein');
      expect([for (final b in thing.bookings) b.entryId], [12, 11, 13]);
    });

    test('of a thing nothing happened to is empty, which is not the same '
        'as not read', () async {
      expect(await writer.readHistory(headphones), isNull);

      expect(await held(headphones), '');
      expect(await held(car), isNull);
    });

    test('names no bookings and no documents the account may not '
        'see', () async {
      server
        ..inventoryReadsBudget = false
        ..inventoryReadsDocuments = false;
      await pull();

      await writer.readHistory(car);

      expect(await held(car), 's1 s2');
      expect(inventoryHistoryOf(await rows(), car)!.total, 0);
      final thing = inventoryItemsOf(await rows())
          .firstWhere((i) => i.id == car);
      expect(thing.receipts, isNull);
      expect(thing.bookings, isEmpty);
    });

    test('a later read takes the place of the earlier one', () async {
      await writer.readHistory(car);
      server.addInventoryLog(car, 'Ölwechsel', '2026-12-09');

      await writer.readHistory(car);

      expect(await held(car), 's3 s1 b12 d7 b11 s2');
    });

    test('stays as it was read when the things are read again, and goes '
        'with its thing', () async {
      await writer.readHistory(car);
      await writer.readHistory(headphones);

      await pull();
      expect(await held(car), 's1 b12 d7 b11 s2');

      server.inventoryItems.removeWhere((i) => i['id'] == headphones);
      await pull();
      expect(await held(headphones), isNull);
      expect(await held(car), isNotNull);
    });

    test('stays when a place is renamed or a category deleted', () async {
      final place = server.addInventoryLocation('Garage');
      final key = server.addInventoryCategory('Werkzeug');
      await store.replace(inventoryArea, [
        ...await list('/inventory/categories'),
        ...inventoryLocationRows(await list('/inventory/locations')),
        for (final row in await list('/inventory/items')) inventoryItemRow(row),
      ], idOf: inventoryRowId);
      await writer.readHistory(car);
      final held0 = await rows();
      final garage = [for (final r in held0) ?InventoryLocation.fromRow(r)]
          .firstWhere((p) => p.id == place);
      final tools = inventoryCategoriesOf(held0)
          .firstWhere((c) => c.key == key);

      expect(await writer.renamePlace(garage, 'Carport'), isNull);
      expect(await writer.deleteCategory(tools), isNull);

      expect(await held(car), 's1 b12 d7 b11 s2');
    });

    test('without a connection what was read stays', () async {
      await writer.readHistory(car);
      server
        ..offline = true
        ..addInventoryLog(car, 'Ölwechsel', '2026-12-09');

      expect(await writer.readHistory(car), InventoryFailure.offline);

      expect(await held(car), 's1 b12 d7 b11 s2');
    });

    test('of a thing that is deleted: the thing leaves the device with '
        'what was read of it', () async {
      await writer.readHistory(car);
      server.inventoryItems.removeWhere((i) => i['id'] == car);

      expect(await writer.readHistory(car), InventoryFailure.itemGone);

      expect(await held(car), isNull);
      expect(inventoryItemsOf(await rows()).map((i) => i.id), [headphones]);
    });

    test('where the account may no longer read the inventory, its rights '
        'are read again', () async {
      server.areaAccess['inventory'] = 'none';

      expect(await writer.readHistory(car), InventoryFailure.noAccess);

      expect(rights, 1);
      expect(await held(car), isNull);
    });

    test('follows a date that was marked as done', () async {
      await writer.readHistory(car);
      final thing = inventoryItemsOf(await rows())
          .firstWhere((i) => i.id == car);

      expect(
        await writer.complete(
          thing,
          thing.dates.single,
          CompletionDraft(performedOn: DateTime.utc(2026, 12, 9)),
          key: 'k-done',
        ),
        isNull,
      );
      await settle();

      expect(await held(car), 's3 s1 b12 d7 b11 s2');
      expect((await logOf(car, 3)).label, 'TÜV');
    });
  });

  group('a new entry', () {
    test('is sent with what was entered and stands in the history at once, '
        'where its day puts it', () async {
      await writer.readHistory(car);
      // The read after it does not come through: what was written stands.
      server.dropped.add((
        method: 'GET',
        path: '/inventory/items/$car/history',
      ));

      expect(
        await writer.addLog(
          car,
          entry('  Ölwechsel ', '2026-12-05', vendor: ' Werkstatt Süd '),
          key: 'k-1',
        ),
        isNull,
      );

      expect(server.bodies['POST /inventory/items/$car/service-log'], {
        'label': 'Ölwechsel',
        'performed_on': '2026-12-05',
        'vendor': 'Werkstatt Süd',
      });
      expect(await held(car), 's3 s1 b12 d7 b11 s2');
      final added = await logOf(car, 3);
      expect(
        '${added.label} ${added.vendor} ${added.odometer} ${added.note}',
        'Ölwechsel Werkstatt Süd null null',
      );
      await settle();
      expect(refreshed, 1);
    });

    test('has the history and the thing read again: its reading can have '
        'moved', () async {
      await writer.readHistory(car);

      expect(
        await writer.addLog(
          car,
          entry('Inspektion', '2026-12-08', km: '85200'),
          key: 'k-1',
        ),
        isNull,
      );
      await settle();

      expect(refreshed, 1);
      expect(await held(car), await onServer(car));
      final thing = server.inventoryItems.firstWhere((i) => i['id'] == car);
      expect(
        '${thing['odometer']} ${thing['odometer_on']}',
        '85200 2026-12-08',
      );
    });

    test('on a thing whose history was never read brings it', () async {
      expect(
        await writer.addLog(headphones, entry('Akku', '2026-12-01'), key: 'k'),
        isNull,
      );
      await settle();

      expect(await held(headphones), 's3');
    });

    test('that got no answer is filed once when it is sent again under '
        'the same key', () async {
      await writer.readHistory(car);
      final path = '/inventory/items/$car/service-log';
      server.unanswered.add((method: 'POST', path: path));

      expect(
        await writer.addLog(car, entry('Ölwechsel', '2026-12-09'), key: 'k-1'),
        InventoryFailure.unanswered,
      );
      expect(await held(car), 's1 b12 d7 b11 s2');
      expect(
        await writer.addLog(car, entry('Ölwechsel', '2026-12-09'), key: 'k-1'),
        isNull,
      );

      expect(
        server.inventoryServiceLog.where((l) => l['label'] == 'Ölwechsel'),
        hasLength(1),
      );
      expect(await held(car), 's3 s1 b12 d7 b11 s2');
    });

    test('with a reading below the last one, on or after its day, is '
        'refused and changes nothing; before that day it is taken and the '
        'reading of the thing stays', () async {
      await writer.readHistory(car);

      expect(
        await writer.addLog(
          car,
          entry('Tippfehler', '2026-12-08', km: '8450'),
          key: 'k-1',
        ),
        InventoryFailure.odometerTooLow,
      );
      expect(await held(car), 's1 b12 d7 b11 s2');
      expect(refreshed, 0);

      expect(
        await writer.addLog(
          car,
          entry('Früher', '2026-10-01', km: '80000'),
          key: 'k-2',
        ),
        isNull,
      );
      expect(await held(car), 's1 b12 d7 b11 s2 s3');
      final thing = server.inventoryItems.firstWhere((i) => i['id'] == car);
      expect(thing['odometer'], 84500);
    });
  });

  group('an entry that exists', () {
    test('is replaced by what is sent: what is left out is gone, and it '
        'moves with its day', () async {
      await writer.readHistory(car);

      expect(
        await writer.changeLog(
          car,
          1,
          entry('Inspektion', '2026-10-15', note: 'groß'),
        ),
        isNull,
      );

      expect(server.bodies['PUT /inventory/items/$car/service-log/1'], {
        'label': 'Inspektion',
        'performed_on': '2026-10-15',
        'note': 'groß',
      });
      expect(await held(car), 'b12 d7 b11 s2 s1');
      final changed = await logOf(car, 1);
      expect('${changed.vendor} ${changed.note}', 'null groß');
      await settle();
      expect(await held(car), await onServer(car));
      expect(refreshed, 1);
    });

    test('that somebody deleted meanwhile leaves the device, and the app '
        'says so', () async {
      await writer.readHistory(car);
      server.inventoryServiceLog.removeWhere((l) => l['id'] == 1);

      expect(
        await writer.changeLog(car, 1, entry('Inspektion', '2026-12-05')),
        InventoryFailure.logGone,
      );

      expect(await held(car), 'b12 d7 b11 s2');
    });

    test('is deleted and leaves the history; the thing is read again and '
        'has lost the reading that came from it', () async {
      await writer.readHistory(car);

      expect(await writer.deleteLog(car, 2), isNull);

      expect(await held(car), 's1 b12 d7 b11');
      await settle();
      expect(refreshed, 1);
      final thing = server.inventoryItems.firstWhere((i) => i['id'] == car);
      expect(thing['odometer'], isNull);
    });

    test('that is deleted already counts as deleted', () async {
      await writer.readHistory(car);
      server.inventoryServiceLog.removeWhere((l) => l['id'] == 1);

      expect(await writer.deleteLog(car, 1), isNull);

      expect(await held(car), 'b12 d7 b11 s2');
    });
  });

  group('refused', () {
    test('without a connection nothing is sent and nothing changes', () async {
      await writer.readHistory(car);
      server.offline = true;

      expect(
        await writer.addLog(car, entry('Ölwechsel', '2026-12-09'), key: 'k'),
        InventoryFailure.offline,
      );
      expect(
        await writer.changeLog(car, 1, entry('Anders', '2026-12-05')),
        InventoryFailure.offline,
      );
      expect(await writer.deleteLog(car, 1), InventoryFailure.offline);

      expect(await held(car), 's1 b12 d7 b11 s2');
      expect((await logOf(car, 1)).label, 'Inspektion');
      expect(server.inventoryServiceLog, hasLength(2));
      expect(refreshed, 0);
    });

    test('for a thing of somebody else, also for an entry that is not '
        'there: the rights are read again', () async {
      server.inventoryEditOthers = false;
      server.addInventoryLog(headphones, 'Akku', '2026-12-01');
      await writer.readHistory(headphones);

      expect(
        await writer.addLog(
          headphones,
          entry('Polster', '2026-12-02'),
          key: 'k',
        ),
        InventoryFailure.notOwner,
      );
      expect(
        await writer.changeLog(headphones, 3, entry('Akku neu', '2026-12-01')),
        InventoryFailure.notOwner,
      );
      expect(await writer.deleteLog(headphones, 99), InventoryFailure.notOwner);

      expect(rights, 3);
      expect(await held(headphones), 's3');
      expect((await logOf(headphones, 3)).label, 'Akku');
    });

    test('for an account that may only read: the history is still '
        'read', () async {
      server.areaAccess['inventory'] = 'read';

      expect(await writer.readHistory(car), isNull);
      expect(
        await writer.addLog(car, entry('Ölwechsel', '2026-12-09'), key: 'k'),
        InventoryFailure.readOnly,
      );
      expect(await writer.deleteLog(car, 1), InventoryFailure.readOnly);

      expect(rights, 2);
      expect(await held(car), 's1 b12 d7 b11 s2');
    });

    test('for a thing that is deleted: it leaves the device with its '
        'history', () async {
      await writer.readHistory(car);
      server.inventoryItems.removeWhere((i) => i['id'] == car);

      expect(
        await writer.addLog(car, entry('Ölwechsel', '2026-12-09'), key: 'k'),
        InventoryFailure.itemGone,
      );

      expect(await held(car), isNull);
      expect(inventoryItemsOf(await rows()).map((i) => i.id), [headphones]);
    });

    test('a sign-in that ended is passed on', () async {
      server.credential = 'other';

      expect(
        await writer.addLog(car, entry('Ölwechsel', '2026-12-09'), key: 'k'),
        InventoryFailure.signedOut,
      );

      expect(ended, 1);
    });

    test('what the server does not take is told apart from a reading that '
        'is too low', () async {
      // The sheet does not let a label this long through.
      server.wrongOnPurpose = true;
      final failure = await writer.addLog(
        car,
        CompletionDraft(
          performedOn: DateTime.utc(2026, 12, 9),
          label: 'x' * 101,
        ),
        key: 'k',
      );

      expect(failure, InventoryFailure.invalid);
    });
  });
}
