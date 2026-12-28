import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/database.dart';
import 'sync_lock.dart';

abstract final class OutboxEntity {
  static const shoppingList = 'shopping_list';
  static const shoppingItem = 'shopping_item';
  static const task = 'task';

  /// A reminder of the server. There is no local row behind it: the id in
  /// the queue is the reminder's id on the server.
  static const reminder = 'reminder';

  /// The signed-in person's own reminder of a task. The id in the queue is
  /// the local id of the task.
  static const taskReminder = 'task_reminder';
}

/// In the change of a shopping item: the local id of the list it moves
/// to. The list may be filed offline, so its id on the server is only
/// known when the change is sent; it then goes as `list_id`.
const shoppingMoveKey = 'move_to_list';

/// The tags a task had when they were changed here. Never sent: what the
/// household did to its tags meanwhile is not undone by the change.
const taskTagsBaseKey = 'tags_from';

abstract final class OutboxOp {
  static const create = 'create';
  static const update = 'update';
  static const delete = 'delete';

  /// Tasks: a status change, sent through its own route.
  static const status = 'status';

  /// Tasks: a tick in one line of the description, sent through its own
  /// route with the line as it read before.
  static const check = 'check';

  /// Shopping lists: remove a named set of checked items in one request.
  static const clearChecked = 'clear_checked';

  /// Reminders: the person answered it, so it is no longer due anywhere.
  static const dismiss = 'dismiss';

  /// The reminder of a task: remind at the moment named, in place of
  /// whatever was set before.
  static const set = 'set';

  /// The reminder of a task: do not remind any more.
  static const clear = 'clear';
}

/// The queue of local changes waiting for the server.
///
/// Changes are sent in the order they were made. A change that is being sent
/// right now is never touched, so the queue can be edited while a sync runs.
/// That mark is kept in the queue itself: the sync may run in another isolate
/// than the one that edits.
class OutboxQueue {
  OutboxQueue(this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase db;
  final DateTime Function() _clock;

  Future<void> markInFlight(int opId) {
    return (db.update(db.outbox)..where((o) => o.id.equals(opId))).write(
      OutboxCompanion(sendingSince: Value(_clock())),
    );
  }

  Future<void> clearInFlight(int opId) {
    return (db.update(db.outbox)..where((o) => o.id.equals(opId))).write(
      const OutboxCompanion(sendingSince: Value(null)),
    );
  }

  /// A mark older than [syncStaleAfter] was left behind by a run that never
  /// finished.
  bool _inFlight(OutboxRow op) {
    final since = op.sendingSince;
    return since != null && _clock().difference(since) < syncStaleAfter;
  }

  Future<void> add(
    String entity,
    int localId,
    String op, [
    Map<String, dynamic> payload = const {},
  ]) {
    return db
        .into(db.outbox)
        .insert(
          OutboxCompanion.insert(
            entity: entity,
            localId: localId,
            op: op,
            payload: Value(jsonEncode(payload)),
          ),
        );
  }

  /// Queues a field change. When the newest waiting change of the same row is
  /// of the same kind, the two become one request: the later value wins field
  /// by field.
  Future<void> addMerged(
    String entity,
    int localId,
    String op,
    Map<String, dynamic> fields,
  ) async {
    final latest =
        await (db.select(db.outbox)
              ..where(
                (o) => o.entity.equals(entity) & o.localId.equals(localId),
              )
              ..orderBy([(o) => OrderingTerm.desc(o.id)])
              ..limit(1))
            .getSingleOrNull();
    if (latest != null && latest.op == op && !_inFlight(latest)) {
      final merged = {...decodePayload(latest), ...fields};
      await (db.update(db.outbox)..where((o) => o.id.equals(latest.id))).write(
        OutboxCompanion(payload: Value(jsonEncode(merged))),
      );
      return;
    }
    await add(entity, localId, op, fields);
  }

  /// Queues a change that stands for the whole state of a thing, such as
  /// the one reminder of a task. Whatever still waits for the same thing is
  /// out of date and goes; a change on its way stays and is followed by
  /// this one.
  Future<void> replace(
    String entity,
    int localId,
    String op, [
    Map<String, dynamic> payload = const {},
  ]) async {
    await dropWaiting(entity, localId);
    await add(entity, localId, op, payload);
  }

  /// Forgets what waits for a thing and is not on its way yet.
  Future<void> dropWaiting(String entity, int localId) async {
    final waiting = [
      for (final op in await _opsFor(entity, localId))
        if (!_inFlight(op)) op.id,
    ];
    if (waiting.isEmpty) return;
    await (db.delete(db.outbox)..where((o) => o.id.isIn(waiting))).go();
  }

  /// For a row the server has never seen: forgets every waiting change of it,
  /// so nothing is sent at all. Returns `false` when its creation is already
  /// on its way and the row has to be deleted through the server instead.
  Future<bool> cancelUnsent(String entity, int localId) async {
    final ops = await _opsFor(entity, localId);
    if (ops.any(_inFlight)) return false;
    await (db.delete(
      db.outbox,
    )..where((o) => o.entity.equals(entity) & o.localId.equals(localId))).go();
    return true;
  }

  /// Drops waiting field and status changes of a row that is about to be
  /// deleted anyway.
  Future<void> dropPendingEdits(String entity, int localId) async {
    final ops = await _opsFor(entity, localId);
    final moot = ops
        .where(
          (o) =>
              (o.op == OutboxOp.update ||
                  o.op == OutboxOp.status ||
                  o.op == OutboxOp.check) &&
              !_inFlight(o),
        )
        .map((o) => o.id)
        .toList();
    if (moot.isEmpty) return;
    await (db.delete(db.outbox)..where((o) => o.id.isIn(moot))).go();
  }

  /// Whether a change of kind [op] that names [field] waits for a row or
  /// is on its way.
  Future<bool> names(
    String entity,
    int localId,
    String op,
    String field,
  ) async {
    final ops = await _opsFor(entity, localId);
    return ops.any((o) => o.op == op && decodePayload(o).containsKey(field));
  }

  Future<List<OutboxRow>> _opsFor(String entity, int localId) {
    return (db.select(
      db.outbox,
    )..where((o) => o.entity.equals(entity) & o.localId.equals(localId))).get();
  }

  Future<OutboxRow?> next() {
    return (db.select(db.outbox)
          ..orderBy([(o) => OrderingTerm.asc(o.id)])
          ..limit(1))
        .getSingleOrNull();
  }

  Future<void> remove(int opId) {
    return (db.delete(db.outbox)..where((o) => o.id.equals(opId))).go();
  }

  Future<void> removeAllFor(String entity, int localId) {
    return (db.delete(
      db.outbox,
    )..where((o) => o.entity.equals(entity) & o.localId.equals(localId))).go();
  }

  Future<void> countAttempt(OutboxRow op) {
    return (db.update(db.outbox)..where((o) => o.id.equals(op.id))).write(
      OutboxCompanion(attempts: Value(op.attempts + 1)),
    );
  }

  /// Local ids of the rows that still have changes waiting. A pull must not
  /// overwrite these with what the server says.
  Future<Set<int>> dirtyIds(String entity) async {
    final rows =
        await (db.selectOnly(db.outbox, distinct: true)
              ..addColumns([db.outbox.localId])
              ..where(db.outbox.entity.equals(entity)))
            .get();
    return rows.map((r) => r.read(db.outbox.localId)!).toSet();
  }

  /// Item ids named by waiting [OutboxOp.clearChecked] changes; these rows
  /// are dirty too although the change is filed under their list.
  Future<Set<int>> itemsBeingCleared() async {
    final ops = await (db.select(
      db.outbox,
    )..where((o) => o.op.equals(OutboxOp.clearChecked))).get();
    return {
      for (final op in ops)
        ...((decodePayload(op)['items'] as List?) ?? const []).cast<int>(),
    };
  }

  Stream<int> watchCount() {
    final count = db.outbox.id.count();
    return (db.selectOnly(
      db.outbox,
    )..addColumns([count])).watchSingle().map((r) => r.read(count) ?? 0);
  }

  /// Puts [to] in the place of [from] where the changes waiting for
  /// [entity] name it in [field], such as a category the server renamed:
  /// sent with the old name, the server would refuse them. How many it
  /// changed.
  Future<int> rewriteField(
    String entity,
    String field,
    String from,
    String to,
  ) async {
    var changed = 0;
    final ops = await (db.select(
      db.outbox,
    )..where((o) => o.entity.equals(entity))).get();
    for (final op in ops) {
      final payload = decodePayload(op);
      if (payload[field] != from) continue;
      payload[field] = to;
      await (db.update(db.outbox)..where((o) => o.id.equals(op.id))).write(
        OutboxCompanion(payload: Value(jsonEncode(payload))),
      );
      changed++;
    }
    return changed;
  }

  static Map<String, dynamic> decodePayload(OutboxRow op) {
    final decoded = jsonDecode(op.payload);
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  }
}
