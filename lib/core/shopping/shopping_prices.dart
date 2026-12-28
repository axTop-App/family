import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';

/// The last time an item of this name was bought, as the server keeps it.
class LastPurchase {
  const LastPurchase({required this.priceCents, this.storeName, this.at});

  final int priceCents;
  final String? storeName;
  final DateTime? at;
}

/// The last purchase of an item called [name], leaving out the item
/// itself ([serverId]); `null` when there is none, without a connection or
/// when the server refuses. Asked again for every sheet, as the web app.
final shoppingLastPurchaseProvider = FutureProvider.autoDispose
    .family<LastPurchase?, (String, int?)>((ref, key) async {
      final (name, serverId) = key;
      if (name.trim().isEmpty) return null;
      final api = ref.read(apiClientProvider);
      if (api == null) return null;
      try {
        final answer = await api.get(
          '/shopping/price-history',
          query: {
            'name': name.trim(),
            'exclude_item_id': ?serverId?.toString(),
            'limit': '1',
          },
        );
        final rows = answer is Map ? answer['data'] : null;
        if (rows is! List || rows.isEmpty) return null;
        final row = rows.first;
        if (row is! Map || row['price_cents'] is! int) return null;
        final at = row['purchased_at'];
        return LastPurchase(
          priceCents: row['price_cents'] as int,
          storeName: row['store_name'] as String?,
          at: at is String ? DateTime.tryParse(at)?.toLocal() : null,
        );
      } on Object {
        return null;
      }
    });

/// The price a row counts with: the item's own, else what one of its name
/// cost when last bought. 0 is a price (a free item); `null` is none.
({int cents, bool estimated})? rowPrice(int? price, int? estimate) {
  final cents = price ?? estimate;
  if (cents == null || cents < 0) return null;
  return (cents: cents, estimated: price == null);
}

/// The sums of a list as the web app shows them: what is still to buy and
/// what is in the cart, each marked where an estimate is in it. A ticked
/// item counts with its estimate too: the cart is what the till will ask.
class ShoppingSummary {
  const ShoppingSummary({
    required this.pending,
    required this.purchased,
    required this.pendingEstimated,
    required this.purchasedEstimated,
  });

  final int pending;
  final int purchased;
  final bool pendingEstimated;
  final bool purchasedEstimated;

  int get total => pending + purchased;
  bool get totalEstimated => pendingEstimated || purchasedEstimated;
}

/// The sums of [items]; `null` where none has a price or an estimate.
ShoppingSummary? shoppingSummary(
  Iterable<({int? price, int? estimate, bool checked})> items,
) {
  var pending = 0, purchased = 0;
  var pendingEstimated = false, purchasedEstimated = false, any = false;
  for (final item in items) {
    final price = rowPrice(item.price, item.estimate);
    if (price == null) continue;
    any = true;
    if (item.checked) {
      purchased += price.cents;
      purchasedEstimated |= price.estimated;
    } else {
      pending += price.cents;
      pendingEstimated |= price.estimated;
    }
  }
  return any
      ? ShoppingSummary(
          pending: pending,
          purchased: purchased,
          pendingEstimated: pendingEstimated,
          purchasedEstimated: purchasedEstimated,
        )
      : null;
}
