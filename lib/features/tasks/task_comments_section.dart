import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/db/database.dart';
import '../../core/look/clock.dart';
import '../../core/tasks/task_comments.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'tasks_screen.dart' show membersProvider;

/// What to tell the person when a comment could not be read or written.
String taskCommentErrorText(AppLocalizations l, TaskCommentException e) =>
    switch (e.failure) {
      TaskCommentFailure.offline => l.adminErrorOffline,
      TaskCommentFailure.taskGone => l.taskCommentTaskGone,
      TaskCommentFailure.commentGone => l.taskCommentGone,
      TaskCommentFailure.notAllowed => l.taskCommentNotAllowed,
      TaskCommentFailure.ended => l.taskCommentSignedOut,
      TaskCommentFailure.refused => switch (e.detail) {
        final detail? => l.accountErrorRefusedDetail(detail),
        null => l.accountErrorRefused,
      },
    };

/// The comments of a task the server knows, read when the form opens and
/// after each change made here. Only with a connection.
class TaskCommentsSection extends ConsumerStatefulWidget {
  const TaskCommentsSection({
    super.key,
    required this.taskId,
    required this.canWrite,
    required this.me,
  });

  /// The task's id on the server.
  final int taskId;

  /// Whether the person may write tasks; then also comments, locked or not.
  final bool canWrite;

  /// The signed-in person: their own comments can be changed and removed.
  final int? me;

  @override
  ConsumerState<TaskCommentsSection> createState() =>
      _TaskCommentsSectionState();
}

class _TaskCommentsSectionState extends ConsumerState<TaskCommentsSection> {
  final _field = TextEditingController();
  List<TaskComment>? _comments;
  TaskCommentException? _loadError;
  var _loading = false;
  var _sending = false;
  String? _sendError;

  /// The key of what is being sent, kept for the same text so that a try
  /// again after no answer does not write it twice.
  ({String text, String key})? _pending;

  TaskComments get _service => ref.read(taskCommentsProvider);

  @override
  void initState() {
    super.initState();
    _field.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final comments = await _service.list(widget.taskId);
      if (!mounted) return;
      setState(() {
        _comments = comments;
        _loadError = null;
      });
    } on TaskCommentException catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final text = _field.text.trim();
    if (text.isEmpty || _sending) return;
    final pending = _pending?.text == text
        ? _pending!
        : (text: text, key: const Uuid().v4());
    setState(() {
      _pending = pending;
      _sending = true;
      _sendError = null;
    });
    try {
      await _service.add(widget.taskId, text, key: pending.key);
      if (!mounted) return;
      _field.clear();
      _pending = null;
      await _load();
    } on TaskCommentException catch (e) {
      if (!mounted) return;
      setState(() => _sendError = taskCommentErrorText(context.l10n, e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _tell(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _edit(TaskComment comment) async {
    final l = context.l10n;
    final text = await showDialog<String>(
      context: context,
      builder: (context) => _EditDialog(text: comment.text),
    );
    if (text == null || text.trim().isEmpty || text.trim() == comment.text) {
      return;
    }
    try {
      await _service.edit(widget.taskId, comment.id, text);
    } on TaskCommentException catch (e) {
      if (mounted) _tell(taskCommentErrorText(l, e));
    }
    if (mounted) await _load();
  }

  Future<void> _remove(TaskComment comment) async {
    final l = context.l10n;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l.taskCommentDeleteConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.delete),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await _service.remove(widget.taskId, comment.id);
      if (mounted) _tell(l.taskCommentDeleted);
    } on TaskCommentException catch (e) {
      if (mounted) _tell(taskCommentErrorText(l, e));
    }
    if (mounted) await _load();
  }

  void _mention(({int at, String typed}) typing, MemberRow member) {
    final cursor = _field.selection.baseOffset;
    final result = insertMention(_field.text, typing.at, cursor, member);
    _field.value = TextEditingValue(
      text: result.text,
      selection: TextSelection.collapsed(offset: result.cursor),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final members = ref.watch(membersProvider).value ?? const <MemberRow>[];
    final comments = _comments;
    final loadError = _loadError;
    final typing = mentionAt(_field.text, _field.selection.baseOffset);
    final choices = typing == null
        ? const <MemberRow>[]
        : mentionChoices(typing.typed, members);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        Text(
          l.taskCommentsLabel,
          style: theme.textTheme.labelLarge?.copyWith(color: muted),
        ),
        const SizedBox(height: 4),
        if (comments == null && loadError == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(),
          )
        else if (loadError != null && (comments == null || !_loading)) ...[
          Text(
            loadError.failure == TaskCommentFailure.offline
                ? l.adminErrorOffline
                : comments == null
                ? l.taskCommentsLoadError
                : taskCommentErrorText(l, loadError),
            style: TextStyle(color: theme.colorScheme.error),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: _loading ? null : _load,
              child: Text(l.retry),
            ),
          ),
        ],
        if (comments != null && comments.isEmpty)
          Text(l.taskCommentsEmpty, style: TextStyle(color: muted)),
        if (comments != null)
          for (final comment in comments) _comment(l, comment, members),
        if (widget.canWrite) ...[
          if (choices.isNotEmpty && typing != null)
            Wrap(
              spacing: 8,
              children: [
                for (final member in choices)
                  ActionChip(
                    avatar: const Icon(Icons.alternate_email, size: 18),
                    label: Text(member.displayName),
                    onPressed: () => _mention(typing, member),
                  ),
              ],
            ),
          TextField(
            controller: _field,
            minLines: 1,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: l.taskCommentPlaceholder,
              errorText: _sendError,
              errorMaxLines: 3,
              suffixIcon: IconButton(
                tooltip: l.taskCommentSubmit,
                icon: _sending
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
                onPressed: _field.text.trim().isEmpty || _sending
                    ? null
                    : _send,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _comment(
    AppLocalizations l,
    TaskComment comment,
    List<MemberRow> members,
  ) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final mine = widget.canWrite && comment.userId == widget.me;
    final at = comment.updatedAt ?? comment.createdAt;
    final when = '${numericDate(at)} ${clockText(at, l.localeName)}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Author and time in one text, so that the buttons keep to
              // the end and a long name or time wraps instead.
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: comment.authorName ?? l.taskCommentUnknownAuthor,
                        style: theme.textTheme.labelLarge,
                      ),
                      TextSpan(
                        text:
                            '  ${comment.updatedAt == null ? when : l.taskCommentEdited(when)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (mine) ...[
                IconButton(
                  tooltip: l.taskCommentEdit,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  onPressed: () => _edit(comment),
                ),
                IconButton(
                  tooltip: l.taskCommentDelete,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.delete_outline, size: 20),
                  onPressed: () => _remove(comment),
                ),
              ],
            ],
          ),
          Text.rich(
            TextSpan(
              children: [
                for (final part in splitMentions(comment.text, members))
                  TextSpan(
                    text: part.text,
                    style: switch (part.member) {
                      null => null,
                      final member => TextStyle(
                        color: theme.colorScheme.primary,
                        fontWeight: member.id == widget.me
                            ? FontWeight.bold
                            : FontWeight.w500,
                        backgroundColor: member.id == widget.me
                            ? theme.colorScheme.primaryContainer
                            : null,
                      ),
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Changes the text of a comment; pops the new text.
class _EditDialog extends StatefulWidget {
  const _EditDialog({required this.text});

  final String text;

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final _controller = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.taskCommentEdit),
      content: TextField(
        controller: _controller,
        autofocus: true,
        minLines: 1,
        maxLines: 6,
        textCapitalization: TextCapitalization.sentences,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(l.save),
        ),
      ],
    );
  }
}
