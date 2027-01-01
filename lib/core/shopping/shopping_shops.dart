import '../db/database.dart';

// The planned store of an item: a filter and a grouping of the list by it.
// Both belong to the device and the list, as in the web app.

/// Which items of a list show: all, those for no store, or those for one.
sealed class ShopFilter {
  const ShopFilter();

  /// Reads what [key] wrote; anything else shows all.
  factory ShopFilter.of(String? key) => switch (key) {
    'none' => const NoShop(),
    final String key when (int.tryParse(key) ?? 0) > 0 => OneShop(
      int.parse(key),
    ),
    _ => const AllShops(),
  };

  String get key;
}

class AllShops extends ShopFilter {
  const AllShops();

  @override
  String get key => 'all';
}

class NoShop extends ShopFilter {
  const NoShop();

  @override
  String get key => 'none';
}

class OneShop extends ShopFilter {
  const OneShop(this.id);

  /// The store at the server.
  final int id;

  @override
  String get key => '$id';
}

String shopFilterKey(int list) => 'shopping_shop_filter_$list';

String shopGroupingKey(int list) => 'shopping_by_shop_$list';

/// A list as the page shows it with [stores], the ones the household has.
class ShoppingShops {
  ShoppingShops(this.stores, this.items, {ShopFilter filter = const AllShops()})
    : filter = filter is OneShop && !stores.any((s) => s.id == filter.id)
          // A store kept here and deleted since hides nothing.
          ? const AllShops()
          : filter;

  final List<ShoppingStoreRow> stores;
  final List<ShoppingItemRow> items;
  final ShopFilter filter;

  /// Where [item] is to be bought; `null` for no store and one that is gone.
  ShoppingStoreRow? storeOf(ShoppingItemRow item) {
    for (final store in stores) {
      if (store.id == item.plannedStoreId) return store;
    }
    return null;
  }

  late final _planned = {for (final item in items) ?storeOf(item)?.id};

  /// Whether the list plans at all; without, there is nothing to choose.
  bool get plans => _planned.isNotEmpty;

  /// The stores to filter by: those of an item, and the one chosen.
  late final choices = [
    for (final store in stores)
      if (_planned.contains(store.id) || filter.key == '${store.id}') store,
  ];

  late final shown = [
    for (final item in items)
      if (switch (filter) {
        AllShops() => true,
        NoShop() => storeOf(item) == null,
        OneShop(:final id) => storeOf(item)?.id == id,
      })
        item,
  ];

  /// [open] by store, those without one last; within a store as the
  /// [categories] stand, one gone from them last, and as sorted there.
  List<(ShoppingStoreRow?, List<ShoppingItemRow>)> byShop(
    List<ShoppingItemRow> open,
    List<String> categories,
  ) {
    int place(ShoppingItemRow item) {
      final at = categories.indexOf(item.category);
      return at < 0 ? categories.length : at;
    }

    final sorted = open.indexed.toList()
      ..sort((a, b) {
        final byPlace = place(a.$2).compareTo(place(b.$2));
        return byPlace != 0 ? byPlace : a.$1.compareTo(b.$1);
      });
    return [
      for (final store in <ShoppingStoreRow?>[...stores, null])
        if ([
              for (final (_, item) in sorted)
                if (storeOf(item)?.id == store?.id) item,
            ]
            case final inside when inside.isNotEmpty)
          (store, inside),
    ];
  }
}
