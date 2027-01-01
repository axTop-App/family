import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../categories/category_admin.dart';
import '../db/database.dart';
import '../providers.dart';
import '../sync/outbox.dart';
import '../sync/sync_controller.dart';

/// Puts the household's categories of shopping on the device, as the
/// server lists them; what the server no longer has goes.
Future<void> writeShoppingCategories(AppDatabase db, List<dynamic> rows) {
  return db.transaction(() async {
    await db.delete(db.shoppingCategories).go();
    for (final c in rows.whereType<Map>()) {
      final id = c['id'];
      final name = c['name'];
      if (id is! int || name is! String) continue;
      await db
          .into(db.shoppingCategories)
          .insert(
            ShoppingCategoriesCompanion.insert(
              id: Value(id),
              name: name,
              icon: c['icon'] as String? ?? '',
              sortOrder: c['sort_order'] as int? ?? 0,
            ),
            mode: InsertMode.insertOrReplace,
          );
    }
  });
}

/// Lets the items on the device follow a category the server renamed, or
/// moved to another: the rows, and what still waits to be sent, which the
/// server would refuse under the old name.
Future<void> moveShoppingCategoryOnDevice(
  AppDatabase db,
  OutboxQueue queue, {
  required String from,
  required String to,
}) {
  return db.transaction(() async {
    await (db.update(db.shoppingItems)..where((i) => i.category.equals(from)))
        .write(ShoppingItemsCompanion(category: Value(to)));
    await queue.rewriteField(OutboxEntity.shoppingItem, 'category', from, to);
  });
}

/// The categories of shopping, as the web app manages them from the menu
/// of a list. A category is named by its id; renaming one renames its
/// items on every list, deleting one moves them to the first one left.
class ShoppingCategoryAdmin implements CategoryIconAdmin {
  ShoppingCategoryAdmin(this._ref);

  final Ref _ref;

  AppDatabase get _db => _ref.read(databaseProvider);

  @override
  Future<void> refresh() async {
    final answer = await _call((api) => api.get('/shopping/categories'));
    final data = answer is Map ? answer['data'] : null;
    if (data is List) await writeShoppingCategories(_db, data);
  }

  @override
  Future<void> add(String name) => _add({'name': name});

  @override
  Future<void> addWithIcon(String name, String icon) =>
      _add({'name': name, 'icon': icon});

  Future<void> _add(Map<String, dynamic> body) async {
    await _call((api) => api.post('/shopping/categories', body: body));
    await refresh();
  }

  @override
  Future<void> chooseIcon(String key, String icon) async {
    await _call(
      (api) => api.put('/shopping/categories/$key', body: {'icon': icon}),
    );
    await refresh();
  }

  @override
  Future<void> rename(String key, String name) async {
    final from = await _nameOf(key);
    final answer = await _call(
      (api) => api.put('/shopping/categories/$key', body: {'name': name}),
    );
    final data = answer is Map ? answer['data'] : null;
    final to = data is Map && data['name'] is String
        ? data['name'] as String
        : name;
    if (from != null) await _follow(from, to);
    await refresh();
    _syncSoon();
  }

  @override
  Future<void> reorder(List<String> keys) async {
    final answer = await _call(
      (api) => api.patch(
        '/shopping/categories/reorder',
        body: {
          'order': [for (final key in keys) int.parse(key)],
        },
      ),
    );
    final data = answer is Map ? answer['data'] : null;
    if (data is List) {
      await writeShoppingCategories(_db, data);
    } else {
      await refresh();
    }
  }

  /// Deletes a category; its items go to the first category left.
  @override
  Future<void> remove(String key) async {
    final from = await _nameOf(key);
    await removeCategory(
      () async => _call((api) => api.delete('/shopping/categories/$key')),
    );
    await refresh();
    final left = await (_db.select(
      _db.shoppingCategories,
    )..orderBy([(c) => OrderingTerm.asc(c.sortOrder)])).get();
    if (from != null && left.isNotEmpty) await _follow(from, left.first.name);
    _syncSoon();
  }

  Future<String?> _nameOf(String key) async {
    final id = int.tryParse(key);
    if (id == null) return null;
    final row = await (_db.select(
      _db.shoppingCategories,
    )..where((c) => c.id.equals(id))).getSingleOrNull();
    return row?.name;
  }

  Future<void> _follow(String from, String to) => moveShoppingCategoryOnDevice(
    _db,
    _ref.read(outboxProvider),
    from: from,
    to: to,
  );

  /// The server moved items on every list; the lists are read again.
  void _syncSoon() => _ref.read(syncProvider.notifier).syncNow();

  Future<dynamic> _call(Future<dynamic> Function(ApiClient api) send) =>
      callCategoryApi(_ref, send, goneReason: 'shopping_category_not_found');
}

final shoppingCategoryAdminProvider = Provider<ShoppingCategoryAdmin>(
  ShoppingCategoryAdmin.new,
);
