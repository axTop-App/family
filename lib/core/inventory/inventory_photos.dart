import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'inventory.dart';

/// The bytes of a photo the server sends as a data URL; `null` for what
/// cannot be read as one.
Uint8List? photoBytesOf(Object? dataUrl) {
  if (dataUrl is! String) return null;
  final match = RegExp(
    r'^data:image/[a-z0-9.+-]+;base64,',
    caseSensitive: false,
  ).matchAsPrefix(dataUrl);
  if (match == null) return null;
  try {
    final bytes = base64Decode(dataUrl.substring(match.end).trim());
    return bytes.isEmpty ? null : bytes;
  } on FormatException {
    return null;
  }
}

/// The photos of things the device keeps: one file each, named after the
/// thing and after what tells its photo from another one, so that a photo
/// that changed is another file.
class InventoryPhotos {
  InventoryPhotos(this._root);

  /// Where the files lie. Asked for when first needed.
  final Future<Directory> Function() _root;

  static String _name(int id, String key) => '${id}_$key';

  /// The photo of the thing [id] that [key] names, where the device holds
  /// it, else `null`.
  Future<File?> file(int id, String key) async {
    final file = File(p.join((await _root()).path, _name(id, key)));
    return await file.exists() ? file : null;
  }

  /// Keeps [dataUrl] as a photo of the thing [id], next to any other of
  /// it. What is there already is not written again; what cannot be read
  /// as a photo is not written at all.
  Future<void> add(int id, Object? dataUrl) async {
    final key = photoKeyOf(dataUrl);
    if (key == null) return;
    final root = await _root();
    final file = File(p.join(root.path, _name(id, key)));
    if (await file.exists()) return;
    final bytes = photoBytesOf(dataUrl);
    if (bytes == null) return;
    await root.create(recursive: true);
    // There as a whole or not at all.
    final partial = File('${file.path}$_partial');
    await partial.writeAsBytes(bytes, flush: true);
    await partial.rename(file.path);
  }

  /// Keeps [dataUrl] as the photo of the thing [id] and drops any other
  /// photo of it; `null`, or what cannot be read as a photo, drops them
  /// all.
  Future<void> put(int id, Object? dataUrl) async {
    await add(id, dataUrl);
    final key = photoKeyOf(dataUrl);
    final wanted = key == null ? null : _name(id, key);
    await _sweep(
      await _root(),
      keep: (name) => !name.startsWith('${id}_') || name == wanted,
    );
  }

  /// Takes the photo of the thing [id] off the device.
  Future<void> remove(int id) => put(id, null);

  /// Removes every photo but those of [held]: the things with the key of
  /// their photo.
  Future<void> keepOnly(Set<(int, String)> held) async {
    final names = {for (final (id, key) in held) _name(id, key)};
    await _sweep(await _root(), keep: names.contains);
  }

  /// Removes all photos.
  Future<void> clear() => keepOnly(const {});

  Future<void> _sweep(
    Directory root, {
    required bool Function(String name) keep,
  }) async {
    if (!await root.exists()) return;
    await for (final entry in root.list()) {
      if (keep(p.basename(entry.path))) continue;
      await entry.delete(recursive: true);
    }
  }
}

const _partial = '.part';
