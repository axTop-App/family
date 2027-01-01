import '../areas/day_keys.dart';
import '../reminders/server_reminder.dart';
import '../time/household_time.dart';

// The signed-in person's own reminder of one planned meal, with a note such
// as "thaw the meat". It belongs to that one meal, also where the meal is
// part of a series. The server files reminders under the calendar.

/// The longest note the server takes.
const mealReminderNoteLimit = 200;

/// Without a time of its own a meal reminds at this hour of its day.
const _usualHour = '09:00';

/// A reminder as the server keeps it, or as the form wants it.
class MealReminder {
  MealReminder(DateTime at, {String? note})
    : at = at.toUtc(),
      note = note == null || note.trim().isEmpty ? null : note.trim();

  /// The moment, in UTC.
  final DateTime at;
  final String? note;

  /// `{data: …}` of `GET /reminders`; `null` where there is none.
  static MealReminder? of(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is! Map<String, dynamic>) return null;
    final read = ServerReminder.fromJson(data);
    final note = data['note'];
    return read == null
        ? null
        : MealReminder(read.firesAt, note: note is String ? note : null);
  }

  /// Whether both say the same, to the minute.
  bool sameAs(MealReminder other) =>
      note == other.note &&
      at.millisecondsSinceEpoch ~/ 60000 ==
          other.at.millisecondsSinceEpoch ~/ 60000;

  /// This reminder with its meal moved by [days]: as many days on, at the
  /// same time on the household's clock, as the server moves it.
  MealReminder movedBy(int days, String? zone) => days == 0
      ? this
      : MealReminder(
          momentOfClock(
            wallClockAt(at, zone: zone).add(Duration(days: days)),
            zone,
          ),
          note: note,
        );
}

/// The moment at which the household's clock shows [clock].
DateTime momentOfClock(DateTime clock, String? zone) => wallTimeInstant(
  clock.year,
  clock.month,
  clock.day,
  hour: clock.hour,
  minute: clock.minute,
  second: clock.second,
  zone: zone,
);

/// What a new reminder begins with, on the household's clock: the beginning
/// of the meal on [day] where it has a time of its own ([start]), 9 o'clock
/// where it has none, and the next quarter of an hour where that is over.
DateTime usualMealReminder(
  String day,
  String? start, {
  required DateTime now,
  String? zone,
}) {
  final clock = DateTime.parse('${day}T${start ?? _usualHour}:00Z');
  if (momentOfClock(clock, zone).isAfter(now)) return clock;
  const quarter = 15 * 60 * 1000;
  final next = (now.millisecondsSinceEpoch ~/ quarter + 1) * quarter;
  return wallClockAt(
    DateTime.fromMillisecondsSinceEpoch(next, isUtc: true),
    zone: zone,
  );
}

/// How many days a meal moves from one day (`YYYY-MM-DD`) to another.
int mealDaysMoved(String from, String to) => daysBetween(
  DateTime.parse('${from}T00:00:00Z'),
  DateTime.parse('${to}T00:00:00Z'),
);
