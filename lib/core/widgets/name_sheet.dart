import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import 'color_dots.dart';
import 'common.dart';

/// What the server refused, as the sheet says it: [taken] puts [text] under
/// the field, as the name is the problem.
typedef NameSheetRefusal = ({String text, bool taken});

/// The name of a group (a place, a category) to file it or to change it,
/// and the way to delete it.
class NameSheet extends StatefulWidget {
  const NameSheet({
    super.key,
    required this.title,
    this.name = '',
    required this.onSave,
    this.onDelete,
    this.deleteTitle = '',
    this.deleteBody,
    this.confirmDelete,
    this.askBeforeRename = false,
    this.fixedNote,
    this.maxLength = 100,
    this.colors = const [],
    this.color,
    this.onColor,
    this.colorLabel = '',
    this.renameTitle,
    this.extra,
    this.extraChanged,
  });

  final String title;

  /// The name as the app shows it; empty for something new.
  final String name;

  /// Sends the name; answers `null` when it went through. [key] names the
  /// try to file something new: it stays the same while the same name is
  /// sent, so that a try sent again is filed once.
  final Future<NameSheetRefusal?> Function(String name, String key) onSave;

  /// Deletes it; `null` where that is not offered.
  final Future<NameSheetRefusal?> Function()? onDelete;

  /// What the app asks before it deletes, and what it says will follow.
  final String deleteTitle;
  final String? deleteBody;

  /// Asks in its own way before deleting, in place of the plain question;
  /// `false` where the person gave up.
  final Future<bool> Function(BuildContext context)? confirmDelete;

  /// A built-in category: another name is one the app no longer
  /// translates, for good.
  final bool askBeforeRename;

  /// Where set, the name cannot change: the sheet shows it with this note
  /// and offers only to delete.
  final String? fixedNote;

  final int maxLength;

  /// Where not empty, the tones to choose one from under the name, [color]
  /// chosen at first; [onColor] hears each choice. Another tone alone is a
  /// change to save.
  final List<String> colors;
  final String? color;
  final ValueChanged<String>? onColor;

  /// What stands over the tones.
  final String colorLabel;

  /// What [askBeforeRename] asks, where it is not a category.
  final String? renameTitle;

  /// More to choose, under the tones; [extraChanged] says whether it is a
  /// change to save.
  final Widget? extra;
  final bool Function()? extraChanged;

  @override
  State<NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<NameSheet> {
  late final _name = TextEditingController(text: widget.name);
  bool _busy = false;
  bool _nameMissing = false;
  NameSheetRefusal? _refusal;
  late String? _color = widget.color;

  /// Names the try, and the name it was last sent with.
  String _key = const Uuid().v4();
  String? _sent;

  bool get _isNew => widget.name.isEmpty;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _run(Future<NameSheetRefusal?> Function() change) async {
    setState(() {
      _busy = true;
      _refusal = null;
    });
    final refusal = await change();
    if (!mounted) return;
    if (refusal == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _refusal = refusal;
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    final l = context.l10n;
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameMissing = true);
      return;
    }
    final renamed = name != widget.name;
    if (!_isNew &&
        !renamed &&
        _color == widget.color &&
        !(widget.extraChanged?.call() ?? false)) {
      Navigator.of(context).pop();
      return;
    }
    if (widget.askBeforeRename && renamed) {
      final sure = await confirmAction(
        context,
        title: widget.renameTitle ?? l.contactCategoryRenameTitle,
        detail: l.contactCategoryRenameBody,
        confirm: l.rename,
      );
      if (!sure || !mounted) return;
    }
    if (_sent != null && _sent != name) _key = const Uuid().v4();
    _sent = name;
    await _run(() => widget.onSave(name, _key));
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final ask = widget.confirmDelete;
    final sure = ask != null
        ? await ask(context)
        : await confirmAction(
            context,
            title: widget.deleteTitle,
            detail: widget.deleteBody,
            confirm: l.delete,
            destructive: true,
          );
    final delete = widget.onDelete;
    if (!sure || !mounted || delete == null) return;
    await _run(delete);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final refusal = _refusal;
    final taken = refusal?.taken ?? false;
    final fixed = widget.fixedNote;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: AbsorbPointer(
        absorbing: _busy,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            if (fixed != null) ...[
              Text(widget.name, style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(
                fixed,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ] else
              TextField(
                controller: _name,
                autofocus: _isNew,
                readOnly: _busy,
                onChanged: (_) => setState(() {
                  _nameMissing = false;
                  if (taken) _refusal = null;
                }),
                onSubmitted: (_) => _save(),
                textInputAction: TextInputAction.done,
                textCapitalization: TextCapitalization.sentences,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(widget.maxLength),
                ],
                decoration: InputDecoration(
                  labelText: l.contactCategoryName,
                  errorText: _nameMissing
                      ? l.contactCategoryNameMissing
                      : taken
                      ? refusal?.text
                      : null,
                ),
              ),
            if (widget.colors.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(widget.colorLabel, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 8),
              ColorDots(
                tones: widget.colors,
                chosen: _color ?? '',
                label: widget.colorLabel,
                onChosen: (tone) {
                  setState(() => _color = tone);
                  widget.onColor?.call(tone);
                },
              ),
            ],
            if (widget.extra case final extra?) ...[
              const SizedBox(height: 16),
              extra,
            ],
            if (refusal != null && !taken) ...[
              const SizedBox(height: 12),
              Text(refusal.text, style: TextStyle(color: scheme.error)),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                if (widget.onDelete != null)
                  TextButton(
                    onPressed: _delete,
                    style: TextButton.styleFrom(foregroundColor: scheme.error),
                    child: Text(l.delete),
                  ),
                const Spacer(),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else if (fixed != null)
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      MaterialLocalizations.of(context).closeButtonLabel,
                    ),
                  )
                else
                  FilledButton(onPressed: _save, child: Text(l.save)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
