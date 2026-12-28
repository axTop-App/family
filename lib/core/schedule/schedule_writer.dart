// Writing into the own schedule: exceptions that replace what the pattern
// has for a day, and extra shifts that come on top. The server works out
// what a day shows, so after every change the area is read again.

import 'dart:async';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/area_store.dart';
import '../areas/day_keys.dart';
import '../calendar/holidays.dart';
import 'schedule_days.dart';
import 'schedule_patterns.dart';

/// Why a change to the schedule did not go through.
enum ScheduleFailure {
  /// No connection came about. Nothing was sent.
  offline,

  /// The request was sent and no answer came back.
  unanswered,

  /// The server cannot right now.
  temporary,

  /// The server no longer accepts the sign-in of the device.
  signedOut,

  /// The account may read the schedule, not write it.
  readOnly,

  /// The account may not read the schedule at all, or not any more.
  noAccess,

  /// The kind of shift that was chosen is deleted.
  typeGone,

  /// An extra shift needs a kind of shift.
  typeMissing,

  /// The extra shift that was to be changed is deleted.
  extraGone,

  /// The span ends before it begins.
  reversed,

  /// Somebody else filed the kind of shift or the extra field; only they
  /// may change it.
  notCreator,

  /// The kind of shift still stands in a pattern, an exception or an
  /// extra shift.
  typeInUse,

  /// The extra field that was chosen or changed is deleted.
  fieldGone,

  /// The pattern is deleted.
  patternGone,

  /// The cycle would get shorter than the days the server holds for it.
  cycleConflict,

  /// The server does not take what was entered.
  invalid,

  /// Refused for a reason the app does not know.
  refused,
}

ScheduleFailure scheduleFailureOf(ApiException error) {
  switch (error.kind) {
    case ApiErrorKind.network:
      return error.maybeDelivered
          ? ScheduleFailure.unanswered
          : ScheduleFailure.offline;
    case ApiErrorKind.protocol:
      return ScheduleFailure.unanswered;
    case ApiErrorKind.server || ApiErrorKind.rateLimited:
      return ScheduleFailure.temporary;
    case ApiErrorKind.unauthorized:
      return ScheduleFailure.signedOut;
    case ApiErrorKind.forbidden:
      return switch (error.reason) {
        'module_read_only' => ScheduleFailure.readOnly,
        'module_access_denied' => ScheduleFailure.noAccess,
        _ => ScheduleFailure.refused,
      };
    case ApiErrorKind.notFound:
      return error.reason == 'schedule_extra_shift_not_found'
          ? ScheduleFailure.extraGone
          : ScheduleFailure.refused;
    case ApiErrorKind.rejected:
      return switch (error.reason) {
        // An earlier try under the same key is still being carried out.
        'idempotency_in_progress' => ScheduleFailure.unanswered,
        'schedule_selected_shift_type_not_found' => ScheduleFailure.typeGone,
        'schedule_shift_type_required' => ScheduleFailure.typeMissing,
        'range_reversed' => ScheduleFailure.reversed,
        _ =>
          error.statusCode == 400
              ? ScheduleFailure.invalid
              : ScheduleFailure.refused,
      };
  }
}

/// Why filing, changing or deleting a kind of shift or an extra field of
/// the household did not go through.
ScheduleFailure scheduleSetupFailureOf(ApiException error) {
  // These routes refuse without a reason who did not file the row.
  if (error.kind == ApiErrorKind.forbidden && error.reason == null) {
    return ScheduleFailure.notCreator;
  }
  return switch (error.reason) {
    'schedule_shift_type_not_found' => ScheduleFailure.typeGone,
    'schedule_shift_type_in_use' => ScheduleFailure.typeInUse,
    'schedule_custom_field_not_found' ||
    'schedule_selected_custom_field_not_found' => ScheduleFailure.fieldGone,
    _ => scheduleFailureOf(error),
  };
}

/// Why filing, changing or deleting a pattern did not go through.
ScheduleFailure schedulePatternFailureOf(ApiException error) =>
    switch (error.reason) {
      'schedule_pattern_not_found' => ScheduleFailure.patternGone,
      'schedule_cycle_length_conflict' => ScheduleFailure.cycleConflict,
      _ => scheduleFailureOf(error),
    };

/// What the fields of a kind of shift hold, as the server takes it: the
/// number of each field as text, empty values left out.
Map<String, String> _fieldValues(Map<int, String> values) => {
  for (final MapEntry(:key, :value) in values.entries)
    if (value.trim().isNotEmpty) '$key': value.trim(),
};

String? _note(String note) => note.trim().isEmpty ? null : note.trim();

/// An exception as the person entered it: what the days from [from] to
/// [to] have instead of what the pattern says.
class OverrideDraft {
  const OverrideDraft({
    required this.from,
    required this.to,
    this.typeId,
    this.note = '',
    this.values = const {},
  });

  /// The first and the last day; UTC midnight.
  final DateTime from;
  final DateTime to;

  /// The kind of shift; `null` for a day off.
  final int? typeId;
  final String note;

  /// What the fields of the kind hold, by the number of the field.
  final Map<int, String> values;

  bool get oneDay => from == to;

  /// How many days the span covers.
  int get days => daysBetween(from, to) + 1;

  /// A day off holds no values.
  Map<String, String> get _values =>
      typeId == null ? const {} : _fieldValues(values);

  /// Everything the server asks for at one day.
  Map<String, dynamic> dayBody() => {
    'shift_type_id': typeId,
    'note': _note(note),
    'field_values': _values,
  };

  Map<String, dynamic> spanBody() => {
    'from': dayKey(from),
    'to': dayKey(to),
    ...dayBody(),
  };
}

/// An extra shift as the person entered it. Filed new it may cover the
/// days from [from] to [to]; changed it lies on [from].
class ExtraDraft {
  const ExtraDraft({
    required this.from,
    required this.to,
    required this.typeId,
    this.note = '',
    this.lead,
    this.values = const {},
  });

  final DateTime from;
  final DateTime to;
  final int typeId;
  final String note;

  /// How many minutes before the shift it reminds; `null` for the lead
  /// that holds for all shifts.
  final int? lead;
  final Map<int, String> values;

  bool get oneDay => from == to;

  int get days => daysBetween(from, to) + 1;

  Map<String, dynamic> _fields() => {
    'shift_type_id': typeId,
    'note': _note(note),
    'reminder_offset_minutes': lead,
    // Always sent: left out, the server keeps the values of before, also
    // those of a kind the shift no longer has.
    'field_values': _fieldValues(values),
  };

  Map<String, dynamic> dayBody() => {'date_key': dayKey(from), ..._fields()};

  Map<String, dynamic> spanBody() => {
    'from': dayKey(from),
    'to': dayKey(to),
    ..._fields(),
  };
}

/// A kind of shift as the person entered it.
class ShiftTypeDraft {
  const ShiftTypeDraft({
    required this.name,
    this.shortCode = '',
    this.start,
    this.end,
    this.color = shiftTypeColorDefault,
    this.icon,
    this.fields = const [],
  });

  /// What [type] holds.
  ShiftTypeDraft.of(ShiftType type)
    : this(
        name: type.name,
        shortCode: type.shortCode ?? '',
        start: type.start,
        end: type.end,
        color: type.color ?? shiftTypeColorDefault,
        icon: type.icon,
        fields: type.fields,
      );

  final String name;
  final String shortCode;

  /// `HH:MM`, both or none.
  final String? start;
  final String? end;
  final String color;

  /// The name of a Lucide icon; `null` for none.
  final String? icon;

  /// The extra fields the kind asks for, in their order.
  final List<ShiftField> fields;

  /// The kind itself. The icon goes where it is set, or with [before]
  /// where the person changed it: one set elsewhere meanwhile stays.
  Map<String, dynamic> details({ShiftTypeDraft? before}) => {
    'name': name.trim(),
    'short_code': shortCode.trim().isEmpty ? null : shortCode.trim(),
    'start_time': start == null || end == null ? null : start,
    'end_time': start == null || end == null ? null : end,
    'color': color,
    if (before == null ? icon != null : icon != before.icon) 'icon': icon,
  };

  /// Which fields hang at the kind, as the server takes the whole of it.
  List<Map<String, dynamic>> attachment() => [
    for (final (position, field) in fields.indexed)
      {
        'custom_field_id': field.id,
        'position': position,
        'show_in_overlay': field.overlay,
      },
  ];
}

/// Writes exceptions and extra shifts of the signed-in person, and the
/// kinds of shift and extra fields of the household. A device writes its
/// own days and what its account filed; the server refuses anything else.
class ScheduleWriter {
  ScheduleWriter({
    required this.api,
    required this.store,
    required this.clock,
    required this.refresh,
    required this.refreshRights,
    required this.sessionEnded,
    required this.replan,
  });

  final ApiClient api;
  final AreaStore store;
  final DateTime Function() clock;

  /// Reads the areas again.
  final Future<void> Function() refresh;

  /// Reads again what the account may do.
  final Future<void> Function() refreshRights;

  /// The server no longer accepts the sign-in.
  final Future<void> Function() sessionEnded;

  /// Reads the reminders of the device again: the server works out those
  /// for the shifts anew with every change.
  final Future<void> Function() replan;

  /// Enters the exception for its day or span. A span replaces every
  /// exception in it. [key] names the try, so that a span sent twice is
  /// filled once.
  Future<ScheduleFailure?> setOverride(OverrideDraft draft, String key) =>
      _write(
        () => draft.oneDay
            ? api.put(
                '/schedule/overrides/${dayKey(draft.from)}',
                body: draft.dayBody(),
              )
            : api.post(
                '/schedule/overrides/fill',
                body: draft.spanBody(),
                idempotencyKey: key,
              ),
      );

  /// Takes the exceptions of the days from [from] to [to] away: the
  /// pattern holds again. One that is gone already counts as done.
  Future<ScheduleFailure?> clearOverride(DateTime from, DateTime to) => _write(
    () => from == to
        ? api.delete('/schedule/overrides/${dayKey(from)}')
        : api.delete(
            '/schedule/overrides',
            query: {'from': dayKey(from), 'to': dayKey(to)},
          ),
    goneIsDone: 'schedule_override_not_found',
  );

  /// Files the extra shift on its day, or one on each day of its span.
  /// [key] names the try, so that one sent twice is filed once.
  Future<ScheduleFailure?> addExtra(ExtraDraft draft, String key) => _write(
    () => draft.oneDay
        ? api.post(
            '/schedule/extras',
            body: draft.dayBody(),
            idempotencyKey: key,
          )
        : api.post(
            '/schedule/extras/fill',
            body: draft.spanBody(),
            idempotencyKey: key,
          ),
  );

  /// Changes the extra shift [id] to what [draft] says for its first day.
  Future<ScheduleFailure?> changeExtra(int id, ExtraDraft draft) =>
      _write(() => api.put('/schedule/extras/$id', body: draft.dayBody()));

  /// Deletes the extra shift [id]. One that is gone already counts as
  /// done.
  Future<ScheduleFailure?> deleteExtra(int id) => _write(
    () => api.delete('/schedule/extras/$id'),
    goneIsDone: 'schedule_extra_shift_not_found',
  );

  /// Files the kind of shift and attaches its fields: two steps at the
  /// server. The answer names the kind as soon as there is one, so that
  /// what is left to do is a change of it. [key] names the try of filing.
  Future<({int? id, ScheduleFailure? failure})> addType(
    ShiftTypeDraft draft,
    String key,
  ) async {
    int? id;
    try {
      final answer = await api.post(
        '/schedule/shift-types',
        body: draft.details(),
        idempotencyKey: key,
      );
      final data = answer is Map<String, dynamic> ? answer['data'] : null;
      final filed = data is Map<String, dynamic> ? data['id'] : null;
      if (filed is! int) throw const ApiException(ApiErrorKind.protocol);
      id = filed;
      if (draft.fields.isNotEmpty) {
        await api.put(
          '/schedule/shift-types/$id/fields',
          body: {'fields': draft.attachment()},
        );
      }
    } on ApiException catch (error) {
      final failure = await _failed(error, of: scheduleSetupFailureOf);
      // The kind is there, whatever became of its fields.
      if (id != null && !_rereads.contains(failure)) await reread();
      return (id: id, failure: failure);
    }
    await reread();
    unawaited(replan());
    return (id: id, failure: null);
  }

  /// Files [drafts] one after the other, each under its key of [keys],
  /// and stops at the first that fails: what is filed by then stays. The
  /// schedule is read again once, at the end. Answers how many were filed.
  Future<({int made, ScheduleFailure? failure})> addTypes(
    List<ShiftTypeDraft> drafts,
    List<String> keys,
  ) async {
    var made = 0;
    ScheduleFailure? failure;
    for (final (index, draft) in drafts.indexed) {
      try {
        await api.post(
          '/schedule/shift-types',
          body: draft.details(),
          idempotencyKey: keys[index],
        );
        made++;
      } on ApiException catch (error) {
        failure = await _failed(error, of: scheduleSetupFailureOf);
        break;
      }
    }
    // After some failures the schedule is read again already.
    if (made > 0 && !_rereads.contains(failure)) {
      await reread();
      unawaited(replan());
    }
    return (made: made, failure: failure);
  }

  /// Changes the kind of shift [id] from [before] to [draft]: the kind
  /// itself and which fields hang at it, each only where it differs.
  Future<ScheduleFailure?> changeType(
    int id,
    ShiftTypeDraft before,
    ShiftTypeDraft draft,
  ) async {
    final details = '${draft.details()}' != '${before.details()}';
    final attachment = '${draft.attachment()}' != '${before.attachment()}';
    if (!details && !attachment) return null;
    var written = false;
    try {
      if (details) {
        await api.put(
          '/schedule/shift-types/$id',
          body: draft.details(before: before),
        );
        written = true;
      }
      if (attachment) {
        await api.put(
          '/schedule/shift-types/$id/fields',
          body: {'fields': draft.attachment()},
        );
      }
    } on ApiException catch (error) {
      final failure = await _failed(error, of: scheduleSetupFailureOf);
      // The first half went through.
      if (written && !_rereads.contains(failure)) await reread();
      return failure;
    }
    await reread();
    unawaited(replan());
    return null;
  }

  /// Deletes the kind of shift [id]. One that is gone already counts as
  /// done; one that is still used stays.
  Future<ScheduleFailure?> deleteType(int id) => _write(
    () => api.delete('/schedule/shift-types/$id'),
    goneIsDone: 'schedule_shift_type_not_found',
    of: scheduleSetupFailureOf,
  );

  /// Files an extra field of the household. [key] names the try.
  Future<ScheduleFailure?> addField(String name, String key) => _write(
    () => api.post(
      '/schedule/custom-fields',
      body: {'name': name.trim()},
      idempotencyKey: key,
    ),
    of: scheduleSetupFailureOf,
  );

  Future<ScheduleFailure?> renameField(int id, String name) => _write(
    () => api.put('/schedule/custom-fields/$id', body: {'name': name.trim()}),
    of: scheduleSetupFailureOf,
  );

  /// Deletes the extra field [id] with what shifts hold for it. One that
  /// is gone already counts as done.
  Future<ScheduleFailure?> deleteField(int id) => _write(
    () => api.delete('/schedule/custom-fields/$id'),
    goneIsDone: 'schedule_custom_field_not_found',
    of: scheduleSetupFailureOf,
  );

  /// Files the pattern and sets the days of its cycle: two steps at the
  /// server. The answer names the pattern as soon as there is one, so that
  /// what is left to do is a change of it. [key] names the try of filing.
  Future<({int? id, ScheduleFailure? failure})> addPattern(
    PatternDraft draft,
    String key,
  ) async {
    int? id;
    try {
      await filePattern(api, draft, key, (filed) => id = filed);
    } on ApiException catch (error) {
      final failure = await _failed(error, of: schedulePatternFailureOf);
      // The pattern is there, whatever became of its days.
      if (id != null && !_rereads.contains(failure)) await reread();
      return (id: id, failure: failure);
    }
    await reread();
    unawaited(replan());
    return (id: id, failure: null);
  }

  /// Changes the pattern [id] from [before] to [draft], as
  /// [patternChangeSteps] says.
  Future<ScheduleFailure?> changePattern(
    int id,
    PatternDraft before,
    PatternDraft draft,
  ) async {
    final steps = patternChangeSteps(api, id, before, draft);
    if (steps.isEmpty) return null;
    var written = false;
    try {
      for (final step in steps) {
        await step();
        written = true;
      }
    } on ApiException catch (error) {
      final failure = await _failed(error, of: schedulePatternFailureOf);
      // The first half went through.
      if (written && !_rereads.contains(failure)) await reread();
      return failure;
    }
    await reread();
    unawaited(replan());
    return null;
  }

  /// Deletes the pattern [id] with the days of its cycle. One that is gone
  /// already counts as done.
  Future<ScheduleFailure?> deletePattern(int id) => _write(
    () => api.delete('/schedule/patterns/$id'),
    goneIsDone: 'schedule_pattern_not_found',
    of: schedulePatternFailureOf,
  );

  /// Sends one change and reads the schedule again, whatever came of it
  /// where the device may hold something stale. With [goneIsDone] a 404
  /// of that reason is what the person wanted. [of] reads the refusal.
  Future<ScheduleFailure?> _write(
    Future<Object?> Function() send, {
    String? goneIsDone,
    ScheduleFailure Function(ApiException error) of = scheduleFailureOf,
  }) async {
    try {
      await send();
    } on ApiException catch (error) {
      if (goneIsDone == null ||
          error.kind != ApiErrorKind.notFound ||
          error.reason != goneIsDone) {
        return _failed(error, of: of);
      }
    }
    await reread();
    unawaited(replan());
    return null;
  }

  /// Reads the whole area again: what a day shows the server works out
  /// from pattern, exception and extra shifts. The holidays stay as the
  /// device holds them: no change to the schedule moves one. Where reading
  /// fails, what the device holds stays and all areas are read again when
  /// they can be.
  Future<void> reread() async {
    try {
      await store.replace(
        scheduleArea,
        await readScheduleRows(api, clock()),
        idOf: scheduleRowId,
        keep: isHolidayRowId,
      );
    } on ApiException {
      unawaited(refresh());
    }
  }

  /// The failures after which the schedule is read again.
  static const _rereads = {
    ScheduleFailure.unanswered,
    ScheduleFailure.typeGone,
    ScheduleFailure.extraGone,
    ScheduleFailure.fieldGone,
    ScheduleFailure.patternGone,
    ScheduleFailure.cycleConflict,
    ScheduleFailure.notCreator,
    ScheduleFailure.typeInUse,
    ScheduleFailure.invalid,
  };

  /// What a failure sets in motion besides its message.
  Future<ScheduleFailure> _failed(
    ApiException error, {
    ScheduleFailure Function(ApiException error) of = scheduleFailureOf,
  }) async {
    final failure = of(error);
    switch (failure) {
      case ScheduleFailure.signedOut:
        await sessionEnded();
      case ScheduleFailure.readOnly || ScheduleFailure.noAccess:
        await refreshRights();
      case ScheduleFailure.unanswered:
        // It may be carried out.
        await reread();
        unawaited(replan());
      case ScheduleFailure.typeGone ||
          ScheduleFailure.extraGone ||
          ScheduleFailure.fieldGone ||
          ScheduleFailure.patternGone ||
          ScheduleFailure.cycleConflict ||
          ScheduleFailure.notCreator ||
          ScheduleFailure.typeInUse ||
          ScheduleFailure.invalid:
        // The kinds, their fields or the shift are no longer what the
        // device holds.
        await reread();
      case ScheduleFailure.offline ||
          ScheduleFailure.temporary ||
          ScheduleFailure.typeMissing ||
          ScheduleFailure.reversed ||
          ScheduleFailure.refused:
        break;
    }
    return failure;
  }
}

/// Files [draft] on [api], for [userId] where one is named, and sets the
/// days of its cycle: two steps at the server. [filed] hears the number of
/// the pattern as soon as there is one. [key] names the try of filing.
Future<void> filePattern(
  ApiClient api,
  PatternDraft draft,
  String key,
  void Function(int id) filed, {
  int? userId,
}) async {
  final answer = await api.post(
    '/schedule/patterns',
    body: {...draft.details(), 'user_id': ?userId},
    idempotencyKey: key,
  );
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  final id = data is Map<String, dynamic> ? data['id'] : null;
  if (id is! int) throw const ApiException(ApiErrorKind.protocol);
  filed(id);
  final days = draft.dayRows();
  if (days.isNotEmpty) {
    await api.put('/schedule/patterns/$id/days', body: {'days': days});
  }
}

/// What changes the pattern [id] from [before] to [draft] on [api], in its
/// order: the pattern itself and the days of its cycle, each only where it
/// differs; nothing where nothing does. Where the cycle gets shorter the
/// days go first, and they go even where the device sees no difference:
/// the server may hold rows of days off behind the new end, and it refuses
/// a cycle that leaves rows outside.
List<Future<void> Function()> patternChangeSteps(
  ApiClient api,
  int id,
  PatternDraft before,
  PatternDraft draft,
) {
  final shorter = draft.cycle < before.cycle;
  final details = '${draft.details()}' != '${before.details()}';
  final days = shorter || '${draft.dayRows()}' != '${before.dayRows()}';
  Future<void> putDetails() =>
      api.put('/schedule/patterns/$id', body: draft.details());
  Future<void> putDays() =>
      api.put('/schedule/patterns/$id/days', body: {'days': draft.dayRows()});
  return [
    if (shorter) ...[
      putDays,
      if (details) putDetails,
    ] else ...[
      if (details) putDetails,
      if (days) putDays,
    ],
  ];
}
