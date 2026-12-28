import 'package:collection/collection.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import 'health_failure.dart';
import 'prevention_types.dart';

/// The longest name, provider, batch and note the server takes.
const preventionNameMax = 200;
const preventionShortMax = 100;
const preventionNoteMax = 5000;

/// The longest lead of a reminder the server takes, in days.
const preventionOffsetMax = 365;

/// Within this many days a due date shows as near, as in the web app.
const preventionSoonDays = 30;

/// A vaccination or check-up a person had, as `/health/prevention/records`
/// lists it.
class PreventionRecord {
  const PreventionRecord({
    required this.id,
    required this.userId,
    required this.givenOn,
    this.typeId,
    this.name,
    this.doseNumber,
    this.batch,
    this.provider,
    this.note,
    this.intervalMonths,
    this.nextDueOn,
    this.reminderOffsetDays,
    this.visibility = 'private',
  });

  static PreventionRecord? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final userId = row['user_id'];
    final givenOn = row['given_on'];
    if (id is! int || userId is! int || givenOn is! String) return null;
    String? text(String key) => switch (row[key]) {
      final String value when value.trim().isNotEmpty => value,
      _ => null,
    };
    int? number(String key) => switch (row[key]) {
      final int value => value,
      final num value => value.round(),
      _ => null,
    };
    return PreventionRecord(
      id: id,
      userId: userId,
      givenOn: givenOn,
      typeId: number('type_id'),
      name: text('name'),
      doseNumber: number('dose_number'),
      batch: text('batch'),
      provider: text('provider'),
      note: text('note'),
      intervalMonths: number('interval_months'),
      nextDueOn: text('next_due_on'),
      reminderOffsetDays: number('reminder_offset_days'),
      visibility: row['visibility'] == 'family' ? 'family' : 'private',
    );
  }

  final int id;
  final int userId;

  /// The day, `YYYY-MM-DD`.
  final String givenOn;

  /// `null` for an entry with a free name, and for one whose kind was
  /// deleted.
  final int? typeId;
  final String? name;
  final int? doseNumber;
  final String? batch;
  final String? provider;
  final String? note;
  final int? intervalMonths;
  final String? nextDueOn;
  final int? reminderOffsetDays;
  final String visibility;

  /// What the entry is called: its kind as the household names it now, else
  /// the name it was filed with.
  String label(Map<int, PreventionType> types) =>
      types[typeId]?.name ?? name ?? '';
}

/// What is due of one kind, from the latest entry of it, as
/// `/health/prevention/due` lists it.
class PreventionDue {
  const PreventionDue({
    required this.typeName,
    required this.dueOn,
    required this.daysLeft,
    this.typeId,
    this.recordId,
    this.icon,
  });

  static PreventionDue? of(Object? row) {
    if (row is! Map) return null;
    final name = row['type_name'];
    final due = row['due_on'];
    final left = row['days_left'];
    if (name is! String || due is! String || left is! num) return null;
    final typeId = row['type_id'];
    final recordId = row['record_id'];
    final icon = row['icon'];
    return PreventionDue(
      typeName: name,
      dueOn: due,
      daysLeft: left.round(),
      typeId: typeId is int ? typeId : null,
      recordId: recordId is int ? recordId : null,
      icon: icon is String && icon.isNotEmpty ? icon : null,
    );
  }

  final int? typeId;
  final String typeName;
  final int? recordId;

  /// `YYYY-MM-DD`.
  final String dueOn;

  /// Negative when overdue.
  final int daysLeft;
  final String? icon;

  bool get overdue => daysLeft < 0;
  bool get soon => daysLeft >= 0 && daysLeft <= preventionSoonDays;
}

/// The entries of one kind, latest first.
class PreventionGroup {
  const PreventionGroup(this.title, this.records);

  final String title;
  final List<PreventionRecord> records;
}

/// The entries by kind, or by name where they have none, as the web app
/// lists them: the group with the latest entry first.
List<PreventionGroup> preventionGroups(
  List<PreventionRecord> records,
  Map<int, PreventionType> types,
) {
  final byKey = <String, List<PreventionRecord>>{};
  for (final record in records) {
    final key = record.typeId != null
        ? 'type:${record.typeId}'
        : 'name:${record.name ?? ''}';
    byKey.putIfAbsent(key, () => []).add(record);
  }
  int latestFirst(PreventionRecord a, PreventionRecord b) {
    final day = b.givenOn.compareTo(a.givenOn);
    return day != 0 ? day : b.id.compareTo(a.id);
  }

  final groups = [
    for (final list in byKey.values)
      PreventionGroup(list.first.label(types), list.sorted(latestFirst)),
  ];
  return groups.sorted((a, b) => latestFirst(a.records.first, b.records.first));
}

/// What is due, the most pressing first.
List<PreventionDue> preventionDueOrder(List<PreventionDue> due) =>
    due.sortedBy<num>((item) => item.daysLeft);

/// What the form sends.
class PreventionDraft {
  const PreventionDraft({
    required this.givenOn,
    this.typeId,
    this.name = '',
    this.doseNumber,
    this.provider = '',
    this.batch = '',
    this.note = '',
    this.intervalMonths,
    this.nextDueOn,
    this.reminderOffsetDays,
    this.visibility,
  });

  final int? typeId;
  final String name;
  final String givenOn;
  final int? doseNumber;
  final String provider;
  final String batch;
  final String note;
  final int? intervalMonths;
  final String? nextDueOn;
  final int? reminderOffsetDays;

  /// `null` leaves it to the default of the person the entry is for.
  final String? visibility;

  /// What `POST` and `PATCH` take. A new entry leaves out what is empty; a
  /// changed one sends it as `null`, which clears it on the server. The
  /// name goes along only without a kind, as in the web app. [forUser] is
  /// the person the entry is filed for, where it is not the account.
  Map<String, Object?> body({required bool existing, int? forUser}) {
    String? text(String value) => value.trim().isEmpty ? null : value.trim();
    final fields = <String, Object?>{
      'dose_number': doseNumber,
      'provider': text(provider),
      'batch': text(batch),
      'note': text(note),
      'interval_months': intervalMonths,
      'reminder_offset_days': reminderOffsetDays,
    };
    return {
      'type_id': typeId,
      if (typeId == null) 'name': name.trim(),
      'given_on': givenOn,
      'next_due_on': nextDueOn,
      for (final MapEntry(:key, :value) in fields.entries)
        if (value != null || existing) key: value,
      'visibility': ?visibility,
      if (!existing) 'user_id': ?forUser,
    };
  }
}

/// What the page shows of one person.
class PreventionView {
  const PreventionView({
    required this.types,
    required this.records,
    required this.due,
  });

  final List<PreventionType> types;
  final List<PreventionRecord> records;
  final List<PreventionDue> due;

  Map<int, PreventionType> get typesById => {
    for (final type in types) type.id: type,
  };
}

/// Thrown when the server did not do what was asked.
class PreventionException implements Exception {
  const PreventionException(this.failure);

  final HealthFailure failure;

  @override
  String toString() => 'PreventionException($failure)';
}

/// Reads and files vaccinations and check-ups. Only with a connection:
/// nothing of it is kept on the device.
class PreventionClient {
  PreventionClient({
    required this.api,
    required this.sessionEnded,
    required this.refreshRights,
  });

  final ApiClient api;
  final Future<void> Function() sessionEnded;

  /// Reads the rights of the account again, after the server refused.
  final Future<void> Function() refreshRights;

  /// The kinds, the entries and what is due of the person [userId].
  Future<PreventionView> read(int userId) => _call(() async {
    final query = {'user_id': '$userId'};
    final answers = await Future.wait([
      api.get('/health/prevention/types'),
      api.get('/health/prevention/records', query: query),
      api.get('/health/prevention/due', query: query),
    ]);
    List<Object?> data(Object? answer) => switch (answer) {
      {'data': final List rows} => rows,
      _ => const [],
    };
    return PreventionView(
      types: [for (final row in data(answers[0])) ?PreventionType.of(row)],
      records: [for (final row in data(answers[1])) ?PreventionRecord.of(row)],
      due: preventionDueOrder([
        for (final row in data(answers[2])) ?PreventionDue.of(row),
      ]),
    );
  });

  /// Only what is due of the person [userId], the most pressing first:
  /// the line of the overview.
  Future<List<PreventionDue>> due(int userId) => _call(() async {
    final answer = await api.get(
      '/health/prevention/due',
      query: {'user_id': '$userId'},
    );
    return preventionDueOrder([
      if (answer case {'data': final List rows})
        for (final row in rows) ?PreventionDue.of(row),
    ]);
  });

  /// The household's kinds, read again after one was deleted.
  Future<List<PreventionType>> readTypes() => _call(() async {
    final answer = await api.get('/health/prevention/types');
    return [
      if (answer case {'data': final List rows})
        for (final row in rows) ?PreventionType.of(row),
    ];
  });

  /// Files [draft] for [forUser] (the account when `null`), or changes the
  /// entry [id].
  Future<void> save(PreventionDraft draft, {int? id, int? forUser}) =>
      _call(() async {
        if (id == null) {
          await api.post(
            '/health/prevention/records',
            body: draft.body(existing: false, forUser: forUser),
          );
        } else {
          await api.patch(
            '/health/prevention/records/$id',
            body: draft.body(existing: true),
          );
        }
      });

  /// Deletes the entry [id]; one that is gone already counts as deleted.
  Future<void> delete(int id) async {
    try {
      await _call(() => api.delete('/health/prevention/records/$id'));
    } on PreventionException catch (e) {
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
      throw PreventionException(failure);
    }
  }
}
