import 'package:drift/drift.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../db/database.dart';
import '../sync/outbox.dart';
import 'server_reminder.dart';

/// What became of asking the server about the reminder of a task that
/// somebody opened.
enum TaskReminderRead {
  /// Not asked: the account may not read reminders, nobody is signed in, or
  /// the server has not seen the task yet.
  skipped,

  /// The server answered and the answer is noted.
  read,

  /// The server could not be asked. What was noted before stays.
  failed,
}

/// What the server says about the signed-in person's own reminder of single
/// tasks, kept so a task can show it without a connection.
///
/// The server lists reminders per task only, so the answer is fetched when
/// somebody looks at a task rather than with every sync.
class TaskReminderNotes {
  const TaskReminderNotes({required this.db, required this.queue});

  final AppDatabase db;
  final OutboxQueue queue;

  /// For the moment somebody opens a task. The server files reminders
  /// under the calendar, so without [calendarReadable] it would only say
  /// no and is not asked. A failure is no reason to bother the person: the
  /// task shows what was noted before.
  Future<TaskReminderRead> refreshOnOpen(
    ApiClient? api,
    int taskId, {
    required bool calendarReadable,
  }) async {
    if (api == null || !calendarReadable) return TaskReminderRead.skipped;
    try {
      return await refresh(api, taskId)
          ? TaskReminderRead.read
          : TaskReminderRead.skipped;
    } on ApiException {
      return TaskReminderRead.failed;
    }
  }

  /// Asks the server for the reminder of the task with the local id
  /// [taskId] and notes the answer. Returns `false` without asking for a
  /// task the server has not seen yet.
  ///
  /// Throws an [ApiException] when the server could not be asked; what was
  /// noted before stays then.
  Future<bool> refresh(ApiClient api, int taskId) async {
    final task = await (db.select(
      db.tasks,
    )..where((t) => t.id.equals(taskId))).getSingleOrNull();
    final serverId = task?.serverId;
    if (serverId == null) return false;
    final answer = await api.get(
      '/reminders',
      query: {'entity_type': 'task', 'entity_id': serverId},
    );
    if (answer is! Map<String, dynamic>) {
      throw const ApiException(ApiErrorKind.protocol);
    }
    final data = answer['data'];
    final DateTime? remindAt;
    if (data == null) {
      remindAt = null;
    } else {
      final reminder = data is Map<String, dynamic>
          ? ServerReminder.fromJson(data)
          : null;
      if (reminder == null) throw const ApiException(ApiErrorKind.protocol);
      remindAt = reminder.firesAt;
    }
    await note(taskId, remindAt);
    return true;
  }

  /// Notes that the server keeps the reminder of the task at [remindAt], or
  /// none for `null`. While a change of the person waits, the server's word
  /// is older than theirs and is not taken.
  Future<void> note(int taskId, DateTime? remindAt) {
    return db.transaction(() async {
      final waiting = await queue.dirtyIds(OutboxEntity.taskReminder);
      if (waiting.contains(taskId)) return;
      final task = await (db.select(
        db.tasks,
      )..where((t) => t.id.equals(taskId))).getSingleOrNull();
      if (task == null) return;
      await db
          .into(db.taskReminders)
          .insertOnConflictUpdate(
            TaskRemindersCompanion.insert(
              taskId: Value(taskId),
              remindAt: Value(remindAt?.toUtc()),
            ),
          );
    });
  }

  /// Back to "not known": the next look at the task asks again.
  Future<void> forget(int taskId) =>
      (db.delete(db.taskReminders)..where((r) => r.taskId.equals(taskId))).go();
}
