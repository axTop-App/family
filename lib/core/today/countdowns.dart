import '../areas/day_keys.dart';

// The "Stichtage" of the web app's overview: appointments and tasks marked
// for a countdown and documents running out, as `GET /dashboard` lists them.
// The server counts the days on the day it answers; the device counts them
// again from the date, so that they stay right without a connection.

/// Where the household's grace period is kept: so many days a countdown
/// stays after its day.
const countdownGraceKey = 'countdown_grace_days';

/// The server's grace period where the household set none.
const countdownGraceDefault = 7;

/// Up to here the days are counted exactly; above, they are rounded.
const countdownExactDays = 30;
const _weeksUntil = 60;
const _monthsUntil = 364;
const _daysPerMonth = 30.44;
const _daysPerYear = 365.25;

/// Where a countdown comes from.
enum CountdownSource { event, task, document }

/// One countdown as the overview named it.
class Countdown {
  const Countdown({
    required this.source,
    required this.id,
    required this.title,
    required this.date,
    this.icon,
    this.color,
    this.personName,
  });

  final CountdownSource source;

  /// The number of the appointment, task or document on the server.
  final int id;
  final String title;

  /// The next day of it, UTC midnight.
  final DateTime date;

  /// A Lucide name.
  final String? icon;
  final String? color;

  /// For a document, the person it is about.
  final String? personName;

  static Countdown? of(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final source = CountdownSource.values.asNameMap()[json['source']];
    final id = json['id'];
    final title = json['title'];
    final date = parseDayKey(json['date']);
    if (source == null || id is! int || title is! String || date == null) {
      return null;
    }
    String? text(String key) => switch (json[key]) {
      final String value when value.isNotEmpty => value,
      _ => null,
    };
    return Countdown(
      source: source,
      id: id,
      title: title,
      date: date,
      icon: text('icon'),
      color: text('color'),
      personName: text('person_name'),
    );
  }

  Map<String, dynamic> toJson() => {
    'source': source.name,
    'id': id,
    'title': title,
    'date': dayKey(date),
    'icon': icon,
    'color': color,
    'person_name': personName,
  };
}

/// The countdowns as they stand on [today] (`YYYY-MM-DD`), with their
/// days: those over for longer than [graceDays] left out, the nearest
/// first.
List<({Countdown countdown, int days})> countdownsOn(
  List<Countdown> countdowns,
  String today,
  int graceDays,
) {
  final day = parseDayKey(today);
  if (day == null) return const [];
  final shown = [
    for (final countdown in countdowns)
      (countdown: countdown, days: countdown.date.difference(day).inDays),
  ]..removeWhere((entry) => entry.days < -graceDays);
  return shown..sort((a, b) => a.days.compareTo(b.days));
}

/// How near a countdown is, the channel of its colour.
enum CountdownRank { overdue, now, soon, later }

CountdownRank countdownRank(int days) {
  if (days < 0) return CountdownRank.overdue;
  if (days <= 1) return CountdownRank.now;
  if (days <= countdownExactDays) return CountdownRank.soon;
  return CountdownRank.later;
}

/// The words a countdown is told in.
enum CountdownWords { overdue, today, tomorrow, days, weeks, months, years }

/// How the web app tells [days]: exactly up to a month, roughly above.
({CountdownWords words, int count}) countdownPhrase(int days) {
  if (days < 0) return (words: CountdownWords.overdue, count: -days);
  if (days == 0) return (words: CountdownWords.today, count: 0);
  if (days == 1) return (words: CountdownWords.tomorrow, count: 1);
  if (days <= countdownExactDays) {
    return (words: CountdownWords.days, count: days);
  }
  if (days <= _weeksUntil) {
    return (words: CountdownWords.weeks, count: (days / 7).round());
  }
  if (days <= _monthsUntil) {
    return (
      words: CountdownWords.months,
      count: (days / _daysPerMonth).round(),
    );
  }
  final years = (days / _daysPerYear).round();
  return (words: CountdownWords.years, count: years < 1 ? 1 : years);
}
