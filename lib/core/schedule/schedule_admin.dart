// The days and patterns of another member of the household: an admin
// writes their exceptions, extra shifts and patterns with the
// administration. A device writes only its own (measured: 403 for every day
// and every pattern of somebody else).

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/day_keys.dart';
import 'schedule_patterns.dart';
import 'schedule_writer.dart';

/// Enters the exception for [userId] on its day or span. [key] names the
/// try, so that a span sent twice is filled once.
Future<ScheduleFailure?> setOverrideFor(
  ApiClient api,
  int userId,
  OverrideDraft draft,
  String key,
) => _write(
  () => draft.oneDay
      ? api.put(
          '/schedule/overrides/${dayKey(draft.from)}',
          body: {...draft.dayBody(), 'user_id': userId},
        )
      : api.post(
          '/schedule/overrides/fill',
          body: {...draft.spanBody(), 'user_id': userId},
          idempotencyKey: key,
        ),
);

/// Takes the exceptions of [userId] from [from] to [to] away. One that is
/// gone already counts as done.
Future<ScheduleFailure?> clearOverrideFor(
  ApiClient api,
  int userId,
  DateTime from,
  DateTime to,
) => _write(
  () => from == to
      ? api.delete(
          '/schedule/overrides/${dayKey(from)}',
          query: {'user_id': '$userId'},
        )
      : api.delete(
          '/schedule/overrides',
          query: {'from': dayKey(from), 'to': dayKey(to), 'user_id': '$userId'},
        ),
  goneIsDone: 'schedule_override_not_found',
);

/// Files the extra shift of [userId] on its day, or one on each day of its
/// span.
Future<ScheduleFailure?> addExtraFor(
  ApiClient api,
  int userId,
  ExtraDraft draft,
  String key,
) => _write(
  () => draft.oneDay
      ? api.post(
          '/schedule/extras',
          body: {...draft.dayBody(), 'user_id': userId},
          idempotencyKey: key,
        )
      : api.post(
          '/schedule/extras/fill',
          body: {...draft.spanBody(), 'user_id': userId},
          idempotencyKey: key,
        ),
);

/// Changes the extra shift [id] of somebody else.
Future<ScheduleFailure?> changeExtraOf(
  ApiClient api,
  int id,
  ExtraDraft draft,
) => _write(() => api.put('/schedule/extras/$id', body: draft.dayBody()));

/// Deletes the extra shift [id] of somebody else; one that is gone counts
/// as deleted.
Future<ScheduleFailure?> deleteExtraOf(ApiClient api, int id) => _write(
  () => api.delete('/schedule/extras/$id'),
  goneIsDone: 'schedule_extra_shift_not_found',
);

/// Files the pattern [draft] of [userId] with the days of its cycle. The
/// answer names the pattern as soon as there is one, even where its days
/// could not be set.
Future<({int? id, ScheduleFailure? failure})> addPatternFor(
  ApiClient api,
  int userId,
  PatternDraft draft,
  String key,
) async {
  int? id;
  final failure = await _write(
    () => filePattern(api, draft, key, (filed) => id = filed, userId: userId),
    of: schedulePatternFailureOf,
  );
  return (id: id, failure: failure);
}

/// Changes the pattern [id] of somebody else from [before] to [draft].
Future<ScheduleFailure?> changePatternOf(
  ApiClient api,
  int id,
  PatternDraft before,
  PatternDraft draft,
) => _write(() async {
  for (final step in patternChangeSteps(api, id, before, draft)) {
    await step();
  }
  return null;
}, of: schedulePatternFailureOf);

/// Deletes the pattern [id] of somebody else; one that is gone counts as
/// deleted.
Future<ScheduleFailure?> deletePatternOf(ApiClient api, int id) => _write(
  () => api.delete('/schedule/patterns/$id'),
  goneIsDone: 'schedule_pattern_not_found',
  of: schedulePatternFailureOf,
);

/// What the schedule refuses comes back as its failure, read by [of]. Only
/// a sign-in the server no longer takes goes up: that is the
/// administration's, not the device's.
Future<ScheduleFailure?> _write(
  Future<Object?> Function() send, {
  String? goneIsDone,
  ScheduleFailure Function(ApiException error) of = scheduleFailureOf,
}) async {
  try {
    await send();
    return null;
  } on ApiException catch (error) {
    if (error.kind == ApiErrorKind.unauthorized) rethrow;
    if (goneIsDone != null &&
        error.kind == ApiErrorKind.notFound &&
        error.reason == goneIsDone) {
      return null;
    }
    return of(error);
  }
}
