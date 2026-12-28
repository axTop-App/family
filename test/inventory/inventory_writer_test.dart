import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/inventory/inventory.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_draft.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_failure.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_photos.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_writer.dart';

import '../support/fake_server.dart';

/// Marking a tracked date as done, reading, filing, changing and deleting a
/// thing, and what every refusal sets in motion.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late AreaStore store;
  late InventoryWriter writer;
  late Directory root;
  var refreshed = 0;
  var rights = 0;
  var ended = 0;

  ApiClient api() => ApiClient(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    httpClient: server.client,
  );

  /// Brings the device in line with the server, as a sync does.
  Future<void> pull() async {
    final answer = await api().get('/inventory/items') as Map;
    await store.replace(inventoryArea, [
      for (final row in answer['data'] as List)
        inventoryItemRow(row as Map<String, dynamic>),
    ], idOf: inventoryRowId);
  }

  Future<InventoryItem?> held(int id) async {
    for (final item in inventoryItemsOf(await store.read(inventoryArea))) {
      if (item.id == id) return item;
    }
    return null;
  }

  TrackedDate dateOf(InventoryItem item, String label) =>
      item.dates.firstWhere((d) => d.label == label);

  CompletionDraft done({String km = ''}) =>
      CompletionDraft(performedOn: DateTime.utc(2026, 11, 28), odometer: km);

  late int car;
  late int headphones;

  setUp(() async {
    refreshed = rights = ended = 0;
    server = FakeServer()..clock = () => DateTime.utc(2026, 11, 28, 13);
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    root = Directory.systemTemp.createTempSync('inventory-writer');
    writer = InventoryWriter(
      api: api(),
      store: store,
      refresh: () async => refreshed++,
      refreshRights: () async => rights++,
      sessionEnded: () async => ended++,
      photos: InventoryPhotos(() async => root),
    );
    car = server.addInventoryItem(
      'Auto',
      category: 'vehicles',
      odometer: 84500,
      price: 9000,
      photo: fakePhoto(),
      dates: [('TÜV', '2026-12-10', 24), ('Ölwechsel', '2026-11-20', null)],
    );
    headphones = server.addInventoryItem(
      'Kopfhörer',
      category: 'electronics',
      by: 4,
      dates: [('Akku', '2026-12-01', 12)],
    );
    await pull();
  });

  tearDown(() async {
    await db.close();
    root.deleteSync(recursive: true);
  });

  /// The photos the device holds, by the name of their file.
  List<String> files() =>
      [for (final entry in root.listSync()) p.basename(entry.path)]..sort();
  String fileOf(int id, String photo) => '${id}_${photoKeyOf(photo)}';

  String path(int item, int date) =>
      'POST /inventory/items/$item/dates/$date/complete';

  test('a date that comes again is moved to where the server puts '
      'it', () async {
    final item = (await held(car))!;
    final inspection = dateOf(item, 'TÜV');

    expect(
      await writer.complete(
        item,
        inspection,
        CompletionDraft(
          performedOn: DateTime.utc(2026, 11, 27),
          odometer: '85000',
          vendor: 'Werkstatt Müller',
          note: 'ohne Mängel',
        ),
        key: 'k1',
      ),
      isNull,
    );

    expect(server.bodies[path(car, inspection.id)], {
      'performed_on': '2026-11-27',
      'odometer': 85000,
      'vendor': 'Werkstatt Müller',
      'note': 'ohne Mängel',
    });
    final after = (await held(car))!;
    expect(dateOf(after, 'TÜV').day, DateTime.utc(2028, 12, 10));
    expect(after.odometer, 85000);
    expect(refreshed, 1);
    // Its photo is on the device with it.
    expect(after.photoKey, photoKeyOf(fakePhoto()));
    expect(files(), [fileOf(car, fakePhoto())]);
    // What the answer carries besides is not kept either.
    final row = (await store.read(inventoryArea))
        .firstWhere((r) => r['id'] == car);
    expect(row.containsKey('photo_data'), isFalse);
  });

  test('a date that does not come again is gone', () async {
    final item = (await held(car))!;

    expect(
      await writer.complete(item, dateOf(item, 'Ölwechsel'), done(), key: 'k'),
      isNull,
    );

    expect([for (final d in (await held(car))!.dates) d.label], ['TÜV']);
    expect(server.inventoryServiceLog.single['label'], 'Ölwechsel');
  });

  test('sent twice with the same key, the date moves once', () async {
    final item = (await held(car))!;
    final inspection = dateOf(item, 'TÜV');

    await writer.complete(item, inspection, done(), key: 'same');
    await writer.complete(item, inspection, done(), key: 'same');

    expect(
      server.headers[path(car, inspection.id)]?['Idempotency-Key'],
      'same',
    );
    expect(server.inventoryServiceLog, hasLength(1));
    expect(dateOf((await held(car))!, 'TÜV').day, DateTime.utc(2028, 12, 10));
  });

  group('refused', () {
    test('without a connection nothing is sent and nothing '
        'changes', () async {
      final item = (await held(car))!;
      server.offline = true;

      expect(
        await writer.complete(item, dateOf(item, 'TÜV'), done(), key: 'k'),
        InventoryFailure.offline,
      );
      expect(refreshed, 0);
      expect(dateOf((await held(car))!, 'TÜV').day, DateTime.utc(2026, 12, 10));
    });

    test('where no answer came back, the inventory is read again', () async {
      final item = (await held(car))!;
      server.unanswered.add((method: 'POST', path: '/inventory/items/'));

      expect(
        await writer.complete(item, dateOf(item, 'TÜV'), done(), key: 'k'),
        InventoryFailure.unanswered,
      );
      expect(refreshed, 1);
    });

    test('an earlier try that is still being carried out counts as one '
        'without an answer', () async {
      final item = (await held(car))!;
      server.refusals.add((
        method: 'POST',
        path: '/inventory/items/',
        status: 409,
        reason: 'idempotency_in_progress',
      ));

      expect(
        await writer.complete(item, dateOf(item, 'TÜV'), done(), key: 'k'),
        InventoryFailure.unanswered,
      );
      expect(refreshed, 1);
    });

    test('a thing of somebody else: the rights are read again', () async {
      server.inventoryEditOthers = false;
      final item = (await held(headphones))!;

      expect(
        await writer.complete(item, item.dates.single, done(), key: 'k'),
        InventoryFailure.notOwner,
      );
      expect(rights, 1);
      expect(server.inventoryServiceLog, isEmpty);
    });

    test('an account that may only read, or not at all: the rights are '
        'read again', () async {
      final item = (await held(car))!;
      server.areaAccess['inventory'] = 'read';
      expect(
        await writer.complete(item, dateOf(item, 'TÜV'), done(), key: 'a'),
        InventoryFailure.readOnly,
      );
      server.areaAccess['inventory'] = 'none';
      expect(
        await writer.complete(item, dateOf(item, 'TÜV'), done(), key: 'b'),
        InventoryFailure.noAccess,
      );
      expect(rights, 2);
    });

    test('a date that is done already: the inventory is read again', () async {
      final item = (await held(car))!;
      final oil = dateOf(item, 'Ölwechsel');
      await writer.complete(item, oil, done(), key: 'first');
      refreshed = 0;

      expect(
        await writer.complete(item, oil, done(), key: 'second'),
        InventoryFailure.dateGone,
      );
      expect(refreshed, 1);
      expect(await held(car), isNotNull);
    });

    test('a thing that is deleted leaves the device', () async {
      final item = (await held(car))!;
      server.inventoryItems.removeWhere((i) => i['id'] == car);

      expect(
        await writer.complete(item, dateOf(item, 'TÜV'), done(), key: 'k'),
        InventoryFailure.itemGone,
      );
      expect(await held(car), isNull);
      expect(await held(headphones), isNotNull);
    });

    test('a reading below the last one changes nothing', () async {
      final item = (await held(car))!;

      expect(
        await writer.complete(
          item,
          dateOf(item, 'TÜV'),
          done(km: '80000'),
          key: 'k',
        ),
        InventoryFailure.odometerTooLow,
      );
      expect(refreshed, 0);
      expect(server.inventoryServiceLog, isEmpty);
    });

    test('a sign-in that ended is passed on', () async {
      final item = (await held(car))!;
      server.credential = 'other';

      expect(
        await writer.complete(item, dateOf(item, 'TÜV'), done(), key: 'k'),
        InventoryFailure.signedOut,
      );
      expect(ended, 1);
    });

    test('an error of the server changes nothing', () async {
      final item = (await held(car))!;
      server.failures.add((
        method: 'POST',
        path: '/inventory/items/',
        status: 503,
      ));

      expect(
        await writer.complete(item, dateOf(item, 'TÜV'), done(), key: 'k'),
        InventoryFailure.temporary,
      );
      expect(refreshed, 0);
    });
  });

  group('a thing', () {
    Map<String, dynamic> onServer(int id) =>
        server.inventoryItems.firstWhere((i) => i['id'] == id);
    Future<Map<String, dynamic>> read(int id) async =>
        (await writer.readItem(id)).row!;
    Map<String, dynamic> bodyOf(
      InventoryDraft draft, {
      Map<String, dynamic>? read,
      bool km = false,
    }) => draft.body(read: read, prices: true, tracksOdometer: km);

    test('is read as the server holds it, with its photo; the device keeps '
        'the photo as a file', () async {
      onServer(car)['name'] = 'Auto (neu)';
      expect(files(), isEmpty);

      final answer = await writer.readItem(car);

      expect(answer.failure, isNull);
      expect(answer.row!['name'], 'Auto (neu)');
      expect(answer.row!['photo_data'], fakePhoto());
      expect((await held(car))!.name, 'Auto (neu)');
      expect(
        (await store.read(inventoryArea))
            .any((row) => row.containsKey('photo_data')),
        isFalse,
      );
      expect((await held(car))!.photoKey, photoKeyOf(fakePhoto()));
      expect(files(), [fileOf(car, fakePhoto())]);
    });

    test('that is deleted cannot be read and leaves the device with its '
        'photo', () async {
      await writer.readItem(car);
      expect(files(), hasLength(1));
      server.inventoryItems.removeWhere((i) => i['id'] == car);

      final answer = await writer.readItem(car);

      expect(answer.failure, InventoryFailure.itemGone);
      expect(answer.row, isNull);
      expect(await held(car), isNull);
      expect(files(), isEmpty);
    });

    test('that is filed with a photo has it on the device at once', () async {
      final answer = await writer.createItem({
        ...bodyOf(const InventoryDraft(name: 'Lampe')),
        'photo_data': fakeJpeg([1]),
      }, key: 'k1');

      expect(answer.failure, isNull);
      expect(onServer(answer.id!)['photo_data'], fakeJpeg([1]));
      expect((await held(answer.id!))!.photoKey, photoKeyOf(fakeJpeg([1])));
      expect(files(), [
        fileOf(answer.id!, fakeJpeg([1])),
      ]);
    });

    test('gets another photo, and the old one leaves the device', () async {
      final row = await read(car);
      expect(files(), [fileOf(car, fakePhoto())]);

      final failure = await writer.updateItem(car, {
        ...bodyOf(InventoryDraft.of(row), read: row, km: true),
        'photo_data': fakeJpeg([2]),
      });

      expect(failure, isNull);
      expect(onServer(car)['photo_data'], fakeJpeg([2]));
      expect((await held(car))!.photoKey, photoKeyOf(fakeJpeg([2])));
      expect(files(), [
        fileOf(car, fakeJpeg([2])),
      ]);
    });

    test('loses its photo, on the server and on the device', () async {
      final row = await read(car);

      final failure = await writer.updateItem(car, {
        ...bodyOf(InventoryDraft.of(row), read: row, km: true),
        'photo_data': null,
      });

      expect(failure, isNull);
      expect(onServer(car)['photo_data'], isNull);
      expect((await held(car))!.photoKey, isNull);
      expect(files(), isEmpty);
    });

    test('is not changed with what is no photo, and keeps the one it '
        'has', () async {
      final row = await read(car);

      for (final photo in [
        'data:image/png;base64,AAAA',
        'data:image/svg+xml;base64,AAAA',
        'https://example.org/a.png',
      ]) {
        final failure = await writer.updateItem(car, {
          ...bodyOf(InventoryDraft.of(row), read: row, km: true),
          'photo_data': photo,
        });
        expect(failure, InventoryFailure.invalid, reason: photo);
      }

      expect(onServer(car)['photo_data'], fakePhoto());
      expect(files(), [fileOf(car, fakePhoto())]);
    });

    test('is not read without a connection', () async {
      server.offline = true;

      expect((await writer.readItem(car)).failure, InventoryFailure.offline);
      expect(await held(car), isNotNull);
    });

    test('is filed with what was entered and stands on the device', () async {
      final cellar = server.addInventoryLocation('Keller');
      final shelf = server.addInventoryLocation('Regal 2', parent: cellar);

      final answer = await writer.createItem(
        bodyOf(
          InventoryDraft(
            name: 'Bohrmaschine',
            category: 'household',
            locationId: shelf,
            price: '89,90',
            warranty: '24',
            purchaseDate: DateTime.utc(2026, 12, 1),
            dates: [
              TrackedDateDraft(
                label: 'Akku prüfen',
                day: DateTime.utc(2027, 6, 1),
                offset: '14',
                months: '12',
              ),
            ],
          ),
        ),
        key: 'k1',
      );

      expect(answer.failure, isNull);
      final item = (await held(answer.id!))!;
      expect(item.name, 'Bohrmaschine');
      expect(item.category, 'household');
      expect(item.locationPath, 'Keller · Regal 2');
      expect(item.purchasePrice, 89.9);
      expect(item.dates.single.label, 'Akku prüfen');
      expect(item.dates.single.intervalMonths, 12);
      final filed = onServer(answer.id!);
      expect(filed['created_by'], 1);
      expect(filed['currency'], 'EUR');
      expect(
        (filed['tracked_dates'] as List).single['reminder_offset_days'],
        14,
      );
      expect(refreshed, 1);
    });

    test('with only a name lands in "other", there and in good '
        'shape', () async {
      final answer = await writer.createItem(
        bodyOf(const InventoryDraft(name: 'Ding')),
        key: 'k1',
      );

      final filed = onServer(answer.id!);
      expect(
        (filed['category'], filed['status'], filed['condition']),
        ('other', 'active', 'good'),
      );
    });

    test('sent again after an answer that got lost is filed once', () async {
      final body = bodyOf(const InventoryDraft(name: 'Bohrmaschine'));
      server.unanswered.add((method: 'POST', path: '/inventory/items'));

      final first = await writer.createItem(body, key: 'k1');
      expect(first.failure, InventoryFailure.unanswered);
      final second = await writer.createItem(body, key: 'k1');

      expect(second.failure, isNull);
      expect(
        server.inventoryItems.where((i) => i['name'] == 'Bohrmaschine').length,
        1,
      );
      expect((await held(second.id!))!.name, 'Bohrmaschine');
    });

    test('of an account that sees no prices is filed without one', () async {
      server.inventoryViewPrices = false;

      final answer = await writer.createItem(
        const InventoryDraft(
          name: 'Ding',
          price: '5',
        ).body(prices: false, tracksOdometer: false),
        key: 'k1',
      );

      expect(onServer(answer.id!)['purchase_price'], isNull);
      expect((await held(answer.id!))!.purchasePrice, isNull);
    });

    test('has a reading only in a category that tracks one', () async {
      final draft = InventoryDraft(
        name: 'Roller',
        category: 'vehicles',
        odometer: '1200',
        odometerUnit: 'mi',
        odometerOn: DateTime.utc(2026, 11, 20),
      );

      final tracked = await writer.createItem(
        bodyOf(draft, km: true),
        key: 'a',
      );
      final other = await writer.createItem(
        bodyOf(draft.copyWith(category: 'electronics')),
        key: 'b',
      );

      final item = (await held(tracked.id!))!;
      expect(
        (item.odometer, item.odometerUnit, item.odometerOn),
        (1200, 'mi', DateTime.utc(2026, 11, 20)),
      );
      expect((await held(other.id!))!.odometer, isNull);
    });

    test('that is changed keeps its photo, its currency and its dates with '
        'their numbers', () async {
      onServer(car)['currency'] = 'USD';
      final row = await read(car);
      final before = [
        for (final date in onServer(car)['tracked_dates'] as List) date['id'],
      ];

      final failure = await writer.updateItem(
        car,
        bodyOf(
          InventoryDraft.of(row).copyWith(name: 'Auto neu', notes: 'Notiz'),
          read: row,
          km: true,
        ),
      );

      expect(failure, isNull);
      final now = onServer(car);
      expect(now['name'], 'Auto neu');
      expect(now['notes'], 'Notiz');
      expect(now['photo_data'], fakePhoto());
      expect(now['currency'], 'USD');
      expect(now['purchase_price'], 9000);
      expect(now['odometer'], 84500);
      expect([
        for (final date in now['tracked_dates'] as List) date['id'],
      ], before);
      expect(
        server.bodies['PUT /inventory/items/$car']!.containsKey(
          'tracked_dates',
        ),
        isFalse,
      );
      // The device shows it at once, still without the photo.
      expect((await held(car))!.name, 'Auto neu');
      expect(
        (await store.read(inventoryArea))
            .any((row) => row.containsKey('photo_data')),
        isFalse,
      );
    });

    test('whose dates are changed gets them anew', () async {
      final row = await read(car);
      final draft = InventoryDraft.of(row);

      final failure = await writer.updateItem(
        car,
        bodyOf(
          draft.copyWith(
            dates: [
              for (final date in draft.dates)
                if (date.label == 'TÜV') date,
              TrackedDateDraft(
                label: 'Inspektion',
                day: DateTime.utc(2027, 3, 1),
                offset: '14',
                months: '12',
              ),
            ],
          ),
          read: row,
          km: true,
        ),
      );

      expect(failure, isNull);
      expect(
        [for (final date in (await held(car))!.dates) date.label],
        ['TÜV', 'Inspektion'],
      );
    });

    test('of an account that sees no prices keeps its price', () async {
      server.inventoryViewPrices = false;
      final row = await read(car);
      expect(row.containsKey('purchase_price'), isFalse);

      await writer.updateItem(
        car,
        InventoryDraft.of(row)
            .copyWith(name: 'Auto neu')
            .body(read: row, prices: false, tracksOdometer: true),
      );

      expect(onServer(car)['purchase_price'], 9000);
      expect(onServer(car)['name'], 'Auto neu');
    });

    test('is deleted and leaves the device with its photo', () async {
      await writer.readItem(car);
      expect(files(), hasLength(1));

      expect(await writer.deleteItem(car), isNull);

      expect(server.inventoryItems.any((i) => i['id'] == car), isFalse);
      expect(await held(car), isNull);
      expect(await held(headphones), isNotNull);
      expect(files(), isEmpty);
    });

    group('refused', () {
      test('a place that is gone: the inventory is read again', () async {
        final answer = await writer.createItem(
          bodyOf(const InventoryDraft(name: 'Ding', locationId: 77)),
          key: 'k1',
        );

        expect(answer.failure, InventoryFailure.locationGone);
        expect(answer.id, isNull);
        expect(refreshed, 1);
        expect(server.inventoryItems.any((i) => i['name'] == 'Ding'), isFalse);
      });

      test('a category that is gone: the inventory is read again', () async {
        final row = await read(car);

        expect(
          await writer.updateItem(
            car,
            bodyOf(
              InventoryDraft.of(row).copyWith(category: 'boats'),
              read: row,
            ),
          ),
          InventoryFailure.invalid,
        );
        expect(refreshed, 1);
        expect(onServer(car)['category'], 'vehicles');
      });

      test('a thing that is deleted leaves the device', () async {
        final row = await read(car);
        server.inventoryItems.removeWhere((i) => i['id'] == car);

        expect(
          await writer.updateItem(
            car,
            bodyOf(InventoryDraft.of(row), read: row, km: true),
          ),
          InventoryFailure.itemGone,
        );
        expect(await held(car), isNull);

        expect(await writer.deleteItem(car), InventoryFailure.itemGone);
      });

      test('a thing of somebody else: the rights are read again', () async {
        server.inventoryEditOthers = false;
        final row = await read(headphones);

        expect(
          await writer.updateItem(
            headphones,
            bodyOf(InventoryDraft.of(row).copyWith(name: 'Meins'), read: row),
          ),
          InventoryFailure.notOwner,
        );
        expect(await writer.deleteItem(headphones), InventoryFailure.notOwner);
        expect(rights, 2);
        expect(onServer(headphones)['name'], 'Kopfhörer');
        expect((await held(headphones))!.name, 'Kopfhörer');
      });

      test('an account that may only read', () async {
        server.areaAccess['inventory'] = 'read';

        final answer = await writer.createItem(
          bodyOf(const InventoryDraft(name: 'Ding')),
          key: 'k1',
        );

        expect(answer.failure, InventoryFailure.readOnly);
        expect(await writer.deleteItem(car), InventoryFailure.readOnly);
        expect(rights, 2);
        expect(await held(car), isNotNull);
      });

      test('without a connection nothing is sent and nothing '
          'changes', () async {
        final row = await read(car);
        server.offline = true;

        expect(
          (await writer.createItem(
            bodyOf(const InventoryDraft(name: 'Ding')),
            key: 'k1',
          )).failure,
          InventoryFailure.offline,
        );
        expect(
          await writer.updateItem(
            car,
            bodyOf(
              InventoryDraft.of(row).copyWith(name: 'Auto neu'),
              read: row,
              km: true,
            ),
          ),
          InventoryFailure.offline,
        );
        expect(await writer.deleteItem(car), InventoryFailure.offline);
        expect(refreshed, 0);
        expect((await held(car))!.name, 'Auto');
      });

      test('where no answer came back to a change, the inventory is read '
          'again', () async {
        final row = await read(car);
        server.unanswered.add((method: 'PUT', path: '/inventory/items/'));

        expect(
          await writer.updateItem(
            car,
            bodyOf(
              InventoryDraft.of(row).copyWith(name: 'Auto neu'),
              read: row,
              km: true,
            ),
          ),
          InventoryFailure.unanswered,
        );
        expect(refreshed, 1);
      });

      test('a sign-in that ended is passed on', () async {
        server.credential = 'other';

        expect(await writer.deleteItem(car), InventoryFailure.signedOut);
        expect(ended, 1);
      });
    });
  });

  group('bookings', () {
    late int receipt;
    late int series;

    setUp(() async {
      receipt = server.addBudgetEntry('Reifen', -480, '2026-11-20')!;
      series = server.addBudgetEntry('Leasing', -300, '2026-10-01')!;
      server
        ..addBudgetEntry('Leasing', -300, '2026-11-01', parent: series)
        ..addBudgetEntry('Strom', -80, '2026-11-25', pending: true);
      await pull();
    });

    test('a booking is linked in its role and stands at the thing on the '
        'device', () async {
      expect(await writer.linkBooking(car, receipt, 'accessory'), isNull);
      final booking = (await held(car))!.bookings.single;
      expect(booking.entryId, receipt);
      expect(booking.role, 'accessory');
      expect(booking.amount, -480);
      expect(refreshed, 1);

      expect(
        await writer.linkBooking(car, receipt, 'accessory'),
        InventoryFailure.bookingLinked,
      );
      expect(await writer.linkBooking(car, receipt, 'maintenance'), isNull);
      expect((await held(car))!.bookings, hasLength(2));

      // Taken off in every role at once, as the server does.
      expect(await writer.unlinkBooking(car, receipt), isNull);
      expect((await held(car))!.bookings, isEmpty);
    });

    test('what the server refuses to link', () async {
      final made =
          server.budgetEntries.firstWhere(
                (e) => e['recurrence_parent_id'] == series,
              )['id']
              as int;
      expect(
        await writer.linkBooking(car, made, 'purchase'),
        InventoryFailure.invalid,
      );
      final expected =
          server.budgetEntries.firstWhere((e) => e['title'] == 'Strom')['id']
              as int;
      expect(
        await writer.linkBooking(car, expected, 'purchase'),
        InventoryFailure.invalid,
      );
      expect(
        await writer.linkBooking(car, 999, 'purchase'),
        InventoryFailure.bookingGone,
      );
      server.inventoryEditOthers = false;
      server.userId = 2;
      expect(
        await writer.linkBooking(car, receipt, 'purchase'),
        InventoryFailure.notOwner,
      );
    });

    test('a new thing comes with its purchase: without a price it takes '
        'the amount of the booking', () async {
      final filed = await writer.createItem({
        'name': 'Winterreifen',
        'category': 'vehicles',
        'purchase_price': null,
        'entry_id': receipt,
      }, key: 'k-booking');
      expect(filed.failure, isNull);
      final item = (await held(filed.id!))!;
      expect(item.purchasePrice, 480);
      expect(item.bookings.single.role, 'purchase');

      final gone = await writer.createItem({
        'name': 'Schneeketten',
        'category': 'vehicles',
        'entry_id': 999,
      }, key: 'k-gone');
      expect(gone.failure, InventoryFailure.bookingGone);
    });
  });
}
