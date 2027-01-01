import 'package:drift/drift.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../core/db/database.dart';
import '../../core/sync/outbox.dart';

class ShoppingListOverview {
  const ShoppingListOverview({
    required this.list,
    required this.total,
    required this.checked,
  });

  final ShoppingListRow list;
  final int total;
  final int checked;

  int get open => total - checked;
}

class ShoppingSuggestion {
  const ShoppingSuggestion({required this.name, this.category, this.quantity});

  final String name;
  final String? category;
  final String? quantity;
}

/// Everything the shopping screens read and change. Every change is written
/// to the local database first and queued for the server in the same
/// transaction, so the screens work the same with and without a connection.
class ShoppingRepository {
  ShoppingRepository({
    required this.db,
    required this.queue,
    required this.onChanged,
    this.api,
  });

  final AppDatabase db;
  final OutboxQueue queue;

  /// Called after a change was queued, to start a sync.
  final void Function() onChanged;

  /// Only used for name suggestions; everything else goes through the queue.
  final ApiClient? api;

  Stream<List<ShoppingListOverview>> watchLists() {
    final query = db.customSelect(
      'SELECT l.*, '
      '(SELECT COUNT(*) FROM shopping_items i '
      '  WHERE i.list_id = l.id AND i.pending_delete = 0) AS item_total, '
      '(SELECT COUNT(*) FROM shopping_items i '
      '  WHERE i.list_id = l.id AND i.pending_delete = 0 '
      '  AND i.is_checked = 1) AS item_checked '
      'FROM shopping_lists l WHERE l.pending_delete = 0 '
      'ORDER BY l.position, l.id',
      readsFrom: {db.shoppingLists, db.shoppingItems},
    );
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          ShoppingListOverview(
            list: db.shoppingLists.map(row.data),
            total: row.read<int>('item_total'),
            checked: row.read<int>('item_checked'),
          ),
      ],
    );
  }

  Stream<ShoppingListRow?> watchList(int id) {
    return (db.select(db.shoppingLists)
          ..where((l) => l.id.equals(id) & l.pendingDelete.equals(false)))
        .watchSingleOrNull();
  }

  Stream<List<ShoppingItemRow>> watchItems(int listId) {
    return (db.select(db.shoppingItems)
          ..where(
            (i) => i.listId.equals(listId) & i.pendingDelete.equals(false),
          )
          ..orderBy([
            (i) => OrderingTerm.asc(i.sortOrder),
            (i) => OrderingTerm.asc(i.id),
          ]))
        .watch();
  }

  Stream<List<ShoppingCategoryRow>> watchCategories() {
    return (db.select(
      db.shoppingCategories,
    )..orderBy([(c) => OrderingTerm.asc(c.sortOrder)])).watch();
  }

  Future<int> createList(String name) async {
    final id = await db.transaction(() async {
      final position = await _nextListPosition();
      final id = await db
          .into(db.shoppingLists)
          .insert(
            ShoppingListsCompanion.insert(
              name: name.trim(),
              position: Value(position),
            ),
          );
      await queue.add(OutboxEntity.shoppingList, id, OutboxOp.create);
      return id;
    });
    onChanged();
    return id;
  }

  Future<int> _nextListPosition() async {
    final max = db.shoppingLists.position.max();
    final row = await (db.selectOnly(
      db.shoppingLists,
    )..addColumns([max])).getSingle();
    return (row.read(max) ?? -1) + 1;
  }

  Future<void> renameList(int id, String name) async {
    final trimmed = name.trim();
    await db.transaction(() async {
      await (db.update(db.shoppingLists)..where((l) => l.id.equals(id))).write(
        ShoppingListsCompanion(name: Value(trimmed)),
      );
      final list = await _list(id);
      // An unsent list is created with whatever name it has by then.
      if (list?.serverId != null) {
        await queue.addMerged(OutboxEntity.shoppingList, id, OutboxOp.update, {
          'name': trimmed,
        });
      }
    });
    onChanged();
  }

  Future<void> deleteList(int id) async {
    await db.transaction(() async {
      final list = await _list(id);
      if (list == null) return;
      final items = await (db.select(
        db.shoppingItems,
      )..where((i) => i.listId.equals(id))).get();
      if (list.serverId == null &&
          await queue.cancelUnsent(OutboxEntity.shoppingList, id)) {
        for (final item in items) {
          await queue.removeAllFor(OutboxEntity.shoppingItem, item.id);
        }
        await (db.delete(db.shoppingLists)..where((l) => l.id.equals(id))).go();
        return;
      }
      await (db.update(db.shoppingLists)..where((l) => l.id.equals(id))).write(
        const ShoppingListsCompanion(pendingDelete: Value(true)),
      );
      await queue.dropPendingEdits(OutboxEntity.shoppingList, id);
      await queue.add(OutboxEntity.shoppingList, id, OutboxOp.delete);
    });
    onChanged();
  }

  Future<int> addItem(
    int listId, {
    required String name,
    String? quantity,
    String? category,
    String? notes,
    String? url,
    int? plannedStoreId,
    bool checked = false,
  }) async {
    final cleanName = name.trim();
    final cleanQuantity = _blankToNull(quantity);
    final id = await db.transaction(() async {
      final localCategory = category ?? await _defaultCategory();
      final maxOrder = db.shoppingItems.sortOrder.max();
      final row =
          await (db.selectOnly(db.shoppingItems)
                ..addColumns([maxOrder])
                ..where(db.shoppingItems.listId.equals(listId)))
              .getSingle();
      final id = await db
          .into(db.shoppingItems)
          .insert(
            ShoppingItemsCompanion.insert(
              listId: listId,
              name: cleanName,
              quantity: Value(cleanQuantity),
              category: localCategory,
              notes: Value(_blankToNull(notes)),
              url: Value(_blankToNull(url)),
              plannedStoreId: Value(plannedStoreId),
              isChecked: Value(checked),
              sortOrder: Value((row.read(maxOrder) ?? 0) + 1),
            ),
          );
      await queue.add(OutboxEntity.shoppingItem, id, OutboxOp.create, {
        'name': cleanName,
        'quantity': ?cleanQuantity,
        // Without a choice the server decides, by the same rule as above.
        'category': ?category,
        'notes': ?_blankToNull(notes),
        'url': ?_blankToNull(url),
        'planned_store_id': ?plannedStoreId,
      });
      if (checked) {
        await queue.add(OutboxEntity.shoppingItem, id, OutboxOp.update, {
          'is_checked': true,
        });
      }
      return id;
    });
    onChanged();
    return id;
  }

  /// The server's rule for an item without a category: "Sonstiges" while the
  /// household has it, otherwise the last category.
  Future<String> _defaultCategory() async {
    final categories = await (db.select(
      db.shoppingCategories,
    )..orderBy([(c) => OrderingTerm.asc(c.sortOrder)])).get();
    const fallback = 'Sonstiges';
    if (categories.isEmpty || categories.any((c) => c.name == fallback)) {
      return fallback;
    }
    return categories.last.name;
  }

  /// How many items of [listId] are open on the device.
  Future<int> openCount(int listId) async {
    final rows =
        await (db.select(db.shoppingItems)..where(
              (i) =>
                  i.listId.equals(listId) &
                  i.isChecked.equals(false) &
                  i.pendingDelete.equals(false),
            ))
            .get();
    return rows.length;
  }

  Future<void> setChecked(int itemId, bool checked) async {
    await db.transaction(() async {
      await (db.update(db.shoppingItems)..where((i) => i.id.equals(itemId)))
          .write(ShoppingItemsCompanion(isChecked: Value(checked)));
      await queue.addMerged(
        OutboxEntity.shoppingItem,
        itemId,
        OutboxOp.update,
        {'is_checked': checked},
      );
    });
    onChanged();
  }

  /// Changes an item; [priceCents], [storeId] and [plannedStoreId] stay as
  /// they are unless given, and `null` in them clears. A [listId] other than the item's
  /// moves it there, with everything it carries, to the end of its
  /// category, as the server does.
  Future<void> updateItem(
    ShoppingItemRow item, {
    required String name,
    String? quantity,
    required String category,
    String? notes,
    String? url,
    Value<int?> priceCents = const Value.absent(),
    Value<int?> storeId = const Value.absent(),
    Value<int?> plannedStoreId = const Value.absent(),
    int? listId,
  }) async {
    final moveTo = listId != null && listId != item.listId ? listId : null;
    final next = (
      name: name.trim(),
      quantity: _blankToNull(quantity),
      notes: _blankToNull(notes),
      url: _blankToNull(url),
    );
    final patch = <String, dynamic>{
      if (next.name != item.name) 'name': next.name,
      if (next.quantity != item.quantity) 'quantity': next.quantity,
      if (category != item.category) 'category': category,
      if (next.notes != item.notes) 'notes': next.notes,
      if (next.url != item.url) 'url': next.url,
      if (priceCents.present && priceCents.value != item.priceCents)
        'price_cents': priceCents.value,
      if (storeId.present && storeId.value != item.storeId)
        'store_id': storeId.value,
      if (plannedStoreId.present && plannedStoreId.value != item.plannedStoreId)
        'planned_store_id': plannedStoreId.value,
      shoppingMoveKey: ?moveTo,
    };
    if (patch.isEmpty) return;
    await db.transaction(() async {
      final position = moveTo == null
          ? const Value<int>.absent()
          : Value(await _lastPosition(moveTo, category, item.id) + 1);
      await (db.update(
        db.shoppingItems,
      )..where((i) => i.id.equals(item.id))).write(
        ShoppingItemsCompanion(
          name: Value(next.name),
          quantity: Value(next.quantity),
          category: Value(category),
          notes: Value(next.notes),
          url: Value(next.url),
          priceCents: priceCents,
          storeId: storeId,
          plannedStoreId: plannedStoreId,
          listId: moveTo == null ? const Value.absent() : Value(moveTo),
          sortOrder: position,
        ),
      );
      await queue.addMerged(
        OutboxEntity.shoppingItem,
        item.id,
        OutboxOp.update,
        patch,
      );
    });
    onChanged();
  }

  /// The highest place in [category] of the list [listId], leaving out
  /// [except]; 0 where there is none.
  Future<int> _lastPosition(int listId, String category, int except) async {
    final top = db.shoppingItems.sortOrder.max();
    final row =
        await (db.selectOnly(db.shoppingItems)
              ..addColumns([top])
              ..where(
                db.shoppingItems.listId.equals(listId) &
                    db.shoppingItems.category.equals(category) &
                    db.shoppingItems.id.equals(except).not(),
              ))
            .getSingle();
    return row.read(top) ?? 0;
  }

  Future<void> deleteItem(int itemId) async {
    await db.transaction(() => _deleteItem(itemId));
    onChanged();
  }

  Future<void> _deleteItem(int itemId) async {
    final item = await (db.select(
      db.shoppingItems,
    )..where((i) => i.id.equals(itemId))).getSingleOrNull();
    if (item == null) return;
    if (item.serverId == null &&
        await queue.cancelUnsent(OutboxEntity.shoppingItem, itemId)) {
      await (db.delete(
        db.shoppingItems,
      )..where((i) => i.id.equals(itemId))).go();
      return;
    }
    await (db.update(db.shoppingItems)..where((i) => i.id.equals(itemId)))
        .write(const ShoppingItemsCompanion(pendingDelete: Value(true)));
    await queue.dropPendingEdits(OutboxEntity.shoppingItem, itemId);
    await queue.add(OutboxEntity.shoppingItem, itemId, OutboxOp.delete);
  }

  /// Removes every checked item of the list, or of those the device holds
  /// under the ids in [only]. Returns how many went.
  Future<int> clearChecked(int listId, {Set<int>? only}) async {
    final count = await db.transaction(() async {
      final checked =
          await (db.select(db.shoppingItems)..where(
                (i) =>
                    i.listId.equals(listId) &
                    i.isChecked.equals(true) &
                    i.pendingDelete.equals(false) &
                    (only == null ? const Constant(true) : i.id.isIn(only)),
              ))
              .get();
      if (checked.isEmpty) return 0;
      final sent = <int>[];
      for (final item in checked) {
        if (item.serverId == null) {
          // Never reached the server, or is on its way there right now.
          await _deleteItem(item.id);
        } else {
          sent.add(item.id);
        }
      }
      if (sent.isNotEmpty) {
        await (db.update(db.shoppingItems)..where((i) => i.id.isIn(sent)))
            .write(const ShoppingItemsCompanion(pendingDelete: Value(true)));
        for (final id in sent) {
          await queue.dropPendingEdits(OutboxEntity.shoppingItem, id);
        }
        await queue.add(
          OutboxEntity.shoppingList,
          listId,
          OutboxOp.clearChecked,
          {'items': sent},
        );
      }
      return checked.length;
    });
    if (count > 0) onChanged();
    return count;
  }

  /// Names that fit what is being typed: from the household's history when
  /// the server answers, otherwise from the items held on the device.
  Future<List<ShoppingSuggestion>> suggest(String input) async {
    final text = input.trim();
    if (text.isEmpty) return const [];
    final api = this.api;
    if (api != null) {
      try {
        final answer = await api.get(
          '/shopping/suggestions',
          query: {'q': text},
        );
        final data = answer is Map<String, dynamic> ? answer['data'] : null;
        if (data is List) {
          return [
            for (final s in data.cast<Map<String, dynamic>>())
              ShoppingSuggestion(
                name: s['name'] as String,
                category: s['category'] as String?,
                quantity: s['quantity'] as String?,
              ),
          ];
        }
      } on ApiException {
        // Offline or not allowed: fall through to what the device knows.
      }
    }
    final pattern = '%${text.replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
    final rows =
        await (db.select(db.shoppingItems)
              ..where((i) => i.name.like(pattern, escapeChar: r'\'))
              ..orderBy([(i) => OrderingTerm.desc(i.id)])
              ..limit(40))
            .get();
    final seen = <String>{};
    return [
      for (final row in rows)
        if (seen.add(row.name.toLowerCase()))
          ShoppingSuggestion(
            name: row.name,
            category: row.category,
            quantity: row.quantity,
          ),
    ].take(8).toList();
  }

  Future<ShoppingListRow?> _list(int id) => (db.select(
    db.shoppingLists,
  )..where((l) => l.id.equals(id))).getSingleOrNull();
}

String? _blankToNull(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}
