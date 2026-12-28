import 'dart:math' as math;

import '../api/api_client.dart';
import '../api/api_exception.dart';
import 'health_failure.dart';

/// The setting in `meta` that says whether the cycle part is on for the
/// account (`health_cycle_effective` of `/preferences`): `1` or `0`.
const cycleShownKey = 'health_cycle_effective';

/// The bleeding strengths of the web app, weakest first.
const cycleFlows = ['spotting', 'light', 'medium', 'heavy'];

/// The symptoms of the web app (`SYMPTOM_TYPES`), in its order.
const cycleSymptoms = [
  'cramps',
  'headache',
  'backache',
  'bloating',
  'tender_breasts',
  'acne',
  'fatigue',
  'nausea',
  'cravings',
  'insomnia',
  'constipation',
  'diarrhea',
  'joint_pain',
  'dizziness',
  'hot_flashes',
  'swelling',
  'libido_change',
  'discharge_change',
  'appetite_change',
  'concentration_difficulty',
];

/// The feelings of the web app (`MOOD_TYPES`).
const cycleFeelings = [
  'great',
  'good',
  'neutral',
  'sensitive',
  'sad',
  'irritable',
  'anxious',
];

const cycleMucus = ['dry', 'sticky', 'creamy', 'watery', 'eggwhite'];
const cycleTests = ['negative', 'positive'];
const cycleIntimacy = ['protected', 'unprotected', 'solo'];

/// The range a basal temperature may have, by unit, as the server checks.
const cycleTempRange = {'c': (34.0, 42.0), 'f': (93.0, 108.0)};

/// The longest note the web app's forms take.
const cycleNoteMax = 2000;

/// A `YYYY-MM-DD` key as a date (UTC, so that sums know no clock change);
/// `null` where it is none.
DateTime? cycleDay(String? key) {
  if (key == null || key.length < 10) return null;
  final parts = key.substring(0, 10).split('-');
  if (parts.length != 3) return null;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (year == null || month == null || day == null) return null;
  return DateTime.utc(year, month, day);
}

/// A date as its `YYYY-MM-DD` key.
String cycleKey(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

/// Days from [from] to [to] (both keys).
int cycleDaysBetween(String from, String to) =>
    cycleDay(to)!.difference(cycleDay(from)!).inDays;

String _addDays(String key, int days) =>
    cycleKey(cycleDay(key)!.add(Duration(days: days)));

class CyclePeriod {
  const CyclePeriod({
    required this.id,
    required this.userId,
    required this.start,
    this.end,
    this.note,
    this.visibility = 'private',
  });

  static CyclePeriod? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final userId = row['user_id'];
    final start = row['start_date'];
    if (id is! int || userId is! int || start is! String) return null;
    if (cycleDay(start) == null) return null;
    final end = row['end_date'];
    final note = row['note'];
    return CyclePeriod(
      id: id,
      userId: userId,
      start: start.substring(0, 10),
      end: end is String && cycleDay(end) != null ? end.substring(0, 10) : null,
      note: note is String && note.trim().isNotEmpty ? note : null,
      visibility: row['visibility'] == 'family' ? 'family' : 'private',
    );
  }

  final int id;
  final int userId;

  /// `YYYY-MM-DD`.
  final String start;

  /// `YYYY-MM-DD`; `null` while it runs.
  final String? end;
  final String? note;
  final String visibility;

  /// Its days counting both ends; `null` while it runs.
  int? get length => end == null ? null : cycleDaysBetween(start, end!) + 1;
}

/// A logged day.
class CycleDay {
  const CycleDay({
    required this.id,
    required this.userId,
    required this.date,
    this.flow,
    this.note,
    this.visibility = 'private',
    this.symptoms = const {},
    this.feelings = const [],
    this.basalTemp,
    this.basalTempUnit,
    this.cervixMucus,
    this.lhTest,
    this.pregnancyTest,
    this.intimacy,
    this.mood,
  });

  static CycleDay? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final userId = row['user_id'];
    final date = row['log_date'];
    if (id is! int || userId is! int || date is! String) return null;
    if (cycleDay(date) == null) return null;
    String? choice(Object? value, List<String> known) =>
        value is String && known.contains(value) ? value : null;
    final note = row['note'];
    final temp = row['basal_temp'];
    final unit = row['basal_temp_unit'];
    return CycleDay(
      id: id,
      userId: userId,
      date: date.substring(0, 10),
      flow: choice(row['flow'], cycleFlows),
      note: note is String && note.trim().isNotEmpty ? note : null,
      visibility: row['visibility'] == 'family' ? 'family' : 'private',
      symptoms: {
        if (row['symptoms'] case final List list)
          for (final entry in list)
            if (entry case {'key': final String key})
              key: switch (entry['intensity']) {
                final int n when n >= 1 && n <= 3 => n,
                _ => null,
              },
      },
      feelings: [
        if (row['feelings'] case final List list)
          for (final key in list)
            if (key is String) key,
      ],
      basalTemp: temp is num ? temp.toDouble() : null,
      basalTempUnit: unit == 'c' || unit == 'f' ? unit as String : null,
      cervixMucus: choice(row['cervix_mucus'], cycleMucus),
      lhTest: choice(row['lh_test'], cycleTests),
      pregnancyTest: choice(row['pregnancy_test'], cycleTests),
      intimacy: choice(row['intimacy'], cycleIntimacy),
      mood: row['mood'] is String && (row['mood'] as String).isNotEmpty
          ? row['mood'] as String
          : null,
    );
  }

  final int id;
  final int userId;

  /// `YYYY-MM-DD`.
  final String date;
  final String? flow;
  final String? note;
  final String visibility;

  /// Symptom keys with their strength (1 to 3, `null` for none given).
  final Map<String, int?> symptoms;
  final List<String> feelings;
  final double? basalTemp;
  final String? basalTempUnit;

  /// The four fields only the owner reads.
  final String? cervixMucus;
  final String? lhTest;
  final String? pregnancyTest;
  final String? intimacy;

  /// The single mood of older entries, before there were feelings.
  final String? mood;

  /// Whether the day has something to show as an entry (the web app's
  /// `hasLog`; intimacy has a mark of its own).
  bool get hasEntry =>
      flow != null ||
      symptoms.isNotEmpty ||
      feelings.isNotEmpty ||
      mood != null ||
      note != null ||
      cervixMucus != null ||
      lhTest != null ||
      pregnancyTest != null ||
      basalTemp != null;
}

/// The person's own cycle settings (`GET /health/cycle/settings`). Numbers
/// stay as the server keeps them; the forecast bounds them itself.
class CycleSettings {
  const CycleSettings({
    this.cycleLength,
    this.periodLength,
    this.lutealLength,
    this.trackFertility = true,
    this.pregnancyMode = false,
    this.pregnancyDueDate,
    this.defaultVisibility = 'private',
    this.remindPeriodDaysBefore,
    this.remindLogDaily = false,
    this.contraception,
    this.perimenopause = false,
    this.showPms = true,
    this.notifyPartnerUserId,
    this.notifyPartnerDaysBefore,
    this.eligiblePartners = const {},
  });

  static CycleSettings of(Object? data) {
    if (data is! Map) return const CycleSettings();
    int? number(Object? value) => value is num ? value.round() : null;
    bool flag(Object? value, bool otherwise) => switch (value) {
      true || 1 => true,
      false || 0 => false,
      _ => otherwise,
    };
    final due = data['pregnancy_due_date'];
    final contraception = data['contraception'];
    return CycleSettings(
      cycleLength: number(data['cycle_length_avg']),
      periodLength: number(data['period_length_avg']),
      lutealLength: number(data['luteal_length']),
      trackFertility: flag(data['track_fertility'], true),
      pregnancyMode: flag(data['pregnancy_mode'], false),
      pregnancyDueDate: due is String && cycleDay(due) != null
          ? due.substring(0, 10)
          : null,
      defaultVisibility: data['default_visibility'] == 'family'
          ? 'family'
          : 'private',
      remindPeriodDaysBefore: number(data['remind_period_days_before']),
      remindLogDaily: flag(data['remind_log_daily'], false),
      contraception: contraception is String && contraception.isNotEmpty
          ? contraception
          : null,
      perimenopause: flag(data['perimenopause_mode'], false),
      showPms: flag(data['show_pms'], true),
      notifyPartnerUserId: number(data['notify_partner_user_id']),
      notifyPartnerDaysBefore: number(data['notify_partner_days_before']),
      eligiblePartners: {
        if (data['eligible_partners'] case final List list)
          for (final row in list)
            if (row case {
              'id': final int id,
              'display_name': final String name,
            })
              id: name,
      },
    );
  }

  /// The usual length of a cycle the person set; `null` for none.
  final int? cycleLength;

  /// The usual length of a period the person set; `null` for none.
  final int? periodLength;

  /// The length of the luteal phase; `null` for the usual 14 days.
  final int? lutealLength;
  final bool trackFertility;
  final bool pregnancyMode;

  /// `YYYY-MM-DD`.
  final String? pregnancyDueDate;
  final String defaultVisibility;

  /// Days before the expected period to be told; `null` for never.
  final int? remindPeriodDaysBefore;
  final bool remindLogDaily;
  final String? contraception;
  final bool perimenopause;
  final bool showPms;
  final int? notifyPartnerUserId;
  final int? notifyPartnerDaysBefore;

  /// Who may be told of the next period, by id.
  final Map<int, String> eligiblePartners;

  /// `PUT /health/cycle/settings` takes the whole set.
  Map<String, Object?> body() => {
    'cycle_length_avg': cycleLength,
    'period_length_avg': periodLength,
    'luteal_length': lutealLength ?? 14,
    'track_fertility': trackFertility,
    'pregnancy_mode': pregnancyMode,
    'pregnancy_due_date': pregnancyDueDate,
    'default_visibility': defaultVisibility,
    'remind_period_days_before': remindPeriodDaysBefore,
    'remind_log_daily': remindLogDaily,
    'contraception': contraception,
    'perimenopause_mode': perimenopause,
    'show_pms': showPms,
    'notify_partner_user_id': notifyPartnerUserId,
    'notify_partner_days_before': notifyPartnerUserId == null
        ? null
        : notifyPartnerDaysBefore,
  };
}

/// A day as the form sends it: always the whole day.
class CycleDayDraft {
  const CycleDayDraft({
    required this.date,
    this.flow,
    this.symptoms = const {},
    this.feelings = const [],
    this.note = '',
    this.visibility = 'private',
    this.basalTemp,
    this.basalTempUnit = 'c',
    this.cervixMucus,
    this.lhTest,
    this.pregnancyTest,
    this.intimacy,
  });

  final String date;
  final String? flow;
  final Map<String, int?> symptoms;
  final List<String> feelings;
  final String note;
  final String visibility;
  final double? basalTemp;
  final String basalTempUnit;
  final String? cervixMucus;
  final String? lhTest;
  final String? pregnancyTest;
  final String? intimacy;

  /// `POST /health/cycle/logs`: the eleven keys the server asks for and
  /// the feelings, which then replace the stored ones.
  Map<String, Object?> body() => {
    'log_date': date,
    'flow': flow,
    'note': note.trim().isEmpty ? null : note.trim(),
    'visibility': visibility,
    'symptoms': [
      for (final MapEntry(:key, :value) in symptoms.entries)
        {'key': key, 'intensity': value},
    ],
    'basal_temp': basalTemp,
    'basal_temp_unit': basalTemp == null ? null : basalTempUnit,
    'cervix_mucus': cervixMucus,
    'lh_test': lhTest,
    'pregnancy_test': pregnancyTest,
    'intimacy': intimacy,
    'feelings': feelings,
  };
}

int _byStart(CyclePeriod a, CyclePeriod b) {
  final byDay = a.start.compareTo(b.start);
  return byDay != 0 ? byDay : a.id.compareTo(b.id);
}

/// The days a period covers: a running one [avgPeriod] days from its start.
(String, String) cyclePeriodRange(CyclePeriod period, int avgPeriod) =>
    (period.start, period.end ?? _addDays(period.start, avgPeriod - 1));

/// Whether [day] lies in one of [periods].
bool cycleInPeriod(String day, List<CyclePeriod> periods, int avgPeriod) =>
    periods.any((period) {
      final (from, to) = cyclePeriodRange(period, avgPeriod);
      return from.compareTo(day) <= 0 && day.compareTo(to) <= 0;
    });

/// The strongest bleeding logged in [period]; `null` where none was.
String? cycleHeaviestFlow(
  CyclePeriod period,
  List<CycleDay> days,
  int avgPeriod,
) {
  final (from, to) = cyclePeriodRange(period, avgPeriod);
  var rank = 0;
  for (final day in days) {
    final flow = day.flow;
    if (flow == null) continue;
    if (day.date.compareTo(from) < 0 || day.date.compareTo(to) > 0) continue;
    rank = math.max(rank, cycleFlows.indexOf(flow) + 1);
  }
  return rank == 0 ? null : cycleFlows[rank - 1];
}

/// The latest period without an end that did not start after [today].
CyclePeriod? cycleOpenPeriod(List<CyclePeriod> periods, String today) {
  final open = [
    for (final period in periods)
      if (period.end == null && period.start.compareTo(today) <= 0) period,
  ]..sort((a, b) => _byStart(b, a));
  return open.firstOrNull;
}

/// Whether [from] to [to] overlaps a period other than [except]; a period
/// without an end runs on.
bool cycleOverlaps(
  String from,
  String? to,
  List<CyclePeriod> periods, {
  int? except,
}) {
  final end = to ?? '9999-12-31';
  return periods.any(
    (period) =>
        period.id != except &&
        from.compareTo(period.end ?? '9999-12-31') <= 0 &&
        period.start.compareTo(end) <= 0,
  );
}

/// The days from the start of [period] to the start of the next one;
/// `null` for the latest.
int? cycleLengthAfter(CyclePeriod period, List<CyclePeriod> periods) {
  final sorted = [...periods]..sort(_byStart);
  final at = sorted.indexWhere((p) => p.id == period.id);
  if (at < 0 || at + 1 >= sorted.length) return null;
  return cycleDaysBetween(period.start, sorted[at + 1].start);
}

/// The six weeks shown for the month of [month], Monday first.
List<String> cycleMonthDays(DateTime month) {
  final first = DateTime.utc(month.year, month.month);
  final start = first.subtract(Duration(days: first.weekday - 1));
  return [for (var i = 0; i < 42; i++) cycleKey(start.add(Duration(days: i)))];
}

class CycleException implements Exception {
  const CycleException(
    this.failure, [
    this.reason,
    this.params,
    this.rowErrors,
  ]);

  final HealthFailure failure;
  final String? reason;

  /// Limits the server names, as `limit` and `limit_kb`.
  final Map<String, Object?>? params;

  /// The rows a refused import names.
  final List<String>? rowErrors;

  @override
  String toString() => 'CycleException($failure, $reason)';
}

/// Reads and writes the cycle of the account; reads others' shared one.
class CycleClient {
  CycleClient({
    required this.api,
    required this.sessionEnded,
    required this.refreshRights,
  });

  final ApiClient api;
  final Future<void> Function() sessionEnded;
  final Future<void> Function() refreshRights;

  Future<List<CyclePeriod>> periods(int userId) => _call(() async {
    final answer = await api.get(
      '/health/cycle/periods',
      query: {'user_id': '$userId'},
    );
    return [
      if (answer case {'data': final List rows})
        for (final row in rows) ?CyclePeriod.of(row),
    ];
  });

  Future<List<CycleDay>> days(int userId) => _call(() async {
    final answer = await api.get(
      '/health/cycle/logs',
      query: {'user_id': '$userId'},
    );
    return [
      if (answer case {'data': final List rows})
        for (final row in rows) ?CycleDay.of(row),
    ];
  });

  /// The account's own settings.
  Future<CycleSettings> settings() => _call(() async {
    final answer = await api.get('/health/cycle/settings');
    return CycleSettings.of(answer is Map ? answer['data'] : null);
  });

  /// Saves the whole set of [settings]; answers what the server keeps.
  Future<CycleSettings> saveSettings(CycleSettings settings) => _call(() async {
    final answer = await api.put(
      '/health/cycle/settings',
      body: settings.body(),
    );
    return CycleSettings.of(answer is Map ? answer['data'] : null);
  });

  /// Sets every own period and day to [visibility]; answers how many.
  Future<({int periods, int logs})> applyVisibility(String visibility) =>
      _call(() async {
        final answer = await api.patch(
          '/health/cycle/visibility',
          body: {'visibility': visibility},
        );
        final data = answer is Map ? answer['data'] : null;
        int count(String key) =>
            data is Map && data[key] is int ? data[key] as int : 0;
        return (periods: count('periods'), logs: count('logs'));
      });

  /// Imports periods from [csv], all or none; starts already there are
  /// skipped.
  Future<({int imported, int skipped})> importPeriods(String csv) => _call(
    () async {
      final answer = await api.post('/health/cycle/import', body: {'csv': csv});
      final data = answer is Map ? answer['data'] : null;
      int count(String key) =>
          data is Map && data[key] is int ? data[key] as int : 0;
      return (imported: count('imported'), skipped: count('skipped'));
    },
  );

  Future<CyclePeriod?> addPeriod({
    required String start,
    String? end,
    String note = '',
    required String visibility,
  }) => _call(() async {
    final answer = await api.post(
      '/health/cycle/periods',
      body: {
        'start_date': start,
        'end_date': end,
        'visibility': visibility,
        'note': note.trim().isEmpty ? null : note.trim(),
      },
    );
    return answer is Map ? CyclePeriod.of(answer['data']) : null;
  });

  /// Sends [changes] of [period]; `end_date: null` lets it run again.
  Future<void> changePeriod(CyclePeriod period, Map<String, Object?> changes) =>
      _call(
        () => api.patch('/health/cycle/periods/${period.id}', body: changes),
      );

  /// One gone already counts as deleted.
  Future<void> deletePeriod(CyclePeriod period) =>
      _gone(() => api.delete('/health/cycle/periods/${period.id}'));

  Future<CycleDay?> saveDay(CycleDayDraft draft) => _call(() async {
    final answer = await api.post('/health/cycle/logs', body: draft.body());
    return answer is Map ? CycleDay.of(answer['data']) : null;
  });

  /// One gone already counts as deleted.
  Future<void> deleteDay(CycleDay day) =>
      _gone(() => api.delete('/health/cycle/logs/${day.id}'));

  Future<void> _gone(Future<Object?> Function() action) async {
    try {
      await _call(action);
    } on CycleException catch (e) {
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
      throw CycleException(failure, e.reason, e.params, e.rowErrors);
    }
  }
}
