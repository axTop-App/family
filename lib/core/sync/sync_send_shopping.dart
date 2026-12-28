part of 'sync_engine.dart';

/// Sending the changes of shopping lists and their items.
extension SyncSendShopping on SyncEngine {
  Future<void> _executeList(OutboxRow op) async {
    final list = await _list(op.localId);
    if (list == null) return queue.remove(op.id);
    final payload = OutboxQueue.decodePayload(op);
    final serverId = list.serverId;

    switch (op.op) {
      case OutboxOp.create:
        final answer = await api.post('/shopping', body: {'name': list.name});
        final id = _data(answer)['id'] as int;
        await db.transaction(() async {
          await (db.update(db.shoppingLists)
                ..where((l) => l.id.equals(list.id)))
              .write(ShoppingListsCompanion(serverId: Value(id)));
          await queue.remove(op.id);
        });
      case OutboxOp.update:
        if (serverId != null) {
          await api.put('/shopping/$serverId', body: payload);
        }
        await queue.remove(op.id);
      case OutboxOp.delete:
        if (serverId != null) await api.delete('/shopping/$serverId');
        await db.transaction(() async {
          await _deleteListLocally(list.id);
          await queue.remove(op.id);
        });
      case OutboxOp.clearChecked:
        final itemIds = ((payload['items'] as List?) ?? const []).cast<int>();
        final rows = await (db.select(
          db.shoppingItems,
        )..where((i) => i.id.isIn(itemIds))).get();
        final serverIds = rows.map((r) => r.serverId).nonNulls.toList();
        dynamic answer;
        if (serverId != null && serverIds.isNotEmpty) {
          answer = await api.delete(
            '/shopping/$serverId/items/checked',
            body: {'ids': serverIds},
          );
        }
        await db.transaction(() async {
          await (db.delete(
            db.shoppingItems,
          )..where((i) => i.id.isIn(itemIds))).go();
          // The server only removes what is still checked there; anything
          // it kept comes back with the next read of the list.
          final removed = answer is Map<String, dynamic>
              ? answer['deleted']
              : null;
          if (removed == serverIds.length) {
            await _noteListChange(
              answer is Map<String, dynamic> ? answer['list_change'] : null,
            );
          } else {
            await _forgetVersion(list.id);
          }
          await queue.remove(op.id);
        });
      default:
        await queue.remove(op.id);
    }
  }

  Future<void> _executeItem(OutboxRow op) async {
    final item = await _item(op.localId);
    if (item == null) return queue.remove(op.id);
    final payload = OutboxQueue.decodePayload(op);
    final serverId = item.serverId;

    switch (op.op) {
      case OutboxOp.create:
        final list = await _list(item.listId);
        final listServerId = list?.serverId;
        if (listServerId == null) {
          // The list never reached the server, so neither can the item.
          return db.transaction(() async {
            await (db.delete(
              db.shoppingItems,
            )..where((i) => i.id.equals(item.id))).go();
            await queue.removeAllFor(OutboxEntity.shoppingItem, item.id);
          });
        }
        final answer = await _withoutGoneCategory(
          payload,
          (body) => api.post('/shopping/$listServerId/items', body: body),
        );
        final data = _data(answer);
        await db.transaction(() async {
          // Sent without a category, the item got the one the server chose,
          // which differs from the device's guess when the categories were
          // changed elsewhere meanwhile; unless a later change names one.
          final chosen = data['category'];
          final named =
              await (db.select(db.outbox)..where(
                    (o) =>
                        o.entity.equals(OutboxEntity.shoppingItem) &
                        o.localId.equals(item.id) &
                        o.id.equals(op.id).not(),
                  ))
                  .get();
          final keepOwn =
              payload.containsKey('category') ||
              named.any(
                (o) => OutboxQueue.decodePayload(o).containsKey('category'),
              );
          await (db.update(
            db.shoppingItems,
          )..where((i) => i.id.equals(item.id))).write(
            ShoppingItemsCompanion(
              serverId: Value(data['id'] as int),
              sortOrder: Value(data['sort_order'] as int? ?? item.sortOrder),
              category: chosen is String && !keepOwn
                  ? Value(chosen)
                  : const Value.absent(),
            ),
          );
          await _noteListChange(answer['list_change']);
          await queue.remove(op.id);
        });
      case OutboxOp.update:
        if (serverId == null) return queue.remove(op.id);
        // The list it moves to goes by its id on the server, known only
        // now; one that never reached the server takes nothing along.
        final moveTo = payload.remove(shoppingMoveKey);
        if (moveTo is int) {
          final target = (await _list(moveTo))?.serverId;
          if (target != null) payload['list_id'] = target;
        }
        if (payload.isEmpty) {
          await _forgetVersion(item.listId);
          return queue.remove(op.id);
        }
        dynamic answer;
        try {
          answer = await _withoutGoneCategory(
            payload,
            (body) => api.patch('/shopping/items/$serverId', body: body),
          );
          if (!payload.containsKey('category')) {
            await _forgetVersion(item.listId);
          }
        } on ApiException catch (e) {
          // The store was deleted meanwhile: the rest of the change still
          // counts, as in the web app's form, which would offer no store.
          if (e.reason != 'shopping_store_not_found' ||
              payload['store_id'] == null) {
            rethrow;
          }
          final rest = {...payload}..remove('store_id');
          await (db.update(db.shoppingItems)
                ..where((i) => i.id.equals(item.id)))
              .write(const ShoppingItemsCompanion(storeId: Value(null)));
          answer = rest.isEmpty
              ? null
              : await api.patch('/shopping/items/$serverId', body: rest);
        }
        await db.transaction(() async {
          await _noteListChange(
            answer is Map<String, dynamic> ? answer['list_change'] : null,
          );
          await queue.remove(op.id);
        });
      case OutboxOp.delete:
        dynamic answer;
        if (serverId != null) {
          answer = await api.delete('/shopping/items/$serverId');
        }
        await db.transaction(() async {
          await (db.delete(
            db.shoppingItems,
          )..where((i) => i.id.equals(item.id))).go();
          await _noteListChange(
            answer is Map<String, dynamic> ? answer['list_change'] : null,
          );
          await queue.remove(op.id);
        });
      default:
        await queue.remove(op.id);
    }
  }

  /// Sends [body]; where its category was deleted meanwhile, once more
  /// without it, and takes it out of [body]: what the person entered is
  /// worth more than where it was to stand. A change of nothing else is
  /// done then.
  Future<dynamic> _withoutGoneCategory(
    Map<String, dynamic> body,
    Future<dynamic> Function(Map<String, dynamic> body) send,
  ) async {
    try {
      return await send(body);
    } on ApiException catch (e) {
      final gone =
          e.statusCode == 400 &&
          body['category'] != null &&
          (e.reason == 'shopping_category_not_found' ||
              (e.message?.startsWith('category must be one of') ?? false) ||
              e.message == 'Invalid category.');
      if (!gone) rethrow;
      body.remove('category');
      return body.isEmpty ? null : await send(body);
    }
  }
}
