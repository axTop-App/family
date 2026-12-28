// The availability status each member sets for themselves (`/availability`,
// since v2.98.0): a state, a note and when it runs out. Everybody in the
// household reads everybody's.

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/area_store.dart';
import '../db/database.dart';
import '../time/household_time.dart';

/// The area the statuses are kept under, a row per member as the server
/// sent it. That the area was read at all says the server knows the route.
const availabilityArea = 'availability';

/// Where the sync notes when a server last answered that it has no such
/// route, so that it does not ask with every run.
const availabilityMissingKey = 'availability_missing_at';

/// The longest note the server takes.
const availabilityNoteLength = 200;

enum AvailabilityState {
  available('available'),
  busy('busy'),
  doNotDisturb('do_not_disturb'),
  away('away');

  const AvailabilityState(this.wire);

  /// The word of the server.
  final String wire;

  static AvailabilityState? of(Object? wire) {
    for (final state in values) {
      if (state.wire == wire) return state;
    }
    return null;
  }
}

/// The status of one member.
class Availability {
  const Availability({
    required this.userId,
    required this.state,
    required this.expiresAt,
    this.note,
  });

  final int userId;
  final AvailabilityState state;
  final String? note;

  /// When it runs out, in UTC.
  final DateTime expiresAt;

  bool activeAt(DateTime now) => expiresAt.isAfter(now);

  /// A row of the server; `null` for one the app cannot read: a state it
  /// does not know, or no time it runs out.
  static Availability? of(Object? row) {
    if (row is! Map<String, dynamic>) return null;
    final userId = row['user_id'];
    final state = AvailabilityState.of(row['state']);
    final expires = row['expires_at'];
    final expiresAt = expires is String ? DateTime.tryParse(expires) : null;
    if (userId is! int || state == null || expiresAt == null) return null;
    final note = row['note'];
    return Availability(
      userId: userId,
      state: state,
      note: note is String && note.trim().isNotEmpty ? note.trim() : null,
      expiresAt: expiresAt.toUtc(),
    );
  }
}

/// The statuses that have not run out at [now], by member.
Map<int, Availability> activeAvailability(
  Iterable<Map<String, dynamic>> rows,
  DateTime now,
) => {
  for (final row in rows)
    if (Availability.of(row) case final status? when status.activeAt(now))
      status.userId: status,
};

/// How long a status is to hold, as the web app offers it.
enum AvailabilityDuration { hour, fourHours, endOfDay, tomorrow, week }

/// When a status set at [now] runs out. A span from now is the same moment
/// everywhere; "midnight" and "tomorrow at eight" are the household's clock
/// ([zone]), as in the web app.
DateTime availabilityExpiry(
  AvailabilityDuration duration,
  DateTime now, {
  String? zone,
}) {
  switch (duration) {
    case AvailabilityDuration.hour:
      return now.toUtc().add(const Duration(hours: 1));
    case AvailabilityDuration.fourHours:
      return now.toUtc().add(const Duration(hours: 4));
    case AvailabilityDuration.week:
      return now.toUtc().add(const Duration(days: 7));
    case AvailabilityDuration.endOfDay:
      final wall = wallClockAt(now, zone: zone);
      return wallTimeInstant(
        wall.year,
        wall.month,
        wall.day,
        hour: 23,
        minute: 59,
        second: 59,
        zone: zone,
      );
    case AvailabilityDuration.tomorrow:
      final wall = wallClockAt(now, zone: zone);
      // The day after, whatever the month.
      final next = DateTime.utc(wall.year, wall.month, wall.day + 1);
      return wallTimeInstant(
        next.year,
        next.month,
        next.day,
        hour: 8,
        zone: zone,
      );
  }
}

/// `YYYY-MM-DDTHH:MM:SSZ`: the server takes no fractions of a second.
String availabilityStamp(DateTime at) =>
    '${at.toUtc().toIso8601String().substring(0, 19)}Z';

/// Reads the statuses of the household and keeps them. Throws what the
/// server answers; a 404 means it has no such route.
Future<void> pullAvailability(ApiClient api, AppDatabase db) async {
  final answer = await api.get('/availability');
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  await AreaStore(db).replace(
    availabilityArea,
    [
      if (data is List)
        for (final row in data)
          if (row is Map<String, dynamic>) row,
    ],
    idOf: (row) => switch (row['user_id']) {
      final int id => '$id',
      _ => null,
    },
  );
}

/// Why setting or clearing the own status did not go through.
enum AvailabilityFailure {
  /// No connection: it goes with one only.
  offline,

  /// The server could not right now.
  temporary,
  signedOut,
  refused,

  /// The server has no such route (any more).
  unsupported,

  /// The time it runs out has passed meanwhile.
  past,

  /// The server did not take a field; the message says which.
  invalid,
}

class AvailabilityException implements Exception {
  const AvailabilityException(this.failure, {this.message});

  final AvailabilityFailure failure;
  final String? message;
}

AvailabilityException availabilityFailureOf(ApiException e) =>
    AvailabilityException(switch (e.kind) {
      ApiErrorKind.network ||
      ApiErrorKind.protocol => AvailabilityFailure.offline,
      ApiErrorKind.server ||
      ApiErrorKind.rateLimited => AvailabilityFailure.temporary,
      ApiErrorKind.unauthorized => AvailabilityFailure.signedOut,
      ApiErrorKind.forbidden => AvailabilityFailure.refused,
      ApiErrorKind.notFound => AvailabilityFailure.unsupported,
      ApiErrorKind.rejected =>
        e.reason == 'availability_expiry_past'
            ? AvailabilityFailure.past
            : AvailabilityFailure.invalid,
    }, message: e.message);

/// Sets and clears the signed-in person's own status, with a connection
/// only. What the server answers is put on the device at once, so "Today"
/// follows without a sync.
class AvailabilityWriter {
  AvailabilityWriter({
    required this.api,
    required this.db,
    required this.me,
    required this.sessionEnded,
  });

  final ApiClient api;
  final AppDatabase db;

  /// The id of the signed-in person.
  final int me;
  final Future<void> Function() sessionEnded;

  Future<T> _call<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on ApiException catch (e) {
      final failure = availabilityFailureOf(e);
      if (failure.failure == AvailabilityFailure.signedOut) {
        await sessionEnded();
      }
      if (failure.failure == AvailabilityFailure.unsupported) {
        await AreaStore(db).forget(availabilityArea);
      }
      throw failure;
    }
  }

  Future<void> set(
    AvailabilityState state, {
    required DateTime expiresAt,
    String? note,
  }) async {
    final text = note?.trim();
    final answer = await _call(
      () => api.put(
        '/availability',
        body: {
          'state': state.wire,
          'note': text == null || text.isEmpty ? null : text,
          'expires_at': availabilityStamp(expiresAt),
        },
      ),
    );
    final row = answer is Map<String, dynamic> ? answer['data'] : null;
    if (row is Map<String, dynamic> && row['user_id'] is int) {
      await AreaStore(db).put(availabilityArea, '${row['user_id']}', row);
    }
  }

  /// Clears the status; the server answers the same where there is none.
  Future<void> clear() async {
    await _call(() => api.delete('/availability'));
    await AreaStore(db).remove(availabilityArea, '$me');
  }
}
