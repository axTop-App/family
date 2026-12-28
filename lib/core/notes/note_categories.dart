/// The categories of the notes: the catalogue the account sees, as rows of
/// the area `notes` beside the notes themselves, and whether the account
/// may manage those of the household.
library;

const noteCategoryNameMax = 80;

/// How many categories the server takes for one note.
const noteCategoriesMax = 50;

/// What marks a row of the area as a category, and as the rights row.
const _categoryKind = 'category';
const _rightsKind = 'category_rights';

/// The key of the row that says what the account may do with the
/// categories.
const noteCategoryRightsId = 'category-rights';

/// The key of the row of the category [id].
String noteCategoryRowId(int id) => 'category:$id';

/// Whether [row] of the area is a category or the rights row, not a note.
bool isNoteCategoryRow(Map<String, dynamic> row) =>
    row['kind'] == _categoryKind || row['kind'] == _rightsKind;

/// The key of a category or rights row, `null` for any other row.
String? noteCategoryRowKey(Map<String, dynamic> row) {
  if (row['kind'] == _rightsKind) return noteCategoryRightsId;
  if (row['kind'] != _categoryKind) return null;
  final id = row['id'];
  return id is int ? noteCategoryRowId(id) : null;
}

/// A category of the server as the device keeps it.
Map<String, dynamic> noteCategoryRow(Map<String, dynamic> category) => {
  ...category,
  'kind': _categoryKind,
};

/// The row that keeps whether the account may manage the categories of the
/// household.
Map<String, dynamic> noteCategoryRightsRow({required bool manageHousehold}) => {
  'kind': _rightsKind,
  'can_manage_household': manageHousehold,
};

/// What `GET /notes/categories` (and the answer to a new order) says, as
/// rows: the rights row, then the categories.
List<Map<String, dynamic>> noteCategoryRows(Object? answer) {
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  final meta = answer is Map<String, dynamic> ? answer['meta'] : null;
  return [
    noteCategoryRightsRow(
      manageHousehold: meta is Map && meta['can_manage_household'] == true,
    ),
    if (data is List)
      for (final category in data)
        if (category is Map<String, dynamic> && category['id'] is int)
          noteCategoryRow(category),
  ];
}

class NoteCategory {
  const NoteCategory({
    required this.id,
    required this.name,
    this.household = false,
    this.sortOrder = 0,
  });

  final int id;
  final String name;

  /// Whether it belongs to the household. A personal one is seen and
  /// managed only by who filed it.
  final bool household;
  final int sortOrder;

  /// A category as the server names it, in the catalogue or at a note;
  /// `null` for one the app cannot read.
  static NoteCategory? fromRow(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final name = row['name'];
    final order = row['sort_order'];
    if (id is! int || name is! String || name.trim().isEmpty) return null;
    return NoteCategory(
      id: id,
      name: name.trim(),
      household: row['scope'] == 'household',
      sortOrder: order is int ? order : 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is NoteCategory &&
      other.id == id &&
      other.name == name &&
      other.household == household &&
      other.sortOrder == sortOrder;

  @override
  int get hashCode => Object.hash(id, name, household, sortOrder);

  @override
  String toString() =>
      'NoteCategory($id, $name, ${household ? 'household' : 'personal'}, '
      '$sortOrder)';
}

/// The order of the server: those of the household first, then by their
/// place, their name and their number.
int compareNoteCategories(NoteCategory a, NoteCategory b) {
  if (a.household != b.household) return a.household ? -1 : 1;
  final byPlace = a.sortOrder.compareTo(b.sortOrder);
  if (byPlace != 0) return byPlace;
  final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
  return byName != 0 ? byName : a.id.compareTo(b.id);
}

/// The catalogue among [rows], in the order of the server.
List<NoteCategory> noteCategoriesOf(List<Map<String, dynamic>> rows) => [
  for (final row in rows)
    if (row['kind'] == _categoryKind) ?NoteCategory.fromRow(row),
]..sort(compareNoteCategories);

/// Whether the server lets the account manage the categories of the
/// household. A device counts as its account without admin rights, so this
/// needs the capability, also for an admin.
bool canManageHouseholdCategories(List<Map<String, dynamic>> rows) => rows.any(
  (row) => row['kind'] == _rightsKind && row['can_manage_household'] == true,
);
