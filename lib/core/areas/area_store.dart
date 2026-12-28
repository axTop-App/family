import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/database.dart';

/// The rows of the areas the app keeps as the server sent them. A sync
/// replaces the rows of an area as a whole; in between the device only puts
/// in what the server answered to a change it was asked for.
class AreaStore {
  const AreaStore(this.db);

  final AppDatabase db;

  /// Where the time of the last read of [area] is kept in `Meta`. Without
  /// the entry the area was never read.
  static String readAtKey(String area) => 'area_${area}_read_at';

  /// Brings the rows of [area] in line with [rows], in the order given.
  /// Writes nothing where they are the same already, so nothing that watches
  /// them is woken for nothing. Rows without [idOf] are left out. A row the
  /// device holds already and [rows] do not name stays, after the others,
  /// where [keep] takes its id: what the device read apart from the list.
  Future<void> replace(
    String area,
    List<Map<String, dynamic>> rows, {
    required String? Function(Map<String, dynamic> row) idOf,
    bool Function(String id)? keep,
  }) async {
    final fresh = <(String, String)>[];
    final seen = <String>{};
    for (final row in rows) {
      final id = idOf(row);
      if (id == null || !seen.add(id)) continue;
      fresh.add((id, jsonEncode(row)));
    }
    await db.transaction(() async {
      final held = await _rows(area).get();
      if (keep != null) {
        for (final row in held) {
          if (keep(row.id) && seen.add(row.id)) fresh.add((row.id, row.json));
        }
      }
      var same = held.length == fresh.length;
      for (var i = 0; same && i < held.length; i++) {
        same = held[i].id == fresh[i].$1 && held[i].json == fresh[i].$2;
      }
      if (same) return;
      await (db.delete(db.areaRows)..where((r) => r.area.equals(area))).go();
      await db.batch((batch) {
        batch.insertAll(db.areaRows, [
          for (var i = 0; i < fresh.length; i++)
            AreaRowsCompanion.insert(
              area: area,
              id: fresh[i].$1,
              position: i,
              json: fresh[i].$2,
            ),
        ]);
      });
    });
  }

  /// Puts one row the server has just answered with in its place: over the
  /// row with the same [id], or before all others.
  Future<void> put(String area, String id, Map<String, dynamic> row) async {
    await db.transaction(() async {
      final held = await _rows(area).get();
      var position = held.isEmpty ? 0 : held.first.position - 1;
      for (final other in held) {
        if (other.id == id) position = other.position;
      }
      await db
          .into(db.areaRows)
          .insertOnConflictUpdate(
            AreaRowsCompanion.insert(
              area: area,
              id: id,
              position: position,
              json: jsonEncode(row),
            ),
          );
    });
  }

  /// Takes one row off the device.
  Future<void> remove(String area, String id) => (db.delete(
    db.areaRows,
  )..where((r) => r.area.equals(area) & r.id.equals(id))).go();

  /// Removes what the device holds of [area], and that it ever read it.
  Future<void> forget(String area) async {
    await db.transaction(() async {
      await (db.delete(db.areaRows)..where((r) => r.area.equals(area))).go();
      await (db.delete(
        db.meta,
      )..where((m) => m.key.equals(readAtKey(area)))).go();
    });
  }

  /// The rows of [area] in the order of the server, each as it was sent.
  /// Follows every change.
  Stream<List<Map<String, dynamic>>> watch(String area) =>
      _rows(area).watch().map(_decode);

  Future<List<Map<String, dynamic>>> read(String area) async =>
      _decode(await _rows(area).get());

  /// Whether [area] was read at least once. Follows every change.
  Stream<bool> watchLoaded(String area) =>
      (db.select(db.meta)..where((m) => m.key.equals(readAtKey(area))))
          .watch()
          .map((rows) => rows.isNotEmpty);

  SimpleSelectStatement<$AreaRowsTable, AreaRow> _rows(String area) =>
      db.select(db.areaRows)
        ..where((r) => r.area.equals(area))
        ..orderBy([(r) => OrderingTerm.asc(r.position)]);

  static List<Map<String, dynamic>> _decode(List<AreaRow> rows) => [
    for (final row in rows) ?_object(row.json),
  ];

  static Map<String, dynamic>? _object(String raw) {
    try {
      final value = jsonDecode(raw);
      return value is Map<String, dynamic> ? value : null;
    } on FormatException {
      return null;
    }
  }
}
