import '../api/api_client.dart';

// The household's pantry: products with their batches (one batch is one
// row at the server), where they are kept and how long they keep. The
// device holds what the sync read; the status (expired, soon, low) is
// worked out here, as the web app does, with the household's today.

const pantryArea = 'pantry';

/// The module whose right decides about the pantry, and the name under
/// which the household switches it off.
const pantryModule = 'pantry';

/// The units the server knows, in the web app's order. Tube, roll, box and
/// portion came after v2.100.0; an older server refuses them.
const pantryUnits = [
  'pcs',
  'g',
  'kg',
  'ml',
  'l',
  'pkg',
  'can',
  'bottle',
  'jar',
  'bag',
  'tube',
  'roll',
  'box',
  'portion',
];

/// The unit of a row as the server names it. One the app does not know
/// stays what it is: read as pieces it would be saved as pieces, and the
/// server would hang the batch onto another product.
String pantryUnitOf(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : 'pcs';

/// How many days ahead "soon" reaches.
const pantrySoonDays = 7;

/// The category the server puts what has none in.
const pantryDefaultCategory = 'Sonstiges';

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

double? _number(Object? value) => value is num ? value.toDouble() : null;

/// One batch: an amount of a product in one place, with one best-before
/// date.
class PantryItem {
  const PantryItem({
    required this.id,
    required this.name,
    this.quantity = 1,
    this.unit = 'pcs',
    this.locationId,
    this.locationName,
    this.category = pantryDefaultCategory,
    this.expiresOn,
    this.purchasedOn,
    this.minQuantity,
    this.notes,
    this.productId,
    this.version,
  });

  final int id;
  final String name;
  final double quantity;
  final String unit;
  final int? locationId;
  final String? locationName;
  final String category;

  /// Best before, `YYYY-MM-DD`; `null` where it keeps.
  final String? expiresOn;

  /// The day it was bought, `YYYY-MM-DD`; `null` where nobody said, and
  /// from servers before v2.104.0.
  final String? purchasedOn;

  /// The product's minimum, which the server sends along.
  final double? minQuantity;
  final String? notes;
  final int? productId;

  /// Counts the changes of the batch; `null` from a server that does not
  /// count them.
  final int? version;

  static PantryItem? of(Map row) {
    final id = row['id'];
    final name = _text(row['name']);
    if (id is! int || name == null) return null;
    final unit = row['unit'];
    return PantryItem(
      id: id,
      name: name,
      quantity: _number(row['quantity']) ?? 0,
      unit: pantryUnitOf(unit),
      locationId: row['location_id'] is int ? row['location_id'] as int : null,
      locationName: _text(row['location_name']),
      category: _text(row['category']) ?? pantryDefaultCategory,
      expiresOn: _text(row['expires_on']),
      purchasedOn: _text(row['purchased_on']),
      minQuantity: _number(row['min_quantity']),
      notes: _text(row['notes']),
      productId: row['product_id'] is int ? row['product_id'] as int : null,
      version: row['version'] is int ? row['version'] as int : null,
    );
  }
}

/// A place things are kept.
class PantryLocation {
  const PantryLocation({
    required this.id,
    required this.name,
    this.icon = 'package',
    this.sortOrder = 0,
  });

  final int id;
  final String name;
  final String icon;
  final int sortOrder;

  static PantryLocation? of(Map row) {
    final id = row['id'];
    final name = _text(row['name']);
    if (id is! int || name == null) return null;
    return PantryLocation(
      id: id,
      name: name,
      icon: _text(row['icon']) ?? 'package',
      sortOrder: row['sort_order'] is int ? row['sort_order'] as int : 0,
    );
  }
}

/// A product with all its batches; it outlives its last one.
class PantryProduct {
  const PantryProduct({
    required this.id,
    required this.name,
    this.unit = 'pcs',
    this.category = pantryDefaultCategory,
    this.minQuantity,
    this.matchCount = 0,
    this.batches = const [],
  });

  final int id;
  final String name;
  final String unit;
  final String category;
  final double? minQuantity;

  /// In how many wordings of recipe ingredients the household linked this
  /// product; they go when the product is deleted. 0 on a server that does
  /// not say.
  final int matchCount;
  final List<PantryItem> batches;

  /// The product with only [batches] of it.
  PantryProduct withBatches(List<PantryItem> batches) => PantryProduct(
    id: id,
    name: name,
    unit: unit,
    category: category,
    minQuantity: minQuantity,
    matchCount: matchCount,
    batches: batches,
  );

  /// The products this one can go into: the server adds up only what is in
  /// the same unit.
  List<PantryProduct> mergeTargets(PantryStock stock) => [
    for (final other in stock.products)
      if (other.id > 0 && other.id != id && other.unit == unit) other,
  ];

  double get total => batches.fold(0, (sum, item) => sum + item.quantity);

  /// Nothing left: with batches, when they add up to nothing; without,
  /// only where a minimum says something should be there.
  bool get out => batches.isEmpty ? (minQuantity ?? 0) > 0 : total <= 0;

  /// Not out, but at or under the minimum.
  bool get low {
    final min = minQuantity;
    return !out && min != null && min > 0 && total <= min;
  }

  /// What is missing to the minimum; `null` without one.
  double? get missing {
    final min = minQuantity;
    if (min == null || min <= 0) return null;
    final gap = min - total;
    return gap > 0 ? gap : null;
  }
}

/// The pantry as the device holds it.
class PantryStock {
  const PantryStock({
    this.products = const [],
    this.locations = const [],
    this.categories = const [],
  });

  final List<PantryProduct> products;
  final List<PantryLocation> locations;
  final List<String> categories;

  List<PantryItem> get items => [for (final p in products) ...p.batches];

  bool get isEmpty => products.isEmpty;

  PantryLocation? location(int? id) =>
      locations.where((l) => l.id == id).firstOrNull;

  PantryItem? item(int id) => items.where((i) => i.id == id).firstOrNull;

  /// The products that need somebody on [today]: out, running low or with
  /// a batch past its date, each one once, as `GET /kitchen/summary`
  /// counts them.
  int attention(DateTime today) => products
      .where(
        (p) => p.out || p.low || p.batches.any((b) => pantryExpired(b, today)),
      )
      .length;

  /// Builds products and their batches from the rows the device keeps. A
  /// batch whose product the device does not know becomes a product of
  /// its own.
  static PantryStock of(List<Map<String, dynamic>> rows) {
    final items = <PantryItem>[];
    final products = <int, Map<String, dynamic>>{};
    final locations = <PantryLocation>[];
    final categories = <(int, String)>[];
    for (final row in rows) {
      switch (row['row']) {
        case 'item':
          if (PantryItem.of(row) case final item?) items.add(item);
        case 'product':
          if (row['id'] is int) products[row['id'] as int] = row;
        case 'location':
          if (PantryLocation.of(row) case final location?) {
            locations.add(location);
          }
        case 'category':
          if (_text(row['name']) case final name?) {
            categories.add((
              row['sort_order'] is int ? row['sort_order'] as int : 0,
              name,
            ));
          }
      }
    }
    locations.sort((a, b) {
      final order = a.sortOrder.compareTo(b.sortOrder);
      return order != 0 ? order : a.id.compareTo(b.id);
    });
    categories.sort((a, b) => a.$1.compareTo(b.$1));
    final byProduct = <int, List<PantryItem>>{};
    final loose = <PantryItem>[];
    for (final item in items) {
      final product = item.productId;
      if (product != null && products.containsKey(product)) {
        byProduct.putIfAbsent(product, () => []).add(item);
      } else {
        loose.add(item);
      }
    }
    int place(PantryItem item) {
      final index = locations.indexWhere((l) => l.id == item.locationId);
      return index < 0 ? locations.length : index;
    }

    final built =
        [
          for (final MapEntry(key: id, value: row) in products.entries)
            if (_text(row['name']) case final name?)
              PantryProduct(
                id: id,
                name: name,
                unit: pantryUnitOf(row['unit']),
                category: _text(row['category']) ?? pantryDefaultCategory,
                minQuantity: _number(row['min_quantity']),
                matchCount: row['match_count'] is int
                    ? row['match_count'] as int
                    : 0,
                batches: (byProduct[id] ?? [])
                  ..sort((a, b) {
                    final where = place(a).compareTo(place(b));
                    if (where != 0) return where;
                    return (a.expiresOn ?? '9999').compareTo(
                      b.expiresOn ?? '9999',
                    );
                  }),
              ),
          for (final item in loose)
            PantryProduct(
              id: -item.id,
              name: item.name,
              unit: item.unit,
              category: item.category,
              minQuantity: item.minQuantity,
              batches: [item],
            ),
        ]..sort((a, b) {
          final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
          return byName != 0 ? byName : a.id.compareTo(b.id);
        });
    return PantryStock(
      products: built,
      locations: locations,
      categories: [for (final (_, name) in categories) name],
    );
  }
}

/// Days from [today] to the best-before date of [item]: negative when it
/// is past; `null` without a date.
int? pantryDaysLeft(PantryItem item, DateTime today) =>
    _daysTo(item.expiresOn, today);

/// How many days ago [item] was bought; `null` without a date.
int? pantryDaysSinceBought(PantryItem item, DateTime today) =>
    switch (_daysTo(item.purchasedOn, today)) {
      final days? => -days,
      null => null,
    };

int? _daysTo(String? date, DateTime today) {
  if (date == null || date.length < 10) return null;
  final day = DateTime.utc(
    int.parse(date.substring(0, 4)),
    int.parse(date.substring(5, 7)),
    int.parse(date.substring(8, 10)),
  );
  final from = DateTime.utc(today.year, today.month, today.day);
  return day.difference(from).inDays;
}

bool pantryExpired(PantryItem item, DateTime today) =>
    (pantryDaysLeft(item, today) ?? 0) < 0;

/// Within [pantrySoonDays], today included, and not past yet.
bool pantrySoon(PantryItem item, DateTime today) {
  final days = pantryDaysLeft(item, today);
  return days != null && days >= 0 && days <= pantrySoonDays;
}

/// What "−" and "+" change at once, as in the web app.
double pantryStep(String unit) => switch (unit) {
  'g' || 'ml' => 100,
  'kg' || 'l' => 0.5,
  _ => 1,
};

/// How the rows of the area are told apart.
String? pantryRowId(Map<String, dynamic> row) => switch (row['row']) {
  'category' => 'category:${row['name']}',
  final String kind when row['id'] is int => '$kind:${row['id']}',
  _ => null,
};

/// The rows the device keeps from the answer of `GET /pantry`.
List<Map<String, dynamic>> pantryRows(Object? answer) {
  if (answer is! Map) return const [];
  Iterable<Map<String, dynamic>> of(Object? list, String kind) => [
    if (list is List)
      for (final row in list)
        if (row is Map<String, dynamic>) {...row, 'row': kind},
  ];
  return [
    ...of(answer['data'], 'item'),
    ...of(answer['products'], 'product'),
    ...of(answer['locations'], 'location'),
    ...of(answer['categories'], 'category'),
  ];
}

Future<List<Map<String, dynamic>>> readPantryRows(ApiClient api) async =>
    pantryRows(await api.get('/pantry'));
