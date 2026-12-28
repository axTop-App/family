// The kinds of waste of the household: what they are called, their colour
// and order, and whether they are put away.

import '../api/api_client.dart';
import '../api/api_exception.dart';
import 'waste_pickups.dart';

/// The longest name the server takes for a kind of waste.
const wasteTypeNameMax = 100;

/// The colours a kind of waste can be given, as the web app offers them.
const wasteTypeColors = [
  '#78808C',
  '#3B82F6',
  '#16A34A',
  '#D97706',
  '#059669',
  '#D946EF',
  '#EF4444',
  '#0891B2',
  '#EA580C',
  '#EC4899',
];

/// The colour a new kind starts with.
const wasteTypeColorDefault = '#16A34A';

/// The icon a kind has where none was chosen, as in the web app.
const wasteTypeIconDefault = 'trash-2';

/// A kind of waste the app can start from. The icon is a name of the
/// Lucide set the web app draws from, and the app with it.
enum WasteTypePreset {
  general('trash-2', '#78808C'),
  recycling('recycle', '#3B82F6'),
  organic('leaf', '#16A34A'),
  paper('newspaper', '#D97706'),
  glass('wine', '#059669'),
  bulky('armchair', '#D946EF');

  const WasteTypePreset(this.icon, this.color);

  final String icon;
  final String color;
}

/// One kind of waste as the server keeps it.
class WasteType {
  const WasteType({
    required this.id,
    required this.name,
    required this.color,
    this.icon,
    this.archived = false,
    this.sortOrder = 0,
  });

  final int id;
  final String name;

  /// `#RRGGBB`.
  final String color;

  /// The name of its icon in the web app.
  final String? icon;

  /// Put away: no longer to choose, its collections stay.
  final bool archived;

  /// Where it stands among the others; the smaller, the further up.
  final int sortOrder;

  /// A row of `/waste/types`, or `null` for one the app cannot read.
  static WasteType? fromRow(Map<String, dynamic> row) {
    final id = row['id'];
    final name = row['name'];
    final order = row['sort_order'];
    if (id is! int || name is! String || order is! int) return null;
    if (row['key'] != null) return null;
    final color = row['color'];
    final icon = row['icon'];
    final archived = row['archived'];
    return WasteType(
      id: id,
      name: name,
      color: color is String ? color : wasteTypeColorDefault,
      icon: icon is String ? icon : null,
      archived: archived == 1 || archived == true,
      sortOrder: order,
    );
  }
}

/// All kinds of waste among [rows], the archived ones too, in the order of
/// the household.
List<WasteType> wasteKindsOf(List<Map<String, dynamic>> rows) =>
    [for (final row in rows) ?WasteType.fromRow(row)]..sort((a, b) {
      final byOrder = a.sortOrder.compareTo(b.sortOrder);
      return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
    });

/// Name and colour of a kind of waste, as its sheet holds them.
class WasteTypeDraft {
  const WasteTypeDraft({required this.name, required this.color, this.icon});

  WasteTypeDraft.of(WasteType type)
    : name = type.name,
      color = type.color,
      icon = type.icon;

  final String name;
  final String color;

  /// The name of its icon in the Lucide set; `null` where none was chosen
  /// for a new kind: the server gives its own then.
  final String? icon;

  String get trimmedName => name.trim();
  bool get nameMissing => trimmedName.isEmpty;
  bool get nameTooLong => trimmedName.length > wasteTypeNameMax;

  /// Tells two contents apart: the same one sent again is the same try.
  String get print => '$trimmedName\u0000$color\u0000${icon ?? ''}';
}

List<Map<String, dynamic>> _rows(Object? answer) {
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  if (data is! List) throw const ApiException(ApiErrorKind.protocol);
  return data.whereType<Map<String, dynamic>>().toList();
}

/// Reads what the device holds of the waste area: the collections of the
/// coming months, whether and when the account is reminded for each kind,
/// the kinds themselves, the archived ones too, their rhythms, the paused
/// ones too, and the calendars that were read in.
Future<List<Map<String, dynamic>>> readWasteRows(
  ApiClient api,
  DateTime now,
) async {
  final window = wasteWindow(now);
  final pickups = _rows(
    await api.get(
      '/waste/occurrences',
      query: {'from': window.from, 'to': window.to},
    ),
  );
  final settings = _rows(await api.get('/waste/reminder-settings'));
  final types = _rows(
    await api.get('/waste/types', query: {'include_archived': '1'}),
  );
  final schedules = _rows(await api.get('/waste/schedules'));
  final sources = _rows(await api.get('/waste/sources'));
  return [...pickups, ...settings, ...types, ...schedules, ...sources];
}
