import '../areas/area_held.dart';
import '../reminders/area_reminder_settings.dart';
import 'waste_pickups.dart';
import 'waste_schedules.dart';
import 'waste_sources.dart';
import 'waste_types.dart';

/// What the device holds of the waste collection, read once.
class WasteHeld extends AreaHeld {
  WasteHeld(super.rows);

  /// Nothing: before the device has read the area.
  static final empty = WasteHeld(const []);

  /// The collections the device holds, as the server ordered them.
  late final List<WastePickupDay> pickupDays = [
    for (final row in rows) ?WastePickupDay.fromRow(row),
  ];

  /// The kinds that have a collection, for the choice of one.
  late final List<({int id, String name})> types = wasteTypesOf(rows);

  /// The kinds as the household set them up.
  late final List<WasteType> kinds = wasteKindsOf(rows);
  late final List<WasteSchedule> schedules = wasteSchedulesOf(rows);
  late final List<WasteSource> sources = wasteSourcesOf(rows);
  late final List<WasteReminderSetting> reminders = wasteReminderSettings(rows);

  /// The colour of a kind, as its collections name it.
  late final Map<int, String> colors = {
    for (final row in rows)
      if (row['type_id'] is int && row['type_color'] is String)
        row['type_id'] as int: row['type_color'] as String,
  };

  /// The collections from [today] on.
  List<WastePickupDay> coming(DateTime today) => comingPickups(rows, today);
}

final wasteHeldProvider = areaHeldProvider(wasteArea, WasteHeld.new);
