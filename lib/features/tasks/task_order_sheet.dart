import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/tasks/task_ordering.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

/// What to tell the person when the order could not be changed.
String taskOrderErrorText(AppLocalizations l, TaskOrderException e) =>
    switch (e.failure) {
      TaskOrderFailure.offline => l.adminErrorOffline,
      TaskOrderFailure.notAllowed => l.taskOrderNotAllowed,
      TaskOrderFailure.taskGone => l.taskOrderGone,
      TaskOrderFailure.ended => l.taskCommentSignedOut,
      TaskOrderFailure.refused => e.detail ?? l.errorGeneric,
    };

/// Opens the sheet that puts the open [tasks] of one category, named
/// [group], in the household's own order. [ranked] are the server ids of
/// the category's tasks that carry a rank; "Sort automatically" takes them
/// away.
Future<void> showTaskOrderSheet(
  BuildContext context, {
  required String group,
  required List<TaskRow> tasks,
  required List<int> ranked,
}) {
  final messenger = ScaffoldMessenger.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => TaskOrderSheet(
      group: group,
      tasks: tasks,
      ranked: ranked,
      onReset: () => messenger.showSnackBar(
        SnackBar(content: Text(context.l10n.taskOrderResetDone(group))),
      ),
    ),
  );
}

class TaskOrderSheet extends ConsumerStatefulWidget {
  const TaskOrderSheet({
    super.key,
    required this.group,
    required this.tasks,
    required this.ranked,
    required this.onReset,
  });

  final String group;

  /// The open tasks the server knows, in the order the list shows them.
  final List<TaskRow> tasks;
  final List<int> ranked;
  final VoidCallback onReset;

  @override
  ConsumerState<TaskOrderSheet> createState() => _TaskOrderSheetState();
}

class _TaskOrderSheetState extends ConsumerState<TaskOrderSheet> {
  late final _order = [...widget.tasks];
  var _busy = false;
  String? _error;

  bool get _moved =>
      _order.indexed.any((entry) => widget.tasks[entry.$1].id != entry.$2.id);

  Future<void> _send(Future<void> Function(TaskOrdering order) call) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await call(ref.read(taskOrderingProvider));
      if (mounted) Navigator.of(context).pop();
    } on TaskOrderException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = taskOrderErrorText(context.l10n, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.group, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              l.taskOrderHint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: ReorderableListView(
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                // The new index already counts without the moved task.
                onReorderItem: (from, to) {
                  if (_busy) return;
                  setState(() => _order.insert(to, _order.removeAt(from)));
                },
                children: [
                  for (final (index, task) in _order.indexed)
                    ListTile(
                      key: ValueKey(task.id),
                      contentPadding: EdgeInsets.zero,
                      title: Text(task.title),
                      trailing: ReorderableDragStartListener(
                        index: index,
                        enabled: !_busy,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Icon(
                            Icons.drag_handle,
                            semanticLabel: l.taskOrderMove(task.title),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 8),
              Text(error, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 12),
            // Breaks onto two lines where the two do not fit side by side.
            OverflowBar(
              alignment: widget.ranked.isEmpty
                  ? MainAxisAlignment.end
                  : MainAxisAlignment.spaceBetween,
              overflowAlignment: OverflowBarAlignment.end,
              overflowSpacing: 8,
              children: [
                if (widget.ranked.isNotEmpty)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _send((order) async {
                            await order.reset(widget.ranked);
                            widget.onReset();
                          }),
                    child: Text(l.taskOrderReset),
                  ),
                FilledButton(
                  onPressed: _busy
                      ? null
                      : _moved
                      ? () => _send(
                          (order) => order.reorder([
                            for (final task in _order) task.serverId!,
                          ]),
                        )
                      : () => Navigator.of(context).pop(),
                  child: Text(l.taskOrderApply),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
