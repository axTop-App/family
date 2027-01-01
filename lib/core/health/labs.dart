import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import 'health_failure.dart';

/// The limits the server takes.
const labNameMax = 200;
const labAnalyteMax = 100;
const labUnitMax = 30;
const labResultsMax = 200;

/// One value of a lab report, as the server lists it.
class LabResult {
  const LabResult({
    required this.id,
    required this.analyte,
    this.value,
    this.unit,
    this.refLow,
    this.refHigh,
    this.flag,
  });

  static LabResult? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final analyte = row['analyte'];
    if (id is! int || analyte is! String) return null;
    num? number(String key) => switch (row[key]) {
      final num value => value,
      _ => null,
    };
    final unit = row['unit'];
    final flag = row['flag'];
    return LabResult(
      id: id,
      analyte: analyte,
      value: number('value_num'),
      unit: unit is String && unit.trim().isNotEmpty ? unit : null,
      refLow: number('ref_low'),
      refHigh: number('ref_high'),
      flag: flag is String && const ['low', 'normal', 'high'].contains(flag)
          ? flag
          : null,
    );
  }

  final int id;
  final String analyte;
  final num? value;
  final String? unit;
  final num? refLow;
  final num? refHigh;

  /// `low`, `normal` or `high`; `null` without a reference.
  final String? flag;

  bool get outside => flag == 'low' || flag == 'high';
}

/// A lab report with its values, as `/health/labs` lists it.
class LabReport {
  const LabReport({
    required this.id,
    required this.userId,
    required this.reportDate,
    this.labName,
    this.note,
    this.visibility = 'private',
    this.results = const [],
  });

  static LabReport? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final userId = row['user_id'];
    final date = row['report_date'];
    if (id is! int || userId is! int || date is! String) return null;
    String? text(String key) => switch (row[key]) {
      final String value when value.trim().isNotEmpty => value,
      _ => null,
    };
    return LabReport(
      id: id,
      userId: userId,
      reportDate: date,
      labName: text('lab_name'),
      note: text('note'),
      visibility: row['visibility'] == 'family' ? 'family' : 'private',
      results: [
        if (row['results'] case final List rows)
          for (final result in rows) ?LabResult.of(result),
      ],
    );
  }

  final int id;
  final int userId;

  /// `YYYY-MM-DD`.
  final String reportDate;
  final String? labName;
  final String? note;
  final String visibility;
  final List<LabResult> results;

  int get outsideCount => results.where((r) => r.outside).length;

  /// The same report with [results].
  LabReport withResults(List<LabResult> results) => LabReport(
    id: id,
    userId: userId,
    reportDate: reportDate,
    labName: labName,
    note: note,
    visibility: visibility,
    results: results,
  );
}

/// A value as the form holds it; [id] is `null` for a new one.
class LabResultDraft {
  const LabResultDraft({
    required this.analyte,
    this.id,
    this.value,
    this.unit = '',
    this.refLow,
    this.refHigh,
  });

  /// The form's copy of a value the server holds.
  factory LabResultDraft.of(LabResult result) => LabResultDraft(
    id: result.id,
    analyte: result.analyte,
    value: result.value,
    unit: result.unit ?? '',
    refLow: result.refLow,
    refHigh: result.refHigh,
  );

  final int? id;
  final String analyte;
  final num? value;
  final String unit;
  final num? refLow;
  final num? refHigh;

  /// Everything a form can change of it.
  List<Object?> get held => [id, analyte, value, unit, refLow, refHigh];

  /// The same value as the server now holds it under [id].
  LabResultDraft withId(int id) => LabResultDraft(
    id: id,
    analyte: analyte,
    value: value,
    unit: unit,
    refLow: refLow,
    refHigh: refHigh,
  );

  /// What the server takes for a new value; the flag it derives itself.
  Map<String, Object?> body() => {
    'analyte': analyte.trim(),
    'value_num': ?value,
    if (unit.trim().isNotEmpty) 'unit': unit.trim(),
    'ref_low': ?refLow,
    'ref_high': ?refHigh,
  };

  /// What changed against [before], for `PATCH /results/:id`. A value once
  /// saved cannot be cleared (400 "value_num cannot be cleared."); the
  /// form does not let it come to that.
  Map<String, Object?> changes(LabResult before) {
    final unitNow = unit.trim().isEmpty ? null : unit.trim();
    return {
      if (analyte.trim() != before.analyte) 'analyte': analyte.trim(),
      if (value != before.value && value != null) 'value_num': value,
      if (unitNow != before.unit) 'unit': unitNow,
      if (refLow != before.refLow) 'ref_low': refLow,
      if (refHigh != before.refHigh) 'ref_high': refHigh,
    };
  }
}

/// What the form sends of a report.
class LabReportDraft {
  const LabReportDraft({
    required this.reportDate,
    this.labName = '',
    this.note = '',
    this.visibility,
    this.results = const [],
  });

  /// `YYYY-MM-DD`.
  final String reportDate;
  final String labName;
  final String note;

  /// `null` leaves it to the default of the person the report is for.
  final String? visibility;
  final List<LabResultDraft> results;

  /// `POST /labs`: the report with its values in one go.
  Map<String, Object?> created({int? forUser}) => {
    'report_date': reportDate,
    if (labName.trim().isNotEmpty) 'lab_name': labName.trim(),
    if (note.trim().isNotEmpty) 'note': note.trim(),
    'visibility': ?visibility,
    'user_id': ?forUser,
    'results': [for (final result in results) result.body()],
  };

  /// `PATCH /labs/:id`: the report's own fields; an emptied one is cleared.
  Map<String, Object?> changed() => {
    'report_date': reportDate,
    'lab_name': labName.trim().isEmpty ? null : labName.trim(),
    'note': note.trim().isEmpty ? null : note.trim(),
    'visibility': ?visibility,
  };
}

/// Thrown when the server did not do what was asked.
class LabException implements Exception {
  const LabException(this.failure);

  final HealthFailure failure;

  @override
  String toString() => 'LabException($failure)';
}

/// Reads and files lab reports. Only with a connection.
class LabClient {
  LabClient({
    required this.api,
    required this.sessionEnded,
    required this.refreshRights,
  });

  final ApiClient api;
  final Future<void> Function() sessionEnded;
  final Future<void> Function() refreshRights;

  /// The reports of [userId] with their values, the latest first.
  Future<List<LabReport>> read(int userId) => _call(() async {
    final answer = await api.get('/health/labs', query: {'user_id': '$userId'});
    return [
      if (answer case {'data': final List rows})
        for (final row in rows) ?LabReport.of(row),
    ];
  });

  /// Files [draft] with its values for [forUser] (the account when
  /// `null`).
  ///
  /// [key] names the form it comes from: the same report sent again after an
  /// answer that got lost is filed once.
  Future<void> create(
    LabReportDraft draft, {
    int? forUser,
    required String key,
  }) => _call(() {
    final body = draft.created(forUser: forUser);
    return api.post(
      '/health/labs',
      body: body,
      idempotencyKey: _once(key, body),
    );
  });

  /// The same for the same [body] out of the same form, another for a
  /// corrected one.
  static String _once(String key, Map<String, Object?> body) =>
      const Uuid().v5(Namespace.url.value, '$key\n${jsonEncode(body)}');

  /// Changes [before] into [draft]: the report's fields, then each value
  /// that is gone, new or changed. Each step done is reported, so that a
  /// try after a failure sends only what is left: [removed] with the id of
  /// a value deleted, [created] with the index in `draft.results` and the
  /// new row, [changed] with the row as the server holds it now. [filed]
  /// tells that the report at the server is no longer the one shown.
  Future<void> change(
    LabReport before,
    LabReportDraft draft, {
    required String key,
    void Function()? filed,
    void Function(int id)? removed,
    void Function(int index, LabResult row)? created,
    void Function(LabResult row)? changed,
  }) => _call(() async {
    await api.patch('/health/labs/${before.id}', body: draft.changed());
    filed?.call();
    final kept = {
      for (final result in draft.results)
        if (result.id != null) result.id,
    };
    for (final old in before.results) {
      if (kept.contains(old.id)) continue;
      try {
        await api.delete('/health/results/${old.id}');
      } on ApiException catch (e) {
        if (e.kind != ApiErrorKind.notFound) rethrow;
      }
      removed?.call(old.id);
    }
    for (final (index, result) in draft.results.indexed) {
      final id = result.id;
      if (id == null) {
        final body = result.body();
        final answer = await api.post(
          '/health/labs/${before.id}/results',
          body: body,
          idempotencyKey: _once('$key $index', body),
        );
        if (LabResult.of(_row(answer)) case final LabResult row) {
          created?.call(index, row);
        }
        continue;
      }
      final old = before.results.where((r) => r.id == id).firstOrNull;
      if (old == null) continue;
      final changes = result.changes(old);
      if (changes.isEmpty) continue;
      final answer = await api.patch('/health/results/$id', body: changes);
      if (LabResult.of(_row(answer)) case final LabResult row) {
        changed?.call(row);
      }
    }
  });

  static Object? _row(Object? answer) => answer is Map ? answer['data'] : null;

  /// Deletes the report [id] with its values; one gone already counts as
  /// deleted.
  Future<void> delete(int id) async {
    try {
      await _call(() => api.delete('/health/labs/$id'));
    } on LabException catch (e) {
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
      throw LabException(failure);
    }
  }
}

/// The flag the server derives: below the low end `low`, above the high
/// end `high`, `normal` within, `null` without a value or a reference.
String? labFlag(num? value, num? low, num? high) {
  if (value == null || (low == null && high == null)) return null;
  if (low != null && value < low) return 'low';
  if (high != null && value > high) return 'high';
  return 'normal';
}

/// Where a value stands to its reference, as shares (0 to 1) of a bar.
typedef LabPosition = ({double from, double to, double point});

/// The reference takes the same place in every bar, so that the values of a
/// report read against each other: the middle half with two ends, all up to
/// three quarters with only an upper one, all from one quarter with only a
/// lower one. A value far outside stays at the edge. `null` without a value,
/// without a reference, or with one that spans nothing.
LabPosition? labPosition(num? value, num? low, num? high) {
  if (value == null) return null;
  // The point keeps its whole circle inside the bar.
  double at(double share) => share.clamp(0.04, 0.96);
  return switch ((low, high)) {
    (final low?, final high?) when high > low => (
      from: 0.25,
      to: 0.75,
      point: at(0.25 + (value - low) / (high - low) / 2),
    ),
    // One end has no width of its own: the scale starts at zero.
    (null, final high?) when high > 0 => (
      from: 0,
      to: 0.75,
      point: at(value / high * 0.75),
    ),
    (final low?, null) when low > 0 => (
      from: 0.25,
      to: 1,
      point: at(value / low * 0.25),
    ),
    _ => null,
  };
}

/// One point of the course of an analyte.
class LabPoint {
  const LabPoint({
    required this.day,
    required this.value,
    this.refLow,
    this.refHigh,
    this.flag,
  });

  /// `YYYY-MM-DD` of the report.
  final String day;
  final num value;
  final num? refLow;
  final num? refHigh;
  final String? flag;
}

/// The values of [analyte] over all [reports], whatever the case of its
/// name, the earliest first.
List<LabPoint> labTrend(List<LabReport> reports, String analyte) {
  final name = analyte.trim().toLowerCase();
  final points = [
    for (final report in reports)
      for (final result in report.results)
        if (result.analyte.trim().toLowerCase() == name &&
            result.value != null &&
            result.value!.isFinite)
          LabPoint(
            day: report.reportDate,
            value: result.value!,
            refLow: result.refLow,
            refHigh: result.refHigh,
            flag: result.flag,
          ),
  ];
  points.sort((a, b) => a.day.compareTo(b.day));
  return points;
}

/// The values of [report], those outside their reference first, each part
/// in the server's order.
List<LabResult> labResultsShown(LabReport report) => [
  ...report.results.where((r) => r.outside),
  ...report.results.where((r) => !r.outside),
];
