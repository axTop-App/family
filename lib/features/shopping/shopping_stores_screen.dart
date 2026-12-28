import 'package:drift/drift.dart' show OrderingTerm, StringExpressionOperators;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/providers.dart';
import '../../core/shopping/shopping_store_admin.dart';
import '../categories/category_manager_screen.dart';

/// The household's stores as the device holds them, by name like the
/// server.
final shoppingStoresProvider = StreamProvider<List<ShoppingStoreRow>>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(
    db.shoppingStores,
  )..orderBy([(s) => OrderingTerm.asc(s.name.lower())])).watch();
});

/// The household's stores: add, rename, delete; the items keep their
/// prices when their store goes.
class ShoppingStoresScreen extends StatelessWidget {
  const ShoppingStoresScreen({super.key});

  @override
  Widget build(BuildContext context) => CategoryManagerScreen(
    admin: (ref) => ref.read(shoppingStoreAdminProvider),
    categories: (ref, l) => [
      for (final s in ref.watch(shoppingStoresProvider).value ?? const [])
        ManagedCategory(key: '${s.id}', label: s.name),
    ],
    reorderable: false,
    texts: (l) => ManagerTexts(
      title: l.shoppingStoresTitle,
      hint: l.shoppingStoresHint,
      newLabel: l.shoppingStoreNew,
      deleteConfirm: l.shoppingStoreDeleteConfirm,
      deleteDetail: l.shoppingStoreDeleteDetail,
      renameNamed: l.shoppingStoreRenameNamed,
      deleteNamed: l.shoppingStoreDeleteNamed,
      added: l.shoppingStoreAdded,
      renamed: l.shoppingStoreRenamed,
      deleted: l.shoppingStoreDeleted,
      exists: l.shoppingStoreExists,
      gone: l.shoppingStoreGone,
      loadError: l.shoppingStoresLoadError,
      notAllowed: l.shoppingStoreNotAllowed,
    ),
  );
}
