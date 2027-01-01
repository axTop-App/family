import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/notes/note_markdown.dart';
import '../../core/notes/notes.dart';
import '../../core/widgets/common.dart';
import '../../core/places/place.dart';

/// Opens the address a link of a note names outside the app.
Future<bool> openNoteLink(Uri link) =>
    launchUrl(link, mode: LaunchMode.externalApplication);

/// The text of a note as the web app shows it: headings, lists, quotes,
/// lines across and the entries of a checklist as boxes, with what is bold,
/// a link and so on inside each. A tap on a link opens it outside the app;
/// where nothing on the device takes it, a message says so.
class NoteMarkdown extends StatefulWidget {
  const NoteMarkdown({
    super.key,
    required this.content,
    required this.canCheck,
    this.canCheckDeep = true,
    required this.onCheck,
    this.open = openNoteLink,
    this.inset = 16,
  });

  final String content;
  final bool canCheck;

  /// The server also ticks the entries further in ([deepChecklistLine]).
  /// Where it does not, their box is shown but cannot be ticked.
  final bool canCheckDeep;
  final void Function(NoteLine line, bool checked) onCheck;

  /// Hands an address to another app; `false` where none takes it.
  final UrlOpener open;

  /// The room the text keeps at its sides: that of a card by default, none
  /// where a frame around it already keeps it.
  final double inset;

  @override
  State<NoteMarkdown> createState() => _NoteMarkdownState();
}

class _NoteMarkdownState extends State<NoteMarkdown> {
  /// How much further in a list stands inside another: as far as its sign
  /// takes, so that it begins where the words above it do.
  static const _step = 24.0;

  /// What listens for a tap on each link shown now.
  final _taps = <TapGestureRecognizer>[];

  void _dropTaps() {
    for (final tap in _taps) {
      tap.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _dropTaps();
    super.dispose();
  }

  Future<void> _open(Uri link) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    var opened = false;
    try {
      opened = await widget.open(link);
    } catch (_) {
      // The system answers a missing app with "no" or with an error.
    }
    if (opened) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(l.noteLinkNoApp)));
  }

  TextSpan _span(NoteSpan span, ThemeData theme) {
    final link = span.link;
    TapGestureRecognizer? tap;
    if (link != null) {
      tap = TapGestureRecognizer()..onTap = () => _open(link);
      _taps.add(tap);
    }
    final lines = [
      if (span.strike) TextDecoration.lineThrough,
      if (span.underline || link != null) TextDecoration.underline,
    ];
    return TextSpan(
      text: span.text,
      recognizer: tap,
      style: TextStyle(
        fontWeight: span.bold ? FontWeight.bold : null,
        fontStyle: span.italic ? FontStyle.italic : null,
        decoration: lines.isEmpty ? null : TextDecoration.combine(lines),
        fontFamily: span.code ? 'monospace' : null,
        backgroundColor: span.code
            ? theme.colorScheme.onSurface.withValues(alpha: 0.08)
            : null,
        color: link != null ? theme.colorScheme.primary : null,
      ),
    );
  }

  Widget _text(NoteBlock block, ThemeData theme, TextStyle? style) => Text.rich(
    TextSpan(children: [for (final span in block.spans) _span(span, theme)]),
    style: style,
  );

  /// An entry of a list: its sign in front, the text beside it.
  Widget _entry(String sign, NoteBlock block, ThemeData theme) => Padding(
    padding: EdgeInsetsDirectional.fromSTEB(
      widget.inset + block.depth * _step,
      2,
      widget.inset,
      2,
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 24),
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ExcludeSemantics(
              excluding: block.kind == NoteBlockKind.bullet,
              child: Text(sign, style: theme.textTheme.bodyLarge),
            ),
          ),
        ),
        Expanded(child: _text(block, theme, theme.textTheme.bodyLarge)),
      ],
    ),
  );

  Widget _block(NoteBlock block, ThemeData theme) {
    final muted = theme.colorScheme.onSurfaceVariant;
    switch (block.kind) {
      case NoteBlockKind.heading:
        return Padding(
          padding: EdgeInsets.fromLTRB(widget.inset, 8, widget.inset, 4),
          child: Semantics(
            header: true,
            child: _text(block, theme, switch (block.level) {
              1 => theme.textTheme.titleLarge,
              2 => theme.textTheme.titleMedium,
              _ => theme.textTheme.titleSmall,
            }),
          ),
        );
      case NoteBlockKind.paragraph:
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.inset, vertical: 4),
          child: _text(block, theme, theme.textTheme.bodyLarge),
        );
      case NoteBlockKind.quote:
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.inset, vertical: 4),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: BorderDirectional(
                start: BorderSide(color: muted, width: 3),
              ),
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 12),
              child: _text(
                block,
                theme,
                theme.textTheme.bodyLarge?.copyWith(color: muted),
              ),
            ),
          ),
        );
      case NoteBlockKind.rule:
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.inset, vertical: 8),
          child: const Divider(height: 1),
        );
      case NoteBlockKind.code:
        // The lines wrap, so that a phone shows them whole.
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.inset, vertical: 4),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                block.text,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ),
        );
      case NoteBlockKind.bullet:
        return _entry('•', block, theme);
      case NoteBlockKind.numbered:
        return _entry('${block.number}.', block, theme);
      case NoteBlockKind.check:
        final checked = block.checked ?? false;
        final side = widget.inset > 8 ? widget.inset - 8 : 0.0;
        final line = NoteLine(
          index: block.line,
          raw: block.raw,
          text: block.text,
          checked: checked,
        );
        return CheckboxListTile(
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          // The box brings room of its own around it.
          contentPadding: EdgeInsetsDirectional.only(
            start: side + block.depth * _step,
            end: side,
          ),
          value: checked,
          onChanged:
              widget.canCheck &&
                  (widget.canCheckDeep || !deepChecklistLine(block.raw))
              ? (value) => widget.onCheck(line, value ?? !checked)
              : null,
          title: _text(
            block,
            theme,
            theme.textTheme.bodyLarge?.copyWith(
              color: checked ? muted : null,
              decoration: checked ? TextDecoration.lineThrough : null,
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    _dropTaps();
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final block in noteBlocks(widget.content)) _block(block, theme),
        ],
      ),
    );
  }
}
