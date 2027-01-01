part of 'sync_engine.dart';

/// Reading the tasks and what a task may be given.
extension SyncTasks on SyncEngine {
  Future<void> pullTasks() async {
    final moves = db.taskOrderMoves;
    final answer = await api.get('/tasks', query: {'include_future': '1'});
    final tasks = _rows(answer);

    await db.transaction(() async {
      final dirty = await queue.dirtyIds(OutboxEntity.task);
      final local = await db.select(db.tasks).get();
      final byServerId = {
        for (final t in local)
          if (t.serverId != null) t.serverId!: t,
      };
      final seen = <int>{};

      Future<int> upsert(int serverId, TasksCompanion row) async {
        seen.add(serverId);
        final existing = byServerId[serverId];
        if (existing == null) return db.into(db.tasks).insert(row);
        if (!dirty.contains(existing.id)) {
          await (db.update(
            db.tasks,
          )..where((t) => t.id.equals(existing.id))).write(
            // Somebody put the tasks in order here while the list was on its
            // way: it may still carry the old one.
            db.taskOrderMoves == moves
                ? row
                : row.copyWith(sortOrder: const Value.absent()),
          );
        }
        return existing.id;
      }

      for (final json in tasks) {
        final localId = await upsert(json['id'] as int, _taskFromJson(json));
        final subtasks = json['subtasks'];
        if (subtasks is! List) continue;
        // A parent that is waiting to be deleted hides its subtasks too.
        final parentDirty = dirty.contains(localId);
        for (final (index, sub)
            in subtasks.cast<Map<String, dynamic>>().indexed) {
          final serverId = sub['id'] as int;
          if (parentDirty) {
            seen.add(serverId);
            continue;
          }
          await upsert(
            serverId,
            TasksCompanion(
              serverId: Value(serverId),
              parentId: Value(localId),
              title: Value(sub['title'] as String? ?? ''),
              status: Value(sub['status'] as String? ?? 'open'),
              sortOrder: Value(index),
              pendingDelete: const Value(false),
            ),
          );
        }
      }

      // Where the list says a reminder of the account will go off and the
      // note of the task says there is none, it was set elsewhere since.
      // The note is forgotten: the task asks again when somebody opens it,
      // and until then it does not claim to know. A wish of the person
      // that still waits is newer than both.
      final wishes = await queue.dirtyIds(OutboxEntity.taskReminder);
      await (db.delete(db.taskReminders)..where(
            (r) =>
                r.remindAt.isNull() &
                r.taskId.isNotIn(wishes) &
                r.taskId.isInQuery(
                  db.selectOnly(db.tasks)
                    ..addColumns([db.tasks.id])
                    ..where(db.tasks.hasReminder.equals(true)),
                ),
          ))
          .go();

      final gone = [
        for (final t in local)
          if (t.serverId != null &&
              !seen.contains(t.serverId) &&
              !dirty.contains(t.id))
            t.id,
      ];
      if (gone.isNotEmpty) {
        await (db.delete(db.tasks)..where((t) => t.id.isIn(gone))).go();
      }
    });

    // A member's new name or colour moves the number of the tasks too.
    if (_moved.contains('tasks') || await _isStale('task_options_at')) {
      final options = await api.get('/tasks/meta/options');
      if (options is Map<String, dynamic>) {
        await db.transaction(() async {
          await _replaceTaskOptions(options);
          await _touch('task_options_at');
        });
      }
    }
  }

  Future<TaskRow?> _task(int id) =>
      (db.select(db.tasks)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<void> _replaceTaskOptions(Map<String, dynamic> options) async {
    // What a new task gets when nobody names points.
    final points = options['default_points'];
    await _keepSetting(taskDefaultPointsKey, points is int ? '$points' : null);
    final users = options['users'];
    if (users is List) {
      await db.delete(db.members).go();
      for (final u in users.cast<Map<String, dynamic>>()) {
        await db
            .into(db.members)
            .insert(
              MembersCompanion.insert(
                id: Value(u['id'] as int),
                displayName: u['display_name'] as String? ?? '',
                avatarColor: u['avatar_color'] as String? ?? '#6C3AED',
                sortOrder: Value(u['sort_order'] as int?),
              ),
              mode: InsertMode.insertOrReplace,
            );
      }
    }
    final categories = options['categories'];
    if (categories is List) await writeTaskCategories(db, categories);
  }
}
