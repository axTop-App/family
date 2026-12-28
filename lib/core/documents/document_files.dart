import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'documents.dart';

/// The files of documents the device keeps, each in a directory of its own
/// named after the id of its document.
class DocumentFiles {
  DocumentFiles(this._root);

  /// Where the files lie. Asked for when first needed.
  final Future<Directory> Function() _root;

  /// The file of [document] where the device holds it, else `null`.
  Future<File?> held(HouseholdDocument document) async {
    final file = await _file(document);
    return await file.exists() ? file : null;
  }

  /// The ids of the documents whose file the device holds.
  Future<Set<int>> heldIds() async {
    final root = await _root();
    if (!await root.exists()) return const {};
    final ids = <int>{};
    await for (final entry in root.list()) {
      final id = int.tryParse(p.basename(entry.path));
      if (entry is! Directory || id == null) continue;
      // A directory with only a half-written file holds nothing.
      await for (final file in entry.list()) {
        if (file is File && !file.path.endsWith(_partial)) ids.add(id);
      }
    }
    return ids;
  }

  /// Keeps [bytes] as the file of [document]. The file is there as a whole
  /// or not at all.
  Future<File> save(HouseholdDocument document, Uint8List bytes) async {
    final file = await _file(document);
    await file.parent.create(recursive: true);
    final partial = File('${file.path}$_partial');
    await partial.writeAsBytes(bytes, flush: true);
    return partial.rename(file.path);
  }

  /// Takes the file of the document [id] off the device.
  Future<void> remove(int id) async {
    final directory = Directory(p.join((await _root()).path, '$id'));
    if (await directory.exists()) await directory.delete(recursive: true);
  }

  /// Removes every file but those of the documents [ids].
  Future<void> keepOnly(Set<int> ids) async {
    final root = await _root();
    if (!await root.exists()) return;
    await for (final entry in root.list()) {
      if (ids.contains(int.tryParse(p.basename(entry.path)))) continue;
      await entry.delete(recursive: true);
    }
  }

  /// Removes all files.
  Future<void> clear() => keepOnly(const {});

  Future<File> _file(HouseholdDocument document) async => File(
    p.join(
      (await _root()).path,
      '${document.id}',
      safeFileName(document.originalName),
    ),
  );
}

const _partial = '.part';

/// [name] as a file may be called: without anything that leads out of its
/// directory or that a file system refuses, and not longer than it takes.
String safeFileName(String name) {
  var safe = name
      .replaceAll(RegExp(r'[\x00-\x1f/\\:*?"<>|]'), '_')
      .replaceAll(RegExp(r'^[.\s]+'), '')
      .trim();
  if (safe.endsWith(_partial)) safe = '${safe}_';
  if (safe.isEmpty) return 'document';
  // A file system counts bytes, and a letter can take several.
  if (utf8.encode(safe).length <= _maxNameBytes) return safe;
  final found = p.extension(safe);
  final extension = utf8.encode(found).length <= 12 ? found : '';
  var stem = safe.substring(0, safe.length - extension.length);
  while (stem.isNotEmpty &&
      utf8.encode(stem).length + utf8.encode(extension).length >
          _maxNameBytes) {
    stem = String.fromCharCodes(stem.runes.take(stem.runes.length - 1));
  }
  return stem.isEmpty ? 'document$extension' : '$stem$extension';
}

const _maxNameBytes = 200;
