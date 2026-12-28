import '../areas/area_held.dart';
import 'housekeeping.dart';

/// What the device holds of the household help, read once.
class HousekeepingHeld extends AreaHeld {
  HousekeepingHeld(super.rows);

  /// Nothing: before the device has read the area.
  static final empty = HousekeepingHeld(const []);

  late final HousekeepingState state = housekeepingOf(rows);
}

final housekeepingHeldProvider = areaHeldProvider(
  housekeepingArea,
  HousekeepingHeld.new,
);
