import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/server_since.dart';
import '../../core/widgets/pull_to_sync.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/notes/note_failure.dart';
import '../../core/notes/notes.dart';
import '../../core/widgets/common.dart';
import '../../core/places/place.dart';
import 'note_category_picker.dart';
import 'note_markdown_view.dart';
import 'notes_providers.dart';
import 'notes_screen.dart';
import '../../core/look/clock.dart';

/// One note: its text, the entries of its checklist to tick, and what the
/// account may do with it.
class NoteScreen extends ConsumerStatefulWidget {
  const NoteScreen({super.key, required this.noteId});

  final int noteId;

  @override
  ConsumerState<NoteScreen> createState() => _NoteScreenState();
}

class _NoteScreenState extends ConsumerState<NoteScreen> {
  bool _busy = false;

  /// Runs one change and says why where it did not go through.
  Future<void> _run(Future<NoteFailure?> Function() change) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    setState(() => _busy = true);
    final failure = await change();
    if (mounted) setState(() => _busy = false);
    if (failure == null) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(noteFailureText(l, failure))));
  }

  Future<void> _delete(Note note) async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.noteDeleteTitle,
      detail: l.noteDeleteBody,
      confirm: l.delete,
      destructive: true,
    );
    final writer = ref.read(noteWriterProvider);
    if (!sure || writer == null) return;
    await _run(() => writer.delete(note));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final notes = ref.watch(notesProvider);
    final session = ref.watch(authProvider).value;
    Note? note;
    for (final held in notes ?? const <Note>[]) {
      if (held.id == widget.noteId) note = held;
    }

    // The note is gone, deleted here or elsewhere: the page closes.
    ref.listen(notesProvider, (previous, next) {
      if (next == null || next.any((n) => n.id == widget.noteId)) return;
      if (context.canPop()) context.pop();
    });

    if (note == null || session == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l.moduleNotes)),
        body: notes == null
            ? const Center(child: CircularProgressIndicator())
            : EmptyState(
                icon: Icons.sticky_note_2_outlined,
                title: l.noteFailGone,
              ),
      );
    }
    final shown = note;
    final rights = ref.watch(noteRightsProvider(shown));
    final writer = ref.watch(noteWriterProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.moduleNotes),
        actions: [
          if (rights.canEdit && writer != null) ...[
            IconButton(
              tooltip: shown.pinned ? l.noteUnpin : l.notePin,
              icon: Icon(
                shown.pinned ? Icons.push_pin : Icons.push_pin_outlined,
              ),
              onPressed: _busy
                  ? null
                  : () => _run(() => writer.togglePin(shown)),
            ),
            IconButton(
              tooltip: l.noteEdit,
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => context.push('/more/notes/${shown.id}/edit'),
            ),
          ] else if (rights.canCategorize && writer != null)
            // The form is closed to this account; sorting the note is not.
            IconButton(
              tooltip: l.noteCategoriesAssign,
              icon: const Icon(Icons.label_outline),
              onPressed: () => openNoteCategoriesSheet(context, ref, shown),
            ),
          if (rights.canEdit && writer != null)
            PopupMenuButton<String>(
              tooltip: l.more,
              onSelected: (_) => _delete(shown),
              itemBuilder: (context) => [
                PopupMenuItem(value: 'delete', child: Text(l.delete)),
              ],
            ),
        ],
      ),
      body: PullToSync(
        child: NoteView(
          note: shown,
          foreign: shown.createdBy != session.account.user.id,
          canCheck: rights.canCheck && writer != null && !_busy,
          canCheckDeep:
              hasDeepChecklistLine(shown.content) &&
              (ref.watch(serverSinceProvider((2, 104))).value ?? false),
          onCheck: (line, checked) =>
              _run(() => writer!.check(shown, line, checked)),
        ),
      ),
    );
  }
}

/// A note on its page: title, signs, the text as the web app shows it,
/// who wrote it and its categories.
class NoteView extends StatelessWidget {
  const NoteView({
    super.key,
    required this.note,
    required this.foreign,
    required this.canCheck,
    this.canCheckDeep = true,
    required this.onCheck,
    this.open = openNoteLink,
  });

  final Note note;

  /// Somebody else wrote it.
  final bool foreign;
  final bool canCheck;

  /// Also the entries further in, which only a newer server ticks.
  final bool canCheckDeep;
  final void Function(NoteLine line, bool checked) onCheck;

  /// Hands the address of a link to another app; `false` where none takes
  /// it.
  final UrlOpener open;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final title = note.title;
    final creator = note.creatorName;
    final changed = note.updatedAt;
    final below = [
      if (creator != null) l.noteBy(creator),
      if (changed != null)
        l.noteChangedOn(
          dayAndClock(
            DateFormat.yMMMd(l.localeName),
            changed.toLocal(),
            l.localeName,
          ),
        ),
    ].join(' · ');
    Widget sign(IconData icon, String label) => Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: muted),
          const SizedBox(width: 4),
          Text(label, style: theme.textTheme.labelMedium),
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Card(
          color: noteTint(context, note),
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text(title, style: theme.textTheme.titleLarge),
                  ),
                if (note.pinned || note.private || note.locked)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Wrap(
                      children: [
                        if (note.pinned) sign(Icons.push_pin, l.notePinned),
                        if (note.private)
                          sign(Icons.visibility_off, l.notePrivate),
                        if (note.locked) sign(Icons.lock_outline, l.noteLocked),
                      ],
                    ),
                  ),
                NoteMarkdown(
                  content: note.content,
                  canCheck: canCheck,
                  canCheckDeep: canCheckDeep,
                  onCheck: onCheck,
                  open: open,
                ),
              ],
            ),
          ),
        ),
        if (note.locked && foreign)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
            child: Text(
              l.noteLockedHint,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          ),
        if (below.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
            child: Text(
              below,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          ),
        if (note.categories.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              children: [
                for (final category in note.categories)
                  Chip(
                    avatar: Icon(noteCategoryIcon(category), size: 18),
                    label: Text(
                      category.name,
                      semanticsLabel: noteCategorySpoken(l, category),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
