import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../db/database.dart';
import '../providers.dart';

/// Why the household's order of tasks could not be changed.
enum TaskOrderFailure {
  /// No connection to the server.
  offline,

  /// The account may look at the order but not change it
  /// (`reorder_not_allowed`).
  notAllowed,

  /// One of the tasks is gone or no longer visible to this account.
  taskGone,

  /// The server no longer knows this device.
  ended,

  /// Refused for another reason; the server's text is the detail.
  refused,
}

class TaskOrderException implements Exception {
  const TaskOrderException(this.failure, [this.detail]);

  final TaskOrderFailure failure;
  final String? detail;

  @override
  String toString() => 'TaskOrderException(${failure.name}, $detail)';
}

/// The household's own order of top-level tasks within a category. It
/// belongs to the household, so it is sent at once and not queued.
class TaskOrdering {
  TaskOrdering(this._ref);

  final Ref _ref;

  /// Puts the tasks with these server ids in this order; the server hands
  /// out the ranks they hold anew and new ones behind the highest.
  Future<void> reorder(List<int> serverIds) async {
    final answer = await _call(
      (api) => api.patch('/tasks/reorder', body: {'order': serverIds}),
    );
    await _keep(answer);
  }

  /// Takes the ranks of these tasks away: they sort by when they are due
  /// again.
  Future<void> reset(List<int> serverIds) async {
    final answer = await _call(
      (api) => api.post('/tasks/reorder/reset', body: {'ids': serverIds}),
    );
    await _keep(answer);
  }

  /// Writes the ranks the server answered into the tasks on the device, so
  /// the list shows them before the next sync.
  Future<void> _keep(dynamic answer) async {
    final db = _ref.read(databaseProvider);
    final data = answer is Map ? answer['data'] : null;
    if (data is! List) return;
    await db.transaction(() async {
      db.taskOrderMoves++;
      for (final item in data.whereType<Map>()) {
        final id = item['id'];
        if (id is! int) continue;
        await (db.update(db.tasks)..where((t) => t.serverId.equals(id))).write(
          TasksCompanion(sortOrder: Value(item['sort_order'] as int?)),
        );
      }
    });
  }

  Future<dynamic> _call(Future<dynamic> Function(ApiClient api) send) async {
    final api = _ref.read(apiClientProvider);
    if (api == null) throw const TaskOrderException(TaskOrderFailure.ended);
    try {
      return await send(api);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        // The server no longer knows this device: back to the sign-in.
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const TaskOrderException(TaskOrderFailure.ended);
      }
      if (e.isTransient) {
        throw const TaskOrderException(TaskOrderFailure.offline);
      }
      throw switch (e.reason) {
        'reorder_not_allowed' => const TaskOrderException(
          TaskOrderFailure.notAllowed,
        ),
        'tasks_task_not_found' => const TaskOrderException(
          TaskOrderFailure.taskGone,
        ),
        _ when e.kind == ApiErrorKind.forbidden => const TaskOrderException(
          TaskOrderFailure.notAllowed,
        ),
        _ when e.kind == ApiErrorKind.notFound => const TaskOrderException(
          TaskOrderFailure.taskGone,
        ),
        _ => TaskOrderException(TaskOrderFailure.refused, e.message),
      };
    }
  }
}

final taskOrderingProvider = Provider<TaskOrdering>(TaskOrdering.new);
