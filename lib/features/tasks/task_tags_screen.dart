import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/sync/sync_controller.dart';
import '../../core/tasks/task_tag_admin.dart';
import '../../core/tasks/task_tags.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

String taskTagErrorText(AppLocalizations l, TaskTagException e) =>
    switch (e.failure) {
      TaskTagFailure.offline => l.adminErrorOffline,
      TaskTagFailure.notAllowed => l.taskTagNotAllowed,
      TaskTagFailure.gone => l.taskTagGone,
      TaskTagFailure.ended => l.taskCommentSignedOut,
      TaskTagFailure.refused => e.detail ?? l.errorGeneric,
    };

/// The web app's sentence after a change, with the locked tasks it passed
/// over behind it.
String taskTagChangeText(String done, AppLocalizations l, TaskTagChange c) =>
    c.skipped > 0 ? '$done ${l.taskTagsSkippedLocked(c.skipped)}' : done;

/// All tags of the household's tasks with how often they are used; each to
/// be renamed (merging into a name in use) or removed everywhere.
class TaskTagsScreen extends ConsumerStatefulWidget {
  const TaskTagsScreen({super.key});

  @override
  ConsumerState<TaskTagsScreen> createState() => _TaskTagsScreenState();
}

class _TaskTagsScreenState extends ConsumerState<TaskTagsScreen> {
  List<TaskTagCount>? _tags;
  TaskTagException? _error;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final tags = await ref.read(taskTagAdminProvider).list();
      if (mounted) setState(() => _tags = tags);
    } on TaskTagException catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _change(
    Future<TaskTagChange> Function(TaskTagAdmin admin) send,
    String Function(TaskTagChange change) said,
  ) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final change = await send(ref.read(taskTagAdminProvider));
      if (!mounted) return;
      setState(() => _tags = change.tags);
      messenger.showSnackBar(
        SnackBar(content: Text(taskTagChangeText(said(change), l, change))),
      );
      // The tasks on the device carry the old names until they are read.
      unawaited(ref.read(syncProvider.notifier).syncNow());
    } on TaskTagException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(taskTagErrorText(l, e))));
      if (e.failure == TaskTagFailure.gone) unawaited(_load());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rename(String tag) async {
    final l = context.l10n;
    final to = await showDialog<String>(
      context: context,
      builder: (context) => _RenameDialog(tag: tag),
    );
    final name = to?.trim() ?? '';
    // Empty or the same: nothing to send, as in the web app.
    if (name.isEmpty || name == tag || !mounted) return;
    await _change(
      (admin) => admin.rename(tag, name),
      (change) => l.taskTagsUpdated(change.updated),
    );
  }

  Future<void> _remove(TaskTagCount tag) async {
    final l = context.l10n;
    final agreed = await confirmAction(
      context,
      title: l.taskTagRemoveConfirm(tag.count, tag.tag),
      confirm: l.delete,
      destructive: true,
    );
    if (!agreed || !mounted) return;
    await _change(
      (admin) => admin.remove(tag.tag),
      (change) => l.taskTagRemovedFrom(change.updated),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final tags = _tags;

    final Widget body;
    if (_error != null && tags == null) {
      body = ScrollableFill(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            EmptyState(
              icon: Icons.cloud_off_outlined,
              title: l.taskTagsLoadError,
              description: _error!.failure == TaskTagFailure.offline
                  ? l.adminErrorOffline
                  : taskTagErrorText(l, _error!),
            ),
            OutlinedButton(onPressed: _load, child: Text(l.retry)),
          ],
        ),
      );
    } else if (tags == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(
              l.taskTagsManageHint,
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
          ),
          if (tags.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(l.taskTagsNone),
            ),
          for (final tag in tags)
            ListTile(
              leading: Icon(Icons.sell_outlined, color: muted),
              title: Text(tag.tag),
              subtitle: Text(l.taskTagUsage(tag.count)),
              onTap: _busy ? null : () => _rename(tag.tag),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: l.taskTagRename(tag.tag),
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: _busy ? null : () => _rename(tag.tag),
                  ),
                  IconButton(
                    tooltip: l.taskTagRemoveEverywhere(tag.tag),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: _busy ? null : () => _remove(tag),
                  ),
                ],
              ),
            ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l.taskTagsManage)),
      body: RefreshIndicator(onRefresh: _load, child: body),
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.tag});

  final String tag;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = TextEditingController(text: widget.tag)
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.tag.length);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.taskTagRename(widget.tag)),
      content: TextField(
        controller: _name,
        autofocus: true,
        maxLength: maxTaskTagLength,
        maxLengthEnforcement: MaxLengthEnforcement.enforced,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(labelText: l.taskTagName),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_name.text),
          child: Text(l.save),
        ),
      ],
    );
  }
}
