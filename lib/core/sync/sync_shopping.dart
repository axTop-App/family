part of 'sync_engine.dart';

/// Reading the shopping lists, their items and what goes with them.
extension SyncShopping on SyncEngine {
  Future<void> pullShopping() async {
    final listsAnswer = await api.get('/shopping');
    final versionsAnswer = await api.get('/shopping/versions');
    final lists = _rows(listsAnswer);
    final versions = <int, int>{
      for (final v in _rows(versionsAnswer))
        v['list_id'] as int: v['version'] as int,
    };

    await db.transaction(() async {
      final dirty = await queue.dirtyIds(OutboxEntity.shoppingList);
      final local = await db.select(db.shoppingLists).get();
      final byServerId = {
        for (final l in local)
          if (l.serverId != null) l.serverId!: l,
      };
      final seen = <int>{};
      for (final (index, json) in lists.indexed) {
        final serverId = json['id'] as int;
        seen.add(serverId);
        final existing = byServerId[serverId];
        final accepts = Value(json['accepts_new_items'] != 0);
        if (existing == null) {
          await db
              .into(db.shoppingLists)
              .insert(
                ShoppingListsCompanion.insert(
                  serverId: Value(serverId),
                  name: json['name'] as String,
                  acceptsNewItems: accepts,
                  position: Value(index),
                ),
              );
        } else {
          await (db.update(
            db.shoppingLists,
          )..where((l) => l.id.equals(existing.id))).write(
            ShoppingListsCompanion(
              name: dirty.contains(existing.id)
                  ? const Value.absent()
                  : Value(json['name'] as String),
              acceptsNewItems: accepts,
              position: Value(index),
            ),
          );
        }
      }
      for (final l in local) {
        final serverId = l.serverId;
        if (serverId == null || seen.contains(serverId)) continue;
        if (dirty.contains(l.id)) continue;
        await _deleteListLocally(l.id);
      }
    });

    final current = await (db.select(
      db.shoppingLists,
    )..where((l) => l.serverId.isNotNull())).get();
    for (final list in current) {
      final version = versions[list.serverId];
      if (list.heldVersion != null && list.heldVersion == version) continue;
      try {
        await _pullItems(list);
      } on ApiException catch (e) {
        // Deleted between the two requests; the next run removes the list.
        if (e.kind != ApiErrorKind.notFound) rethrow;
      }
    }

    if (await _isStale('shopping_categories_at')) {
      final answer = await api.get('/shopping/categories');
      await db.transaction(() async {
        await _replaceCategories(_rows(answer));
        await _touch('shopping_categories_at');
      });
    }
    if (await _isStale('shopping_stores_at')) {
      final answer = await api.get('/shopping/stores');
      await db.transaction(() async {
        await writeShoppingStores(db, _rows(answer));
        await _touch('shopping_stores_at');
      });
    }
  }

  Future<void> _pullItems(ShoppingListRow list) async {
    final answer = await api.get('/shopping/${list.serverId}/items');
    if (answer is! Map<String, dynamic>) {
      throw const ApiException(ApiErrorKind.protocol);
    }
    final items = _rows(answer);
    final categories = answer['categories'];

    await db.transaction(() async {
      if (categories is List) {
        await _replaceCategories(categories.cast<Map<String, dynamic>>());
        await _touch('shopping_categories_at');
      }
      final dirty = {
        ...await queue.dirtyIds(OutboxEntity.shoppingItem),
        ...await queue.itemsBeingCleared(),
      };
      final serverIds = [for (final i in items) i['id'] as int];
      final known =
          await (db.select(db.shoppingItems)..where(
                (i) => i.listId.equals(list.id) | i.serverId.isIn(serverIds),
              ))
              .get();
      final byServerId = {
        for (final i in known)
          if (i.serverId != null) i.serverId!: i,
      };
      var skipped = false;

      for (final json in items) {
        final existing = byServerId[json['id'] as int];
        final row = _itemFromJson(json, list.id);
        if (existing == null) {
          await db.into(db.shoppingItems).insert(row);
        } else if (dirty.contains(existing.id)) {
          skipped = true;
        } else {
          await (db.update(
            db.shoppingItems,
          )..where((i) => i.id.equals(existing.id))).write(row);
        }
      }

      final seen = serverIds.toSet();
      for (final i in known) {
        if (i.listId != list.id || i.serverId == null) continue;
        if (seen.contains(i.serverId)) continue;
        if (dirty.contains(i.id)) {
          skipped = true;
          continue;
        }
        await (db.delete(
          db.shoppingItems,
        )..where((row) => row.id.equals(i.id))).go();
      }

      // A skipped row may differ from the server in fields the waiting
      // change does not carry, so the list has to be read once more later.
      await (db.update(
        db.shoppingLists,
      )..where((l) => l.id.equals(list.id))).write(
        ShoppingListsCompanion(
          heldVersion: Value(skipped ? null : answer['version'] as int?),
        ),
      );
    });
  }

  Future<ShoppingListRow?> _list(int id) => (db.select(
    db.shoppingLists,
  )..where((l) => l.id.equals(id))).getSingleOrNull();

  Future<ShoppingItemRow?> _item(int id) => (db.select(
    db.shoppingItems,
  )..where((i) => i.id.equals(id))).getSingleOrNull();

  Future<void> _deleteListLocally(int listId) async {
    final items = await (db.select(
      db.shoppingItems,
    )..where((i) => i.listId.equals(listId))).get();
    for (final item in items) {
      await queue.removeAllFor(OutboxEntity.shoppingItem, item.id);
    }
    await queue.removeAllFor(OutboxEntity.shoppingList, listId);
    await (db.delete(db.shoppingLists)..where((l) => l.id.equals(listId))).go();
  }

  Future<void> _forgetVersion(int listId) {
    return (db.update(db.shoppingLists)..where((l) => l.id.equals(listId)))
        .write(const ShoppingListsCompanion(heldVersion: Value(null)));
  }

  /// The server names the counter before and after each write. When the
  /// local state matched `before`, the write was the only change and the
  /// list does not have to be read again.
  Future<void> _noteListChange(dynamic change) async {
    if (change is! Map<String, dynamic>) return;
    final serverId = change['list_id'];
    final before = change['before'];
    final after = change['after'];
    if (serverId is! int || before is! int || after is! int) return;
    if (change['estimates_moved'] == true) {
      // The estimates of other items of the list moved along: it is read
      // again.
      await (db.update(db.shoppingLists)
            ..where((l) => l.serverId.equals(serverId)))
          .write(const ShoppingListsCompanion(heldVersion: Value(null)));
      return;
    }
    await (db.update(db.shoppingLists)..where(
          (l) => l.serverId.equals(serverId) & l.heldVersion.equals(before),
        ))
        .write(ShoppingListsCompanion(heldVersion: Value(after)));
  }

  Future<void> _replaceCategories(List<Map<String, dynamic>> categories) =>
      writeShoppingCategories(db, categories);
}
