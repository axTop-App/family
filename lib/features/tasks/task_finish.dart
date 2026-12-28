import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/providers.dart';
import '../../l10n/app_localizations.dart';
import 'tasks_repository.dart';

/// How long the hint about open subtasks stays, with its way to tick them
/// all off.
const taskSubtasksHintTime = Duration(seconds: 8);

/// Sets the status of [task]. Where finishing it leaves open subtasks
/// behind, says so and offers to tick them all off, as the web app's
/// receipt does; not for a series, whose next task carries the subtasks on.
Future<void> setTaskStatus(
  BuildContext context,
  WidgetRef ref,
  TaskRow task,
  String status,
) async {
  final repository = ref.read(tasksRepositoryProvider);
  final l = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final asks =
      status == TaskStatus.done &&
      task.status != TaskStatus.done &&
      task.parentId == null &&
      !task.isRecurring;
  final open = asks
      ? await repository.openSubtasks(task.id)
      : const <TaskRow>[];
  await repository.setStatus(task.id, status);
  if (open.isEmpty || messenger == null) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(l.taskDoneSubtasksOpen(open.length, task.title)),
        persist: false,
        duration: taskSubtasksHintTime,
        action: SnackBarAction(
          label: l.taskCheckAllSubtasks,
          onPressed: () async {
            for (final sub in open) {
              await repository.setStatus(sub.id, TaskStatus.done);
            }
            messenger
              ..clearSnackBars()
              ..showSnackBar(
                SnackBar(content: Text(l.taskSubtasksAllDone(task.title))),
              );
          },
        ),
      ),
    );
}
