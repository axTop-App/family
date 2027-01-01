import 'package:material_ui/material_ui.dart';

import '../../core/inventory/inventory.dart';
import '../../core/inventory/inventory_failure.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/name_sheet.dart';
import 'inventory_providers.dart';

/// The name of a place or of a category of the inventory, to file it or to
/// change it, and the way to delete it.
class InventoryNameSheet extends StatelessWidget {
  const InventoryNameSheet({
    super.key,
    required this.title,
    this.name = '',
    required this.onSave,
    this.onDelete,
    this.deleteTitle = '',
    this.deleteBody,
    this.askBeforeRename = false,
    this.takenBy,
    this.extra,
    this.extraChanged,
  });

  /// More to choose under the name, and whether it is a change to save.
  final Widget? extra;
  final bool Function()? extraChanged;

  /// What the app shows as the name of the one that holds [name] under
  /// another name: a built-in category is "other" to the server and
  /// "Sonstiges" to the person. `null` where the name itself is taken.
  final String? Function(String name)? takenBy;

  final String title;

  /// The name as the app shows it; empty for something new.
  final String name;

  /// Sends the name; answers `null` when it went through. [key] names the
  /// try to file something new: it stays the same while the same name is
  /// sent, so that a try sent again is filed once.
  final Future<InventoryFailure?> Function(String name, String key) onSave;

  /// Deletes it; `null` where that is not offered.
  final Future<InventoryFailure?> Function()? onDelete;

  /// What the app asks before it deletes, and what it says will follow.
  final String deleteTitle;
  final String? deleteBody;

  /// A built-in category: another name is one the app no longer
  /// translates, for good.
  final bool askBeforeRename;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    NameSheetRefusal? said(InventoryFailure? failure, [String? name]) =>
        failure == null
        ? null
        : failure == InventoryFailure.nameTaken
        ? (
            text: switch (name == null ? null : takenBy?.call(name)) {
              final shown? => l.inventoryFailNameTakenBy(shown),
              null => l.inventoryFailNameTaken,
            },
            taken: true,
          )
        : (text: inventoryFailureText(l, failure), taken: false);
    final delete = onDelete;
    return NameSheet(
      title: title,
      name: name,
      onSave: (name, key) async => said(await onSave(name, key), name),
      onDelete: delete == null ? null : () async => said(await delete()),
      deleteTitle: deleteTitle,
      deleteBody: deleteBody,
      askBeforeRename: askBeforeRename,
      maxLength: inventoryGroupNameMax,
      extra: extra,
      extraChanged: extraChanged,
    );
  }
}
