import 'dart:async';

import 'package:uuid/uuid.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/area_store.dart';
import 'health.dart';
import 'health_failure.dart';
import 'medication_draft.dart';

/// The reason of the server for a key that was sent before with another
/// body.
const _keyReused = 'idempotency_key_reused';

/// The reason of the server for a medication that is deleted, or not for
/// the account to write.
const _noMedication = 'health_medication_not_found';

/// The reason of the server for a time of a plan that is deleted.
const _noSchedule = 'health_schedule_not_found';

/// Files medications, doses and measurements on the server, with a
/// connection only, and puts what the server answers in the place of what
/// the device holds. Every call answers `null` when it went through.
class HealthWriter {
  HealthWriter({
    required this.api,
    required this.store,
    required this.refresh,
    required this.refreshRights,
    required this.sessionEnded,
    String Function()? newKey,
  }) : newKey = newKey ?? (() => const Uuid().v4());

  final ApiClient api;
  final AreaStore store;

  /// Reads the health area again.
  final Future<void> Function() refresh;

  /// Reads again what the account may do.
  final Future<void> Function() refreshRights;

  /// The server no longer accepts the sign-in.
  final Future<void> Function() sessionEnded;

  /// Names a try the server has not seen.
  final String Function() newKey;

  /// What the server took off the stock for a dose this writer filed, by
  /// the id of the entry. A server that does not keep that number itself
  /// gives back what it is told: exactly this.
  final _deducted = <int, num>{};

  /// Files the dose [dose] as taken, or as skipped. The server files it
  /// new or over what it holds, so the call can be repeated.
  Future<HealthFailure?> record(Dose dose, {required bool taken}) =>
      _file(dose.medication, {
        'status': taken ? 'taken' : 'skipped',
        'schedule_id': dose.schedule.id,
        'scheduled_at': wallTimeText(dose.at),
        if (taken) ..._amount(dose.schedule.doseQty),
      });

  /// The tries of [takeNow] no answer came to, by medication.
  final _open = <int, ({String key, DateTime at})>{};

  /// Files that a medication taken when needed was taken now. Where the
  /// answer got lost, tapping again within a few minutes means the same
  /// dose: it goes under the same key and is filed once.
  Future<HealthFailure?> takeNow(Medication medication) async {
    final now = DateTime.now();
    final open = _open[medication.id];
    final key = open != null && now.difference(open.at).inMinutes < 5
        ? open.key
        : newKey();
    final failure = await _file(medication, {
      'status': 'taken',
      ..._amount(medication.prnDoseQty),
    }, key: key);
    if (failure == HealthFailure.unanswered) {
      _open[medication.id] = (key: key, at: now);
    } else {
      _open.remove(medication.id);
    }
    return failure;
  }

  // Like the web app: the dose of the plan is what leaves the stock.
  Map<String, dynamic> _amount(num? dose) =>
      dose == null ? const {} : {'dose_qty': dose, 'stock_deduct': dose};

  Future<HealthFailure?> _file(
    Medication medication,
    Map<String, dynamic> body, {
    String? key,
  }) async {
    final path = '/health/medications/${medication.id}/logs';
    final Object? answer;
    try {
      answer = key == null
          ? await api.post(path, body: body)
          : await _postOnce(path, body, key);
    } on ApiException catch (error) {
      return _failed(error);
    }
    final map = answer is Map<String, dynamic> ? answer : const {};
    final log = map['data'];
    final deducted = map['stock_deducted'];
    if (log is Map<String, dynamic> && log['id'] is int) {
      final id = log['id'] as int;
      if (deducted is num && deducted > 0) {
        _deducted[id] = (_deducted[id] ?? 0) + deducted;
      }
      await _keep(
        medication.id,
        id,
        log,
        stock: deducted is num ? -deducted : 0,
      );
    }
    unawaited(refresh());
    return null;
  }

  /// Takes back that a dose was taken or skipped. A dose of the plan is
  /// open again, one outside the plan is gone. The stock on the device
  /// moves by what the server says it gave back (`stock_credited`: it
  /// keeps what a dose took off, whoever filed it); a server that says
  /// nothing gave back what this writer sent.
  Future<HealthFailure?> undo(Medication medication, DoseLog log) async {
    final credit = _deducted[log.id] ?? 0;
    final Object? answer;
    try {
      answer = await api.post(
        '/health/logs/${log.id}/undo',
        body: {if (credit > 0) 'stock_credit': credit},
      );
    } on ApiException catch (error) {
      // It is open already: somebody else took it back.
      if (error.reason == 'health_dose_pending') {
        unawaited(refresh());
        return null;
      }
      return _failed(error);
    }
    _deducted.remove(log.id);
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final said = answer is Map<String, dynamic>
        ? answer['stock_credited']
        : null;
    final removed = data is Map<String, dynamic> && data['removed'] == true;
    await _keep(
      medication.id,
      log.id,
      removed || data is! Map<String, dynamic> ? null : data,
      stock: said is num ? said : credit,
    );
    unawaited(refresh());
    return null;
  }

  /// Puts [log] among the doses of the medication on the device, in the
  /// place of the one with the same id, or takes that one away where [log]
  /// is `null`; and moves the stock by [stock].
  Future<void> _keep(
    int medicationId,
    int logId,
    Map<String, dynamic>? log, {
    required num stock,
  }) async {
    final rowId = medicationRowId(medicationId);
    for (final row in await store.read(healthArea)) {
      if (healthRowId(row) != rowId) continue;
      final held = row['logs'];
      final held0 = row['stock_qty'];
      await store.put(healthArea, rowId, {
        ...row,
        'logs': [
          if (held is List)
            for (final entry in held)
              if (entry is! Map || entry['id'] != logId) entry,
          ?log,
        ],
        if (held0 is num && stock != 0)
          'stock_qty': held0 + stock < 0 ? 0 : held0 + stock,
      });
    }
  }

  Map<String, dynamic>? _data(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    return data is Map<String, dynamic> ? data : null;
  }

  /// Puts what [change] makes of the row of a medication in its place.
  Future<void> _change(
    int medicationId,
    Map<String, dynamic> Function(Map<String, dynamic> row) change,
  ) async {
    final rowId = medicationRowId(medicationId);
    for (final row in await store.read(healthArea)) {
      if (healthRowId(row) == rowId) {
        await store.put(healthArea, rowId, change(row));
      }
    }
  }

  /// Puts what [change] makes of the plan of a medication in its place.
  Future<void> _changePlan(
    int medicationId,
    List<Object?> Function(List<Object?> plan) change,
  ) => _change(medicationId, (row) {
    final plan = row['schedules'];
    return {...row, 'schedules': change(plan is List ? plan : const [])};
  });

  /// Files a new medication with its plan, in one go. [key] names the
  /// try: sent again with the same [draft], the server files it once. A
  /// key the server knows with another content is given up for a new one.
  Future<HealthFailure?> createMedication(
    MedicationDraft draft, {
    required String key,
  }) async {
    final Object? answer;
    try {
      answer = await _postOnce(
        '/health/medications',
        medicationCreateBody(draft),
        key,
      );
    } on ApiException catch (error) {
      return _failed(error);
    }
    final data = _data(answer);
    if (data != null && data['id'] is int) {
      // The answer names the plan and no doses; a new one has none.
      await store.put(healthArea, medicationRowId(data['id'] as int), {
        'schedules': const <Object>[],
        ...data,
        'logs': const <Object>[],
      });
    }
    unawaited(refresh());
    return null;
  }

  /// Sends [body] under [key]: sent again under the same key, the server
  /// files it once. A key the server knows with another content is given
  /// up for a new one.
  Future<Object?> _postOnce(
    String path,
    Map<String, dynamic> body,
    String key,
  ) async {
    try {
      return await api.post(path, body: body, idempotencyKey: key);
    } on ApiException catch (error) {
      if (error.reason != _keyReused) rethrow;
      return api.post(path, body: body, idempotencyKey: newKey());
    }
  }

  /// Writes what the person changed in the form of the medication [id]:
  /// [before] is what the form opened with, [draft] what it holds now.
  /// First what is the medication's own, then the times of its plan that
  /// are gone, changed and new, each with a call of its own. Nothing is
  /// sent where nothing changed, and nothing the person left alone.
  ///
  /// The calls are no whole: where one fails, those before it stand. Every
  /// one of them can be sent again, so the next try with the same two
  /// drafts ends where this one was to end: a new time goes under the key
  /// of its row and is filed once.
  Future<HealthFailure?> updateMedication(
    int id,
    MedicationDraft before,
    MedicationDraft draft,
  ) async {
    final fields = medicationPatchBody(draft, before);
    final plan = scheduleChanges(draft.schedules, before.schedules);
    var wrote = false;

    /// Files a time anew and puts it into the plan the device holds, in
    /// the place of [stale] where the server no longer knows that one.
    Future<void> add(
      Map<String, dynamic> body,
      String? key, {
      int? stale,
    }) async {
      final data = _data(
        await _postOnce(
          '/health/medications/$id/schedules',
          body,
          key ?? newKey(),
        ),
      );
      wrote = true;
      if (data == null) return;
      await _changePlan(
        id,
        (held) => [
          for (final entry in held)
            if (entry is! Map ||
                (entry['id'] != data['id'] && entry['id'] != stale))
              entry,
          data,
        ],
      );
    }

    try {
      if (fields.isNotEmpty) {
        final data = _data(
          await api.patch('/health/medications/$id', body: fields),
        );
        wrote = true;
        // The answer names neither plan nor doses: those of the device stay.
        if (data != null) await _change(id, (row) => {...row, ...data});
      }
      for (final gone in plan.removed) {
        try {
          await api.delete('/health/schedules/$gone');
        } on ApiException catch (error) {
          // Gone already is what was asked for.
          if (error.kind != ApiErrorKind.notFound) rethrow;
        }
        wrote = true;
        await _changePlan(
          id,
          (held) => [
            for (final entry in held)
              if (entry is! Map || entry['id'] != gone) entry,
          ],
        );
      }
      for (final change in plan.changed) {
        final Map<String, dynamic>? data;
        try {
          data = _data(
            await api.patch(
              '/health/schedules/${change.id}',
              body: change.body,
            ),
          );
        } on ApiException catch (error) {
          if (error.reason != _noSchedule) rethrow;
          // Somebody deleted the time meanwhile; the person wants it as
          // the form shows it.
          await add(change.whole, change.key, stale: change.id);
          continue;
        }
        wrote = true;
        if (data != null) {
          final changed = data;
          await _changePlan(
            id,
            (held) => [
              for (final entry in held)
                entry is Map && entry['id'] == change.id ? changed : entry,
            ],
          );
        }
      }
      for (final fresh in plan.added) {
        await add(fresh.body, fresh.key);
      }
    } on ApiException catch (error) {
      if (error.reason == _noMedication) {
        await store.remove(healthArea, medicationRowId(id));
      }
      final failure = await _failed(error);
      if (wrote || failure == HealthFailure.unanswered) unawaited(refresh());
      return failure;
    }
    if (wrote) unawaited(refresh());
    return null;
  }

  /// Deletes a medication with its plan and all that was filed of it.
  Future<HealthFailure?> deleteMedication(Medication medication) async {
    try {
      await api.delete('/health/medications/${medication.id}');
    } on ApiException catch (error) {
      // Gone already is what was asked for.
      if (error.kind != ApiErrorKind.notFound) return _failed(error);
    }
    await store.remove(healthArea, medicationRowId(medication.id));
    unawaited(refresh());
    return null;
  }

  /// How much leaves the stock when [log] becomes a dose taken: what the
  /// entry says, else its time of the plan, else a dose taken when needed.
  num? _doseOf(Medication medication, DoseLog log) {
    if (log.doseQty case final own?) return own;
    if (log.scheduleId == null) return medication.prnDoseQty;
    for (final schedule in medication.schedules) {
      if (schedule.id == log.scheduleId) return schedule.doseQty;
    }
    return null;
  }

  /// Sets right what was filed of a dose: [status] is `taken` (at
  /// [takenAt], or as it stands where that is `null`), `skipped` or
  /// `pending`. A dose that becomes taken leaves the stock; one that is no
  /// longer taken gives back as [undo] does. An entry
  /// outside the plan cannot be open or skipped: it is removed instead.
  Future<HealthFailure?> correctDose(
    Medication medication,
    DoseLog log, {
    required String status,
    DateTime? takenAt,
  }) async {
    if (status != 'taken') {
      if (log.scheduleId == null) return undo(medication, log);
      if (log.taken || status == 'pending') {
        if (log.status == 'pending') return null;
        final failure = await undo(medication, log);
        if (failure != null || status == 'pending') return failure;
      } else if (log.skipped) {
        return null;
      }
    }
    final at = takenAt == null ? null : wallTimeText(takenAt);
    final Object? answer;
    try {
      if (status != 'taken') {
        answer = await api.post('/health/logs/${log.id}/skip');
      } else if (log.taken) {
        if (at == null || takenAt == log.takenAt) return null;
        answer = await api.patch(
          '/health/logs/${log.id}',
          body: {'status': 'taken', 'taken_at': at},
        );
      } else {
        answer = await api.post(
          '/health/logs/${log.id}/take',
          body: {'taken_at': ?at, 'stock_deduct': ?_doseOf(medication, log)},
        );
      }
    } on ApiException catch (error) {
      return _failed(error);
    }
    final map = answer is Map<String, dynamic> ? answer : const {};
    final deducted = map['stock_deducted'];
    if (deducted is num && deducted > 0) {
      _deducted[log.id] = (_deducted[log.id] ?? 0) + deducted;
    }
    if (_data(answer) case final data?) {
      await _keep(
        medication.id,
        log.id,
        data,
        stock: deducted is num ? -deducted : 0,
      );
    }
    unawaited(refresh());
    return null;
  }

  /// Files a dose that was taken at [takenAt], outside the plan. [qty]
  /// leaves the stock. [key] names the try: sent again with the same
  /// content, the server files the dose once.
  Future<HealthFailure?> addDose(
    Medication medication, {
    required DateTime takenAt,
    required String key,
    num? qty,
  }) => _file(medication, {
    'status': 'taken',
    'taken_at': wallTimeText(takenAt),
    ..._amount(qty),
  }, key: key);

  /// Files a new measurement, for the person the draft names or for who
  /// is signed in. [key] names the try: sent again with the same [draft],
  /// the server files the measurement once.
  Future<HealthFailure?> addVital(
    VitalDraft draft, {
    required String key,
  }) async {
    final Object? answer;
    try {
      answer = await _postOnce('/health/vitals', draft.toBody(), key);
    } on ApiException catch (error) {
      return _failed(error);
    }
    final data = _data(answer);
    if (data != null && data['id'] is int) {
      await store.put(healthArea, vitalRowId(data['id'] as int), data);
    }
    unawaited(refresh());
    return null;
  }

  /// Writes what the person changed in the sheet of the measurement [id]:
  /// [before] is what the sheet opened with, [draft] what it holds now.
  /// Nothing is sent where nothing changed. A measurement the server no
  /// longer knows leaves the device.
  Future<HealthFailure?> updateVital(
    int id,
    VitalDraft before,
    VitalDraft draft,
  ) async {
    final body = vitalPatchBody(draft, before);
    if (body.isEmpty) return null;
    final Object? answer;
    try {
      answer = await api.patch('/health/vitals/$id', body: body);
    } on ApiException catch (error) {
      if (error.kind == ApiErrorKind.notFound) {
        await store.remove(healthArea, vitalRowId(id));
      }
      return _failed(error);
    }
    if (_data(answer) case final data?) {
      await store.put(healthArea, vitalRowId(id), data);
    }
    unawaited(refresh());
    return null;
  }

  Future<HealthFailure?> deleteVital(Vital vital) async {
    try {
      await api.delete('/health/vitals/${vital.id}');
    } on ApiException catch (error) {
      // Gone already is what was asked for.
      if (error.kind != ApiErrorKind.notFound) return _failed(error);
    }
    await store.remove(healthArea, vitalRowId(vital.id));
    unawaited(refresh());
    return null;
  }

  /// What a failure sets in motion besides its message.
  Future<HealthFailure> _failed(ApiException error) async {
    final failure = healthFailureOf(error);
    switch (failure) {
      case HealthFailure.signedOut:
        await sessionEnded();
      case HealthFailure.readOnly || HealthFailure.noAccess:
        await refreshRights();
      // `invalid` among them: a dose of a plan that was changed meanwhile.
      case HealthFailure.gone ||
          HealthFailure.notYours ||
          HealthFailure.invalid ||
          HealthFailure.unanswered:
        unawaited(refresh());
      case HealthFailure.offline ||
          HealthFailure.temporary ||
          HealthFailure.invalidOrder ||
          HealthFailure.outOfRange ||
          HealthFailure.invalidUnit ||
          HealthFailure.typeGone ||
          HealthFailure.noServings ||
          HealthFailure.recipeGone ||
          HealthFailure.noRecipes ||
          HealthFailure.refused:
        break;
    }
    return failure;
  }
}
