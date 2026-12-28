import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../db/database.dart';
import '../providers.dart';

/// Why the items of a category could not be put in order.
enum ShoppingOrderFailure {
  /// No connection to the server.
  offline,

  /// The account may only read the shopping lists.
  notAllowed,

  /// The list is gone.
  gone,

  /// The server no longer knows this device.
  ended,

  /// Refused for another reason; the server's text is the detail.
  refused,
}

class ShoppingOrderException implements Exception {
  const ShoppingOrderException(this.failure, {this.detail});

  final ShoppingOrderFailure failure;
  final String? detail;

  @override
  String toString() => 'ShoppingOrderException(${failure.name}, $detail)';
}

/// The order the server is sent for a category: the open items as the
/// person put them, then the category's other items as the server holds
/// them (checked ones, or what another device added meanwhile). The
/// server wants every item of the category, checked ones too.
List<int> shoppingOrderFor(
  List<Map<String, dynamic>> serverItems,
  String category,
  List<int> open,
) {
  final inCategory =
      [
        for (final item in serverItems)
          if (item['category'] == category && item['id'] is int) item,
      ]..sort((a, b) {
        final byRank = ((a['sort_order'] as int?) ?? 0).compareTo(
          (b['sort_order'] as int?) ?? 0,
        );
        return byRank != 0
            ? byRank
            : (a['id'] as int).compareTo(b['id'] as int);
      });
  final known = {for (final item in inCategory) item['id'] as int};
  final first = [
    for (final id in open)
      if (known.contains(id)) id,
  ];
  return [
    ...first,
    for (final item in inCategory)
      if (!first.contains(item['id'])) item['id'] as int,
  ];
}

/// Puts the items of one category of a list in the household's order, as
/// the web app does by dragging; at once, not through the waiting
/// changes.
class ShoppingOrdering {
  ShoppingOrdering(this._ref);

  final Ref _ref;

  /// Sends [open], the server ids of the open items of [category] on the
  /// list [list] in their new order, and puts the ranks the server answers
  /// on the device.
  Future<void> reorder(
    ShoppingListRow list,
    String category,
    List<int> open,
  ) async {
    final serverId = list.serverId;
    if (serverId == null) {
      throw const ShoppingOrderException(ShoppingOrderFailure.gone);
    }
    final answer = await _call((api) async {
      final read = await api.get('/shopping/$serverId/items');
      final rows = read is Map ? read['data'] : null;
      final order = shoppingOrderFor(
        [if (rows is List) ...rows.whereType<Map<String, dynamic>>()],
        category,
        open,
      );
      return api.patch(
        '/shopping/$serverId/items/reorder',
        body: {'category': category, 'order': order},
      );
    });
    final data = answer is Map ? answer['data'] : null;
    if (data is! List) return;
    final db = _ref.read(databaseProvider);
    await db.transaction(() async {
      for (final item in data.whereType<Map<String, dynamic>>()) {
        final id = item['id'];
        final rank = item['sort_order'];
        if (id is! int || rank is! int) continue;
        await (db.update(db.shoppingItems)..where((i) => i.serverId.equals(id)))
            .write(ShoppingItemsCompanion(sortOrder: Value(rank)));
      }
    });
  }

  Future<dynamic> _call(Future<dynamic> Function(ApiClient api) send) async {
    var api = _ref.read(apiClientProvider);
    if (api == null) {
      await _ref.read(authProvider.future);
      api = _ref.read(apiClientProvider);
    }
    if (api == null) {
      throw const ShoppingOrderException(ShoppingOrderFailure.ended);
    }
    try {
      return await send(api);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const ShoppingOrderException(ShoppingOrderFailure.ended);
      }
      if (e.isTransient) {
        throw const ShoppingOrderException(ShoppingOrderFailure.offline);
      }
      throw switch (e.reason) {
        'shopping_list_not_found' => const ShoppingOrderException(
          ShoppingOrderFailure.gone,
        ),
        _ when e.kind == ApiErrorKind.forbidden => const ShoppingOrderException(
          ShoppingOrderFailure.notAllowed,
        ),
        _ => ShoppingOrderException(
          ShoppingOrderFailure.refused,
          detail: e.message,
        ),
      };
    }
  }
}

final shoppingOrderingProvider = Provider<ShoppingOrdering>(
  ShoppingOrdering.new,
);
