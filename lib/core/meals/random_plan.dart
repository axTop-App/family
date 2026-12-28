import 'dart:math';

import '../areas/day_keys.dart';
import '../recipes/recipes.dart';
import 'meals.dart';

/// Why a week has nothing to fill.
enum RandomPlanReason {
  /// Every meal shown has something planned.
  weekFull,

  /// No recipe goes with a meal that is free.
  noRecipes,
}

/// One meal the plan fills: [recipe] on [day] (`YYYY-MM-DD`) at [type].
typedef RandomAssignment = ({String day, String type, Recipe recipe});

/// What "Plan zufällig füllen" would do with a week.
typedef RandomPlan = ({
  List<RandomAssignment> assignments,

  /// The meals that go, where those planned are replaced.
  List<int> replaced,

  /// Set where [assignments] is empty.
  RandomPlanReason? reason,
});

/// Chooses a recipe for every meal [shown] on the seven days of [week]
/// that is free, or every one where [replace], as the web app's
/// `buildRandomMealAssignments` does: only recipes that go with the meal,
/// and, while others are left, not the one of the meal before on the same
/// day nor the one of the same meal the day before. [pick] gives a number
/// from 0 up to 1.
RandomPlan randomMealPlan({
  required MealWeek week,
  required List<String> shown,
  required List<Recipe> recipes,
  bool replace = false,
  double Function()? pick,
}) {
  final next = pick ?? Random().nextDouble;
  final assignments = <RandomAssignment>[];
  final replaced = <int>{};
  final dayBefore = <String, int>{};
  var anyFree = false;
  for (final date in week.days) {
    final day = dayKey(date);
    int? before;
    for (final type in mealTypes) {
      if (!shown.contains(type)) continue;
      final planned = week.at(day, type);
      if (!replace && planned.isNotEmpty) continue;
      anyFree = true;
      final fitting = [
        for (final recipe in recipes)
          if (recipe.mealTypes.contains(type)) recipe,
      ];
      if (fitting.isEmpty) continue;
      final blocked = {?before, ?dayBefore[type]};
      final preferred = [
        for (final recipe in fitting)
          if (!blocked.contains(recipe.id)) recipe,
      ];
      final pool = preferred.isEmpty ? fitting : preferred;
      final at = (next().clamp(0.0, 0.999999) * pool.length).floor();
      final recipe = pool[at];
      assignments.add((day: day, type: type, recipe: recipe));
      before = recipe.id;
      dayBefore[type] = recipe.id;
      if (replace) replaced.addAll([for (final meal in planned) meal.id]);
    }
  }
  return (
    assignments: assignments,
    replaced: replaced.toList(),
    // A free meal with a fitting recipe always gets one, so nothing filled
    // with a free meal means no recipe fitted.
    reason: assignments.isNotEmpty
        ? null
        : anyFree
        ? RandomPlanReason.noRecipes
        : RandomPlanReason.weekFull,
  );
}

/// The meal [assignment] plans, as the server's `apply-plan` takes it and
/// as the web app's `mealPayloadFromRecipe` builds it.
Map<String, dynamic> randomAssignmentBody(RandomAssignment assignment) {
  final recipe = assignment.recipe;
  return {
    'date': assignment.day,
    'meal_type': assignment.type,
    'title': recipe.title,
    'notes': recipe.notes,
    'recipe_url': recipe.url,
    'recipe_id': recipe.id,
    'ingredients': [
      for (final i in recipe.ingredients)
        {'name': i.name, 'quantity': i.quantity, 'category': i.category},
    ],
  };
}
