import 'package:collection/collection.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import 'health.dart';
import 'health_failure.dart';

/// The longest type and intensity the server takes.
const activityTypeMax = 50;
const activityIntensityMax = 30;
const activityNoteMax = 5000;

/// The kinds the web app offers; the server takes any text.
const activityTypes = [
  'running',
  'cycling',
  'swimming',
  'strength',
  'yoga',
  'walking',
  'other',
];

/// Something a person did, as `/health/activities` lists it.
class Activity {
  const Activity({
    required this.id,
    required this.userId,
    required this.type,
    required this.performedAt,
    this.durationMin,
    this.distanceKm,
    this.intensity,
    this.calories,
    this.note,
    this.visibility = 'private',
    this.hasTime = true,
  });

  static Activity? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final userId = row['user_id'];
    final type = row['type'];
    final at = parseWallTime(row['performed_at']);
    if (id is! int || userId is! int || type is! String || at == null) {
      return null;
    }
    String? text(String key) => switch (row[key]) {
      final String value when value.trim().isNotEmpty => value,
      _ => null,
    };
    num? number(String key) => switch (row[key]) {
      final num value => value,
      _ => null,
    };
    return Activity(
      id: id,
      userId: userId,
      type: type,
      performedAt: at,
      durationMin: number('duration_min'),
      distanceKm: number('distance_km'),
      intensity: text('intensity'),
      calories: number('calories'),
      note: text('note'),
      visibility: row['visibility'] == 'family' ? 'family' : 'private',
      hasTime: '${row['performed_at']}'.contains('T'),
    );
  }

  final int id;
  final int userId;
  final String type;

  /// Wall time of the household.
  final DateTime performedAt;
  final num? durationMin;
  final num? distanceKm;
  final String? intensity;
  final num? calories;
  final String? note;
  final String visibility;

  /// Whether the server holds a time of day, not only the day.
  final bool hasTime;
}

/// The Monday of the week [day] lies in.
DateTime weekStart(DateTime day) =>
    DateTime(day.year, day.month, day.day - (day.weekday - 1));

/// What a week adds up to.
class ActivityWeek {
  const ActivityWeek({
    required this.start,
    required this.minutes,
    required this.count,
    required this.distanceKm,
    required this.calories,
  });

  /// The Monday.
  final DateTime start;

  /// Minutes per day, Monday first.
  final List<num> minutes;
  final int count;
  final num distanceKm;
  final num calories;

  num get totalMinutes => minutes.sum;
}

/// The week from the Monday [start] of [activities].
ActivityWeek activityWeek(List<Activity> activities, DateTime start) {
  final minutes = List<num>.filled(7, 0);
  var count = 0;
  num distance = 0;
  num calories = 0;
  for (final activity in activities) {
    final at = activity.performedAt;
    final day = DateTime(at.year, at.month, at.day).difference(start).inDays;
    if (day < 0 || day > 6) continue;
    count++;
    minutes[day] += activity.durationMin ?? 0;
    distance += activity.distanceKm ?? 0;
    calories += activity.calories ?? 0;
  }
  return ActivityWeek(
    start: start,
    minutes: minutes,
    count: count,
    distanceKm: distance,
    calories: calories,
  );
}

/// What the form sends.
class ActivityDraft {
  const ActivityDraft({
    required this.type,
    required this.performedAt,
    this.durationMin,
    this.distanceKm,
    this.intensity = '',
    this.calories,
    this.note = '',
    this.visibility,
  });

  final String type;
  final DateTime performedAt;
  final int? durationMin;
  final double? distanceKm;
  final String intensity;
  final int? calories;
  final String note;

  /// `null` leaves it to the default of the person the entry is for.
  final String? visibility;

  /// What `POST` and `PATCH` take. A new entry leaves out what is empty; a
  /// changed one sends it as `null`, which clears it on the server.
  /// [forUser] is the person the entry is filed for, where it is not the
  /// account.
  Map<String, Object?> body({required bool existing, int? forUser}) {
    String? text(String value) => value.trim().isEmpty ? null : value.trim();
    final at = performedAt;
    String two(int n) => '$n'.padLeft(2, '0');
    final fields = <String, Object?>{
      'duration_min': durationMin,
      'distance_km': distanceKm,
      'intensity': text(intensity),
      'calories': calories,
      'note': text(note),
    };
    return {
      'type': type.trim(),
      'performed_at':
          '${at.year}-${two(at.month)}-${two(at.day)}'
          'T${two(at.hour)}:${two(at.minute)}',
      for (final MapEntry(:key, :value) in fields.entries)
        if (value != null || existing) key: value,
      'visibility': ?visibility,
      if (!existing) 'user_id': ?forUser,
    };
  }
}

/// Thrown when the server did not do what was asked.
class ActivityException implements Exception {
  const ActivityException(this.failure);

  final HealthFailure failure;

  @override
  String toString() => 'ActivityException($failure)';
}

/// Reads and files activities. Only with a connection: nothing of it is
/// kept on the device.
class ActivityClient {
  ActivityClient({
    required this.api,
    required this.sessionEnded,
    required this.refreshRights,
  });

  final ApiClient api;
  final Future<void> Function() sessionEnded;
  final Future<void> Function() refreshRights;

  /// The activities of [userId] from the day [from] to the end of the day
  /// [to], the latest first. The server compares the text: a bare day as
  /// `to` would leave out that day's activities with a time.
  Future<List<Activity>> read(int userId, DateTime from, DateTime to) =>
      _call(() async {
        String day(DateTime d) =>
            '${d.year}-${'${d.month}'.padLeft(2, '0')}-'
            '${'${d.day}'.padLeft(2, '0')}';
        final answer = await api.get(
          '/health/activities',
          query: {
            'user_id': '$userId',
            'from': day(from),
            'to': '${day(to)}T23:59:59',
          },
        );
        return [
          if (answer case {'data': final List rows})
            for (final row in rows) ?Activity.of(row),
        ];
      });

  /// Files [draft] for [forUser] (the account when `null`), or changes the
  /// activity [id].
  Future<void> save(ActivityDraft draft, {int? id, int? forUser}) =>
      _call(() async {
        if (id == null) {
          await api.post(
            '/health/activities',
            body: draft.body(existing: false, forUser: forUser),
          );
        } else {
          await api.patch(
            '/health/activities/$id',
            body: draft.body(existing: true),
          );
        }
      });

  /// Deletes the activity [id]; one that is gone already counts as deleted.
  Future<void> delete(int id) async {
    try {
      await _call(() => api.delete('/health/activities/$id'));
    } on ActivityException catch (e) {
      if (e.failure != HealthFailure.gone) rethrow;
    }
  }

  Future<T> _call<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ApiException catch (e) {
      final failure = healthFailureOf(e);
      switch (failure) {
        case HealthFailure.signedOut:
          await sessionEnded();
        case HealthFailure.readOnly || HealthFailure.noAccess:
          await refreshRights();
        default:
          break;
      }
      throw ActivityException(failure);
    }
  }
}
