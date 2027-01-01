import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_defaults.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/tasks/task_templates.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

/// Where the templates of tasks are.
const taskTemplatesPath = '/tasks/templates';

String taskTemplateErrorText(AppLocalizations l, TaskTemplateException e) =>
    switch (e.failure) {
      TaskTemplateFailure.offline => l.adminErrorOffline,
      TaskTemplateFailure.notAllowed => l.readOnlyNotice,
      TaskTemplateFailure.gone => l.taskTemplateGone,
      TaskTemplateFailure.tooLarge => l.taskTemplateTooLarge,
      TaskTemplateFailure.ended => l.taskCommentSignedOut,
      TaskTemplateFailure.refused => e.detail ?? l.errorGeneric,
    };

/// Asks for a name and keeps the task [serverId], called [title], with its
/// subtasks as a template.
Future<void> saveTaskAsTemplate(
  BuildContext context,
  WidgetRef ref, {
  required int serverId,
  required String title,
}) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final name = await showDialog<String>(
    context: context,
    builder: (context) => _TemplateNameDialog(name: title),
  );
  if (name == null || !context.mounted) return;
  String said;
  try {
    final kept = await ref.read(taskTemplatesProvider).save(serverId, name);
    said = kept?.private ?? false
        ? l.taskTemplateSavedPrivate
        : l.taskTemplateSaved;
  } on TaskTemplateException catch (e) {
    said = e.failure == TaskTemplateFailure.gone
        ? l.taskGone
        : taskTemplateErrorText(l, e);
  }
  messenger.showSnackBar(SnackBar(content: Text(said)));
}

/// The templates: a tap makes a task from one, and the page closes with
/// what the device calls it, or 0 where it has not come here yet.
class TaskTemplatesScreen extends ConsumerStatefulWidget {
  const TaskTemplatesScreen({super.key});

  @override
  ConsumerState<TaskTemplatesScreen> createState() =>
      _TaskTemplatesScreenState();
}

class _TaskTemplatesScreenState extends ConsumerState<TaskTemplatesScreen> {
  List<TaskTemplate>? _templates;
  TaskTemplateException? _error;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final templates = await ref.read(taskTemplatesProvider).list();
      if (mounted) setState(() => _templates = templates);
    } on TaskTemplateException catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// One change at a time; a refusal is said and the list read again.
  Future<bool> _change(Future<void> Function(TaskTemplates) send) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await send(ref.read(taskTemplatesProvider));
      return true;
    } on TaskTemplateException catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(taskTemplateErrorText(l, e))),
      );
      if (mounted && e.failure == TaskTemplateFailure.gone) {
        unawaited(_load());
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _use(TaskTemplate template) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    int? made;
    final done = await _change((templates) async {
      final own = (await ref.read(taskDefaultsProvider.future)).target;
      made = await templates.use(
        template,
        lists: own.isEmpty
            ? const []
            : await ref
                  .read(taskSyncTargetsProvider.future)
                  .then(
                    (lists) => lists.map((c) => c.target.value),
                    // Without the lists the task stays in none.
                    onError: (_) => const <String>[],
                  ),
      );
    });
    if (!done || !mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(l.taskTemplateCreated)));
    setState(() => _busy = true);
    // A slow connection does not hold the page: the task is made already.
    await ref
        .read(syncProvider.notifier)
        .syncNow()
        .timeout(const Duration(seconds: 10), onTimeout: () {});
    if (!mounted) return;
    final db = ref.read(databaseProvider);
    final row = made == null
        ? null
        : await (db.select(
            db.tasks,
          )..where((t) => t.serverId.equals(made!))).getSingleOrNull();
    if (mounted) context.pop(row?.id ?? 0);
  }

  Future<void> _rename(TaskTemplate template) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _TemplateNameDialog(name: template.name),
    );
    if (name == null || name.trim() == template.name || !mounted) return;
    if (await _change((templates) => templates.rename(template, name))) {
      await _load();
    }
  }

  Future<void> _remove(TaskTemplate template) async {
    final l = context.l10n;
    final agreed = await confirmAction(
      context,
      title: l.taskTemplateDeleteAsk(template.name),
      confirm: l.delete,
      destructive: true,
    );
    if (!agreed || !mounted) return;
    if (await _change((templates) => templates.remove(template))) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final templates = _templates;
    // Nobody is assigned to a task from a template: with "assignees" as the
    // own default only the person would see it.
    final onlyMe =
        ref.watch(taskDefaultsProvider).value?.visibility ==
            TaskVisibility.assignees &&
        (templates?.any((t) => !t.private) ?? false);

    final Widget body;
    if (_error case final error?) {
      body = ScrollableFill(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            EmptyState(
              icon: Icons.cloud_off_outlined,
              title: taskTemplateErrorText(l, error),
            ),
            OutlinedButton(onPressed: _load, child: Text(l.retry)),
          ],
        ),
      );
    } else if (templates == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (templates.isEmpty) {
      body = ScrollableFill(
        child: EmptyState(
          icon: Icons.copy_outlined,
          title: l.taskTemplatesEmpty,
          description: l.taskTemplatesEmptyHint,
        ),
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          if (onlyMe)
            ListTile(
              leading: Icon(Icons.warning_amber_outlined, color: scheme.error),
              title: Text(
                l.taskVisibilityNobody,
                style: TextStyle(color: scheme.error),
              ),
            ),
          for (final template in templates)
            ListTile(
              key: ValueKey('template ${template.id}'),
              leading: const Icon(Icons.copy_outlined),
              title: Text(template.name),
              subtitle: Text(
                [
                  l.taskTemplateSteps(template.steps.length),
                  if (template.private) l.taskVisibilityPrivate,
                ].join(' · '),
              ),
              onTap: _busy ? null : () => _use(template),
              trailing: PopupMenuButton<void Function()>(
                tooltip: l.more,
                enabled: !_busy,
                onSelected: (act) => act(),
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: () => _rename(template),
                    child: Text(l.rename),
                  ),
                  PopupMenuItem(
                    value: () => _remove(template),
                    child: Text(l.delete),
                  ),
                ],
              ),
            ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l.taskTemplateNew)),
      body: RefreshIndicator(onRefresh: _load, child: body),
    );
  }
}

/// Asks for the name of a template; pops the text, never an empty one.
class _TemplateNameDialog extends StatefulWidget {
  const _TemplateNameDialog({required this.name});

  final String name;

  @override
  State<_TemplateNameDialog> createState() => _TemplateNameDialogState();
}

class _TemplateNameDialogState extends State<_TemplateNameDialog> {
  late final _name = TextEditingController(
    text: widget.name,
  )..selection = TextSelection(baseOffset: 0, extentOffset: widget.name.length);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done(String text) {
    if (text.trim().isNotEmpty) Navigator.of(context).pop(text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.taskTemplateName),
      content: TextField(
        key: const ValueKey('template name'),
        controller: _name,
        autofocus: true,
        maxLength: 200,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        onSubmitted: _done,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        ValueListenableBuilder(
          valueListenable: _name,
          builder: (context, value, _) => FilledButton(
            onPressed: value.text.trim().isEmpty
                ? null
                : () => _done(_name.text),
            child: Text(l.save),
          ),
        ),
      ],
    );
  }
}
