// The inventory of the household as the device shows it: rows of the server
// read into categories, places and things, their order and the search, when
// a warranty ends, what is due, and what the account may do.

import '../areas/day_keys.dart';

/// The name of the area, on the server and in the rows on the device.
const inventoryArea = 'inventory';

/// How many days ahead a date counts as due soon, and how many days back a
/// warranty that ended still shows. The web app's numbers.
const inventoryAlertDays = 30;

const inventoryVendorMax = 100;

/// How long the name of a place or of a category may be.
const inventoryGroupNameMax = 100;
const inventoryNoteMax = 5000;

/// How long the label of an entry in the service log may be.
const serviceLogLabelMax = 100;

/// The most receipts the server takes for one thing.
const inventoryReceiptsMax = 100;

// What the row of a thing does not keep: the photo (megabytes in every
// answer, it lies in a file of its own).
const _notKept = ['photo_data', 'category_icon'];

/// What tells one row of the area apart: a category, a place, a thing or
/// the history of a thing. Places and things are numbered each for
/// themselves.
String? inventoryRowId(Map<String, dynamic> row) {
  if (row['history_of'] case final int item) return inventoryHistoryId(item);
  final id = row['id'];
  if (!row.containsKey('category')) {
    final key = row['key'];
    if (key is String && key.isNotEmpty) return 'category:$key';
    if (row.containsKey('parent_id')) return id is int ? 'location:$id' : null;
  }
  return id is int ? '$id' : null;
}

/// The places in the answer of `/inventory/locations` as the device keeps
/// them: each for itself, a place inside another with its `parent_id`.
List<Map<String, dynamic>> inventoryLocationRows(
  List<Map<String, dynamic>> tree,
) => [
  for (final place in tree) ...[
    {...place}..remove('subcategories'),
    if (place['subcategories'] case final List inside)
      for (final child in inside.whereType<Map<String, dynamic>>())
        {...child}..remove('subcategories'),
  ],
];

/// Under what the history of the thing [item] lies among the rows.
String inventoryHistoryId(int item) => 'history:$item';

/// The thing whose history lies under [id]; `null` for another row.
int? inventoryHistoryItem(String id) =>
    id.startsWith('history:') ? int.tryParse(id.substring(8)) : null;

/// The history of the thing [item] as the device keeps it, from what
/// `/inventory/items/:id/history` answers; `null` for an answer the app
/// cannot read.
Map<String, dynamic>? inventoryHistoryRow(int item, Object? data) {
  if (data is! Map<String, dynamic>) return null;
  final timeline = data['timeline'];
  final total = data['total'];
  if (timeline is! List) return null;
  return {
    'history_of': item,
    'timeline': timeline.whereType<Map<String, dynamic>>().toList(),
    'total': total is num ? total : 0,
  };
}

/// [timeline] with the entry of the service log [log], as the server
/// answered it, in the place its day gives it; an entry of the same number
/// goes.
List<Map<String, dynamic>> historyWithLog(
  List<Map<String, dynamic>> timeline,
  Map<String, dynamic> log,
) => _inServerOrder([
  ...historyWithoutLog(timeline, log['id']),
  {
    'type': 'service_log',
    'id': log['id'],
    'date': log['performed_on'],
    'label': log['label'],
    'odometer': log['odometer'],
    'vendor': log['vendor'],
    'note': log['note'],
  },
]);

/// [timeline] without the entry [id] of the service log.
List<Map<String, dynamic>> historyWithoutLog(
  List<Map<String, dynamic>> timeline,
  Object? id,
) => [
  for (final row in timeline)
    if (row['type'] != 'service_log' || row['id'] != id) row,
];

// By day, the newest first; on one day the service log by number, the
// highest first, then bookings, then documents, each as they came.
List<Map<String, dynamic>> _inServerOrder(List<Map<String, dynamic>> rows) {
  int kind(Map<String, dynamic> row) => switch (row['type']) {
    'service_log' => 0,
    'budget_entry' => 1,
    _ => 2,
  };
  final placed = rows.indexed.toList()
    ..sort((a, b) {
      final byDay = '${b.$2['date']}'.compareTo('${a.$2['date']}');
      if (byDay != 0) return byDay;
      final byKind = kind(a.$2) - kind(b.$2);
      if (byKind != 0) return byKind;
      final first = a.$2['id'];
      final second = b.$2['id'];
      if (kind(a.$2) == 0 && first is int && second is int) {
        return second - first;
      }
      return a.$1 - b.$1;
    });
  return [for (final (_, row) in placed) row];
}

/// A thing as the device keeps it: without its photo, which lies in a file
/// of its own, and with what tells that photo from another one.
Map<String, dynamic> inventoryItemRow(Map<String, dynamic> row) {
  final kept = {...row};
  final key = photoKeyOf(row['photo_data']);
  _notKept.forEach(kept.remove);
  kept.remove('photo_key');
  if (key != null) kept['photo_key'] = key;
  return kept;
}

/// What tells one photo from another: its length and a sum over its text.
/// `null` for what is no photo.
String? photoKeyOf(Object? dataUrl) {
  if (dataUrl is! String || dataUrl.isEmpty) return null;
  // FNV-1a, 32 bits.
  var sum = 0x811c9dc5;
  for (final unit in dataUrl.codeUnits) {
    sum = ((sum ^ unit) * 0x01000193) & 0xffffffff;
  }
  return '${dataUrl.length.toRadixString(16)}-'
      '${sum.toRadixString(16).padLeft(8, '0')}';
}

class InventoryCategory {
  const InventoryCategory({
    required this.key,
    this.name,
    this.builtIn = false,
    this.tracksOdometer = false,
    this.icon,
  });

  final String key;

  /// The name the household gave it. The built-in ones carry none worth
  /// showing; the app names them itself.
  final String? name;
  final bool builtIn;

  /// Whether things of this category have a reading of kilometres or miles.
  final bool tracksOdometer;

  /// A name of the Lucide set.
  final String? icon;

  static InventoryCategory? fromRow(Map<String, dynamic> row) {
    final key = row['key'];
    if (row.containsKey('category') || key is! String || key.isEmpty) {
      return null;
    }
    return InventoryCategory(
      key: key,
      name: _text(row['name']),
      builtIn: _text(row['label_key']) != null,
      tracksOdometer: _flag(row['tracks_odometer']),
      icon: _text(row['icon']),
    );
  }
}

/// Where things are kept: a place, or a place inside one.
class InventoryLocation {
  const InventoryLocation({
    required this.id,
    required this.name,
    this.parentId,
    this.sortOrder = 0,
  });

  final int id;
  final String name;

  /// The place it lies in; `null` for a place of its own.
  final int? parentId;
  final int sortOrder;

  static InventoryLocation? fromRow(Map<String, dynamic> row) {
    final id = row['id'];
    final name = _text(row['name']);
    final parent = row['parent_id'];
    final order = row['sort_order'];
    if (row.containsKey('category') ||
        !row.containsKey('parent_id') ||
        id is! int ||
        name == null) {
      return null;
    }
    return InventoryLocation(
      id: id,
      name: name,
      parentId: parent is int ? parent : null,
      sortOrder: order is int ? order : 0,
    );
  }
}

/// A place as a form offers it: [path] names it with the place it lies in,
/// as the server does ("Keller · Regal 2").
typedef InventoryPlace = ({int id, String path});

/// A place of the upper level with the places inside it.
typedef InventoryPlaceGroup = ({
  InventoryLocation place,
  List<InventoryLocation> inside,
});

/// The places among [rows] as the household ordered them: those of the
/// upper level, each with the ones inside it.
List<InventoryPlaceGroup> inventoryPlaceTreeOf(
  List<Map<String, dynamic>> rows,
) {
  final all = [for (final row in rows) ?InventoryLocation.fromRow(row)];
  int inOrder(InventoryLocation a, InventoryLocation b) {
    final byOrder = a.sortOrder.compareTo(b.sortOrder);
    if (byOrder != 0) return byOrder;
    final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return byName != 0 ? byName : a.id.compareTo(b.id);
  }

  final ids = {for (final place in all) place.id};
  // A place whose own place the device does not hold stands for itself.
  final roots =
      all.where((p) => p.parentId == null || !ids.contains(p.parentId)).toList()
        ..sort(inOrder);
  return [
    for (final root in roots)
      (
        place: root,
        inside: all.where((p) => p.parentId == root.id).toList()..sort(inOrder),
      ),
  ];
}

/// The places among [rows] in the order of the household, each place
/// followed by the ones inside it.
List<InventoryPlace> inventoryPlacesOf(List<Map<String, dynamic>> rows) => [
  for (final group in inventoryPlaceTreeOf(rows)) ...[
    (id: group.place.id, path: group.place.name),
    for (final child in group.inside)
      (id: child.id, path: '${group.place.name} · ${child.name}'),
  ],
];

/// A date of a thing the household keeps an eye on, like an inspection.
class TrackedDate {
  const TrackedDate({
    required this.id,
    required this.label,
    required this.day,
    this.intervalMonths,
    this.reminderDays,
  });

  final int id;
  final String label;
  final DateTime day;

  /// How many days before it the household is reminded; `null` where the
  /// server names none.
  final int? reminderDays;

  /// After how many months it comes again; `null` for once.
  final int? intervalMonths;

  static TrackedDate? _of(Object? entry) {
    if (entry is! Map) return null;
    final id = entry['id'];
    final day = parseDayKey(entry['date']);
    final months = entry['interval_months'];
    final lead = entry['reminder_offset_days'];
    if (id is! int || day == null) return null;
    return TrackedDate(
      reminderDays: lead is int && lead >= 0 ? lead : null,
      id: id,
      label: _text(entry['label']) ?? '',
      day: day,
      intervalMonths: months is int && months > 0 ? months : null,
    );
  }
}

class InventoryItem {
  const InventoryItem({
    required this.id,
    required this.name,
    this.category = 'other',
    this.brand,
    this.model,
    this.serialNumber,
    this.accountUsername,
    this.locationPath,
    this.purchaseDate,
    this.purchasePrice,
    this.currency,
    this.vendor,
    this.warrantyMonths,
    this.condition,
    this.status = 'active',
    this.notes,
    this.createdBy,
    this.odometer,
    this.odometerUnit,
    this.odometerOn,
    this.photoKey,
    this.dates = const [],
    this.receipts,
    this.bookings = const [],
  });

  final int id;
  final String name;
  final String category;
  final String? brand;
  final String? model;
  final String? serialNumber;
  final String? accountUsername;

  /// Where it is, as the server writes it: "Keller · Regal 2".
  final String? locationPath;
  final DateTime? purchaseDate;

  /// `null` also where the account may not see prices.
  final num? purchasePrice;
  final String? currency;
  final String? vendor;
  final int? warrantyMonths;

  /// `new`, `good`, `fair` or `poor`.
  final String? condition;

  /// `active`, `sold`, `disposed` or `lost`.
  final String status;
  final String? notes;
  final int? createdBy;
  final int? odometer;
  final String? odometerUnit;
  final DateTime? odometerOn;

  /// Names the photo of the thing among the files the device keeps; `null`
  /// where it has none.
  final String? photoKey;

  /// By day, the earliest first.
  final List<TrackedDate> dates;

  /// The documents attached to the thing that the account may see; `null`
  /// where it may not read documents at all.
  final List<InventoryReceipt>? receipts;

  /// The bookings linked to the thing that the account may see, the newest
  /// first.
  final List<InventoryBooking> bookings;

  /// A row of `/inventory/items`, or `null` for one the app cannot read.
  static InventoryItem? fromRow(Map<String, dynamic> row) {
    final id = row['id'];
    final name = _text(row['name']);
    if (id is! int || name == null || !row.containsKey('category')) {
      return null;
    }
    final price = row['purchase_price'];
    final months = row['warranty_months'];
    final createdBy = row['created_by'];
    final odometer = row['odometer'];
    final tracked = row['tracked_dates'];
    final attached = row['attachments'];
    final linked = row['linked_entries'];
    return InventoryItem(
      id: id,
      name: name,
      category: _text(row['category']) ?? 'other',
      brand: _text(row['brand']),
      model: _text(row['model']),
      serialNumber: _text(row['serial_number']),
      accountUsername: _text(row['account_username']),
      locationPath: _text(row['location_path']),
      purchaseDate: parseDayKey(row['purchase_date']),
      purchasePrice: price is num ? price : null,
      currency: _text(row['currency']),
      vendor: _text(row['vendor']),
      warrantyMonths: months is int ? months : null,
      condition: _text(row['condition']),
      status: _text(row['status']) ?? 'active',
      notes: _text(row['notes']),
      createdBy: createdBy is int ? createdBy : null,
      odometer: odometer is int ? odometer : null,
      odometerUnit: _text(row['odometer_unit']),
      odometerOn: parseDayKey(row['odometer_on']),
      photoKey: _text(row['photo_key']),
      dates: [
        if (tracked is List)
          for (final entry in tracked) ?TrackedDate._of(entry),
      ]..sort((a, b) => a.day.compareTo(b.day)),
      receipts: attached is List
          ? [for (final entry in attached) ?InventoryReceipt._of(entry)]
          : null,
      bookings: [
        if (linked is List)
          for (final entry in linked) ?InventoryBooking._of(entry),
      ],
    );
  }
}

/// A document attached to a thing.
class InventoryReceipt {
  const InventoryReceipt({required this.documentId, required this.name});

  final int documentId;

  /// The name of the document, else that of its file.
  final String name;

  static InventoryReceipt? _of(Object? entry) {
    if (entry is! Map<String, dynamic>) return null;
    final id = entry['document_id'];
    if (id is! int) return null;
    return InventoryReceipt(
      documentId: id,
      name: _text(entry['name']) ?? _text(entry['original_name']) ?? '',
    );
  }
}

/// A booking of the budget linked to a thing.
class InventoryBooking {
  const InventoryBooking({
    required this.entryId,
    required this.title,
    required this.amount,
    this.role = 'purchase',
    this.day,
  });

  final int entryId;
  final String title;

  /// As the budget holds it: what was spent is below zero.
  final num amount;

  /// `purchase`, `refund`, `instalment`, `maintenance` or `accessory`.
  final String role;
  final DateTime? day;

  static InventoryBooking? _of(Object? entry) {
    if (entry is! Map<String, dynamic>) return null;
    final id = entry['entry_id'];
    final amount = entry['amount'];
    if (id is! int || amount is! num) return null;
    return InventoryBooking(
      entryId: id,
      title: _text(entry['title']) ?? '',
      amount: amount,
      role: _text(entry['role']) ?? 'purchase',
      day: parseDayKey(entry['date']),
    );
  }
}

/// What happened to a thing, the newest first, as the device read it last.
class InventoryHistory {
  const InventoryHistory({this.entries = const [], this.total = 0});

  final List<HistoryEntry> entries;

  /// The sum of the bookings among [entries]; 0 without any.
  final num total;
}

/// The readings of a thing over time, as the web app draws them: every
/// entry of the service log with a reading, and the thing's own reading
/// where no entry lies on its day; the oldest first.
List<({DateTime day, int value})> odometerPoints(
  InventoryHistory? history, {
  int? odometer,
  DateTime? odometerOn,
}) {
  final points = <({DateTime day, int value})>[
    for (final entry in history?.entries ?? const <HistoryEntry>[])
      if (entry case HistoryLog(:final day?, odometer: final value?))
        (day: day, value: value),
  ];
  if (odometer != null &&
      odometerOn != null &&
      !points.any((point) => point.day == odometerOn)) {
    points.add((day: odometerOn, value: odometer));
  }
  return points..sort((a, b) => a.day.compareTo(b.day));
}

/// One line of the history of a thing.
sealed class HistoryEntry {
  const HistoryEntry({required this.id, required this.label, this.day});

  final int id;
  final String label;
  final DateTime? day;

  static HistoryEntry? _of(Map<String, dynamic> row) {
    final id = row['id'];
    if (id is! int) return null;
    final label = _text(row['label']) ?? '';
    final day = parseDayKey(row['date']);
    final odometer = row['odometer'];
    final amount = row['amount'];
    return switch (row['type']) {
      'service_log' => HistoryLog(
        id: id,
        label: label,
        day: day,
        odometer: odometer is int ? odometer : null,
        vendor: _text(row['vendor']),
        note: _text(row['note']),
      ),
      'budget_entry' when amount is num => HistoryBooking(
        id: id,
        label: label,
        day: day,
        amount: amount,
        role: _text(row['role']) ?? 'maintenance',
      ),
      'document' => HistoryDocument(id: id, label: label, day: day),
      _ => null,
    };
  }
}

/// An entry of the service log: [id] is its number there.
class HistoryLog extends HistoryEntry {
  const HistoryLog({
    required super.id,
    required super.label,
    super.day,
    this.odometer,
    this.vendor,
    this.note,
  });

  final int? odometer;
  final String? vendor;
  final String? note;
}

/// A booking for maintenance or an accessory: [id] is its number in the
/// budget.
class HistoryBooking extends HistoryEntry {
  const HistoryBooking({
    required super.id,
    required super.label,
    required this.amount,
    this.role = 'maintenance',
    super.day,
  });

  final num amount;
  final String role;
}

/// A document, on the day it was attached: [id] is its number among the
/// documents.
class HistoryDocument extends HistoryEntry {
  const HistoryDocument({required super.id, required super.label, super.day});
}

/// The history of the thing [item] among [rows]; `null` where the device
/// never read it.
InventoryHistory? inventoryHistoryOf(
  List<Map<String, dynamic>> rows,
  int item,
) {
  for (final row in rows) {
    if (row['history_of'] != item) continue;
    final timeline = row['timeline'];
    final total = row['total'];
    return InventoryHistory(
      entries: [
        if (timeline is List)
          for (final entry in timeline.whereType<Map<String, dynamic>>())
            ?HistoryEntry._of(entry),
      ],
      total: total is num ? total : 0,
    );
  }
  return null;
}

String? _text(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}

bool _flag(Object? value) => value == true || value == 1;

/// The categories among [rows], in the order of the household.
List<InventoryCategory> inventoryCategoriesOf(
  List<Map<String, dynamic>> rows,
) => [for (final row in rows) ?InventoryCategory.fromRow(row)];

/// The things among [rows], by name. Rows the app cannot read are left out.
List<InventoryItem> inventoryItemsOf(List<Map<String, dynamic>> rows) =>
    [for (final row in rows) ?InventoryItem.fromRow(row)]..sort((a, b) {
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return byName != 0 ? byName : a.id.compareTo(b.id);
    });

/// What the things in [currency] cost together, as the web app's
/// `computeMetrics`: the purchase prices, not a value of today; a price in
/// another currency is left out rather than added unconverted. Counted in
/// cents, so that the sum comes out exact.
num inventoryTotal(List<InventoryItem> items, String currency) {
  var cents = 0;
  for (final item in items) {
    final price = item.purchasePrice;
    if (price != null && item.currency == currency) {
      cents += (price * 100).round();
    }
  }
  return cents / 100;
}

/// The things whose name, brand, model or serial number contain [query].
List<InventoryItem> searchInventory(List<InventoryItem> items, String query) {
  final wanted = query.trim().toLowerCase();
  if (wanted.isEmpty) return items;
  bool has(String? text) => text != null && text.toLowerCase().contains(wanted);
  return [
    for (final item in items)
      if (has(item.name) ||
          has(item.brand) ||
          has(item.model) ||
          has(item.serialNumber))
        item,
  ];
}

/// The things of one category. [category] is `null` for those whose
/// category the device does not know.
typedef InventoryGroup = ({
  InventoryCategory? category,
  List<InventoryItem> items,
});

/// [items] by category in the order of [categories]; categories without
/// things are left out, things of an unknown category come last.
List<InventoryGroup> inventoryGroups(
  List<InventoryItem> items,
  List<InventoryCategory> categories,
) {
  final known = {for (final category in categories) category.key};
  final unknown = [
    for (final item in items)
      if (!known.contains(item.category)) item,
  ];
  return [
    for (final category in categories)
      if (items.where((i) => i.category == category.key).toList() case final own
          when own.isNotEmpty)
        (category: category, items: own),
    if (unknown.isNotEmpty) (category: null, items: unknown),
  ];
}

/// The last day of the warranty: the day of the purchase so many months
/// on, or the last day of that month where it has no such day.
DateTime? warrantyEnd(InventoryItem item) {
  final bought = item.purchaseDate;
  final months = item.warrantyMonths;
  if (bought == null || months == null) return null;
  final lastDay = DateTime.utc(bought.year, bought.month + months + 1, 0).day;
  return DateTime.utc(
    bought.year,
    bought.month + months,
    bought.day < lastDay ? bought.day : lastDay,
  );
}

enum DueState { overdue, soon, later }

/// How [day] stands on [today].
DueState dueState(DateTime day, DateTime today) {
  final days = daysBetween(today, day);
  if (days < 0) return DueState.overdue;
  return days <= inventoryAlertDays ? DueState.soon : DueState.later;
}

/// The most pressing of a thing: a tracked date, or its warranty where
/// [label] is `null`.
class Deadline {
  const Deadline({
    required this.day,
    required this.days,
    required this.state,
    this.label,
  });

  final DateTime day;

  /// Whole days from today; negative once it has passed.
  final int days;
  final DueState state;

  /// The name of the tracked date; `null` for the warranty.
  final String? label;

  bool get isWarranty => label == null;
}

/// What a thing needs attention for, or `null`: a tracked date that is
/// overdue, then whatever runs out soonest within thirty days, then a
/// warranty that ended within the last thirty.
Deadline? deadlineOf(InventoryItem item, DateTime today) {
  final found = <(int, Deadline)>[];
  final end = warrantyEnd(item);
  if (end != null) {
    final days = daysBetween(today, end);
    final state = dueState(end, today);
    if (state == DueState.soon ||
        (state == DueState.overdue && -days <= inventoryAlertDays)) {
      found.add((
        state == DueState.overdue ? 2 : 1,
        Deadline(day: end, days: days, state: state),
      ));
    }
  }
  for (final date in item.dates) {
    final state = dueState(date.day, today);
    if (state == DueState.later) continue;
    found.add((
      state == DueState.overdue ? 0 : 1,
      Deadline(
        day: date.day,
        days: daysBetween(today, date.day),
        state: state,
        label: date.label,
      ),
    ));
  }
  if (found.isEmpty) return null;
  found.sort((a, b) {
    final byRank = a.$1.compareTo(b.$1);
    return byRank != 0 ? byRank : a.$2.days.compareTo(b.$2.days);
  });
  return found.first.$2;
}

/// Whether the account may change [item]: mark its dates as done, change
/// or delete it. The server decides; this only says what is worth
/// offering. [access] is the account's right on the inventory,
/// [editOthers] whether it may change what others filed.
bool canChangeItem(
  InventoryItem item, {
  required int? userId,
  required String access,
  required bool editOthers,
}) => access == 'write' && (editOthers || item.createdBy == userId);

/// What the sheet holds of a date that was done, or of an entry of the
/// service log.
class CompletionDraft {
  const CompletionDraft({
    required this.performedOn,
    this.label,
    this.odometer = '',
    this.vendor = '',
    this.note = '',
  });

  /// What the sheet shows of the entry [log] before anything is changed.
  CompletionDraft.ofLog(HistoryLog log, {required DateTime today})
    : this(
        performedOn: log.day ?? today,
        label: log.label,
        odometer: log.odometer == null ? '' : '${log.odometer}',
        vendor: log.vendor ?? '',
        note: log.note ?? '',
      );

  final DateTime performedOn;

  /// What was done, as typed; `null` where the server names it itself, as
  /// for a date that was done.
  final String? label;

  /// As typed; empty for none.
  final String odometer;
  final String vendor;
  final String note;

  /// The reading as a number, `null` for none or one that is no number.
  int? get odometerValue {
    final value = int.tryParse(odometer.trim());
    return value != null && value >= 0 ? value : null;
  }

  /// Why the draft cannot be sent, or `null`.
  CompletionFault? get fault {
    if (label case final label?) {
      if (label.trim().isEmpty) return CompletionFault.labelMissing;
      if (label.trim().length > serviceLogLabelMax) {
        return CompletionFault.labelTooLong;
      }
    }
    if (odometer.trim().isNotEmpty && odometerValue == null) {
      return CompletionFault.odometer;
    }
    if (vendor.trim().length > inventoryVendorMax) {
      return CompletionFault.vendorTooLong;
    }
    if (note.trim().length > inventoryNoteMax) {
      return CompletionFault.noteTooLong;
    }
    return null;
  }

  /// What the server is sent.
  Map<String, dynamic> toBody() => {
    'label': ?label?.trim(),
    'performed_on': dayKey(performedOn),
    'odometer': ?odometerValue,
    if (vendor.trim().isNotEmpty) 'vendor': vendor.trim(),
    if (note.trim().isNotEmpty) 'note': note.trim(),
  };
}

enum CompletionFault {
  labelMissing,
  labelTooLong,
  odometer,
  vendorTooLong,
  noteTooLong,
}
