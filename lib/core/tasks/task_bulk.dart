import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../db/database.dart';
import '../providers.dart';
import '../sync/outbox.dart';
import '../sync/sync_controller.dart';
import 'task_archive.dart';
import 'task_tags.dart';

/// What a change of several tasks at once did on the server: how many it
/// changed and how many locked ones it passed over.
class TaskBulkResult {
  const TaskBulkResult(this.changed, this.skipped);

  final int changed;
  final int skipped;
}

/// Archiving and tagging several tasks at once, through the server's routes
/// for that (`POST /tasks/archive`, `POST /tasks/tags/apply`), as the web
/// app's multiple selection does: the server passes over a locked task of
/// somebody else instead of refusing the lot. Needs a connection; failures
/// come as [TaskArchiveException].
class TaskBulk {
  TaskBulk(this._ref);

  final Ref _ref;

  /// The most ids the server takes in one call (`MAX_BULK_TASKS`).
  static const _batch = 500;

  /// Puts the tasks with [serverIds] into the archive and takes those the
  /// server archived off the device, unless a change to one still waits;
  /// a locked one of somebody else than [me] the server passes over.
  Future<TaskBulkResult> archive(
    List<int> serverIds, {
    required int? me,
  }) async {
    // The server takes at most [_batch] at a time, as the web app sends
    // them.
    var archived = 0;
    var skipped = 0;
    for (var i = 0; i < serverIds.length; i += _batch) {
      final part = serverIds.sublist(
        i,
        i + _batch < serverIds.length ? i + _batch : serverIds.length,
      );
      final data = _data(
        await _call((api) => api.post('/tasks/archive', body: {'ids': part})),
      );
      archived += _count(data['archived']);
      skipped += _count(data['skipped']);
    }
    final db = _ref.read(databaseProvider);
    final dirty = await _ref.read(outboxProvider).dirtyIds(OutboxEntity.task);
    // The server does not name which ones it passed over: the locked ones
    // of others, as measured; the next sync brings any other it kept back.
    await db.transaction(() async {
      final tasks = await (db.select(
        db.tasks,
      )..where((t) => t.serverId.isIn(serverIds))).get();
      for (final task in tasks) {
        if (task.locked && task.createdBy != me) continue;
        final subtasks = await (db.select(
          db.tasks,
        )..where((t) => t.parentId.equals(task.id))).get();
        final ids = [task.id, for (final s in subtasks) s.id];
        if (ids.any(dirty.contains)) continue;
        await (db.delete(db.tasks)..where((t) => t.id.isIn(ids))).go();
      }
    });
    unawaited(_ref.read(syncProvider.notifier).syncNow());
    return TaskBulkResult(archived, skipped);
  }

  /// Adds [tag] to the tasks with [serverIds], or takes it away; the device
  /// shows the change on those [me] may change at once, the sync brings the
  /// rest of the truth.
  Future<TaskBulkResult> applyTag(
    List<int> serverIds,
    String tag, {
    required bool add,
    required int? me,
  }) async {
    final tags = normalizeTags([tag]);
    final answer = await _call(
      (api) => api.post(
        '/tasks/tags/apply',
        body: {'ids': serverIds, add ? 'add' : 'remove': tags},
      ),
    );
    final data = _data(answer);
    final db = _ref.read(databaseProvider);
    final key = taskTagKey(tags.single);
    await db.transaction(() async {
      final tasks = await (db.select(
        db.tasks,
      )..where((t) => t.serverId.isIn(serverIds))).get();
      for (final task in tasks) {
        if (task.locked && task.createdBy != me) continue;
        final kept = decodeTags(task.tags);
        final next = add
            ? normalizeTags([...kept, tags.single])
            : [
                for (final t in kept)
                  if (taskTagKey(t) != key) t,
              ];
        await (db.update(db.tasks)..where((t) => t.id.equals(task.id))).write(
          TasksCompanion(tags: Value(jsonEncode(next))),
        );
      }
    });
    unawaited(_ref.read(syncProvider.notifier).syncNow());
    return TaskBulkResult(_count(data['updated']), _count(data['skipped']));
  }

  static int _count(Object? value) => value is int ? value : 0;

  static Map<String, dynamic> _data(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    return data is Map<String, dynamic> ? data : const {};
  }

  Future<dynamic> _call(Future<dynamic> Function(ApiClient api) send) async {
    var api = _ref.read(apiClientProvider);
    if (api == null) {
      await _ref.read(authProvider.future);
      api = _ref.read(apiClientProvider);
    }
    if (api == null) throw const TaskArchiveException(TaskArchiveFailure.ended);
    try {
      return await send(api);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const TaskArchiveException(TaskArchiveFailure.ended);
      }
      if (e.isTransient) {
        throw const TaskArchiveException(TaskArchiveFailure.offline);
      }
      throw switch (e.kind) {
        ApiErrorKind.forbidden => const TaskArchiveException(
          TaskArchiveFailure.notAllowed,
        ),
        _ => TaskArchiveException(TaskArchiveFailure.refused, e.message),
      };
    }
  }
}

final taskBulkProvider = Provider<TaskBulk>(TaskBulk.new);
