import '../areas/area_held.dart';
import 'inventory.dart';

/// What the device holds of the inventory, read once.
class InventoryHeld extends AreaHeld {
  InventoryHeld(super.rows);

  /// Nothing: before the device has read the inventory.
  static final empty = InventoryHeld(const []);

  /// The things by name.
  late final List<InventoryItem> items = inventoryItemsOf(rows);

  /// The categories in the order of the household.
  late final List<InventoryCategory> categories = inventoryCategoriesOf(rows);
  late final List<InventoryPlace> places = inventoryPlacesOf(rows);

  /// The places of the upper level, each with the ones inside it.
  late final List<InventoryPlaceGroup> placeTree = inventoryPlaceTreeOf(rows);

  InventoryItem? item(int id) {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  /// The history of the thing [item]; `null` where the device never read it.
  InventoryHistory? history(int item) => inventoryHistoryOf(rows, item);
}

final inventoryHeldProvider = areaHeldProvider(
  inventoryArea,
  InventoryHeld.new,
);
