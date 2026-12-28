import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/notes/note_format.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

/// The words that stand in for text nobody marked, in the language of the
/// app.
NoteFormatWords noteFormatWords(AppLocalizations l) => NoteFormatWords(
  text: l.noteFormatWordText,
  code: l.noteFormatWordCode,
  linkText: l.noteFormatWordLinkText,
  url: l.noteFormatWordUrl,
);

/// Puts the marks of [format] into the text of [controller], as the web app
/// does, around what is marked there or at the cursor.
void applyNoteFormat(
  TextEditingController controller,
  NoteFormat format,
  NoteFormatWords words,
) {
  final value = controller.value;
  final edit = formatNoteText(
    value.text,
    value.selection.start,
    value.selection.end,
    format,
    words,
  );
  controller.value = TextEditingValue(
    text: edit.text,
    selection: TextSelection(baseOffset: edit.start, extentOffset: edit.end),
  );
}

/// What everybody brings along from a word processor: Ctrl or Cmd with B,
/// I and U, for a `CallbackShortcuts` around the text field.
Map<ShortcutActivator, VoidCallback> noteFormatShortcuts(
  ValueChanged<NoteFormat> onFormat,
) => {
  for (final (key, format) in const [
    (LogicalKeyboardKey.keyB, NoteFormat.bold),
    (LogicalKeyboardKey.keyI, NoteFormat.italic),
    (LogicalKeyboardKey.keyU, NoteFormat.underline),
  ]) ...{
    SingleActivator(key, control: true): () => onFormat(format),
    SingleActivator(key, meta: true): () => onFormat(format),
  },
};

/// The bar where a form shows it: at the lower edge, so above the keyboard.
/// Over the text the menu of a selection would lie on it. [focusNode] tells
/// the form when a keyboard moved the focus onto one of the buttons.
class NoteFormatDock extends StatelessWidget {
  const NoteFormatDock({
    super.key,
    required this.focusNode,
    required this.onFormat,
  });

  final FocusNode focusNode;
  final ValueChanged<NoteFormat> onFormat;

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: focusNode,
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainer,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: NoteFormatBar(onFormat: onFormat),
          ),
        ),
      ),
    );
  }
}

/// The bar above the text of a note: one button per mark of the Markdown
/// the app shows, in the order of the web app, in one line that scrolls
/// sideways. It does not know the text field; [onFormat] does the work.
class NoteFormatBar extends StatelessWidget {
  const NoteFormatBar({super.key, required this.onFormat});

  final ValueChanged<NoteFormat> onFormat;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    Widget button(NoteFormat format, IconData icon, String name) => IconButton(
      tooltip: name,
      icon: Icon(icon),
      visualDensity: VisualDensity.compact,
      onPressed: () => onFormat(format),
    );
    const gap = SizedBox(height: 24, child: VerticalDivider(width: 16));
    return Semantics(
      container: true,
      label: l.noteFormatBar,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            button(NoteFormat.bold, Icons.format_bold, l.noteFormatBold),
            button(NoteFormat.italic, Icons.format_italic, l.noteFormatItalic),
            button(
              NoteFormat.underline,
              Icons.format_underlined,
              l.noteFormatUnderline,
            ),
            button(
              NoteFormat.strikethrough,
              Icons.format_strikethrough,
              l.noteFormatStrikethrough,
            ),
            gap,
            button(NoteFormat.heading, Icons.title, l.noteFormatHeading),
            button(
              NoteFormat.list,
              Icons.format_list_bulleted,
              l.noteFormatList,
            ),
            button(
              NoteFormat.orderedList,
              Icons.format_list_numbered,
              l.noteFormatOrderedList,
            ),
            button(
              NoteFormat.checklist,
              Icons.checklist,
              l.noteFormatChecklist,
            ),
            gap,
            button(NoteFormat.link, Icons.link, l.noteFormatLink),
            button(NoteFormat.code, Icons.code, l.noteFormatCode),
            button(NoteFormat.quote, Icons.format_quote, l.noteFormatQuote),
            button(
              NoteFormat.divider,
              Icons.horizontal_rule,
              l.noteFormatDivider,
            ),
          ],
        ),
      ),
    );
  }
}
