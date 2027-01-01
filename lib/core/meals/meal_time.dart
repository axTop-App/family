import 'meals.dart';

// When a meal is and how long it takes, by the one rule of the web app
// (`public/shared/meal-time.ts`). A meal keeps only a time and a duration of
// its own; what is usual for its kind stands here and is never sent. Times
// are the household's clock.

/// When a meal without a time of its own is, by kind.
const _usualStarts = {
  'breakfast': '08:00',
  'lunch': '12:30',
  'snack': '15:30',
  'dinner': '18:30',
};

/// How long a meal without a duration of its own takes, in minutes.
const usualMealMinutes = 30;

/// The longest a meal may take: one day.
const longestMealMinutes = 1440;

/// A time (`HH:MM`) and a duration of a meal's own; `null` for the usual.
typedef MealTimes = ({String? start, int? minutes});

/// When a meal of kind [type] is without a time of its own.
String usualMealStart(String type) =>
    _usualStarts[type] ?? _usualStarts['dinner']!;

int _minuteOfDay(String clock) =>
    int.parse(clock.substring(0, 2)) * 60 + int.parse(clock.substring(3, 5));

/// `HH:MM` of what a server or a person gave as a time; `null` where it is
/// none.
String? mealClock(Object? value) {
  if (value is! String) return null;
  final match = RegExp(r'^([01]\d|2[0-3]):[0-5]\d').firstMatch(value.trim());
  return match?[0];
}

/// When a meal begins and ends.
extension MealTime on Meal {
  String get start => startTime ?? usualMealStart(type);

  int get startMinute => _minuteOfDay(start);

  int get minutes => durationMinutes ?? usualMealMinutes;

  /// The clock at the end; past midnight it is one of the next day.
  String get end {
    final clock = (startMinute + minutes) % 1440;
    String two(int n) => '$n'.padLeft(2, '0');
    return '${two(clock ~/ 60)}:${two(clock % 60)}';
  }

  /// Whether somebody planned a time or a duration: only then is there
  /// something to show.
  bool get ownTime => startTime != null || durationMinutes != null;
}

/// [meals] by their beginning; those that begin together keep their order.
List<Meal> mealsByTime(List<Meal> meals) {
  final order = [for (final (index, meal) in meals.indexed) (index, meal)];
  order.sort((a, b) {
    final byStart = a.$2.startMinute.compareTo(b.$2.startMinute);
    return byStart != 0 ? byStart : a.$1.compareTo(b.$1);
  });
  return [for (final (_, meal) in order) meal];
}
