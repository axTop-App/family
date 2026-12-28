import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/inventory/inventory.dart';
import '../../core/inventory/inventory_failure.dart';
import '../../core/inventory/inventory_held.dart';
import '../../core/widgets/common.dart';
import 'inventory_name_sheet.dart';
import 'inventory_providers.dart';

/// The places of the inventory: their names and their order, on two levels.
class InventoryPlacesScreen extends ConsumerWidget {
  const InventoryPlacesScreen({super.key});

  /// Files a place: inside [parent], or among those of the upper level.
  Future<void> _create(
    BuildContext context,
    WidgetRef ref, [
    InventoryLocation? parent,
  ]) {
    final l = context.l10n;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => InventoryNameSheet(
        title: parent == null
            ? l.inventoryPlaceNew
            : l.inventoryPlaceInsideNew(parent.name),
        onSave: (name, key) async {
          final writer = ref.read(inventoryWriterProvider);
          if (writer == null) return InventoryFailure.signedOut;
          return writer.createPlace(name, parent: parent, key: key);
        },
      ),
    );
  }

  /// Opens [place] to rename or to delete it; [hasInside] says whether
  /// places lie in it.
  Future<void> _change(
    BuildContext context,
    WidgetRef ref,
    InventoryLocation place, {
    required bool hasInside,
  }) {
    final l = context.l10n;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => InventoryNameSheet(
        title: l.inventoryPlaceEdit,
        name: place.name,
        onSave: (name, _) async {
          final writer = ref.read(inventoryWriterProvider);
          if (writer == null) return InventoryFailure.signedOut;
          return writer.renamePlace(place, name);
        },
        onDelete: () async {
          final writer = ref.read(inventoryWriterProvider);
          if (writer == null) return InventoryFailure.signedOut;
          return writer.deletePlace(place);
        },
        deleteTitle: l.inventoryPlaceDeleteTitle(place.name),
        deleteBody: hasInside
            ? l.inventoryPlaceDeleteBodyInside
            : l.inventoryPlaceDeleteBody,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final held = ref.watch(inventoryHeldProvider);
    final writer = ref.watch(inventoryWriterProvider);
    final canWrite =
        (ref.watch(authProvider).value?.canWrite(inventoryArea) ?? false) &&
        writer != null;
    return Scaffold(
      appBar: AppBar(title: Text(l.inventoryPlaces)),
      floatingActionButton: canWrite && held != null
          ? FloatingActionButton.extended(
              onPressed: () => _create(context, ref),
              icon: const Icon(Icons.add),
              label: Text(l.inventoryPlaceNew),
            )
          : null,
      body: held == null
          ? const Center(child: CircularProgressIndicator())
          : InventoryPlacesView(
              tree: held.placeTree,
              canWrite: canWrite,
              onOpen: (place, {required hasInside}) =>
                  _change(context, ref, place, hasInside: hasInside),
              onAddInside: (parent) => _create(context, ref, parent),
              onReorder: (order, parent) async =>
                  writer?.reorderPlaces(order, parent: parent),
            ),
    );
  }
}

/// The places in the order of the household, each with the ones inside
/// it; to tap and to drag for an account that may write.
class InventoryPlacesView extends StatefulWidget {
  const InventoryPlacesView({
    super.key,
    required this.tree,
    required this.canWrite,
    required this.onOpen,
    required this.onAddInside,
    required this.onReorder,
  });

  final List<InventoryPlaceGroup> tree;
  final bool canWrite;
  final void Function(InventoryLocation place, {required bool hasInside})
  onOpen;

  /// Files a place inside the one given.
  final void Function(InventoryLocation parent) onAddInside;

  /// Sends the numbers of all places of one level in their new order:
  /// those inside [parent], or those of the upper level. `null` when it
  /// went through.
  final Future<InventoryFailure?> Function(
    List<int> order,
    InventoryLocation? parent,
  )
  onReorder;

  @override
  State<InventoryPlacesView> createState() => _InventoryPlacesViewState();
}

class _InventoryPlacesViewState extends State<InventoryPlacesView> {
  /// The order the person just dragged, shown until the server answered:
  /// of the places inside `parent`, or of those of the upper level.
  ({int? parent, List<int> ids})? _moved;

  List<InventoryLocation> _inOrder(
    List<InventoryLocation> places,
    List<int> ids,
  ) => [
    for (final id in ids) ...places.where((place) => place.id == id),
    ...places.where((place) => !ids.contains(place.id)),
  ];

  List<InventoryPlaceGroup> get _shown {
    final moved = _moved;
    if (moved == null) return widget.tree;
    if (moved.parent == null) {
      final order = _inOrder([
        for (final group in widget.tree) group.place,
      ], moved.ids);
      return [
        for (final place in order)
          ...widget.tree.where((group) => group.place.id == place.id),
      ];
    }
    return [
      for (final group in widget.tree)
        group.place.id == moved.parent
            ? (place: group.place, inside: _inOrder(group.inside, moved.ids))
            : group,
    ];
  }

  Future<void> _move(
    InventoryLocation? parent,
    List<InventoryLocation> level,
    int from,
    int to,
  ) async {
    if (_moved != null || to == from) return;
    final ids = [for (final place in level) place.id];
    ids.insert(to, ids.removeAt(from));
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    setState(() => _moved = (parent: parent?.id, ids: ids));
    final failure = await widget.onReorder(ids, parent);
    if (mounted) setState(() => _moved = null);
    if (failure == null) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(inventoryFailureText(l, failure))));
  }

  Widget _handle(int index) => ReorderableDragStartListener(
    index: index,
    child: Tooltip(
      message: context.l10n.contactCategoryMove,
      child: const Padding(
        padding: EdgeInsets.all(8),
        child: Icon(Icons.drag_handle),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final shown = _shown;
    final canWrite = widget.canWrite;
    if (shown.isEmpty) {
      return ScrollableFill(
        child: EmptyState(
          icon: Icons.place_outlined,
          title: l.inventoryPlacesEmptyTitle,
          description: canWrite ? l.inventoryPlacesEmptyBody : null,
        ),
      );
    }
    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      // Room for the button over the last place.
      padding: const EdgeInsets.only(bottom: 96),
      header: canWrite
          ? Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Text(
                l.inventoryPlacesHint,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            )
          : null,
      itemCount: shown.length,
      onReorderItem: (from, to) =>
          _move(null, [for (final group in shown) group.place], from, to),
      itemBuilder: (context, index) {
        final (:place, :inside) = shown[index];
        return Column(
          key: ValueKey(place.id),
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.place_outlined),
              title: Text(place.name),
              trailing: canWrite
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // A place inside another takes none itself.
                        if (place.parentId == null)
                          IconButton(
                            icon: const Icon(Icons.add),
                            tooltip: l.inventoryPlaceAddInside(place.name),
                            onPressed: () => widget.onAddInside(place),
                          ),
                        _handle(index),
                      ],
                    )
                  : null,
              onTap: canWrite
                  ? () => widget.onOpen(place, hasInside: inside.isNotEmpty)
                  : null,
            ),
            if (inside.isNotEmpty)
              // A list of its own: its handles move a place among the ones
              // beside it, never out of the place they lie in.
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: inside.length,
                onReorderItem: (from, to) => _move(place, inside, from, to),
                itemBuilder: (context, at) {
                  final child = inside[at];
                  return ListTile(
                    key: ValueKey(child.id),
                    contentPadding: const EdgeInsets.only(left: 40, right: 24),
                    leading: const Icon(Icons.subdirectory_arrow_right),
                    title: Text(child.name),
                    trailing: canWrite ? _handle(at) : null,
                    onTap: canWrite
                        ? () => widget.onOpen(child, hasInside: false)
                        : null,
                  );
                },
              ),
          ],
        );
      },
    );
  }
}
