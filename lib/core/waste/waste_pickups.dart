// Collections of the waste module as the device shows them. The server
// works out the days; the device reads them and tells past from coming.

import '../areas/day_keys.dart';

/// The name of the area, on the server and in the rows on the device.
const wasteArea = 'waste';

/// How many days ahead the device reads.
const wasteWindowDays = 183;

/// What tells the rows of the area apart: a collection has the key of
/// the server, a row without one is the account's reminder setting for one
/// kind of waste, a kind itself, a rhythm, or a calendar that was read in.
String? wasteRowId(Map<String, dynamic> row) {
  final key = row['key'];
  if (key is String && key.isNotEmpty) return key;
  final type = row['type_id'];
  if (type is int && row.containsKey('enabled')) return 'setting:$type';
  final id = row['id'];
  if (id is! int) return null;
  if (row.containsKey('recurrence_kind')) return 'schedule:$id';
  if (row.containsKey('content_hash')) return 'source:$id';
  return row.containsKey('sort_order') ? 'type:$id' : null;
}

/// Where a collection comes from.
enum WasteOriginKind {
  /// A rhythm of the household: it can be moved and skipped.
  schedule,

  /// Entered for one day: it can be changed and deleted.
  oneOff,

  /// A calendar that was read in: the app leaves it alone.
  import,
}

/// One reason a kind of waste is collected on a day.
class WasteOrigin {
  const WasteOrigin.schedule({
    required int this.scheduleId,
    required DateTime this.originalDay,
    this.moved = false,
  }) : kind = WasteOriginKind.schedule,
       pickupId = null,
       sourceName = null;

  const WasteOrigin.oneOff(int this.pickupId)
    : kind = WasteOriginKind.oneOff,
      scheduleId = null,
      originalDay = null,
      moved = false,
      sourceName = null;

  const WasteOrigin.import({this.sourceName})
    : kind = WasteOriginKind.import,
      scheduleId = null,
      originalDay = null,
      pickupId = null,
      moved = false;

  final WasteOriginKind kind;

  /// The rhythm, and the day it asks for: the server knows a collection of
  /// a rhythm by that day, also once it was moved.
  final int? scheduleId;
  final DateTime? originalDay;

  /// Moved away from the day of its rhythm.
  final bool moved;

  /// The id of a collection entered for one day.
  final int? pickupId;

  /// What the calendar is called that a collection was read in from.
  final String? sourceName;

  /// One entry of `origins` of a row of `/waste/occurrences` on [day];
  /// `null` for one the app cannot read.
  static WasteOrigin? of(Object? entry, DateTime day) {
    if (entry is! Map) return null;
    switch (entry['kind']) {
      case 'schedule':
        final id = entry['schedule_id'];
        if (id is! int) return null;
        // An unmoved collection names no day of its own: it is the day.
        return WasteOrigin.schedule(
          scheduleId: id,
          originalDay: parseDayKey(entry['original_date']) ?? day,
          moved: entry['moved'] == true,
        );
      case 'one_off':
        final id = entry['one_off_id'];
        return id is int ? WasteOrigin.oneOff(id) : null;
      case 'import':
        final name = entry['source_name'];
        return WasteOrigin.import(
          sourceName: name is String && name.trim().isNotEmpty ? name : null,
        );
    }
    return null;
  }
}

/// One kind of waste collected on one day.
class WastePickupDay {
  const WastePickupDay({
    required this.day,
    required this.typeId,
    required this.name,
    this.color,
    this.icon,
    this.movedFrom,
    this.origins = const [],
  });

  /// The name of the kind's icon in the Lucide set.
  final String? icon;

  /// The day, as the household's calendar shows it; UTC midnight.
  final DateTime day;
  final int typeId;
  final String name;
  final String? color;

  /// The day the collection was planned for before it was moved.
  final DateTime? movedFrom;

  /// Why it is collected that day; several where a rhythm and a single
  /// entry fall on the same day.
  final List<WasteOrigin> origins;

  /// A row of `/waste/occurrences`, or `null` for one the app cannot read.
  static WastePickupDay? fromRow(Map<String, dynamic> row) {
    final day = parseDayKey(row['date_key']);
    final typeId = row['type_id'];
    final name = row['type_name'];
    if (day == null || typeId is! int || name is! String) return null;
    DateTime? movedFrom;
    final origins = row['origins'];
    if (row['moved'] == true && origins is List) {
      for (final origin in origins) {
        if (origin is Map && origin['moved'] == true) {
          movedFrom = parseDayKey(origin['original_date']);
          if (movedFrom != null) break;
        }
      }
    }
    final color = row['type_color'];
    final icon = row['type_icon'];
    return WastePickupDay(
      day: day,
      typeId: typeId,
      name: name,
      color: color is String ? color : null,
      icon: icon is String ? icon : null,
      movedFrom: movedFrom,
      origins: [
        if (origins is List)
          for (final origin in origins) ?WasteOrigin.of(origin, day),
      ],
    );
  }

  /// Whole days from [today] to the collection.
  int daysFrom(DateTime today) => daysBetween(today, day);
}

/// The collections from [today] on, in the order of the server (by day,
/// then by kind). Rows the app cannot read are left out.
List<WastePickupDay> comingPickups(
  List<Map<String, dynamic>> rows,
  DateTime today,
) => [
  for (final row in rows)
    if (WastePickupDay.fromRow(row) case final pickup?)
      if (pickup.daysFrom(today) >= 0) pickup,
];

/// The next collection of every kind, the soonest first.
List<WastePickupDay> nextPerType(List<WastePickupDay> coming) {
  final seen = <int>{};
  return [
    for (final pickup in coming)
      if (seen.add(pickup.typeId)) pickup,
  ];
}

/// The kinds of waste a collection can be entered for: those the account
/// has a reminder setting for, which the server lists for every kind that
/// is not archived.
List<({int id, String name})> wasteTypesOf(List<Map<String, dynamic>> rows) => [
  for (final row in rows)
    if (row['type_id'] case final int id when row.containsKey('enabled'))
      if (row['type_name'] case final String name) (id: id, name: name),
];

/// The first and last day to ask the server for, as it wants them written.
/// It starts a day early: the household's calendar may be behind the
/// device's.
({String from, String to}) wasteWindow(DateTime now) =>
    readWindow(now, wasteWindowDays);
