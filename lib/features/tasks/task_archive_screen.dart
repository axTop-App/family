import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/tasks/task_archive.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

/// What the person reads when a task could not go into the archive or come
/// back from it.
String taskArchiveErrorText(AppLocalizations l, TaskArchiveException e) =>
    switch (e.failure) {
      TaskArchiveFailure.offline => l.adminErrorOffline,
      TaskArchiveFailure.notAllowed => l.taskArchiveNotAllowed,
      TaskArchiveFailure.gone => l.taskArchiveGone,
      TaskArchiveFailure.ended => l.taskCommentSignedOut,
      TaskArchiveFailure.refused => e.detail ?? l.errorGeneric,
    };

/// The household's archived tasks, each to be restored by whoever may.
class TaskArchiveScreen extends ConsumerStatefulWidget {
  const TaskArchiveScreen({super.key});

  @override
  ConsumerState<TaskArchiveScreen> createState() => _TaskArchiveScreenState();
}

class _TaskArchiveScreenState extends ConsumerState<TaskArchiveScreen> {
  /// The task being restored right now.
  int? _restoring;

  Future<void> _restore(ArchivedTask task) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    // Asked for before the wait: the task comes back to the list even where
    // somebody left the page meanwhile.
    final sync = ref.read(syncProvider.notifier);
    setState(() => _restoring = task.serverId);
    try {
      await ref.read(taskArchiveProvider).restore(task.serverId);
      messenger.showSnackBar(SnackBar(content: Text(l.taskRestoredDone)));
      if (mounted) ref.invalidate(archivedTasksProvider);
      // Back to the list on the device.
      unawaited(sync.syncNow());
    } on TaskArchiveException catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(taskArchiveErrorText(l, e))),
      );
    } finally {
      if (mounted) setState(() => _restoring = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final session = ref.watch(authProvider).value;
    final canWrite = session?.canWrite('tasks') ?? false;
    final me = session?.account.user.id;
    final archived = ref.watch(archivedTasksProvider);

    Future<void> reload() => ref.refresh(archivedTasksProvider.future);

    final Widget body = switch (archived) {
      AsyncValue(:final error?) => ScrollableFill(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            EmptyState(
              icon: Icons.cloud_off_outlined,
              title: l.taskArchiveLoadError,
              description:
                  error is TaskArchiveException &&
                      error.failure == TaskArchiveFailure.offline
                  ? l.adminErrorOffline
                  : l.taskLoadErrorHint,
            ),
            OutlinedButton(
              onPressed: () => ref.invalidate(archivedTasksProvider),
              child: Text(l.retry),
            ),
          ],
        ),
      ),
      AsyncValue(value: final tasks?) when tasks.isEmpty => ScrollableFill(
        child: EmptyState(
          icon: Icons.inventory_2_outlined,
          title: l.taskArchiveEmpty,
          description: l.taskArchiveEmptyHint,
        ),
      ),
      AsyncValue(value: final tasks?) => ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          for (final task in tasks)
            ListTile(
              leading: Icon(
                task.recurring ? Icons.repeat : Icons.inventory_2_outlined,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              title: Text(task.title),
              subtitle: task.archivedAt == null
                  ? null
                  : Text(
                      '${l.taskArchivedAtLabel} '
                      '${formatMoment(context, task.archivedAt!)}',
                    ),
              trailing: !canWrite || !task.mayRestore(me)
                  ? (task.locked
                        ? Icon(
                            Icons.lock_outline,
                            size: 18,
                            color: theme.colorScheme.onSurfaceVariant,
                          )
                        : null)
                  : _restoring == task.serverId
                  ? const SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : IconButton(
                      tooltip: l.taskRestore,
                      icon: const Icon(Icons.unarchive_outlined),
                      onPressed: _restoring == null
                          ? () => _restore(task)
                          : null,
                    ),
            ),
        ],
      ),
      _ => const Center(child: CircularProgressIndicator()),
    };

    return Scaffold(
      appBar: AppBar(title: Text(l.taskArchiveTitle)),
      body: RefreshIndicator(onRefresh: reload, child: body),
    );
  }
}
