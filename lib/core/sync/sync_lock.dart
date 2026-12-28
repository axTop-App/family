import 'package:uuid/uuid.dart';

import '../db/database.dart';

/// How long a sync may stay silent before it counts as abandoned. A run
/// that was killed half-way neither releases its lock nor clears the mark
/// on the change it was sending; after this time both are ignored.
const syncStaleAfter = Duration(seconds: 90);

/// Makes sure only one sync works on the database at a time, also when the
/// open app and a background run are two isolates.
///
/// The lock is a row in the database that names its holder and when the
/// holder was last heard of. Whoever finds it taken does nothing; the holder
/// renews it while it works.
class SyncLock {
  SyncLock(this.db, {String? owner, DateTime Function()? clock})
    : owner = owner ?? const Uuid().v4(),
      _clock = clock ?? DateTime.now;

  final AppDatabase db;
  final String owner;
  final DateTime Function() _clock;

  static const _key = 'sync_lock';

  /// Takes the lock. Returns `false` when somebody else holds it.
  Future<bool> acquire() {
    return db.transaction(() async {
      final held = await _read();
      final now = _clock();
      if (held != null && now.difference(held.at) < syncStaleAfter) {
        return false;
      }
      await _write(now);
      return true;
    });
  }

  /// Says "still working". Returns `false` when the lock is no longer this
  /// holder's, because it went stale and was taken over or because the
  /// database was emptied by a sign-out; the caller has to stop then.
  Future<bool> renew() {
    return db.transaction(() async {
      final held = await _read();
      if (held?.owner != owner) return false;
      await _write(_clock());
      return true;
    });
  }

  Future<void> release() {
    return db.transaction(() async {
      final held = await _read();
      if (held?.owner != owner) return;
      await (db.delete(db.meta)..where((m) => m.key.equals(_key))).go();
    });
  }

  Future<({String owner, DateTime at})?> _read() async {
    final raw = await db.readMeta(_key);
    if (raw == null) return null;
    final cut = raw.lastIndexOf('|');
    final at = cut < 0 ? null : int.tryParse(raw.substring(cut + 1));
    if (at == null) return null;
    return (
      owner: raw.substring(0, cut),
      at: DateTime.fromMillisecondsSinceEpoch(at),
    );
  }

  Future<void> _write(DateTime at) =>
      db.writeMeta(_key, '$owner|${at.millisecondsSinceEpoch}');
}
