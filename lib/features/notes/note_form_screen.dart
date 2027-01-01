import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/widgets/failure_to_top.dart';
import '../../core/notes/note_failure.dart';
import '../../core/notes/note_format.dart';
import '../../core/notes/notes.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import 'note_category_picker.dart';
import 'note_format_bar.dart';
import 'notes_providers.dart';

/// Files a new note, or changes the one named [noteId].
class NoteFormScreen extends ConsumerStatefulWidget {
  const NoteFormScreen({super.key, this.noteId});

  final int? noteId;

  @override
  ConsumerState<NoteFormScreen> createState() => _NoteFormScreenState();
}

class _NoteFormScreenState extends ConsumerState<NoteFormScreen> {
  /// The note as it was when the form opened; what is read later does not
  /// write over what the person is typing.
  Note? _note;
  bool _looked = false;

  // Names one try to file a note: the same draft sent again is filed once.
  String _key = const Uuid().v4();
  String? _sent;

  Future<NoteFailure?> _save(NoteDraft draft) async {
    final writer = ref.read(noteWriterProvider);
    if (writer == null) return NoteFailure.signedOut;
    final note = _note;
    if (note != null) {
      final rights = ref.read(noteRightsProvider(note));
      return writer.update(
        note,
        draft,
        setPrivate: rights.canSetPrivate,
        setLock: rights.canSetLock,
      );
    }
    final print = [
      draft.title.trim(),
      draft.content.trim(),
      draft.color,
      draft.private,
      draft.locked,
      ...(draft.categoryIds.toList()..sort()),
    ].join('\u0000');
    if (_sent != null && _sent != print) _key = const Uuid().v4();
    _sent = print;
    return writer.create(draft, key: _key);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final id = widget.noteId;
    if (id != null && !_looked) {
      final notes = ref.watch(notesProvider);
      if (notes == null) {
        return Scaffold(
          appBar: AppBar(title: Text(l.noteEdit)),
          body: const Center(child: CircularProgressIndicator()),
        );
      }
      _looked = true;
      for (final held in notes) {
        if (held.id == id) _note = held;
      }
    }
    final note = _note;
    if (id != null && note == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l.noteEdit)),
        body: EmptyState(
          icon: Icons.sticky_note_2_outlined,
          title: l.noteFailGone,
        ),
      );
    }
    return NoteForm(
      title: note == null ? l.noteNew : l.noteEdit,
      initial: note == null
          ? NoteDraft(color: noteColors.first)
          : NoteDraft.of(note),
      canSetPrivate:
          note == null || ref.watch(noteRightsProvider(note)).canSetPrivate,
      canSetLock:
          note == null || ref.watch(noteRightsProvider(note)).canSetLock,
      categories: ref.watch(noteCategoriesProvider) ?? const [],
      onNewCategory: () => openNoteCategorySheet(context, ref),
      onSave: _save,
      onSaved: () {
        if (context.canPop()) context.pop();
      },
    );
  }
}

/// The form of a note: title, text, colour, who sees it and whether others
/// may change it.
class NoteForm extends StatefulWidget {
  const NoteForm({
    super.key,
    required this.title,
    required this.initial,
    required this.canSetPrivate,
    required this.canSetLock,
    this.categories = const [],
    this.onNewCategory,
    required this.onSave,
    required this.onSaved,
  });

  final String title;
  final NoteDraft initial;

  /// Whether the account decides who sees the note.
  final bool canSetPrivate;

  /// Whether the account decides if others may change the note.
  final bool canSetLock;

  /// The categories the account sees, to sort the note into.
  final List<NoteCategory> categories;

  /// Files a new category and answers it; `null` where none is offered.
  final Future<NoteCategory?> Function()? onNewCategory;

  /// Sends the draft; `null` when it went through.
  final Future<NoteFailure?> Function(NoteDraft draft) onSave;
  final VoidCallback onSaved;

  @override
  State<NoteForm> createState() => _NoteFormState();
}

class _NoteFormState extends State<NoteForm> {
  late final _title = TextEditingController(text: widget.initial.title);
  late final _content = TextEditingController(text: widget.initial.content);
  late final _contentFocus = FocusNode()..addListener(_showBar);

  // Tells when a keyboard moved the focus onto a button of the bar.
  late final _barFocus = FocusNode(canRequestFocus: false, skipTraversal: true)
    ..addListener(_showBar);

  /// The bar that writes the marks stands at the lower edge, above the
  /// keyboard, as long as the cursor is in the text.
  bool _barShown = false;
  late String? _color = widget.initial.color;
  late bool _private = widget.initial.private;
  late bool _locked = widget.initial.locked;
  late Set<int> _categoryIds = widget.initial.categoryIds;
  bool _saving = false;
  bool _closing = false;
  bool _showFault = false;
  NoteFailure? _failure;

  NoteDraft get _draft => NoteDraft(
    title: _title.text,
    content: _content.text,
    color: _color,
    private: _private,
    locked: _locked,
    categoryIds: _categoryIds,
  );

  bool get _dirty =>
      _title.text != widget.initial.title ||
      _content.text != widget.initial.content ||
      _color != widget.initial.color ||
      _private != widget.initial.private ||
      _locked != widget.initial.locked ||
      _categoryIds.length != widget.initial.categoryIds.length ||
      !_categoryIds.containsAll(widget.initial.categoryIds);

  Future<void> _newCategory() async {
    final filed = await widget.onNewCategory?.call();
    if (filed == null || !mounted) return;
    setState(() => _categoryIds = {..._categoryIds, filed.id});
  }

  void _showBar() {
    final show = _contentFocus.hasFocus || _barFocus.hasFocus;
    if (show != _barShown) setState(() => _barShown = show);
  }

  /// Puts the marks of [format] into the text, as the web app does, and
  /// leaves the cursor in the field.
  void _format(NoteFormat format) {
    setState(
      () => applyNoteFormat(_content, format, noteFormatWords(context.l10n)),
    );
    _contentFocus.requestFocus();
  }

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    _contentFocus.dispose();
    _barFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final draft = _draft;
    if (draft.fault != null) {
      setState(() => _showFault = true);
      return;
    }
    setState(() {
      _saving = true;
      _failure = null;
    });
    final failure = await widget.onSave(draft);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _failure = failure;
      _closing = failure == null;
    });
    if (failure == null) widget.onSaved();
  }

  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (!sure || !mounted) return;
    setState(() => _closing = true);
    widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return FormGuard(
      canPop: _closing || !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          actions: [
            if (_saving)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              TextButton(onPressed: _save, child: Text(l.save)),
          ],
        ),
        body: AbsorbPointer(
          absorbing: _saving,
          child: Column(
            children: [
              Expanded(child: _fields(context)),
              // Below the fields, so above the keyboard: over the text
              // the menu of a selection would lie on it.
              if (_barShown)
                NoteFormatDock(focusNode: _barFocus, onFormat: _format),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fields(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fault = _showFault ? _draft.fault : null;
    final failure = _failure;
    // A colour the web app does not offer stays on offer for this note.
    final colors = [
      ...noteColors,
      if (_color case final own? when !noteColors.contains(own)) own,
    ];
    return FailureToTop(
      failure: failure,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (failure != null)
            Card(
              color: scheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  noteFailureText(l, failure),
                  style: TextStyle(color: scheme.onErrorContainer),
                ),
              ),
            ),
          TextField(
            controller: _title,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            inputFormatters: [LengthLimitingTextInputFormatter(noteTitleMax)],
            decoration: InputDecoration(
              labelText: l.noteTitleLabel,
              errorText: fault == NoteDraftFault.titleTooLong
                  ? l.noteTitleTooLong
                  : null,
            ),
          ),
          const SizedBox(height: 12),
          // What everybody brings along from a word processor.
          CallbackShortcuts(
            bindings: noteFormatShortcuts(_format),
            child: TextField(
              controller: _content,
              focusNode: _contentFocus,
              onChanged: (_) => setState(() {}),
              textCapitalization: TextCapitalization.sentences,
              keyboardType: TextInputType.multiline,
              minLines: 6,
              maxLines: null,
              maxLength: noteContentMax,
              decoration: InputDecoration(
                labelText: l.noteContentLabel,
                alignLabelWithHint: true,
                helperText: l.noteContentHint,
                helperMaxLines: 2,
                errorText: switch (fault) {
                  NoteDraftFault.empty => l.noteContentMissing,
                  NoteDraftFault.tooLong => l.noteContentTooLong,
                  _ => null,
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(l.noteColorLabel, style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final color in colors)
                Semantics(
                  label: '${l.noteColorLabel} ${colors.indexOf(color) + 1}',
                  selected: color == _color,
                  button: true,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => _color = color),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: parseHexColor(color),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: color == _color
                              ? scheme.primary
                              : scheme.outlineVariant,
                          width: color == _color ? 3 : 1,
                        ),
                      ),
                      child: color == _color
                          ? const Icon(
                              Icons.check,
                              size: 20,
                              color: Colors.black87,
                            )
                          : null,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(l.noteCategories, style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          NoteCategoryPicker(
            categories: widget.categories,
            chosen: _categoryIds,
            onChanged: (chosen) => setState(() => _categoryIds = chosen),
            onNew: widget.onNewCategory == null ? null : _newCategory,
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.notePrivateLabel),
            subtitle: Text(l.notePrivateHint),
            value: _private,
            onChanged: widget.canSetPrivate
                ? (value) => setState(() => _private = value)
                : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.noteLockLabel),
            subtitle: Text(l.noteLockHint),
            value: _locked,
            onChanged: widget.canSetLock
                ? (value) => setState(() => _locked = value)
                : null,
          ),
        ],
      ),
    );
  }
}
