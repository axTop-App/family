import 'dart:convert';

import '../api/api_client.dart';
import 'meal_time.dart';

// The meal plan of the household: what is eaten on which day, at which
// meal, who cooks, from which recipe. The device keeps the week the sync
// read; other weeks are read when they are shown.

const mealsArea = 'meals';

/// The module whose right decides about the meal plan, and the name under
/// which the household switches it off.
const mealsModule = 'meals';

/// The meals of a day, in the web app's order.
const mealTypes = ['breakfast', 'lunch', 'dinner', 'snack'];

/// The meals the household shows, as the last sync read them (a JSON list).
const mealTypesShownKey = 'meals_visible_types';

/// The household's own names of the meals (a JSON object by meal).
const mealTypeNamesKey = 'meals_type_names';

/// The row that tells which week the device holds.
const _weekRow = 'week';

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

bool _flag(Object? value) => value == true || value == 1;

int? _minutes(Object? value) => value is int && value > 0 ? value : null;

/// One ingredient of a meal.
class MealIngredient {
  const MealIngredient({
    required this.id,
    required this.name,
    this.quantity,
    this.category = 'Sonstiges',
    this.onList = false,
  });

  final int id;
  final String name;
  final String? quantity;

  /// The shelf of the shopping list it goes on.
  final String category;

  /// Already put on a shopping list.
  final bool onList;

  static MealIngredient? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final name = _text(row['name']);
    if (id is! int || name == null) return null;
    return MealIngredient(
      id: id,
      name: name,
      quantity: _text(row['quantity']),
      category: _text(row['category']) ?? 'Sonstiges',
      onList: _flag(row['on_shopping_list']),
    );
  }
}

/// A meal as the server describes it.
class Meal {
  const Meal({
    required this.id,
    required this.date,
    required this.type,
    required this.title,
    this.notes,
    this.url,
    this.recipeId,
    this.cookId,
    this.cookName,
    this.cookColor,
    this.recurring = false,
    this.repeatUntil,
    this.ingredients = const [],
    this.recipeIngredients = 0,
    this.recipeOwnImage = false,
    this.recipeServiceImage = false,
    this.recipeImageVersion,
    this.startTime,
    this.durationMinutes,
    this.seriesTimes = (start: null, minutes: null),
    this.hasReminder = false,
    this.namesTimes = false,
  });

  final int id;

  /// The day, `YYYY-MM-DD` in the household's days.
  final String date;

  /// Of [mealTypes].
  final String type;
  final String title;
  final String? notes;
  final String? url;
  final int? recipeId;
  final int? cookId;
  final String? cookName;
  final String? cookColor;

  /// Part of a weekly series.
  final bool recurring;

  /// The last day of the series, `YYYY-MM-DD`; `null` without an end.
  final String? repeatUntil;

  /// The meal's own ingredients; one planned from a recipe has none of its
  /// own until they first go on a shopping list.
  final List<MealIngredient> ingredients;

  /// How many ingredients the recipe has, where the meal has none of its
  /// own.
  final int recipeIngredients;
  final bool recipeOwnImage;
  final bool recipeServiceImage;

  /// Tells one image of the recipe service from another.
  final String? recipeImageVersion;

  /// A time of its own, `HH:MM` on the household's clock, and a duration;
  /// `null` for the usual ones (see `MealTime`).
  final String? startTime;
  final int? durationMinutes;

  /// What the weekly series has, which this one meal may differ from.
  final MealTimes seriesTimes;

  /// Whether the signed-in person set a reminder of this meal.
  final bool hasReminder;

  /// Whether the server knows times of meals (since v2.104.0).
  final bool namesTimes;

  /// How many ingredients there are to buy.
  int get ingredientCount =>
      ingredients.isNotEmpty ? ingredients.length : recipeIngredients;

  static Meal? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final date = _text(row['date']);
    final type = _text(row['meal_type']);
    if (id is! int || date == null || type == null) return null;
    final ingredients = row['ingredients'];
    final count = row['recipe_ingredient_count'];
    return Meal(
      id: id,
      date: date,
      type: type,
      title: _text(row['title']) ?? '',
      notes: _text(row['notes']),
      url: _text(row['recipe_url']),
      recipeId: row['recipe_id'] is int ? row['recipe_id'] as int : null,
      cookId: row['cook_user_id'] is int ? row['cook_user_id'] as int : null,
      cookName: _text(row['cook_name']),
      cookColor: _text(row['cook_color']),
      recurring: row['recurrence_template_id'] != null,
      repeatUntil: _text(row['recurrence_end_date']),
      ingredients: [
        if (ingredients is List)
          for (final ingredient in ingredients) ?MealIngredient.of(ingredient),
      ],
      recipeIngredients: count is int ? count : 0,
      recipeOwnImage: _flag(row['recipe_has_own_image']),
      recipeServiceImage: _flag(row['recipe_has_image']),
      recipeImageVersion: _text(row['recipe_image_version']),
      startTime: mealClock(row['start_time']),
      durationMinutes: _minutes(row['duration_minutes']),
      seriesTimes: (
        start: mealClock(row['recurrence_start_time']),
        minutes: _minutes(row['recurrence_duration_minutes']),
      ),
      hasReminder: _flag(row['has_reminder']),
      namesTimes: row.containsKey('start_time'),
    );
  }
}

/// A week of the plan: its first and last day and its meals by day and
/// meal.
class MealWeek {
  const MealWeek({
    required this.start,
    required this.end,
    this.meals = const [],
  });

  /// `YYYY-MM-DD`, as the server counts the household's week.
  final String start;
  final String end;
  final List<Meal> meals;

  /// The seven days of the week.
  List<DateTime> get days {
    final first = DateTime.utc(
      int.parse(start.substring(0, 4)),
      int.parse(start.substring(5, 7)),
      int.parse(start.substring(8, 10)),
    );
    return [for (var i = 0; i < 7; i++) first.add(Duration(days: i))];
  }

  /// The meals of [day] (`YYYY-MM-DD`) at [type], by their beginning.
  List<Meal> at(String day, String type) => mealsByTime([
    for (final meal in meals)
      if (meal.date == day && meal.type == type) meal,
  ]);

  /// The meals of [day] at the kinds [types]: by their beginning as soon as
  /// one has a time of its own, else kind by kind.
  List<Meal> on(String day, List<String> types) {
    final found = [for (final type in types) ...at(day, type)];
    return found.any((meal) => meal.startTime != null)
        ? mealsByTime(found)
        : found;
  }

  /// The recipes planned this week.
  Set<int> get recipes => {
    for (final meal in meals)
      if (meal.recipeId case final int id) id,
  };
}

/// How the rows of the area are told apart: the meals by id, and one row
/// for the week.
String? mealRowId(Map<String, dynamic> row) => row['id'] is int
    ? 'meal:${row['id']}'
    : row['row'] == _weekRow
    ? _weekRow
    : null;

/// The rows the device keeps from the answer of `GET /meals`: the meals
/// and the week they belong to.
List<Map<String, dynamic>> mealRows(Object? answer) {
  if (answer is! Map) return const [];
  final data = answer['data'];
  return [
    if (_text(answer['weekStart']) case final start?)
      {'row': _weekRow, 'week_start': start, 'week_end': answer['weekEnd']},
    if (data is List)
      for (final row in data)
        if (row is Map<String, dynamic>) row,
  ];
}

/// The week among [rows]; `null` where the device has not read one.
MealWeek? mealWeekOf(List<Map<String, dynamic>> rows) {
  String? start;
  String? end;
  final meals = <Meal>[];
  for (final row in rows) {
    if (row['row'] == _weekRow) {
      start = _text(row['week_start']);
      end = _text(row['week_end']);
    } else if (Meal.of(row) case final meal?) {
      meals.add(meal);
    }
  }
  if (start == null) return null;
  meals.sort((a, b) {
    final byDay = a.date.compareTo(b.date);
    if (byDay != 0) return byDay;
    return mealTypes.indexOf(a.type).compareTo(mealTypes.indexOf(b.type));
  });
  return MealWeek(start: start, end: end ?? start, meals: meals);
}

/// Reads the week with [day] in it (`YYYY-MM-DD`), or the household's
/// current week. Reading a week makes the server set down the meals of
/// weekly series in it, as the web app does.
Future<List<Map<String, dynamic>>> readMealRows(
  ApiClient api, [
  String? day,
]) async => mealRows(
  await api.get('/meals', query: day == null ? null : {'week': day}),
);

/// The meals the household shows, of [raw] as kept; all four where the
/// device does not know.
List<String> mealTypesShown(String? raw) {
  try {
    final list = raw == null ? null : jsonDecode(raw);
    if (list is List) {
      return [
        for (final type in mealTypes)
          if (list.contains(type)) type,
      ];
    }
  } on FormatException {
    // As if not known.
  }
  return mealTypes;
}

/// The household's own names of the meals, of [raw] as kept.
Map<String, String> mealTypeNames(String? raw) {
  try {
    final map = raw == null ? null : jsonDecode(raw);
    if (map is Map) {
      return {
        for (final MapEntry(:key, :value) in map.entries)
          if (key is String && value is String && value.trim().isNotEmpty)
            key: value.trim(),
      };
    }
  } on FormatException {
    // As if none.
  }
  return const {};
}
