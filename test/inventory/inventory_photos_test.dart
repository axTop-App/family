import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yuvomi_mobile/core/inventory/inventory.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_photos.dart';

/// The photos of the inventory as files on the device.
void main() {
  late Directory root;
  late InventoryPhotos photos;

  String photo(List<int> bytes, {String type = 'jpeg'}) =>
      'data:image/$type;base64,${base64Encode(bytes)}';
  final first = photo([1, 2, 3, 4]);
  final second = photo([9, 8, 7]);

  Future<List<String>> names() async => !root.existsSync()
      ? const []
      : ([for (final entry in root.listSync()) p.basename(entry.path)]..sort());

  setUp(() {
    root = Directory(
      p.join(Directory.systemTemp.createTempSync('photos').path, 'inventory'),
    );
    photos = InventoryPhotos(() async => root);
  });

  tearDown(() {
    if (root.parent.existsSync()) root.parent.deleteSync(recursive: true);
  });

  group('what tells a photo from another', () {
    test('is the same for the same photo and another one for another', () {
      expect(photoKeyOf(first), photoKeyOf(photo([1, 2, 3, 4])));
      expect(photoKeyOf(first), isNot(photoKeyOf(second)));
      // Same length, other content.
      expect(photoKeyOf(first), isNot(photoKeyOf(photo([1, 2, 3, 5]))));
      expect(photoKeyOf(first), matches(RegExp(r'^[0-9a-f]+-[0-9a-f]{8}$')));
    });

    test('there is none without a photo', () {
      expect(photoKeyOf(null), isNull);
      expect(photoKeyOf(''), isNull);
      expect(photoKeyOf(7), isNull);
    });

    test('the row of a thing names it and holds no photo', () {
      final row = inventoryItemRow({
        'id': 3,
        'name': 'Laptop',
        'category': 'electronics',
        'photo_data': first,
      });

      expect(row.containsKey('photo_data'), isFalse);
      expect(row['photo_key'], photoKeyOf(first));
      expect(InventoryItem.fromRow(row)!.photoKey, photoKeyOf(first));
    });

    test('the row of a thing without a photo names none, also where an '
        'older row did', () {
      final row = inventoryItemRow({
        'id': 3,
        'name': 'Laptop',
        'category': 'electronics',
        'photo_data': null,
        'photo_key': 'stale',
      });

      expect(row.containsKey('photo_key'), isFalse);
      expect(InventoryItem.fromRow(row)!.photoKey, isNull);
    });
  });

  group('the bytes of a photo', () {
    test('are read from a data URL of any kind of image', () {
      expect(photoBytesOf(first), [1, 2, 3, 4]);
      expect(photoBytesOf(photo([5], type: 'png')), [5]);
      expect(photoBytesOf('data:IMAGE/WEBP;base64,BQ=='), [5]);
    });

    test('there are none in what is no photo', () {
      expect(photoBytesOf(null), isNull);
      expect(photoBytesOf('https://example.org/a.jpg'), isNull);
      expect(photoBytesOf('data:text/plain;base64,BQ=='), isNull);
      expect(photoBytesOf('data:image/jpeg;base64,***'), isNull);
      expect(photoBytesOf('data:image/jpeg;base64,'), isNull);
    });
  });

  test('a photo is kept as a file and found by its key', () async {
    await photos.put(3, first);

    final file = await photos.file(3, photoKeyOf(first)!);
    expect(file!.readAsBytesSync(), [1, 2, 3, 4]);
    expect(await photos.file(3, photoKeyOf(second)!), isNull);
    expect(await photos.file(4, photoKeyOf(first)!), isNull);
    expect(await names(), ['3_${photoKeyOf(first)}']);
  });

  test('a photo that is there already is not written again', () async {
    await photos.put(3, first);
    final file = (await photos.file(3, photoKeyOf(first)!))!;
    final written = file.lastModifiedSync();
    file.setLastModifiedSync(DateTime(2020));

    await photos.put(3, first);

    expect(file.lastModifiedSync(), isNot(written));
    expect(file.lastModifiedSync().year, 2020);
  });

  test('a new photo takes the place of the old one, and that of another '
      'thing stays', () async {
    await photos.put(3, first);
    await photos.put(31, first);

    await photos.put(3, second);

    expect(await names(), [
      '31_${photoKeyOf(first)}',
      '3_${photoKeyOf(second)}',
    ]);
  });

  test('no photo, or what is none, takes the file away', () async {
    await photos.put(3, first);
    await photos.put(4, second);

    await photos.put(3, null);
    expect(await names(), ['4_${photoKeyOf(second)}']);

    await photos.put(4, 'data:image/jpeg;base64,***');
    expect(await names(), isEmpty);

    // Nothing there: nothing happens.
    await photos.remove(9);
  });

  test('only the photos that are still named stay', () async {
    await photos.put(3, first);
    await photos.put(4, second);
    await photos.put(5, first);

    await photos.keepOnly({
      (3, photoKeyOf(first)!),
      // The photo of 4 is another one by now.
      (4, photoKeyOf(first)!),
    });

    expect(await names(), ['3_${photoKeyOf(first)}']);
  });

  test('all photos go, and a storage that was never used is left '
      'alone', () async {
    await photos.clear();
    expect(root.existsSync(), isFalse);

    await photos.put(3, first);
    await photos.clear();

    expect(await names(), isEmpty);
  });
}
