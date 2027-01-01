import 'pantry.dart';

// Taking what was bought into the pantry, as the web app proposes it: the
// amount and unit read from the free text of the shopping item, the place
// from what the pantry already holds.

/// The words a unit may be written as, German and English, as the web app
/// reads them; in lower case, without a closing dot.
const _unitWords = {
  'pcs': 'pcs',
  'pc': 'pcs',
  'piece': 'pcs',
  'pieces': 'pcs',
  'stück': 'pcs',
  'stk': 'pcs',
  'g': 'g',
  'kg': 'kg',
  'ml': 'ml',
  'l': 'l',
  'pkg': 'pkg',
  'pack': 'pkg',
  'packs': 'pkg',
  'pck': 'pkg',
  'pkt': 'pkg',
  'packung': 'pkg',
  'packungen': 'pkg',
  'can': 'can',
  'cans': 'can',
  'tin': 'can',
  'tins': 'can',
  'dose': 'can',
  'dosen': 'can',
  'bottle': 'bottle',
  'bottles': 'bottle',
  'btl': 'bottle',
  'flasche': 'bottle',
  'flaschen': 'bottle',
  'jar': 'jar',
  'jars': 'jar',
  'glas': 'jar',
  'gläser': 'jar',
  'bag': 'bag',
  'bags': 'bag',
  'beutel': 'bag',
  'tube': 'tube',
  'tubes': 'tube',
  'tuben': 'tube',
  'roll': 'roll',
  'rolls': 'roll',
  'rolle': 'roll',
  'rollen': 'roll',
  'box': 'box',
  'boxes': 'box',
  'karton': 'box',
  'kartons': 'box',
  'portion': 'portion',
  'portions': 'portion',
  'portionen': 'portion',
};

/// Whether [word], in lower case and without its dot, names a unit.
bool isUnitWord(String word) => _unitWords.containsKey(word);

/// The amount and unit in the free text of a shopping item: "500 g",
/// "1,5 kg", "3 Dosen". Where it says no amount, or one that cannot be
/// read for certain, it is one piece. [decimal] is the separator of the
/// language, "," or ".".
({double quantity, String unit}) parseShoppingQuantity(
  String? text,
  String decimal,
) {
  const fallback = (quantity: 1.0, unit: 'pcs');
  final source = (text ?? '').trim();
  final other = decimal == ',' ? '.' : ',';
  final match = RegExp('^(\\d+(?:${RegExp.escape(decimal)}\\d+)?)')
      .firstMatch(source);
  if (match == null) return fallback;
  final rest = source.substring(match.end);
  // "1.000 g" in German, "1,5" in English, "1," at all: not certain.
  if (rest.startsWith(other) || rest.startsWith(decimal)) return fallback;
  final quantity = double.tryParse(match.group(1)!.replaceAll(decimal, '.'));
  if (quantity == null || quantity <= 0) return fallback;
  final word = RegExp(r'^\s*(\p{L}+)\.?', unicode: true).firstMatch(rest);
  final unit = word == null ? null : _unitWords[word.group(1)!.toLowerCase()];
  return (quantity: quantity, unit: unit ?? 'pcs');
}

/// The key under which names count as the same, as the server and the web
/// app build it.
String pantryMatchKey(String name) =>
    name.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

/// What the page proposes for one shopping item.
typedef PantryImportPreset = ({double quantity, String unit, int? locationId});

/// Proposes amount, unit and place for a shopping item [name] in
/// [category] with the free [quantity] text, as the web app does:
/// - a pantry row of the same name gives the place, and its unit where the
///   text says none; one with the same unit comes first;
/// - otherwise the place most rows of the category are kept in;
/// - otherwise the first place.
PantryImportPreset pantryImportPreset({
  required String name,
  required String category,
  required String? quantity,
  required String decimal,
  required PantryStock stock,
}) {
  final parsed = parseShoppingQuantity(quantity, decimal);
  final key = pantryMatchKey(name);
  final same = [
    for (final item in pantryRowsInOrder(stock))
      if (key.isNotEmpty && pantryMatchKey(item.name) == key) item,
  ];
  if (same.isNotEmpty) {
    final row =
        same.where((item) => item.unit == parsed.unit).firstOrNull ??
        same.first;
    return (
      quantity: parsed.quantity,
      unit: parsed.unit == 'pcs' ? row.unit : parsed.unit,
      locationId: row.locationId,
    );
  }
  final counts = <int, int>{};
  for (final item in pantryRowsInOrder(stock)) {
    final place = item.locationId;
    if (place == null || item.category != category) continue;
    counts[place] = (counts[place] ?? 0) + 1;
  }
  int? best;
  for (final MapEntry(:key, :value) in counts.entries) {
    if (best == null || value > counts[best]!) best = key;
  }
  return (
    quantity: parsed.quantity,
    unit: parsed.unit,
    locationId: best ?? stock.locations.firstOrNull?.id,
  );
}

/// The pantry rows as the server lists them: those with a place first, by
/// the order of the places, then by name and id; those without last.
List<PantryItem> pantryRowsInOrder(PantryStock stock) {
  int place(PantryItem item) {
    final index = stock.locations.indexWhere((l) => l.id == item.locationId);
    return index < 0 ? stock.locations.length : index;
  }

  return [...stock.items]..sort((a, b) {
    final byPlace = place(a).compareTo(place(b));
    if (byPlace != 0) return byPlace;
    final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return byName != 0 ? byName : a.id.compareTo(b.id);
  });
}
