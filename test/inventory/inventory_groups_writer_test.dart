import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/inventory/inventory.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_failure.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_writer.dart';

import '../support/fake_server.dart';

/// Filing, renaming, ordering and deleting the places and categories of the
/// inventory, what follows for the things on the device, and what every
/// refusal sets in motion.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late AreaStore store;
  late InventoryWriter writer;
  var refreshed = 0;
  var rights = 0;
  var ended = 0;

  ApiClient api() => ApiClient(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    httpClient: server.client,
  );

  Future<List<Map<String, dynamic>>> list(String path) async => [
    for (final row in ((await api().get(path)) as Map)['data'] as List)
      row as Map<String, dynamic>,
  ];

  /// What a sync would put on the device right now.
  Future<List<Map<String, dynamic>>> fresh() async => [
    ...await list('/inventory/categories'),
    ...inventoryLocationRows(await list('/inventory/locations')),
    for (final row in await list('/inventory/items')) inventoryItemRow(row),
  ];

  Future<void> pull() async =>
      store.replace(inventoryArea, await fresh(), idOf: inventoryRowId);

  Future<List<Map<String, dynamic>>> rows() => store.read(inventoryArea);

  /// The places the device offers, as a form names them.
  Future<List<String>> places() async => [
    for (final place in inventoryPlacesOf(await rows())) place.path,
  ];

  /// The keys of the categories the device holds, in their order.
  Future<List<String>> categories() async => [
    for (final category in inventoryCategoriesOf(await rows())) category.key,
  ];

  Future<InventoryItem> thing(int id) async =>
      inventoryItemsOf(await rows()).firstWhere((item) => item.id == id);

  Future<InventoryLocation> place(int id) async =>
      [for (final row in await rows()) ?InventoryLocation.fromRow(row)]
          .firstWhere((place) => place.id == id);

  Future<InventoryCategory> category(String key) async =>
      inventoryCategoriesOf(await rows()).firstWhere((c) => c.key == key);

  /// What the device holds is what a sync would bring, row by row: the
  /// things as the server names them now, the places and the categories.
  Future<void> expectInLine() async {
    String id(Map<String, dynamic> row) => inventoryRowId(row)!;
    final held = {for (final row in await rows()) id(row): row};
    final wanted = {for (final row in await fresh()) id(row): row};
    expect(held.keys.toSet(), wanted.keys.toSet());
    for (final key in wanted.keys) {
      for (final field in const [
        'name',
        'parent_id',
        'sort_order',
        'location_id',
        'location_path',
        'category',
        'label_key',
      ]) {
        expect(held[key]![field], wanted[key]![field], reason: '$key $field');
      }
    }
    expect(await categories(), [
      for (final row in await list('/inventory/categories')) row['key'],
    ]);
  }

  late int cellar;
  late int shelf;
  late int garage;
  late int car;
  late int washer;
  late int box;

  setUp(() async {
    refreshed = rights = ended = 0;
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    writer = InventoryWriter(
      api: api(),
      store: store,
      refresh: () async => refreshed++,
      refreshRights: () async => rights++,
      sessionEnded: () async => ended++,
    );
    cellar = server.addInventoryLocation('Keller');
    shelf = server.addInventoryLocation('Regal 2', parent: cellar);
    garage = server.addInventoryLocation('Garage');
    car = server.addInventoryItem('Auto', category: 'vehicles', place: garage);
    washer = server.addInventoryItem(
      'Waschmaschine',
      category: 'household',
      place: shelf,
    );
    box = server.addInventoryItem('Kiste', place: cellar);
    await pull();
  });

  tearDown(() => db.close());

  group('places', () {
    test('a new place stands after the others and is offered', () async {
      expect(await writer.createPlace('  Dachboden ', key: 'k1'), isNull);

      expect(server.bodies['POST /inventory/locations'], {'name': 'Dachboden'});
      expect(await places(), [
        'Keller',
        'Keller · Regal 2',
        'Garage',
        'Dachboden',
      ]);
      expect(refreshed, 1);
      await expectInLine();
    });

    test('a place inside another stands after the ones beside it', () async {
      final parent = await place(cellar);

      expect(
        await writer.createPlace('Regal 3', parent: parent, key: 'k1'),
        isNull,
      );

      expect(server.bodies['POST /inventory/locations/$cellar/subcategories'], {
        'name': 'Regal 3',
      });
      expect(await places(), [
        'Keller',
        'Keller · Regal 2',
        'Keller · Regal 3',
        'Garage',
      ]);
      await expectInLine();
    });

    test('the same try sent again files the place once', () async {
      server.unanswered.add((method: 'POST', path: '/inventory/locations'));

      expect(
        await writer.createPlace('Dachboden', key: 'k1'),
        InventoryFailure.unanswered,
      );
      expect(await writer.createPlace('Dachboden', key: 'k1'), isNull);

      expect(
        server.inventoryLocations.where((l) => l['name'] == 'Dachboden'),
        hasLength(1),
      );
      expect(await places(), contains('Dachboden'));
    });

    test('a name that stands on the level already is said, in either '
        'case of its letters', () async {
      expect(
        await writer.createPlace('garage', key: 'k1'),
        InventoryFailure.nameTaken,
      );
      expect(
        await writer.createPlace(
          'REGAL 2',
          parent: await place(cellar),
          key: 'k2',
        ),
        InventoryFailure.nameTaken,
      );
      // A place inside another may be named like one of the upper level.
      expect(
        await writer.createPlace(
          'Garage',
          parent: await place(cellar),
          key: 'k3',
        ),
        isNull,
      );
      expect(refreshed, 1);
    });

    test('a place inside one that is gone is not filed, and the '
        'inventory is read again', () async {
      final parent = await place(cellar);
      server.inventoryLocations.removeWhere((l) => l['id'] == cellar);

      expect(
        await writer.createPlace('Regal 3', parent: parent, key: 'k1'),
        InventoryFailure.placeGone,
      );
      expect(refreshed, 1);
    });

    test('another name shows at the place and at the things in it and '
        'in the places inside it', () async {
      expect(
        await writer.renamePlace(await place(cellar), ' Kellerraum '),
        isNull,
      );

      expect(server.bodies['PUT /inventory/locations/$cellar'], {
        'name': 'Kellerraum',
      });
      expect(await places(), ['Kellerraum', 'Kellerraum · Regal 2', 'Garage']);
      expect((await thing(box)).locationPath, 'Kellerraum');
      expect((await thing(washer)).locationPath, 'Kellerraum · Regal 2');
      expect((await thing(car)).locationPath, 'Garage');
      expect(refreshed, 1);
      await expectInLine();
    });

    test('a place inside another is renamed by its own number', () async {
      expect(await writer.renamePlace(await place(shelf), 'Regal B'), isNull);

      expect(server.requests, contains('PUT /inventory/locations/$shelf'));
      expect((await thing(washer)).locationPath, 'Keller · Regal B');
      await expectInLine();
    });

    test('the same name sends nothing', () async {
      final before = server.requests.length;

      expect(await writer.renamePlace(await place(cellar), 'Keller '), isNull);

      expect(server.requests, hasLength(before));
      expect(refreshed, 0);
    });

    test('a name another place of the level has is said and nothing '
        'changes', () async {
      expect(
        await writer.renamePlace(await place(cellar), 'GARAGE'),
        InventoryFailure.nameTaken,
      );

      expect(await places(), ['Keller', 'Keller · Regal 2', 'Garage']);
      expect(refreshed, 0);
    });

    test('renaming a place that is gone says so and reads the inventory '
        'again', () async {
      final gone = await place(garage);
      server.inventoryLocations.removeWhere((l) => l['id'] == garage);

      expect(
        await writer.renamePlace(gone, 'Carport'),
        InventoryFailure.placeGone,
      );
      expect(refreshed, 1);
    });

    test('a deleted place leaves its things without one and the places '
        'inside it on their own', () async {
      expect(await writer.deletePlace(await place(cellar)), isNull);

      expect(server.requests, contains('DELETE /inventory/locations/$cellar'));
      expect(await places(), ['Regal 2', 'Garage']);
      expect((await thing(box)).locationPath, isNull);
      expect(
        (await rows()).firstWhere((r) => r['id'] == box)['location_id'],
        isNull,
      );
      expect((await thing(washer)).locationPath, 'Regal 2');
      expect((await thing(car)).locationPath, 'Garage');
      expect(refreshed, 1);
      await expectInLine();
    });

    test('a place inside another is deleted by its own number', () async {
      expect(await writer.deletePlace(await place(shelf)), isNull);

      expect(server.requests, contains('DELETE /inventory/locations/$shelf'));
      expect(await places(), ['Keller', 'Garage']);
      expect((await thing(washer)).locationPath, isNull);
      await expectInLine();
    });

    test('a place somebody else deleted already is gone as asked', () async {
      final gone = await place(garage);
      server.inventoryLocations.removeWhere((l) => l['id'] == garage);

      expect(await writer.deletePlace(gone), isNull);

      expect(await places(), ['Keller', 'Keller · Regal 2']);
      expect((await thing(car)).locationPath, isNull);
      expect(refreshed, 1);
    });

    test('the places of the upper level take the order sent', () async {
      expect(await writer.reorderPlaces([garage, cellar]), isNull);

      expect(server.bodies['PATCH /inventory/locations/reorder'], {
        'order': [garage, cellar],
      });
      expect(await places(), ['Garage', 'Keller', 'Keller · Regal 2']);
      expect(refreshed, 1);
      await expectInLine();
    });

    test('the places inside one take the order sent, the others stay', () async {
      final parent = await place(cellar);
      await writer.createPlace('Regal 3', parent: parent, key: 'k1');
      final added =
          server.inventoryLocations.firstWhere(
                (l) => l['name'] == 'Regal 3',
              )['id']
              as int;

      expect(
        await writer.reorderPlaces([added, shelf], parent: parent),
        isNull,
      );

      expect(
        server
            .bodies['PATCH /inventory/locations/$cellar/subcategories/reorder'],
        {
          'order': [added, shelf],
        },
      );
      expect(await places(), [
        'Keller',
        'Keller · Regal 3',
        'Keller · Regal 2',
        'Garage',
      ]);
      await expectInLine();
    });

    test('an order the server did not take leaves the device as it '
        'was', () async {
      server.failures.add((
        method: 'PATCH',
        path: '/inventory/locations/reorder',
        status: 503,
      ));

      expect(
        await writer.reorderPlaces([garage, cellar]),
        InventoryFailure.temporary,
      );

      expect(await places(), ['Keller', 'Keller · Regal 2', 'Garage']);
      expect(refreshed, 0);
    });
  });

  group('categories', () {
    test('a new category stands after the others', () async {
      expect(await writer.createCategory(' Werkzeug ', key: 'k1'), isNull);

      expect(server.bodies['POST /inventory/categories'], {'name': 'Werkzeug'});
      expect(await categories(), [
        'electronics',
        'vehicles',
        'household',
        'sports',
        'other',
        'werkzeug',
      ]);
      final filed = await category('werkzeug');
      expect(filed.name, 'Werkzeug');
      expect(filed.builtIn, isFalse);
      expect(refreshed, 1);
      await expectInLine();
    });

    test('the same try sent again files the category once', () async {
      server.unanswered.add((method: 'POST', path: '/inventory/categories'));

      expect(
        await writer.createCategory('Werkzeug', key: 'k1'),
        InventoryFailure.unanswered,
      );
      expect(await writer.createCategory('Werkzeug', key: 'k1'), isNull);

      expect(
        server.inventoryCategories.where((c) => c['name'] == 'Werkzeug'),
        hasLength(1),
      );
      expect(await categories(), contains('werkzeug'));
    });

    test('a name or a key that stands already is said', () async {
      await writer.createCategory('Werkzeug', key: 'k1');

      expect(
        await writer.createCategory('WERKZEUG', key: 'k2'),
        InventoryFailure.nameTaken,
      );
      // The key of a built-in category, whatever the app calls it.
      expect(
        await writer.createCategory('Other', key: 'k3'),
        InventoryFailure.nameTaken,
      );
    });

    test('a built-in category that gets a name keeps it in every '
        'language, and whether it counts kilometres', () async {
      final vehicles = await category('vehicles');
      expect(vehicles.builtIn, isTrue);

      expect(await writer.changeCategory(vehicles, name: 'Fuhrpark'), isNull);

      expect(server.bodies['PUT /inventory/categories/vehicles'], {
        'name': 'Fuhrpark',
      });
      final renamed = await category('vehicles');
      expect(renamed.name, 'Fuhrpark');
      expect(renamed.builtIn, isFalse);
      expect(renamed.tracksOdometer, isTrue);
      expect(await categories(), [
        'electronics',
        'vehicles',
        'household',
        'sports',
        'other',
      ]);
      expect(refreshed, 1);
      await expectInLine();
    });

    test(
      'the same name of a category of the household sends nothing',
      () async {
        await writer.createCategory('Werkzeug', key: 'k1');
        final before = server.requests.length;
        refreshed = 0;

        expect(
          await writer.changeCategory(
            await category('werkzeug'),
            name: 'Werkzeug',
          ),
          isNull,
        );

        expect(server.requests, hasLength(before));
        expect(refreshed, 0);
      },
    );

    test('a name another category has is said', () async {
      await writer.createCategory('Werkzeug', key: 'k1');

      expect(
        await writer.changeCategory(await category('werkzeug'), name: 'sports'),
        InventoryFailure.nameTaken,
      );
      expect((await category('werkzeug')).name, 'Werkzeug');
    });

    test('renaming a category that is gone says so and reads the '
        'inventory again', () async {
      final gone = await category('sports');
      server.inventoryCategories.removeWhere((c) => c['key'] == 'sports');

      expect(
        await writer.changeCategory(gone, name: 'Sport und Spiel'),
        InventoryFailure.categoryGone,
      );
      expect(refreshed, 1);
    });

    test('the things of a deleted category fall to the last resort', () async {
      expect(await writer.deleteCategory(await category('household')), isNull);

      expect(
        server.requests,
        contains('DELETE /inventory/categories/household'),
      );
      expect(await categories(), [
        'electronics',
        'vehicles',
        'sports',
        'other',
      ]);
      expect((await thing(washer)).category, 'other');
      expect((await thing(car)).category, 'vehicles');
      expect(refreshed, 1);
      await expectInLine();
    });

    test('a category somebody else deleted already is gone as asked', () async {
      final gone = await category('household');
      server.inventoryCategories.removeWhere((c) => c['key'] == 'household');

      expect(await writer.deleteCategory(gone), isNull);

      expect(await categories(), isNot(contains('household')));
      expect((await thing(washer)).category, 'other');
      expect(refreshed, 1);
    });

    test('the last resort is not deleted', () async {
      expect(
        await writer.deleteCategory(await category('other')),
        InventoryFailure.invalid,
      );

      expect(await categories(), contains('other'));
    });

    test('the categories take the order sent', () async {
      const order = ['other', 'sports', 'electronics', 'vehicles', 'household'];

      expect(await writer.reorderCategories(order), isNull);

      expect(server.bodies['PATCH /inventory/categories/reorder'], {
        'order': order,
      });
      expect(await categories(), order);
      expect(refreshed, 1);
      await expectInLine();
    });

    test('an order that names a category the server no longer holds is '
        'not taken: the inventory is read again', () async {
      server.inventoryCategories.removeWhere((c) => c['key'] == 'sports');

      expect(
        await writer.reorderCategories(const [
          'other',
          'sports',
          'electronics',
          'vehicles',
          'household',
        ]),
        InventoryFailure.categoryGone,
      );

      expect(await categories(), [
        'electronics',
        'vehicles',
        'household',
        'sports',
        'other',
      ]);
      expect(refreshed, 1);
    });
  });

  group('what a refusal sets in motion', () {
    test('without a connection nothing is sent and nothing changes', () async {
      server.offline = true;

      expect(
        await writer.createPlace('Dachboden', key: 'k1'),
        InventoryFailure.offline,
      );
      expect(
        await writer.deleteCategory(await category('sports')),
        InventoryFailure.offline,
      );

      expect(await places(), ['Keller', 'Keller · Regal 2', 'Garage']);
      expect(await categories(), contains('sports'));
      expect(refreshed, 0);
    });

    test('an account that may only read is told so, and its rights are '
        'read again', () async {
      server.areaAccess['inventory'] = 'read';

      expect(
        await writer.renamePlace(await place(garage), 'Carport'),
        InventoryFailure.readOnly,
      );
      expect(
        await writer.reorderCategories(const ['other', 'sports']),
        InventoryFailure.readOnly,
      );

      expect(rights, 2);
      expect(await places(), contains('Garage'));
    });

    test('a sign-in the server no longer takes ends the session', () async {
      server.failures.add((
        method: 'DELETE',
        path: '/inventory/locations/',
        status: 401,
      ));

      expect(
        await writer.deletePlace(await place(garage)),
        InventoryFailure.signedOut,
      );

      expect(ended, 1);
      expect(await places(), contains('Garage'));
    });

    test('an answer that never came reads the inventory again', () async {
      server.unanswered.add((method: 'PUT', path: '/inventory/categories/'));

      expect(
        await writer.changeCategory(await category('sports'), name: 'Sport'),
        InventoryFailure.unanswered,
      );

      expect(refreshed, 1);
    });

    test('a thing whose place the device does not hold keeps what the '
        'server said of it', () async {
      // Filed between two requests of a sync: the thing names it, the
      // places do not.
      await store.put(inventoryArea, '99', {
        'id': 99,
        'name': 'Leiter',
        'category': 'other',
        'location_id': 77,
        'location_path': 'Schuppen',
      });

      await writer.renamePlace(await place(cellar), 'Kellerraum');

      expect((await thing(99)).locationPath, 'Schuppen');
    });
  });
}
