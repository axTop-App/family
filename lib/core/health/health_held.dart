import '../areas/area_held.dart';
import 'health.dart';

/// What the device holds of the health area, read once.
class HealthHeld extends AreaHeld {
  HealthHeld(super.rows);

  /// Nothing: before the device has read the area.
  static final empty = HealthHeld(const []);

  late final List<Medication> medications = medicationsOf(rows);
  late final List<Vital> vitals = vitalsOf(rows);

  /// The members the account cares for.
  late final Set<int> cared = caredFor(rows);

  Medication? medication(int id) {
    for (final medication in medications) {
      if (medication.id == id) return medication;
    }
    return null;
  }
}

final healthHeldProvider = areaHeldProvider(healthArea, HealthHeld.new);
