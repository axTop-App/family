import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/server_version.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';

/// How many completions one page of the history holds, as in the web app.
const taskHistoryPageSize = 50;

/// How many completions of a series the task shows.
const taskSeriesHistorySize = 10;

/// The ranges the numbers of the days can show, as in the web app.
const taskStatsRanges = [7, 30, 90];

/// How many tasks were done on one day of the household.
typedef TaskDayCount = ({DateTime date, int count});

/// The days of `GET /tasks/stats`, the oldest first.
List<TaskDayCount> taskDaysOf(dynamic answer) => switch (answer) {
  {'data': {'days': final List days}} => [
    for (final day in days)
      if (day case {'date': final String date, 'count': final int count})
        if (DateTime.tryParse(date) case final date?)
          (date: date, count: count),
  ],
  _ => const [],
};

/// Why the history could not be read.
enum TaskHistoryFailure { offline, ended, refused }

class TaskHistoryException implements Exception {
  const TaskHistoryException(this.failure, [this.detail]);

  final TaskHistoryFailure failure;
  final String? detail;

  @override
  String toString() => 'TaskHistoryException(${failure.name}, $detail)';
}

/// One time a task was done, as `GET /tasks/completions` names it.
class TaskCompletion {
  const TaskCompletion({
    required this.id,
    required this.taskId,
    required this.title,
    required this.completedAt,
    this.personId,
    this.personName,
    this.personColor,
    this.userId,
    this.userName,
    this.doneById,
    this.source,
    this.recurring = false,
  });

  factory TaskCompletion.fromJson(Map json) => TaskCompletion(
    id: json['id'] as int,
    taskId: json['task_id'] as int?,
    title: json['title'] as String? ?? '',
    completedAt:
        DateTime.tryParse(json['completed_at'] as String? ?? '')?.toLocal() ??
        DateTime.fromMillisecondsSinceEpoch(0),
    personId: json['person_user_id'] as int?,
    personName: _text(json['person_name']),
    personColor: _text(json['person_color']),
    userId: json['user_id'] as int?,
    userName: _text(json['user_name']),
    doneById: json['done_by_user_id'] as int?,
    source: _text(json['source']),
    recurring: json['is_recurring'] == 1 || json['is_recurring'] == true,
  );

  final int id;

  /// The task on the server; `null` once it was deleted.
  final int? taskId;
  final String title;

  /// On the device's clock.
  final DateTime completedAt;

  /// Whoever did it.
  final int? personId;
  final String? personName;
  final String? personColor;

  /// Whoever ticked it off; differs from the person when somebody ticked
  /// it off for somebody else.
  final int? userId;
  final String? userName;
  final int? doneById;

  /// `caldav` when it was ticked off in a reminder app.
  final String? source;
  final bool recurring;

  /// Done in a reminder app, so nobody of the household is named.
  bool get viaSync => personName == null && source == 'caldav';

  /// Whether somebody else ticked it off for the person; then the web app
  /// names who ticked it off.
  bool get tickedForSomebody => doneById != null && doneById != userId;

  static String? _text(dynamic value) =>
      value is String && value.isNotEmpty ? value : null;
}

/// Where the next page of the history starts.
typedef TaskHistoryCursor = ({String beforeAt, int beforeId});

class TaskHistoryPage {
  const TaskHistoryPage({
    required this.entries,
    this.hasMore = false,
    this.cursor,
  });

  final List<TaskCompletion> entries;
  final bool hasMore;
  final TaskHistoryCursor? cursor;
}

List<TaskCompletion> _entriesOf(dynamic answer) {
  final data = answer is Map ? answer['data'] : null;
  if (data is! List) return const [];
  return [
    for (final item in data.whereType<Map>())
      if (item['id'] is int) TaskCompletion.fromJson(item),
  ];
}

TaskHistoryPage taskHistoryPageOf(dynamic answer) {
  final next = answer is Map ? answer['next_cursor'] : null;
  return TaskHistoryPage(
    entries: _entriesOf(answer),
    hasMore: answer is Map && answer['has_more'] == true,
    cursor: switch (next) {
      {'before_at': final String at, 'before_id': final int id} => (
        beforeAt: at,
        beforeId: id,
      ),
      _ => null,
    },
  );
}

/// Who did which task when, read from the server; there is nothing of it
/// on the device.
class TaskHistory {
  TaskHistory(this._ref);

  final Ref _ref;

  /// One page of the household's history, newest first; only what [person]
  /// did when given, and older than [after] when given.
  Future<TaskHistoryPage> page({int? person, TaskHistoryCursor? after}) async {
    final answer = await _call(
      (api) => api.get(
        '/tasks/completions',
        query: {
          'limit': '$taskHistoryPageSize',
          'user_id': ?person?.toString(),
          if (after != null) ...{
            'before_at': after.beforeAt,
            'before_id': '${after.beforeId}',
          },
        },
      ),
    );
    return taskHistoryPageOf(answer);
  }

  /// How many tasks were done on each of the last [days] days; `null` for
  /// a server before v2.104.0, which does not count them.
  Future<List<TaskDayCount>?> perDay(int days) => _call(
    (api) async => await serverAtLeast(api, 2, 104)
        ? taskDaysOf(await api.get('/tasks/stats', query: {'days': '$days'}))
        : null,
  );

  /// The last completions of the whole series the task with [serverId]
  /// belongs to.
  Future<List<TaskCompletion>> series(int serverId) async => _entriesOf(
    await _call(
      (api) => api.get(
        '/tasks/$serverId/completions',
        query: {'limit': '$taskSeriesHistorySize'},
      ),
    ),
  );

  Future<T> _call<T>(Future<T> Function(ApiClient api) send) async {
    var api = _ref.read(apiClientProvider);
    if (api == null) {
      // The sign-in may still be on its way when a page opens.
      await _ref.read(authProvider.future);
      api = _ref.read(apiClientProvider);
    }
    if (api == null) throw const TaskHistoryException(TaskHistoryFailure.ended);
    try {
      return await send(api);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const TaskHistoryException(TaskHistoryFailure.ended);
      }
      if (e.isTransient) {
        throw const TaskHistoryException(TaskHistoryFailure.offline);
      }
      throw TaskHistoryException(TaskHistoryFailure.refused, e.message);
    }
  }
}

final taskHistoryProvider = Provider<TaskHistory>(TaskHistory.new);

/// "Last done" of a recurring task, by its server id.
final taskSeriesHistoryProvider = FutureProvider.autoDispose
    .family<List<TaskCompletion>, int>(
      (ref, serverId) => ref.watch(taskHistoryProvider).series(serverId),
    );
