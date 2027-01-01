import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/inventory/inventory.dart';
import '../../core/inventory/inventory_failure.dart';
import '../../core/inventory/inventory_held.dart';
import '../../core/api/server_since.dart';
import '../../core/icons/category_icon.dart';
import '../../core/icons/lucide.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/reorderable_keyed_list.dart';
import 'inventory_name_sheet.dart';
import 'inventory_providers.dart';

/// The categories of the inventory: their names, icons and order.
class InventoryCategoriesScreen extends ConsumerWidget {
  const InventoryCategoriesScreen({super.key});

  Future<void> _open(
    BuildContext context,
    WidgetRef ref, {
    required bool chooseIcon,
    InventoryCategory? category,
  }) {
    String? icon;
    final l = context.l10n;
    final label = category == null ? '' : inventoryCategoryName(l, category);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => InventoryNameSheet(
        title: category == null ? l.contactCategoryNew : l.contactCategoryEdit,
        name: label,
        askBeforeRename: category?.builtIn ?? false,
        // "Other" is taken by the built-in category the app calls
        // "Sonstiges": the refusal names it.
        takenBy: (name) {
          final typed = name.trim().toLowerCase();
          final held = ref.read(inventoryHeldProvider);
          for (final other in held?.categories ?? const []) {
            if (!other.builtIn || other.key != typed) continue;
            final shown = inventoryCategoryName(l, other);
            return shown.toLowerCase() == typed ? null : shown;
          }
          return null;
        },
        onSave: (name, key) async {
          final writer = ref.read(inventoryWriterProvider);
          if (writer == null) return InventoryFailure.signedOut;
          return category == null
              ? writer.createCategory(name, icon: icon, key: key)
              : writer.changeCategory(
                  category,
                  name: name == label ? null : name,
                  icon: icon,
                );
        },
        // What is left of a deleted category falls to this one: it stays.
        onDelete: category == null || category.key == 'other'
            ? null
            : () async {
                final writer = ref.read(inventoryWriterProvider);
                if (writer == null) return InventoryFailure.signedOut;
                return writer.deleteCategory(category);
              },
        deleteTitle: l.contactCategoryDeleteTitle(label),
        deleteBody: l.inventoryCategoryDeleteBody,
        extra: !chooseIcon
            ? null
            : StatefulBuilder(
                builder: (context, setState) => CategoryIconField(
                  name: icon ?? category?.icon,
                  fallback: packageIcon,
                  onChosen: (chosen) => setState(() => icon = chosen),
                ),
              ),
        extraChanged: () => icon != null && icon != category?.icon,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final held = ref.watch(inventoryHeldProvider);
    final writer = ref.watch(inventoryWriterProvider);
    // Older servers change the icon of a category only with its name.
    final chooseIcon = ref.watch(serverSinceProvider((2, 104))).value ?? false;
    final canWrite =
        (ref.watch(authProvider).value?.canWrite(inventoryArea) ?? false) &&
        writer != null;
    return Scaffold(
      appBar: AppBar(title: Text(l.inventoryCategories)),
      floatingActionButton: canWrite && held != null
          ? FloatingActionButton.extended(
              onPressed: () => _open(context, ref, chooseIcon: chooseIcon),
              icon: const Icon(Icons.add),
              label: Text(l.contactCategoryNew),
            )
          : null,
      body: held == null
          ? const Center(child: CircularProgressIndicator())
          : InventoryCategoriesView(
              categories: held.categories,
              canWrite: canWrite,
              onOpen: (category) => _open(
                context,
                ref,
                chooseIcon: chooseIcon,
                category: category,
              ),
              onReorder: (order) async => writer?.reorderCategories(order),
            ),
    );
  }
}

/// The categories in the order of the household, each to tap and to drag
/// for an account that may write.
class InventoryCategoriesView extends StatelessWidget {
  const InventoryCategoriesView({
    super.key,
    required this.categories,
    required this.canWrite,
    required this.onOpen,
    required this.onReorder,
  });

  final List<InventoryCategory> categories;
  final bool canWrite;
  final void Function(InventoryCategory category) onOpen;

  /// Sends the keys of all categories in their new order; `null` when it
  /// went through.
  final Future<InventoryFailure?> Function(List<String> order) onReorder;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return ReorderableKeyedList<InventoryCategory, InventoryFailure>(
      entries: categories,
      keyOf: (category) => category.key,
      canWrite: canWrite,
      hint: l.inventoryCategoriesHint,
      moveTooltip: l.contactCategoryMove,
      leading: (category) => LucideIcon(iconOr(category.icon, packageIcon)),
      title: (category) => inventoryCategoryName(l, category),
      onOpen: onOpen,
      onReorder: onReorder,
      // Not the one that was dragged: one of the others is gone.
      failureText: (l, failure) => failure == InventoryFailure.categoryGone
          ? l.inventoryCategoriesChanged
          : inventoryFailureText(l, failure),
    );
  }
}
