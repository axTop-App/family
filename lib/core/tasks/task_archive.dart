import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';
import '../sync/outbox.dart';

/// Why a task could not go into the archive or come back from it.
enum TaskArchiveFailure {
  /// No connection to the server.
  offline,

  /// Locked by somebody else, or the account may only read tasks.
  notAllowed,

  /// The task is gone or no longer visible to this account.
  gone,

  /// The server no longer knows this device.
  ended,

  /// Refused for another reason; the server's text is the detail.
  refused,
}

class TaskArchiveException implements Exception {
  const TaskArchiveException(this.failure, [this.detail]);

  final TaskArchiveFailure failure;
  final String? detail;

  @override
  String toString() => 'TaskArchiveException(${failure.name}, $detail)';
}

/// A task in the archive, as `GET /tasks?archived=only` lists it.
class ArchivedTask {
  const ArchivedTask({
    required this.serverId,
    required this.title,
    required this.archivedAt,
    required this.locked,
    required this.createdBy,
    required this.recurring,
  });

  final int serverId;
  final String title;
  final DateTime? archivedAt;
  final bool locked;
  final int? createdBy;
  final bool recurring;

  /// Whether [me] may take it out of the archive: a locked task only its
  /// creator.
  bool mayRestore(int? me) => !locked || createdBy == me;
}

/// The archived tasks of an answer, newest in the archive first; top-level
/// tasks only, as the list shows them.
List<ArchivedTask> archivedTasksOf(dynamic answer) {
  final data = answer is Map ? answer['data'] : null;
  if (data is! List) return const [];
  final tasks = [
    for (final item in data.whereType<Map>())
      if (item['id'] case final int id when item['parent_task_id'] == null)
        ArchivedTask(
          serverId: id,
          title: item['title'] as String? ?? '',
          archivedAt: DateTime.tryParse(item['archived_at'] as String? ?? ''),
          locked: item['locked'] == 1 || item['locked'] == true,
          createdBy: item['created_by'] as int?,
          recurring: item['is_recurring'] == 1 || item['is_recurring'] == true,
        ),
  ];
  tasks.sort((a, b) {
    final at = a.archivedAt, bt = b.archivedAt;
    if (at == null || bt == null) return at == null ? 1 : -1;
    return bt.compareTo(at);
  });
  return tasks;
}

/// Puts tasks into the household's archive and takes them out again. Like
/// the web app this happens at once, not through the waiting changes.
class TaskArchive {
  TaskArchive(this._ref);

  final Ref _ref;

  /// The tasks in the archive.
  Future<List<ArchivedTask>> archived() async => archivedTasksOf(
    await _call((api) => api.get('/tasks', query: {'archived': 'only'})),
  );

  /// Puts the task with [serverId] into the archive and takes it off the
  /// device, unless a change to it is still waiting: then the next sync
  /// does, once the change is through.
  Future<void> archive(int serverId) async {
    await _call((api) => api.patch('/tasks/$serverId/archive'));
    final db = _ref.read(databaseProvider);
    final dirty = await _ref.read(outboxProvider).dirtyIds(OutboxEntity.task);
    await db.transaction(() async {
      final task = await (db.select(
        db.tasks,
      )..where((t) => t.serverId.equals(serverId))).getSingleOrNull();
      if (task == null) return;
      final subtasks = await (db.select(
        db.tasks,
      )..where((t) => t.parentId.equals(task.id))).get();
      final ids = [task.id, for (final s in subtasks) s.id];
      if (ids.any(dirty.contains)) return;
      await (db.delete(db.tasks)..where((t) => t.id.isIn(ids))).go();
    });
  }

  /// Takes the task with [serverId] out of the archive; the next sync
  /// brings it back to the list.
  Future<void> restore(int serverId) async {
    await _call(
      (api) => api.patch('/tasks/$serverId/archive', body: {'archived': false}),
    );
  }

  Future<dynamic> _call(Future<dynamic> Function(ApiClient api) send) async {
    var api = _ref.read(apiClientProvider);
    if (api == null) {
      // The sign-in may still be on its way when a page opens.
      await _ref.read(authProvider.future);
      api = _ref.read(apiClientProvider);
    }
    if (api == null) throw const TaskArchiveException(TaskArchiveFailure.ended);
    try {
      return await send(api);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        // The server no longer knows this device: back to the sign-in.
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
        ApiErrorKind.notFound => const TaskArchiveException(
          TaskArchiveFailure.gone,
        ),
        _ => TaskArchiveException(TaskArchiveFailure.refused, e.message),
      };
    }
  }
}

final taskArchiveProvider = Provider<TaskArchive>(TaskArchive.new);

/// The archive as the archive page shows it; read anew when it opens.
final archivedTasksProvider = FutureProvider.autoDispose<List<ArchivedTask>>(
  (ref) => ref.watch(taskArchiveProvider).archived(),
);
