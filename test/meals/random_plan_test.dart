import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/meals/meals.dart';
import 'package:yuvomi_mobile/core/meals/random_plan.dart';
import 'package:yuvomi_mobile/core/recipes/recipes.dart';

Recipe _recipe(int id, String title, List<String> types) => Recipe(
  id: id,
  title: title,
  mealTypes: types,
  ingredients: [
    RecipeIngredient(id: id * 10, name: '$title-Zutat', quantity: '1'),
  ],
);

Meal _meal(int id, String date, String type) =>
    Meal.of({'id': id, 'date': date, 'meal_type': type, 'title': 'Reste'})!;

void main() {
  const week = MealWeek(start: '2026-12-21', end: '2026-12-27');
  final pancakes = _recipe(1, 'Pfannkuchen', ['breakfast']);
  final curry = _recipe(2, 'Curry', ['lunch', 'dinner']);
  final soup = _recipe(3, 'Suppe', ['lunch', 'dinner']);

  test('fills the free meals shown with recipes that go with them', () {
    final plan = randomMealPlan(
      week: MealWeek(
        start: week.start,
        end: week.end,
        meals: [_meal(9, '2026-12-21', 'lunch')],
      ),
      shown: const ['breakfast', 'lunch', 'dinner', 'snack'],
      recipes: [pancakes, curry],
      pick: () => 0,
    );
    // Seven breakfasts, six lunches, seven dinners; no snack fits.
    expect(plan.assignments, hasLength(20));
    expect(plan.replaced, isEmpty);
    expect(plan.reason, isNull);
    expect(
      plan.assignments.where((a) => a.day == '2026-12-21').map((a) => a.type),
      ['breakfast', 'dinner'],
    );
    for (final a in plan.assignments) {
      expect(a.recipe.mealTypes, contains(a.type));
    }
  });

  test('keeps away from the meal before and the same meal the day before '
      'while it can', () {
    final plan = randomMealPlan(
      week: week,
      shown: const ['lunch', 'dinner'],
      recipes: [curry, soup],
      pick: () => 0,
    );
    final byDay = <String, List<int>>{};
    for (final a in plan.assignments) {
      (byDay[a.day] ??= []).add(a.recipe.id);
    }
    final days = byDay.keys.toList()..sort();
    for (final (i, day) in days.indexed) {
      final [lunch, dinner] = byDay[day]!;
      expect(lunch, isNot(dinner));
      if (i > 0) expect(lunch, isNot(byDay[days[i - 1]]![0]));
    }
  });

  test('replacing counts the meals that go; a full week and no recipes '
      'say why nothing is filled', () {
    final full = MealWeek(
      start: week.start,
      end: week.end,
      meals: [
        for (final (i, d) in ['21', '22', '23', '24', '25', '26', '27'].indexed)
          _meal(i + 1, '2026-12-$d', 'dinner'),
      ],
    );
    final none = randomMealPlan(
      week: full,
      shown: const ['dinner'],
      recipes: [curry],
    );
    expect(none.assignments, isEmpty);
    expect(none.reason, RandomPlanReason.weekFull);

    final replacing = randomMealPlan(
      week: full,
      shown: const ['dinner'],
      recipes: [curry],
      replace: true,
    );
    expect(replacing.assignments, hasLength(7));
    expect(replacing.replaced, [1, 2, 3, 4, 5, 6, 7]);

    final noRecipes = randomMealPlan(
      week: week,
      shown: const ['snack'],
      recipes: [curry],
    );
    expect(noRecipes.reason, RandomPlanReason.noRecipes);
  });

  test('the body is the web app\'s, with the recipe\'s ingredients', () {
    expect(
      randomAssignmentBody((day: '2026-12-21', type: 'lunch', recipe: curry)),
      {
        'date': '2026-12-21',
        'meal_type': 'lunch',
        'title': 'Curry',
        'notes': null,
        'recipe_url': null,
        'recipe_id': 2,
        'ingredients': [
          {'name': 'Curry-Zutat', 'quantity': '1', 'category': 'Sonstiges'},
        ],
      },
    );
  });
}
