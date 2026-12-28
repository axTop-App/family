import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/tasks/task_tags.dart';
import '../../core/widgets/common.dart';
import 'tasks_screen.dart' show allTasksProvider;

/// The most suggestions shown at once.
const _maxSuggestions = 8;

/// The tags of a task in its form: chips to take away, a field to add, and
/// suggestions from the tags the household's tasks on this device carry.
class TaskTagsField extends ConsumerStatefulWidget {
  const TaskTagsField({
    super.key,
    required this.tags,
    required this.onChanged,
    required this.enabled,
  });

  final List<String> tags;
  final ValueChanged<List<String>> onChanged;
  final bool enabled;

  @override
  ConsumerState<TaskTagsField> createState() => _TaskTagsFieldState();
}

class _TaskTagsFieldState extends ConsumerState<TaskTagsField> {
  final _field = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _field.addListener(_onText);
    // What is left in the field counts once the person moves on.
    _focus.addListener(() {
      if (!_focus.hasFocus) _take(_field.text);
    });
  }

  @override
  void dispose() {
    _field.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// A comma ends a tag, as in the web app.
  void _onText() {
    final text = _field.text;
    final comma = text.lastIndexOf(',');
    if (comma < 0) {
      setState(() {});
      return;
    }
    _take(text.substring(0, comma));
    final rest = text.substring(comma + 1);
    _field.value = TextEditingValue(
      text: rest,
      selection: TextSelection.collapsed(offset: rest.length),
    );
  }

  void _take(String text) {
    final added = text.split(',').where((t) => t.trim().isNotEmpty);
    if (added.isEmpty) return;
    final tags = normalizeTags([...widget.tags, ...added]);
    if (tags.length != widget.tags.length) widget.onChanged(tags);
    if (_field.text.trim() == text.trim()) _field.clear();
  }

  void _remove(String tag) => widget.onChanged([
    for (final t in widget.tags)
      if (t != tag) t,
  ]);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final typed = _field.text.trim().toLowerCase();
    final chosen = widget.tags.map(taskTagKey).toSet();
    final suggestions = typed.isEmpty || !widget.enabled
        ? const <String>[]
        : [
            for (final entry in tagCounts([
              for (final task in ref.watch(allTasksProvider).value ?? const [])
                if (task.parentId == null) decodeTags(task.tags),
            ]))
              if (!chosen.contains(taskTagKey(entry.tag)) &&
                  entry.tag.toLowerCase().contains(typed))
                entry.tag,
          ].take(_maxSuggestions).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l.taskTagsLabel,
          style: theme.textTheme.labelLarge?.copyWith(color: muted),
        ),
        if (widget.tags.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final tag in widget.tags)
                InputChip(
                  label: Text(tag),
                  avatar: const Icon(Icons.sell_outlined, size: 18),
                  onDeleted: widget.enabled ? () => _remove(tag) : null,
                  deleteButtonTooltipMessage: l.taskTagRemove(tag),
                ),
            ],
          ),
        ],
        if (widget.enabled) ...[
          TextField(
            controller: _field,
            focusNode: _focus,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              hintText: l.taskTagsPlaceholder,
              prefixIcon: const Icon(Icons.add),
              border: InputBorder.none,
            ),
            onSubmitted: (text) {
              _take(text);
              // Stay in the field for the next one.
              _focus.requestFocus();
            },
          ),
          if (suggestions.isNotEmpty)
            Wrap(
              spacing: 8,
              children: [
                for (final tag in suggestions)
                  ActionChip(
                    label: Text(tag),
                    onPressed: () {
                      widget.onChanged(normalizeTags([...widget.tags, tag]));
                      _field.clear();
                    },
                  ),
              ],
            ),
          Text(
            l.taskTagsHint,
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
        ],
      ],
    );
  }
}
