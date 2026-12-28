import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/notes/note_failure.dart';
import '../../core/notes/notes.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'notes_providers.dart';

/// The sign of a category: a house for one of the household, a person for
/// a personal one.
IconData noteCategoryIcon(NoteCategory category) =>
    category.household ? Icons.home_outlined : Icons.person_outline;

/// A category as it is read out: its name and whose it is.
String noteCategorySpoken(AppLocalizations l, NoteCategory category) =>
    l.noteCategoryScoped(
      category.name,
      category.household ? l.noteCategoryHousehold : l.noteCategoryPersonal,
    );

/// The categories the account sees, each to choose and to let go, and the
/// way to a new one.
class NoteCategoryPicker extends StatelessWidget {
  const NoteCategoryPicker({
    super.key,
    required this.categories,
    required this.chosen,
    required this.onChanged,
    this.onNew,
  });

  final List<NoteCategory> categories;
  final Set<int> chosen;
  final ValueChanged<Set<int>> onChanged;

  /// Opens the sheet for a new category; `null` where none is offered.
  final VoidCallback? onNew;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final onNew = this.onNew;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (categories.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              l.noteCategoriesEmpty,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final category in categories)
              FilterChip(
                avatar: Icon(noteCategoryIcon(category), size: 18),
                label: Text(
                  category.name,
                  semanticsLabel: noteCategorySpoken(l, category),
                ),
                selected: chosen.contains(category.id),
                onSelected: (on) => onChanged(
                  on
                      ? {...chosen, category.id}
                      : ({...chosen}..remove(category.id)),
                ),
              ),
            if (onNew != null)
              ActionChip(
                avatar: const Icon(Icons.add, size: 18),
                label: Text(l.noteCategoryNew),
                onPressed: onNew,
              ),
          ],
        ),
      ],
    );
  }
}

/// The name of one category, to file it or to rename it, for a new one
/// also whose it is, and the way to delete it.
class NoteCategorySheet extends StatefulWidget {
  const NoteCategorySheet({
    super.key,
    required this.category,
    required this.canChooseHousehold,
    required this.onSave,
    this.onDelete,
  });

  /// The category to change; `null` for a new one.
  final NoteCategory? category;

  /// Whether a new category may be one of the household.
  final bool canChooseHousehold;

  /// Sends the name and, for a new one, whether it is the household's.
  /// Answers `null` when it went through.
  final Future<NoteFailure?> Function(String name, bool household) onSave;
  final Future<NoteFailure?> Function()? onDelete;

  @override
  State<NoteCategorySheet> createState() => _NoteCategorySheetState();
}

class _NoteCategorySheetState extends State<NoteCategorySheet> {
  late final _name = TextEditingController(text: widget.category?.name ?? '');
  late bool _household = widget.category?.household ?? false;
  bool _busy = false;
  bool _nameMissing = false;
  NoteFailure? _failure;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _run(Future<NoteFailure?> Function() change) async {
    setState(() {
      _busy = true;
      _failure = null;
    });
    final failure = await change();
    if (!mounted) return;
    // A category that is gone has nothing left to change here.
    if (failure == null || failure == NoteFailure.categoryGone) {
      final messenger = ScaffoldMessenger.of(context);
      final l = context.l10n;
      Navigator.of(context).pop();
      if (failure != null) {
        messenger
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(noteFailureText(l, failure))));
      }
      return;
    }
    setState(() {
      _busy = false;
      _failure = failure;
    });
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameMissing = true);
      return;
    }
    // Nothing is sent where the name stays.
    if (widget.category?.name == name) {
      Navigator.of(context).pop();
      return;
    }
    await _run(() => widget.onSave(name, _household));
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final category = widget.category;
    final delete = widget.onDelete;
    if (category == null || delete == null) return;
    final sure = await confirmAction(
      context,
      title: l.noteCategoryDeleteTitle(category.name),
      detail: l.noteCategoryDeleteBody,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _run(delete);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final failure = _failure;
    final taken = failure == NoteFailure.nameTaken;
    final isNew = widget.category == null;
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
            Text(
              isNew ? l.noteCategoryNew : l.noteCategoryEdit,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              autofocus: isNew,
              onChanged: (_) => setState(() => _nameMissing = false),
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [
                LengthLimitingTextInputFormatter(noteCategoryNameMax),
              ],
              decoration: InputDecoration(
                labelText: l.noteCategoryName,
                errorText: _nameMissing
                    ? l.noteCategoryNameMissing
                    : taken
                    ? l.noteFailNameTaken
                    : null,
              ),
            ),
            if (isNew && widget.canChooseHousehold) ...[
              const SizedBox(height: 16),
              Text(l.noteCategoryScope, style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.person_outline),
                    label: Text(l.noteCategoryPersonal),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.home_outlined),
                    label: Text(l.noteCategoryHousehold),
                  ),
                ],
                selected: {_household},
                onSelectionChanged: (chosen) =>
                    setState(() => _household = chosen.first),
              ),
              const SizedBox(height: 8),
              Text(
                l.noteCategoryScopeHelp,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (failure != null && !taken) ...[
              const SizedBox(height: 12),
              Text(
                noteFailureText(l, failure),
                style: TextStyle(color: scheme.error),
              ),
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

/// Opens the sheet for a new category, or for [category]. Answers the
/// category the server filed, `null` for everything else.
Future<NoteCategory?> openNoteCategorySheet(
  BuildContext context,
  WidgetRef ref, {
  NoteCategory? category,
}) async {
  // Names one try to file a category: the same one sent again is filed
  // once.
  var key = const Uuid().v4();
  String? sent;
  NoteCategory? filed;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => NoteCategorySheet(
      category: category,
      canChooseHousehold: ref.read(noteHouseholdCategoriesProvider),
      onSave: (name, household) async {
        final writer = ref.read(noteWriterProvider);
        if (writer == null) return NoteFailure.signedOut;
        if (category != null) return writer.renameCategory(category, name);
        final print = '$name\u0000$household';
        if (sent != null && sent != print) key = const Uuid().v4();
        sent = print;
        final result = await writer.createCategory(
          name,
          household: household,
          key: key,
        );
        filed = result.category;
        return result.failure;
      },
      onDelete: category == null
          ? null
          : () async {
              final writer = ref.read(noteWriterProvider);
              return writer == null
                  ? NoteFailure.signedOut
                  : writer.deleteCategory(category);
            },
    ),
  );
  return filed;
}

/// The categories of one note to choose, with the button that sends the
/// choice: for a note the account may sort but not change.
class NoteCategoriesChoice extends StatefulWidget {
  const NoteCategoriesChoice({
    super.key,
    required this.categories,
    required this.initial,
    required this.onSave,
    this.onNew,
  });

  final List<NoteCategory> categories;

  /// What the note carries now.
  final Set<int> initial;

  /// Sends the whole choice; `null` when it went through.
  final Future<NoteFailure?> Function(Set<int> chosen) onSave;

  /// Files a new category and answers it; `null` where none is offered.
  final Future<NoteCategory?> Function()? onNew;

  @override
  State<NoteCategoriesChoice> createState() => _NoteCategoriesChoiceState();
}

class _NoteCategoriesChoiceState extends State<NoteCategoriesChoice> {
  late Set<int> _chosen = widget.initial;
  bool _busy = false;
  NoteFailure? _failure;

  Future<void> _new() async {
    final filed = await widget.onNew?.call();
    if (filed == null || !mounted) return;
    setState(() => _chosen = {..._chosen, filed.id});
  }

  Future<void> _save() async {
    final unchanged =
        _chosen.length == widget.initial.length &&
        _chosen.containsAll(widget.initial);
    if (unchanged) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = true;
      _failure = null;
    });
    final failure = await widget.onSave(_chosen);
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _failure = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final failure = _failure;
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
            Text(l.noteCategories, style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            NoteCategoryPicker(
              categories: widget.categories,
              chosen: _chosen,
              onChanged: (chosen) => setState(() => _chosen = chosen),
              onNew: widget.onNew == null ? null : _new,
            ),
            if (failure != null) ...[
              const SizedBox(height: 12),
              Text(
                noteFailureText(l, failure),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: _busy
                  ? const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 20),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : FilledButton(onPressed: _save, child: Text(l.save)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the sheet that sorts [note] into categories.
Future<void> openNoteCategoriesSheet(
  BuildContext context,
  WidgetRef ref,
  Note note,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => Consumer(
    builder: (context, ref, _) => NoteCategoriesChoice(
      categories: ref.watch(noteCategoriesProvider) ?? const [],
      initial: note.categoryIds,
      onSave: (chosen) async {
        final writer = ref.read(noteWriterProvider);
        return writer == null
            ? NoteFailure.signedOut
            : writer.categorize(note, chosen);
      },
      onNew: () => openNoteCategorySheet(context, ref),
    ),
  ),
);
