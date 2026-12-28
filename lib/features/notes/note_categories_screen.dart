import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/notes/note_failure.dart';
import '../../core/notes/notes.dart';
import '../../core/widgets/common.dart';
import 'note_category_picker.dart';
import 'notes_providers.dart';

/// The categories of the notes: those of the household and the personal
/// ones, their names and their order.
class NoteCategoriesScreen extends ConsumerWidget {
  const NoteCategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final categories = ref.watch(noteCategoriesProvider);
    final writer = ref.watch(noteWriterProvider);
    final canWrite =
        (ref.watch(authProvider).value?.canWrite(notesArea) ?? false) &&
        writer != null;
    return Scaffold(
      appBar: AppBar(title: Text(l.noteCategories)),
      floatingActionButton: canWrite && categories != null
          ? FloatingActionButton.extended(
              onPressed: () => openNoteCategorySheet(context, ref),
              icon: const Icon(Icons.add),
              label: Text(l.noteCategoryNew),
            )
          : null,
      body: categories == null
          ? const Center(child: CircularProgressIndicator())
          : NoteCategoriesView(
              categories: categories,
              canWrite: canWrite,
              canManageHousehold: ref.watch(noteHouseholdCategoriesProvider),
              onOpen: (category) =>
                  openNoteCategorySheet(context, ref, category: category),
              onReorder: (order) async => writer?.reorderCategories(order),
            ),
    );
  }
}

/// The categories in two groups, those of the household first. A group the
/// account may manage takes a tap on a category and lets it be dragged.
class NoteCategoriesView extends StatefulWidget {
  const NoteCategoriesView({
    super.key,
    required this.categories,
    required this.canWrite,
    required this.canManageHousehold,
    required this.onOpen,
    required this.onReorder,
  });

  final List<NoteCategory> categories;
  final bool canWrite;

  /// Whether the server lets the account manage those of the household.
  final bool canManageHousehold;
  final void Function(NoteCategory category) onOpen;

  /// Sends the numbers of all categories of one group in their new order;
  /// `null` when it went through.
  final Future<NoteFailure?> Function(List<int> order) onReorder;

  @override
  State<NoteCategoriesView> createState() => _NoteCategoriesViewState();
}

class _NoteCategoriesViewState extends State<NoteCategoriesView> {
  /// The order the person just dragged, shown until the server answered.
  List<int>? _order;

  /// The categories of one group, in the order just dragged where it is
  /// theirs.
  List<NoteCategory> _group({required bool household}) {
    final group = [
      for (final category in widget.categories)
        if (category.household == household) category,
    ];
    final order = _order;
    if (order == null || !group.any((c) => order.contains(c.id))) return group;
    return [
      for (final id in order) ...group.where((c) => c.id == id),
      ...group.where((c) => !order.contains(c.id)),
    ];
  }

  Future<void> _move(List<NoteCategory> group, int from, int to) async {
    if (_order != null || to == from) return;
    final ids = [for (final category in group) category.id];
    ids.insert(to, ids.removeAt(from));
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    setState(() => _order = ids);
    final failure = await widget.onReorder(ids);
    if (mounted) setState(() => _order = null);
    if (failure == null) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(noteFailureText(l, failure))));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    if (widget.categories.isEmpty) {
      return EmptyState(
        icon: Icons.label_outline,
        title: l.noteCategoriesEmpty,
      );
    }

    Widget head(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Semantics(
        header: true,
        child: Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(color: muted),
        ),
      ),
    );

    Widget list(List<NoteCategory> group, {required bool manage}) =>
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: group.length,
          onReorderItem: (from, to) => _move(group, from, to),
          itemBuilder: (context, index) {
            final category = group[index];
            return ListTile(
              key: ValueKey(category.id),
              leading: Icon(noteCategoryIcon(category)),
              title: Text(
                category.name,
                semanticsLabel: noteCategorySpoken(l, category),
              ),
              trailing: manage
                  ? ReorderableDragStartListener(
                      index: index,
                      child: Tooltip(
                        message: l.noteCategoryMove,
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(Icons.drag_handle),
                        ),
                      ),
                    )
                  : null,
              onTap: manage ? () => widget.onOpen(category) : null,
            );
          },
        );

    final household = _group(household: true);
    final personal = _group(household: false);
    return ListView(
      // Room for the button over the last category.
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        if (widget.canWrite)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              widget.canManageHousehold
                  ? l.noteCategoriesManageHint
                  : l.noteCategoriesPersonalHint,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          ),
        if (household.isNotEmpty) ...[
          head(l.noteCategoryHousehold),
          list(household, manage: widget.canWrite && widget.canManageHousehold),
        ],
        if (personal.isNotEmpty) ...[
          head(l.noteCategoryPersonal),
          list(personal, manage: widget.canWrite),
        ],
      ],
    );
  }
}
