import '../areas/area_held.dart';
import 'meals.dart';

/// What the device holds of the meal plan, read once.
class MealsHeld extends AreaHeld {
  MealsHeld(super.rows);

  /// The week the device holds; `null` where it holds none.
  late final MealWeek? week = mealWeekOf(rows);
}

final mealsHeldProvider = areaHeldProvider(mealsArea, MealsHeld.new);
