import 'package:material_ui/material_ui.dart';

import '../../core/notes/note_format.dart';
import '../../core/notes/notes.dart';
import '../../core/widgets/common.dart';
import '../../core/places/place.dart';
import '../notes/note_format_bar.dart';
import '../notes/note_markdown_view.dart';

/// The description of a task. It stands as the web app shows it, with the
/// entries of a checklist as boxes to tick, until the person writes: then
/// it is the text field with the text as it is written. A task without a
/// description has the field at once.
class TaskDescription extends StatelessWidget {
  const TaskDescription({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.stored,
    required this.writing,
    required this.editable,
    required this.canCheck,
    this.canCheckDeep = true,
    required this.onWrite,
    required this.onCheck,
    required this.onFormat,
    this.open = openNoteLink,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  /// The description as the device holds it.
  final String stored;

  /// The person asked for the field or is in it.
  final bool writing;

  /// The account may change the task.
  final bool editable;

  /// The account may tick an entry: it may write tasks. A lock on the task
  /// does not stand in the way.
  final bool canCheck;

  /// Also the entries further in, which only a newer server ticks.
  final bool canCheckDeep;

  /// The person asks for the field.
  final VoidCallback onWrite;
  final void Function(NoteLine line, bool checked) onCheck;

  /// A shortcut of the keyboard asks for a mark.
  final ValueChanged<NoteFormat> onFormat;

  /// Hands an address to another app; `false` where none takes it.
  final UrlOpener open;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final empty = stored.trim().isEmpty;
    if (editable && (writing || empty)) {
      return CallbackShortcuts(
        bindings: noteFormatShortcuts(onFormat),
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          minLines: 2,
          maxLines: 8,
          maxLength: 5000,
          textCapitalization: TextCapitalization.sentences,
          keyboardType: TextInputType.multiline,
          decoration: InputDecoration(
            labelText: l.taskDescriptionLabel,
            helperText: l.taskDescriptionHint,
            counterText: '',
            alignLabelWithHint: true,
            border: const OutlineInputBorder(),
          ),
        ),
      );
    }
    // Nothing to read and nothing to write.
    if (empty) return const SizedBox.shrink();
    return InputDecorator(
      decoration: InputDecoration(
        labelText: l.taskDescriptionLabel,
        border: const OutlineInputBorder(),
        // The text begins where the title above does.
        contentPadding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: NoteMarkdown(
              content: stored,
              canCheck: canCheck,
              canCheckDeep: canCheckDeep,
              onCheck: onCheck,
              open: open,
              inset: 0,
            ),
          ),
          if (editable)
            IconButton(
              tooltip: l.taskDescriptionEdit,
              icon: const Icon(Icons.edit_outlined),
              visualDensity: VisualDensity.compact,
              onPressed: onWrite,
            )
          else
            const SizedBox(width: 8),
        ],
      ),
    );
  }
}
