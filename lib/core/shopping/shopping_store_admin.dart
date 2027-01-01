import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../categories/category_admin.dart';
import '../db/database.dart';
import '../providers.dart';

/// Puts the household's stores on the device, as the server lists them;
/// what the server no longer has goes.
Future<void> writeShoppingStores(AppDatabase db, List<dynamic> rows) {
  return db.transaction(() async {
    await db.delete(db.shoppingStores).go();
    for (final s in rows.whereType<Map>()) {
      final id = s['id'];
      final name = s['name'];
      if (id is! int || name is! String) continue;
      await db
          .into(db.shoppingStores)
          .insert(
            ShoppingStoresCompanion.insert(id: Value(id), name: name),
            mode: InsertMode.insertOrReplace,
          );
    }
  });
}

/// The stores of shopping, as the web app manages them from the menu of a
/// list: a store is named by its id; the server sorts them by name and
/// keeps no order of its own. Deleting one leaves the items and their
/// prices, only without a store.
class ShoppingStoreAdmin implements CategoryAdmin {
  ShoppingStoreAdmin(this._ref);

  final Ref _ref;

  AppDatabase get _db => _ref.read(databaseProvider);

  @override
  Future<void> refresh() async {
    final answer = await _call((api) => api.get('/shopping/stores'));
    final data = answer is Map ? answer['data'] : null;
    if (data is List) await writeShoppingStores(_db, data);
  }

  @override
  Future<void> add(String name) => file(name);

  /// Files a store and gives its id; a name the household has already
  /// (case aside) gives that store, as the server answers.
  Future<int> file(String name) async {
    final answer = await _call(
      (api) => api.post('/shopping/stores', body: {'name': name}),
    );
    final data = answer is Map ? answer['data'] : null;
    final id = data is Map ? data['id'] : null;
    if (id is! int) {
      throw const CategoryException(CategoryFailure.refused);
    }
    await _db
        .into(_db.shoppingStores)
        .insert(
          ShoppingStoresCompanion.insert(
            id: Value(id),
            name: data!['name'] as String? ?? name,
          ),
          mode: InsertMode.insertOrReplace,
        );
    return id;
  }

  @override
  Future<void> rename(String key, String name) async {
    await _call(
      (api) => api.put('/shopping/stores/$key', body: {'name': name}),
    );
    await refresh();
  }

  /// The server keeps the stores by name.
  @override
  Future<void> reorder(List<String> keys) =>
      throw UnsupportedError('Stores have no order of their own.');

  @override
  Future<void> remove(String key) async {
    await removeCategory(
      () async => _call((api) => api.delete('/shopping/stores/$key')),
    );
    final id = int.tryParse(key);
    if (id != null) {
      await (_db.update(_db.shoppingItems)..where((i) => i.storeId.equals(id)))
          .write(const ShoppingItemsCompanion(storeId: Value(null)));
      await (_db.update(_db.shoppingItems)
            ..where((i) => i.plannedStoreId.equals(id)))
          .write(const ShoppingItemsCompanion(plannedStoreId: Value(null)));
    }
    await refresh();
  }

  Future<dynamic> _call(Future<dynamic> Function(ApiClient api) send) =>
      callCategoryApi(
        _ref,
        send,
        goneReason: 'shopping_store_not_found',
        existsReason: 'shopping_store_exists',
      );
}

final shoppingStoreAdminProvider = Provider<ShoppingStoreAdmin>(
  ShoppingStoreAdmin.new,
);
