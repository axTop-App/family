import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_defaults.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';

/// Why a template of a task could not be read, kept or used.
enum TaskTemplateFailure {
  /// No connection to the server.
  offline,

  /// The account may only read tasks.
  notAllowed,

  /// The template is gone, or the task it was to be made from.
  gone,

  /// More than a hundred subtasks, or a title over 200 characters.
  tooLarge,

  /// The server no longer knows this device.
  ended,

  /// Refused for another reason; the server's text is the detail.
  refused,
}

class TaskTemplateException implements Exception {
  const TaskTemplateException(this.failure, [this.detail]);

  final TaskTemplateFailure failure;
  final String? detail;

  @override
  String toString() => 'TaskTemplateException(${failure.name}, $detail)';
}

/// A task with its subtasks kept under a name, to make new ones from.
class TaskTemplate {
  const TaskTemplate({
    required this.id,
    required this.name,
    required this.steps,
    required this.private,
  });

  final int id;
  final String name;

  /// The titles of the subtasks, in their order.
  final List<String> steps;

  /// Only the person sees it: something that went into it is not for all.
  final bool private;

  static TaskTemplate? of(Object? json) => switch (json) {
    {'id': final int id, 'name': final String name} => TaskTemplate(
      id: id,
      name: name,
      steps: switch (json['steps']) {
        final List steps => steps.whereType<String>().toList(),
        _ => const [],
      },
      private: json['visibility'] == 'private',
    ),
    _ => null,
  };
}

/// The templates of tasks (Yuvomi 2.104.0). They live on the server alone,
/// so all of it needs a connection.
class TaskTemplates {
  TaskTemplates(this._ref);

  final Ref _ref;

  /// By name, as the server orders them.
  Future<List<TaskTemplate>> list() async {
    final answer = await _call((api) => api.get('/tasks/templates'));
    return [
      if (answer case {'data': final List rows})
        for (final row in rows) ?TaskTemplate.of(row),
    ];
  }

  /// Keeps the task [taskId] of the server with its subtasks as [name];
  /// answers what became of it, `null` where the server did not say.
  Future<TaskTemplate?> save(int taskId, String name) async {
    final answer = await _call(
      (api) => api.post(
        '/tasks/templates',
        body: {'task_id': taskId, 'name': name.trim()},
      ),
    );
    return answer is Map ? TaskTemplate.of(answer['data']) : null;
  }

  Future<void> rename(TaskTemplate template, String name) => _call(
    (api) =>
        api.put('/tasks/templates/${template.id}', body: {'name': name.trim()}),
  );

  /// One that is gone already is what was asked for.
  Future<void> remove(TaskTemplate template) async {
    try {
      await _call((api) => api.delete('/tasks/templates/${template.id}'));
    } on TaskTemplateException catch (e) {
      if (e.failure != TaskTemplateFailure.gone) rethrow;
    }
  }

  /// Makes a task from [template] with the own defaults for new tasks, and
  /// in the own reminder list while [lists] offers it; answers its id on
  /// the server.
  Future<int?> use(
    TaskTemplate template, {
    Iterable<String> lists = const [],
  }) async {
    final defaults = await readTaskDefaults(_ref.read(databaseProvider));
    final answer = await _call(
      (api) => api.post(
        '/tasks/templates/${template.id}/tasks',
        body: {
          'visibility': defaults.visibility,
          'locked': defaults.locked,
          'sync_target': lists.contains(defaults.target) ? defaults.target : '',
        },
      ),
    );
    return switch (answer) {
      {'data': {'id': final int id}} => id,
      _ => null,
    };
  }

  Future<dynamic> _call(Future<dynamic> Function(ApiClient api) send) async {
    final api = _ref.read(apiClientProvider);
    if (api == null) {
      throw const TaskTemplateException(TaskTemplateFailure.ended);
    }
    try {
      return await send(api);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const TaskTemplateException(TaskTemplateFailure.ended);
      }
      if (e.isTransient) {
        throw const TaskTemplateException(TaskTemplateFailure.offline);
      }
      if (e.reason == 'task_template_too_large') {
        throw const TaskTemplateException(TaskTemplateFailure.tooLarge);
      }
      throw switch (e.kind) {
        ApiErrorKind.forbidden => const TaskTemplateException(
          TaskTemplateFailure.notAllowed,
        ),
        ApiErrorKind.notFound => const TaskTemplateException(
          TaskTemplateFailure.gone,
        ),
        _ => TaskTemplateException(TaskTemplateFailure.refused, e.message),
      };
    }
  }
}

final taskTemplatesProvider = Provider<TaskTemplates>(TaskTemplates.new);
