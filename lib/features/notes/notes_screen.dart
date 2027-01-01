import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/notes/note_markdown.dart';
import '../../core/notes/notes.dart';
import '../../core/widgets/area_scaffold.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_circle.dart';
import '../tasks/tasks_screen.dart' show initialsOf;
import 'note_category_picker.dart';
import 'notes_providers.dart';
import '../../core/widgets/search_field.dart';

/// The colour of a note laid over the surface, so that the text keeps the
/// colours of the theme in light and dark.
Color noteTint(BuildContext context, Note note) {
  final scheme = Theme.of(context).colorScheme;
  final color = parseHexColor(note.color ?? '', fallback: scheme.surface);
  return Color.alphaBlend(
    color.withValues(alpha: 0.35),
    scheme.surfaceContainerLow,
  );
}

/// The notes of the household.
class NotesScreen extends ConsumerWidget {
  const NotesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final session = ref.watch(authProvider).value;
    final canWrite = session?.canWrite(notesArea) ?? false;
    return AreaScaffold(
      module: notesArea,
      title: l.moduleNotes,
      menu: [
        if (canWrite)
          (
            label: l.noteCategories,
            onTap: () => context.push('/more/notes/categories'),
          ),
      ],
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/more/notes/new'),
              icon: const Icon(Icons.add),
              label: Text(l.noteNew),
            )
          : null,
      builder: (context) => NotesList(
        notes: ref.watch(notesProvider) ?? const [],
        categories: ref.watch(noteCategoriesProvider) ?? const [],
        userId: session?.account.user.id,
        canWrite: canWrite,
        onOpen: (note) => context.push('/more/notes/${note.id}'),
      ),
    );
  }
}

/// The content of the page: a search, the categories to filter by and the
/// notes as cards.
class NotesList extends StatefulWidget {
  const NotesList({
    super.key,
    required this.notes,
    this.categories = const [],
    required this.userId,
    required this.canWrite,
    required this.onOpen,
  });

  final List<Note> notes;

  /// The categories the account sees. The list offers those a note
  /// carries.
  final List<NoteCategory> categories;

  /// The signed-in person, whose notes need no name on them.
  final int? userId;
  final bool canWrite;
  final void Function(Note note) onOpen;

  @override
  State<NotesList> createState() => _NotesListState();
}

class _NotesListState extends State<NotesList> {
  final _search = TextEditingController();

  /// The categories a note must carry to be shown, all of them.
  Set<int> _chosen = const {};

  /// Whose notes are shown; everybody's where nobody is chosen.
  Object? _creator;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    if (widget.notes.isEmpty) {
      return ScrollableFill(
        child: EmptyState(
          icon: Icons.sticky_note_2_outlined,
          title: l.notesEmptyTitle,
          description: widget.canWrite ? l.notesEmptyBody : null,
        ),
      );
    }
    // A category that is gone no longer filters.
    final chosen = _chosen.intersection({
      for (final category in widget.categories) category.id,
    });
    final offered = filterCategories(widget.categories, widget.notes, chosen);
    // The writers are on offer where there is more than one; one who has
    // no note left no longer filters.
    final creators = noteCreators(widget.notes);
    final creator =
        creators.length > 1 && creators.any((c) => c.key == _creator)
        ? _creator
        : null;
    final found = searchNotes(
      notesWithCategories(notesByCreator(widget.notes, creator), chosen),
      _search.text,
    );
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      // Room for the button over the last card.
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          textInputAction: TextInputAction.search,
          decoration: searchDecoration(
            context,
            hint: l.notesSearch,
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: MaterialLocalizations.of(context)
                        .deleteButtonTooltip,
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(_search.clear),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        if (creators.length > 1)
          Semantics(
            container: true,
            label: l.notesFilterCreator,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 4),
              // One line that scrolls: many people must not push the
              // notes down the page.
              child: SingleChildScrollView(
                key: const ValueKey('notes creators'),
                scrollDirection: Axis.horizontal,
                child: Row(
                  spacing: 8,
                  children: [
                    for (final person in creators)
                      FilterChip(
                        // The initials only draw the person; read out is
                        // the name.
                        avatar: ExcludeSemantics(
                          child: MemberCircle(
                            id: switch (person.key) {
                              final int id => id,
                              _ => null,
                            },
                            color: parseHexColor(person.color ?? ''),
                            child: Text(
                              initialsOf(person.name),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        showCheckmark: false,
                        label: Text(person.name),
                        selected: creator == person.key,
                        onSelected: (on) =>
                            setState(() => _creator = on ? person.key : null),
                      ),
                  ],
                ),
              ),
            ),
          ),
        if (offered.isNotEmpty)
          Semantics(
            container: true,
            label: l.noteCategoriesFilter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final category in offered)
                    FilterChip(
                      avatar: Icon(noteCategoryIcon(category), size: 18),
                      label: Text(
                        category.name,
                        semanticsLabel: noteCategorySpoken(l, category),
                      ),
                      selected: chosen.contains(category.id),
                      onSelected: (on) => setState(
                        () => _chosen = on
                            ? {...chosen, category.id}
                            : ({...chosen}..remove(category.id)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (found.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 32),
            child: EmptyState(
              icon: Icons.search_off,
              title: l.notesNothingFound,
            ),
          ),
        for (final note in found)
          _NoteCard(
            note: note,
            foreign: note.createdBy != widget.userId,
            onTap: () => widget.onOpen(note),
          ),
      ],
    );
  }
}

/// What a card shows of the text: the first lines that say something,
/// without the marks of headings, bold and the like; an entry of a list
/// with its dot or number, one of a checklist with its box, and what stands
/// inside another list set in. A line across is left out.
String notePreview(String content, {int lines = 6}) => noteBlocks(content)
    .expand(
      (block) => switch (block.kind) {
        NoteBlockKind.rule => const <String>[],
        NoteBlockKind.bullet => ['${_inside(block)}• ${block.plain.trim()}'],
        NoteBlockKind.numbered => [
          '${_inside(block)}${block.number}. ${block.plain.trim()}',
        ],
        NoteBlockKind.check => [
          '${_inside(block)}${block.checked == true ? '☑' : '☐'} ${block.plain.trim()}',
        ],
        _ => block.plain.split('\n').map((line) => line.trim()),
      },
    )
    .where((line) => line.isNotEmpty)
    .take(lines)
    .join('\n');

/// The room in front of an entry inside another list.
String _inside(NoteBlock entry) => '\u2003' * entry.depth;

class _NoteCard extends StatelessWidget {
  const _NoteCard({
    required this.note,
    required this.foreign,
    required this.onTap,
  });

  final Note note;
  final bool foreign;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final title = note.title;
    final creator = note.creatorName;
    final below = [
      if (foreign && creator != null) l.noteBy(creator),
      for (final category in note.categories) category.name,
    ].join(' · ');
    Widget sign(IconData icon, String label) => Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Icon(icon, size: 18, color: muted, semanticLabel: label),
    );
    return Card(
      color: noteTint(context, note),
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: title == null
                        ? const SizedBox.shrink()
                        : Text(
                            title,
                            style: theme.textTheme.titleMedium,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                  ),
                  if (note.pinned) sign(Icons.push_pin, l.notePinned),
                  if (note.private) sign(Icons.visibility_off, l.notePrivate),
                  if (note.locked) sign(Icons.lock_outline, l.noteLocked),
                ],
              ),
              if (title != null) const SizedBox(height: 4),
              Text(
                notePreview(note.content),
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
              ),
              if (below.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  below,
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
