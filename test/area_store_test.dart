import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';

/// The rows of the areas the app only reads.
void main() {
  late AppDatabase db;
  late AreaStore store;

  String? id(Map<String, dynamic> row) => row['key'] as String?;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
  });

  tearDown(() => db.close());

  test('keeps the rows of an area in the order given and apart from those '
      'of another', () async {
    await store.replace('waste', [
      {'key': 'b', 'n': 1},
      {'key': 'a', 'n': 2},
    ], idOf: id);
    await store.replace('notes', [
      {'key': 'a', 'n': 3},
    ], idOf: id);

    expect(await store.read('waste'), [
      {'key': 'b', 'n': 1},
      {'key': 'a', 'n': 2},
    ]);
    expect(await store.read('notes'), [
      {'key': 'a', 'n': 3},
    ]);
  });

  test('drops what the server no longer names, and rows without an id or '
      'named twice', () async {
    await store.replace('waste', [
      {'key': 'a'},
      {'key': 'b'},
    ], idOf: id);
    await store.replace('waste', [
      {'key': 'b', 'n': 1},
      {'n': 2},
      {'key': 'b', 'n': 3},
    ], idOf: id);

    expect(await store.read('waste'), [
      {'key': 'b', 'n': 1},
    ]);
  });

  test('writes nothing where the rows are the same already', () async {
    final rows = [
      {'key': 'a', 'n': 1},
    ];
    await store.replace('waste', rows, idOf: id);
    var woken = 0;
    final watching = store.watch('waste').listen((_) => woken++);
    await pumpEventQueue();
    expect(woken, 1);

    await store.replace('waste', rows, idOf: id);
    await pumpEventQueue();
    expect(woken, 1);

    await store.replace('waste', [
      {'key': 'a', 'n': 2},
    ], idOf: id);
    await pumpEventQueue();
    expect(woken, 2);
    await watching.cancel();
  });

  test('a row the list does not name stays, after the others, where it is '
      'asked to be kept; one the list names is the one of the list', () async {
    bool apart(String id) => id.startsWith('x');
    await store.replace('notes', [
      {'key': 'a', 'n': 1},
      {'key': 'b', 'n': 2},
    ], idOf: id);
    await store.put('notes', 'x1', {'key': 'x1', 'n': 9});
    await store.put('notes', 'x2', {'key': 'x2', 'n': 8});

    await store.replace(
      'notes',
      [
        {'key': 'b', 'n': 3},
        {'key': 'x2', 'n': 7},
      ],
      idOf: id,
      keep: apart,
    );

    expect(await store.read('notes'), [
      {'key': 'b', 'n': 3},
      {'key': 'x2', 'n': 7},
      {'key': 'x1', 'n': 9},
    ]);

    // Without being asked to, nothing stays.
    await store.replace('notes', [
      {'key': 'b', 'n': 3},
    ], idOf: id);
    expect(await store.read('notes'), [
      {'key': 'b', 'n': 3},
    ]);
  });

  test('forgets the rows of an area and that it was ever read', () async {
    await store.replace('waste', [
      {'key': 'a'},
    ], idOf: id);
    await db.writeMeta(AreaStore.readAtKey('waste'), '2026-11-28T10:00:00Z');
    expect(await store.watchLoaded('waste').first, isTrue);

    await store.forget('waste');

    expect(await store.read('waste'), isEmpty);
    expect(await store.watchLoaded('waste').first, isFalse);
  });

  test('signing out takes the rows off the device', () async {
    await store.replace('waste', [
      {'key': 'a'},
    ], idOf: id);
    await db.wipe();
    expect(await store.read('waste'), isEmpty);
  });

  test('puts a row over the one with its id, a new one before all others, '
      'and takes one away', () async {
    await store.replace('notes', [
      {'key': 'a', 'n': 1},
      {'key': 'b', 'n': 2},
    ], idOf: id);

    await store.put('notes', 'b', {'key': 'b', 'n': 3});
    await store.put('notes', 'c', {'key': 'c', 'n': 4});
    await store.put('waste', 'a', {'key': 'a', 'n': 5});

    expect(await store.read('notes'), [
      {'key': 'c', 'n': 4},
      {'key': 'a', 'n': 1},
      {'key': 'b', 'n': 3},
    ]);

    await store.remove('notes', 'a');

    expect(await store.read('notes'), [
      {'key': 'c', 'n': 4},
      {'key': 'b', 'n': 3},
    ]);
    expect(await store.read('waste'), hasLength(1));
  });
}
