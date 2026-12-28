import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';

/// Why the household's tags could not be read or changed.
enum TaskTagFailure {
  /// No connection to the server.
  offline,

  /// The account may only read tasks.
  notAllowed,

  /// No task the person sees carries the tag (any more).
  gone,

  /// The server no longer knows this device.
  ended,

  /// Refused for another reason; the server's text is the detail.
  refused,
}

class TaskTagException implements Exception {
  const TaskTagException(this.failure, [this.detail]);

  final TaskTagFailure failure;
  final String? detail;

  @override
  String toString() => 'TaskTagException(${failure.name}, $detail)';
}

/// A tag and on how many tasks the person sees it.
typedef TaskTagCount = ({String tag, int count});

/// What renaming or removing a tag did.
class TaskTagChange {
  const TaskTagChange({
    required this.updated,
    required this.skipped,
    required this.tags,
  });

  /// Tasks that changed.
  final int updated;

  /// Tasks locked by somebody else, left as they were.
  final int skipped;

  /// The household's tags afterwards.
  final List<TaskTagCount> tags;
}

/// The tags of an answer, as the server orders them (most used first).
List<TaskTagCount> taskTagCountsOf(dynamic data) => [
  if (data is List)
    for (final item in data.whereType<Map>())
      if (item['tag'] case final String tag when tag.isNotEmpty)
        (tag: tag, count: item['count'] as int? ?? 0),
];

TaskTagChange _changeOf(dynamic answer) {
  final data = answer is Map ? answer['data'] : null;
  return TaskTagChange(
    updated: data is Map ? data['updated'] as int? ?? 0 : 0,
    skipped: data is Map ? data['skipped'] as int? ?? 0 : 0,
    tags: taskTagCountsOf(data is Map ? data['tags'] : null),
  );
}

/// Renames and removes tags for all tasks of the household at once, as the
/// web app's "Manage tags" does; not through the waiting changes.
class TaskTagAdmin {
  TaskTagAdmin(this._ref);

  final Ref _ref;

  Future<List<TaskTagCount>> list() async {
    final answer = await _call((api) => api.get('/tasks/tags'));
    return taskTagCountsOf(answer is Map ? answer['data'] : null);
  }

  /// Renames [from] to [to] on every task the person may change; a name
  /// already in use merges both.
  Future<TaskTagChange> rename(String from, String to) async => _changeOf(
    await _call(
      (api) => api.put(
        '/tasks/tags/${Uri.encodeComponent(from)}',
        body: {'name': to},
      ),
    ),
  );

  /// Takes [tag] off every task the person may change.
  Future<TaskTagChange> remove(String tag) async => _changeOf(
    await _call((api) => api.delete('/tasks/tags/${Uri.encodeComponent(tag)}')),
  );

  Future<dynamic> _call(Future<dynamic> Function(ApiClient api) send) async {
    var api = _ref.read(apiClientProvider);
    if (api == null) {
      // The sign-in may still be on its way when the page opens.
      await _ref.read(authProvider.future);
      api = _ref.read(apiClientProvider);
    }
    if (api == null) throw const TaskTagException(TaskTagFailure.ended);
    try {
      return await send(api);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const TaskTagException(TaskTagFailure.ended);
      }
      if (e.isTransient) throw const TaskTagException(TaskTagFailure.offline);
      throw switch (e.kind) {
        ApiErrorKind.forbidden => const TaskTagException(
          TaskTagFailure.notAllowed,
        ),
        ApiErrorKind.notFound => const TaskTagException(TaskTagFailure.gone),
        _ => TaskTagException(TaskTagFailure.refused, e.message),
      };
    }
  }
}

final taskTagAdminProvider = Provider<TaskTagAdmin>(TaskTagAdmin.new);
