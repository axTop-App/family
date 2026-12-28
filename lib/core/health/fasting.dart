import '../api/api_client.dart';
import '../api/api_exception.dart';
import 'health_failure.dart';

/// One fast, as the server lists it. The times are instants.
class Fast {
  const Fast({
    required this.id,
    required this.userId,
    required this.startAt,
    required this.revision,
    this.endAt,
    this.startZone,
    this.goalMinutes,
    this.rating,
    this.note,
    this.visibility = 'private',
  });

  static Fast? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final userId = row['user_id'];
    final start = _instant(row['start_at']);
    final revision = row['revision'];
    if (id is! int || userId is! int || start == null || revision is! int) {
      return null;
    }
    final note = row['note'];
    return Fast(
      id: id,
      userId: userId,
      startAt: start,
      endAt: _instant(row['end_at']),
      startZone: row['start_tzid'] is String
          ? row['start_tzid'] as String
          : null,
      goalMinutes: row['goal_minutes'] is int
          ? row['goal_minutes'] as int
          : null,
      rating: row['rating'] is int ? row['rating'] as int : null,
      note: note is String && note.trim().isNotEmpty ? note : null,
      visibility: row['visibility'] == 'family' ? 'family' : 'private',
      revision: revision,
    );
  }

  final int id;
  final int userId;
  final DateTime startAt;

  /// `null` while the fast runs.
  final DateTime? endAt;
  final String? startZone;
  final int? goalMinutes;

  /// 1 to 5.
  final int? rating;
  final String? note;
  final String visibility;

  /// Counts every change; a finish names it.
  final int revision;

  bool get running => endAt == null;

  /// How long it lasted, or has lasted at [now].
  Duration length(DateTime now) => (endAt ?? now).difference(startAt).isNegative
      ? Duration.zero
      : (endAt ?? now).difference(startAt);

  /// Whether it lasted at least as long as its goal; `null` without one.
  bool? reached(DateTime now) {
    final goal = goalMinutes;
    if (goal == null) return null;
    return length(now).inMinutes >= goal;
  }
}

DateTime? _instant(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toUtc() : null;

/// An instant as the server takes it, with `Z`.
String fastingInstant(DateTime at) => at.toUtc().toIso8601String();

/// What the forms send of a fast: a new one, one begun earlier, one
/// recorded afterwards, or the changes to one there is.
class FastDraft {
  const FastDraft({
    required this.startAt,
    this.endAt,
    this.goalMinutes,
    this.rating,
    this.note = '',
    this.visibility,
  });

  final DateTime startAt;

  /// `null` while it runs.
  final DateTime? endAt;

  /// Whole hours as minutes; `null` for none.
  final int? goalMinutes;

  /// 1 to 5; `null` for none.
  final int? rating;
  final String note;

  /// `null` leaves it to the person's default (new) or as it is (change).
  final String? visibility;

  String? get _note => note.trim().isEmpty ? null : note.trim();

  /// `POST /health/fasting`.
  Map<String, Object?> created({
    required String zone,
    int? forUser,
    bool acknowledge = false,
  }) => {
    'start_tzid': zone,
    'start_at': fastingInstant(startAt),
    if (endAt case final DateTime end) 'end_at': fastingInstant(end),
    'goal_minutes': goalMinutes,
    'rating': ?rating,
    'note': ?_note,
    'visibility': ?visibility,
    'user_id': ?forUser,
    if (acknowledge) 'acknowledge_safety': true,
  };

  /// What changed against [before], for `PATCH /health/fasting/:id`; an
  /// emptied note or a rating taken away is cleared.
  Map<String, Object?> changes(Fast before) => {
    if (!startAt.isAtSameMomentAs(before.startAt))
      'start_at': fastingInstant(startAt),
    if (endAt != null &&
        (before.endAt == null || !endAt!.isAtSameMomentAs(before.endAt!)))
      'end_at': fastingInstant(endAt!),
    if (goalMinutes != before.goalMinutes) 'goal_minutes': goalMinutes,
    if (rating != before.rating) 'rating': rating,
    if (_note != before.note) 'note': _note,
    if (visibility != null && visibility != before.visibility)
      'visibility': visibility,
  };
}

/// Where the next page of finished fasts starts.
typedef FastCursor = ({String beforeAt, int beforeId});

FastCursor? _cursor(Object? value) => switch (value) {
  {'before_at': final String at, 'before_id': final int id} => (
    beforeAt: at,
    beforeId: id,
  ),
  _ => null,
};

/// What `GET /health/fasting/state` tells about a person.
class FastingState {
  const FastingState({
    required this.serverNow,
    required this.canWrite,
    required this.zone,
    this.active,
    this.history = const [],
    this.more,
    this.acknowledged = false,
    this.defaultGoalMinutes,
    this.clockMode = 'auto',
    this.zoneMode = 'timer',
    this.remindGoal = false,
    this.remindNextStart = false,
  });

  static FastingState? of(Object? data) {
    if (data is! Map) return null;
    final now = _instant(data['server_now']);
    if (now == null) return null;
    final settings = data['settings'];
    return FastingState(
      serverNow: now,
      canWrite: data['canWrite'] == true,
      zone: data['display_tzid'] is String
          ? data['display_tzid'] as String
          : null,
      active: Fast.of(data['active']),
      history: [
        if (data['history'] case final List rows)
          for (final row in rows) ?Fast.of(row),
      ],
      more: data['history_has_more'] == true
          ? _cursor(data['history_next_cursor'])
          : null,
      acknowledged: data['acknowledged'] == true,
      defaultGoalMinutes:
          settings is Map && settings['default_goal_minutes'] is int
          ? settings['default_goal_minutes'] as int
          : null,
      clockMode: switch (settings) {
        {'clock_mode': final String mode}
            when mode == 'elapsed' || mode == 'remaining' =>
          mode,
        _ => 'auto',
      },
      zoneMode: settings is Map && settings['zone_mode'] == 'educational'
          ? 'educational'
          : 'timer',
      remindGoal: settings is Map && _on(settings['remind_goal']),
      remindNextStart: settings is Map && _on(settings['remind_next_start']),
    );
  }

  static bool _on(Object? value) => value == true || value == 1;

  /// The same state with [minutes] as the goal of the next fasts.
  FastingState withGoal(int? minutes) => FastingState(
    serverNow: serverNow,
    canWrite: canWrite,
    zone: zone,
    active: active,
    history: history,
    more: more,
    acknowledged: acknowledged,
    defaultGoalMinutes: minutes,
    clockMode: clockMode,
    zoneMode: zoneMode,
    remindGoal: remindGoal,
    remindNextStart: remindNextStart,
  );

  /// The server's clock when it answered.
  final DateTime serverNow;
  final bool canWrite;

  /// The zone the server shows days in (`display_tzid`).
  final String? zone;
  final Fast? active;

  /// The latest finished fasts.
  final List<Fast> history;

  /// Where more finished fasts start; `null` when there are none.
  final FastCursor? more;

  /// Whether the safety notice was confirmed; `false` also where the
  /// account sees another person.
  final bool acknowledged;
  final int? defaultGoalMinutes;

  /// `auto`, `elapsed` or `remaining`.
  final String clockMode;

  /// `timer` or `educational`.
  final String zoneMode;

  /// Whether the server tells when the goal is reached.
  final bool remindGoal;

  /// Whether the server tells when the next fast is due.
  final bool remindNextStart;
}

/// A span of the statistics.
typedef FastingSpan = ({int count, int totalMinutes, int averageMinutes});

/// A day of the week in the statistics.
typedef FastingDay = ({
  String date,
  int count,
  int totalMinutes,
  int? goalMinutes,
  int goalCount,
  bool hasRecord,
});

/// What `GET /health/fasting/stats` tells.
class FastingStats {
  const FastingStats({
    required this.today,
    required this.allTime,
    required this.year,
    required this.last30Days,
    required this.currentStreak,
    required this.longestStreak,
    required this.weekly,
  });

  static FastingStats? of(Object? data) {
    if (data is! Map || data['today'] is! String) return null;
    FastingSpan span(Object? value) => switch (value) {
      {
        'count': final int count,
        'totalMinutes': final int total,
        'averageMinutes': final int average,
      } =>
        (count: count, totalMinutes: total, averageMinutes: average),
      _ => (count: 0, totalMinutes: 0, averageMinutes: 0),
    };
    return FastingStats(
      today: data['today'] as String,
      allTime: span(data['allTime']),
      year: span(data['year']),
      last30Days: span(data['last30Days']),
      currentStreak: data['currentStreak'] is int
          ? data['currentStreak'] as int
          : 0,
      longestStreak: data['longestStreak'] is int
          ? data['longestStreak'] as int
          : 0,
      weekly: [
        if (data['weekly'] case final List days)
          for (final day in days)
            if (day case {
              'date': final String date,
              'count': final int count,
              'totalMinutes': final int total,
            })
              (
                date: date,
                count: count,
                totalMinutes: total,
                goalMinutes: day['goalMinutes'] is int
                    ? day['goalMinutes'] as int
                    : null,
                goalCount: day['goalCount'] is int
                    ? day['goalCount'] as int
                    : 0,
                hasRecord: day['hasRecord'] == true,
              ),
      ],
    );
  }

  /// `YYYY-MM-DD` in the server's zone.
  final String today;
  final FastingSpan allTime;
  final FastingSpan year;
  final FastingSpan last30Days;
  final int currentStreak;
  final int longestStreak;

  /// Monday to Sunday of the current week.
  final List<FastingDay> weekly;
}

/// Thrown when the server did not do what was asked.
class FastingException implements Exception {
  const FastingException(this.failure, {this.reason});

  final HealthFailure failure;

  /// The server's reason, such as `FASTING_ACK_REQUIRED`.
  final String? reason;

  @override
  String toString() => 'FastingException($failure, $reason)';
}

/// Reads fasts, starts and finishes one. Only with a connection.
class FastingClient {
  FastingClient({
    required this.api,
    required this.sessionEnded,
    required this.refreshRights,
  });

  final ApiClient api;
  final Future<void> Function() sessionEnded;
  final Future<void> Function() refreshRights;

  Future<FastingState> state(int userId) => _call(() async {
    final answer = await api.get(
      '/health/fasting/state',
      query: {'user_id': '$userId'},
    );
    final state = answer is Map ? FastingState.of(answer['data']) : null;
    if (state == null) throw const FormatException('fasting state');
    return state;
  });

  Future<FastingStats> stats(int userId) => _call(() async {
    final answer = await api.get(
      '/health/fasting/stats',
      query: {'user_id': '$userId'},
    );
    final stats = answer is Map ? FastingStats.of(answer['data']) : null;
    if (stats == null) throw const FormatException('fasting stats');
    return stats;
  });

  /// The finished fasts before [cursor] (from the latest when `null`), the
  /// latest first; only those ended between [from] and [to] (calendar days
  /// of the household, both included) where given.
  Future<({List<Fast> fasts, FastCursor? more})> history(
    int userId, [
    FastCursor? cursor,
    String? from,
    String? to,
  ]) => _call(() async {
    final answer = await api.get(
      '/health/fasting/history',
      query: {
        'user_id': '$userId',
        'limit': '10',
        'from': ?from,
        'to': ?to,
        if (cursor != null) ...{
          'before_at': cursor.beforeAt,
          'before_id': '${cursor.beforeId}',
        },
      },
    );
    if (answer is! Map) return (fasts: const <Fast>[], more: null);
    return (
      fasts: [
        if (answer['data'] case final List rows)
          for (final row in rows) ?Fast.of(row),
      ],
      more: answer['has_more'] == true ? _cursor(answer['next_cursor']) : null,
    );
  });

  /// Starts a fast now for [forUser] (the account when `null`).
  /// [acknowledge] confirms the safety notice with it.
  Future<Fast?> start({
    required String zone,
    int? goalMinutes,
    int? forUser,
    bool acknowledge = false,
  }) => _call(() async {
    final answer = await api.post(
      '/health/fasting',
      body: {
        'start_tzid': zone,
        'goal_minutes': goalMinutes,
        'user_id': ?forUser,
        if (acknowledge) 'acknowledge_safety': true,
      },
    );
    return answer is Map ? Fast.of(answer['data']) : null;
  });

  /// Ends [fast] now.
  Future<Fast?> finish(Fast fast) => _call(() async {
    final answer = await api.post(
      '/health/fasting/${fast.id}/finish',
      body: {'expected_revision': fast.revision},
    );
    return answer is Map ? Fast.of(answer['data']) : null;
  });

  /// Lets [fast], just finished, run on again.
  Future<void> reopen(Fast fast) => _call(
    () => api.patch(
      '/health/fasting/${fast.id}',
      body: {'end_at': null, 'expected_revision': fast.revision},
    ),
  );

  /// Saves the goal of the next fasts, in whole hours as minutes; `null`
  /// for none. With [active] the running fast takes the goal too.
  Future<void> setGoal(int? minutes, {Fast? active}) => _call(
    () => api.put(
      '/health/fasting/settings',
      body: {
        'default_goal_minutes': minutes,
        'active_id': active?.id,
        if (active != null) 'expected_revision': active.revision,
      },
    ),
  );

  /// Saves the settings named in [changes]; what is not named stays.
  Future<void> saveSettings(Map<String, Object?> changes) =>
      _call(() => api.put('/health/fasting/settings', body: changes));

  /// Files [draft]: begun earlier when it has no end, recorded afterwards
  /// when it has one.
  Future<Fast?> record(
    FastDraft draft, {
    required String zone,
    int? forUser,
    bool acknowledge = false,
  }) => _call(() async {
    final answer = await api.post(
      '/health/fasting',
      body: draft.created(
        zone: zone,
        forUser: forUser,
        acknowledge: acknowledge,
      ),
    );
    return answer is Map ? Fast.of(answer['data']) : null;
  });

  /// Changes [before] into [draft]; nothing is sent when nothing changed.
  Future<void> change(Fast before, FastDraft draft) async {
    final changes = draft.changes(before);
    if (changes.isEmpty) return;
    await _call(
      () => api.patch(
        '/health/fasting/${before.id}',
        body: {...changes, 'expected_revision': before.revision},
      ),
    );
  }

  /// Deletes [fast]; one gone already counts as deleted.
  Future<void> delete(Fast fast) async {
    try {
      await _call(
        () => api.delete(
          '/health/fasting/${fast.id}',
          query: {'expected_revision': '${fast.revision}'},
        ),
      );
    } on FastingException catch (e) {
      if (e.failure != HealthFailure.gone) rethrow;
    }
  }

  /// The finished fasts of [userId] as the server's CSV file, those ended
  /// between [from] and [to] (calendar days) where given.
  Future<List<int>> export(int userId, {String? from, String? to}) => _call(
    () => api.getBytes(
      '/health/export/fasting',
      query: {'user_id': '$userId', 'from': ?from, 'to': ?to},
    ),
  );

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
          // The right to fast was taken away since the account was read.
          if (e.reason == 'FASTING_CAPABILITY_REQUIRED') await refreshRights();
      }
      throw FastingException(failure, reason: e.reason);
    }
  }
}
