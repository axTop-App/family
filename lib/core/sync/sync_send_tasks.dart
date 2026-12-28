part of 'sync_engine.dart';

/// Sending the changes of tasks.
extension SyncSendTasks on SyncEngine {
  Future<void> _executeTask(OutboxRow op) async {
    final task = await _task(op.localId);
    if (task == null) return queue.remove(op.id);
    final payload = OutboxQueue.decodePayload(op);
    final serverId = task.serverId;

    switch (op.op) {
      case OutboxOp.create:
        final body = {...payload};
        if (task.parentId != null) {
          final parent = await _task(task.parentId!);
          final parentServerId = parent?.serverId;
          if (parentServerId == null) {
            return db.transaction(() async {
              await (db.delete(
                db.tasks,
              )..where((t) => t.id.equals(task.id))).go();
              await queue.removeAllFor(OutboxEntity.task, task.id);
            });
          }
          body['parent_task_id'] = parentServerId;
        }
        final answer = await _withoutGoneCategory(
          body,
          (body) => api.post('/tasks', body: body),
        );
        final data = _data(answer);
        await db.transaction(() async {
          await queue.remove(op.id);
          // The server may have put in the household's default. A change
          // that still waits for this task may carry points of its own, so
          // the answer only counts when nothing waits.
          final points = data['points'];
          final settled = !(await queue.dirtyIds(OutboxEntity.task))
              .contains(task.id);
          await (db.update(db.tasks)..where((t) => t.id.equals(task.id))).write(
            TasksCompanion(
              serverId: Value(data['id'] as int),
              category: Value(data['category'] as String? ?? task.category),
              createdBy: Value(data['created_by'] as int?),
              createdAt: Value(data['created_at'] as String?),
              points: points is int && settled
                  ? Value(points)
                  : const Value.absent(),
            ),
          );
        });
      case OutboxOp.update:
        final base = payload.remove(taskTagsBaseKey);
        if (serverId != null && base is List && payload['tags'] is List) {
          final held = _data(await api.get('/tasks/$serverId'))['tags'];
          if (held is List) {
            payload['tags'] = carryTags(
              base.whereType<String>().toList(),
              (payload['tags'] as List).whereType<String>().toList(),
              held.whereType<String>().toList(),
            );
          }
        }
        final answer = serverId == null
            ? null
            : await _withoutGoneCategory(
                payload,
                (body) => api.put('/tasks/$serverId', body: body),
              );
        // A server after v2.100.0 removes every reminder of a task that
        // loses its due date and says here what went.
        final told = answer is Map<String, dynamic> ? answer['data'] : null;
        await db.transaction(() async {
          await queue.remove(op.id);
          if (othersRemindersRemoved(told) > 0) {
            await addTaskDueNotice(db, task.title);
          }
        });
        if (ownRemindersRemoved(told)) {
          // Also where the app sent nothing about the reminder, as for an
          // account that may only read the calendar. A wish of the person
          // that still waits is newer and stays.
          await TaskReminderNotes(db: db, queue: queue).note(task.id, null);
          await (db.update(
                db.tasks,
              )..where((t) => t.id.equals(task.id) & t.hasReminder.isNotNull()))
              .write(const TasksCompanion(hasReminder: Value(false)));
          _remindersChanged = true;
        }
      case OutboxOp.check:
        if (serverId != null) {
          await api.patch('/tasks/$serverId/check', body: payload);
        }
        await queue.remove(op.id);
      case OutboxOp.status:
        if (serverId != null) {
          await api.patch('/tasks/$serverId/status', body: payload);
        }
        await db.transaction(() async {
          // Finishing and reopening book points on the server. The note
          // outlives a run that breaks off before it reads them.
          if (serverId != null) await db.writeMeta(rewardsDueKey, '1');
          await queue.remove(op.id);
        });
        // A server from v2.98.0 on hangs the reminders of a finished
        // occurrence onto the next one; they are due to be planned now.
        if (serverId != null && task.isRecurring) _remindersChanged = true;
      case OutboxOp.delete:
        if (serverId != null) await api.delete('/tasks/$serverId');
        await db.transaction(() async {
          await (db.delete(db.tasks)..where((t) => t.id.equals(task.id))).go();
          await queue.remove(op.id);
        });
      default:
        await queue.remove(op.id);
    }
  }
}
