import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../db/database.dart';
import '../providers.dart';
import '../reminders/reminder_choice.dart';
import 'own_account.dart';
import '../calendar/sync_targets.dart';

/// Where the own reminders for a new appointment are kept, as minutes
/// before its start (`calendar_default_reminders`).
const eventRemindersKey = 'calendar_default_reminders';

/// Whether a new appointment names the own account (`calendar_default_assign_me`).
const eventAssignMeKey = 'calendar_default_assign_me';

/// How long a new appointment lasts, in minutes; the household's, set by the
/// administration (`calendar_default_duration`).
const eventLengthKey = 'calendar_default_duration';

/// Where a new appointment is written besides Yuvomi, in the form of the
/// web app (`calendar_default_target`); empty for nowhere.
const eventTargetKey = 'calendar_default_target';

/// Who sees a new task, the own default (`tasks_default_visibility`).
const taskVisibilityKey = 'tasks_default_visibility';

/// Whether a new task is locked for others, the own default
/// (`tasks_default_locked`).
const taskLockedKey = 'tasks_default_locked';

/// The reminder list a new task is written into, the own default
/// (`tasks_default_target`, `caldav:<account>|<url>`); empty for none.
const taskTargetKey = 'tasks_default_target';

/// Who may see a task, as the server names it.
abstract final class TaskVisibility {
  static const all = 'all';
  static const assignees = 'assignees';
  static const private = 'private';

  static const values = [all, assignees, private];

  /// [value] where the server knows it, otherwise [all].
  static String of(String? value) => values.contains(value) ? value! : all;
}

/// What a new task starts with. The server does not apply these itself;
/// the form does, as the web app fills its own.
class TaskDefaults {
  const TaskDefaults({
    this.visibility = TaskVisibility.all,
    this.locked = false,
    this.target = '',
  });

  final String visibility;
  final bool locked;

  /// The own reminder list, as [SyncTarget.value] writes it.
  final String target;

  @override
  bool operator ==(Object other) =>
      other is TaskDefaults &&
      other.visibility == visibility &&
      other.locked == locked &&
      other.target == target;

  @override
  int get hashCode => Object.hash(visibility, locked, target);
}

/// The defaults as the sync kept them; [value] reads what is kept under a key.
TaskDefaults taskDefaultsOf(String? Function(String key) value) => TaskDefaults(
  visibility: TaskVisibility.of(value(taskVisibilityKey)),
  locked: value(taskLockedKey) == '1',
  target: value(taskTargetKey) ?? '',
);

/// The task defaults as last read.
Future<TaskDefaults> readTaskDefaults(AppDatabase db) async {
  final values = {
    for (final key in const [taskVisibilityKey, taskLockedKey, taskTargetKey])
      key: await db.readMeta(key),
  };
  return taskDefaultsOf((key) => values[key]);
}

/// The task defaults as last read, watched.
final taskDefaultsProvider = StreamProvider<TaskDefaults>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where(
        (m) =>
            m.key.isIn(const [taskVisibilityKey, taskLockedKey, taskTargetKey]),
      ))
      .watch()
      .map(
        (rows) => taskDefaultsOf(
          (key) => rows
              .where((row) => row.key == key)
              .map((row) => row.value)
              .firstOrNull,
        ),
      );
});

/// At most this many reminders a new appointment starts with.
const maxDefaultReminders = 5;

/// What a new appointment starts with.
class EventDefaults {
  const EventDefaults({
    this.leads = const [],
    this.assignMe = false,
    this.length = const Duration(hours: 1),
    this.target = '',
  });

  /// Lead times before the start, in the order of [reminderLeads].
  final List<Duration> leads;
  final bool assignMe;
  final Duration length;

  /// The own sync target, as [SyncTarget.value] writes it.
  final String target;

  @override
  bool operator ==(Object other) =>
      other is EventDefaults &&
      other.assignMe == assignMe &&
      other.length == length &&
      other.target == target &&
      other.leads.length == leads.length &&
      other.leads.every(leads.contains);

  @override
  int get hashCode =>
      Object.hash(assignMe, length, target, Object.hashAll(leads));
}

/// The defaults as the sync kept them; [value] reads what is kept under a key.
EventDefaults eventDefaultsOf(String? Function(String key) value) {
  final leads = <Duration>{};
  try {
    final list = jsonDecode(value(eventRemindersKey) ?? '[]');
    if (list is List) {
      for (final minutes in list) {
        final lead = Duration(minutes: minutes is num ? minutes.toInt() : -1);
        if (reminderLeads.contains(lead)) leads.add(lead);
      }
    }
  } on FormatException {
    // Kept by an older version or broken: no reminders.
  }
  final minutes = int.tryParse(value(eventLengthKey) ?? '') ?? 60;
  return EventDefaults(
    leads: [
      for (final lead in reminderLeads)
        if (leads.contains(lead)) lead,
    ],
    assignMe: value(eventAssignMeKey) == '1',
    length: Duration(minutes: minutes > 0 ? minutes : 60),
    target: value(eventTargetKey) ?? '',
  );
}

/// The defaults as last read.
Future<EventDefaults> readEventDefaults(AppDatabase db) async {
  final values = {
    for (final key in const [
      eventRemindersKey,
      eventAssignMeKey,
      eventLengthKey,
      eventTargetKey,
    ])
      key: await db.readMeta(key),
  };
  return eventDefaultsOf((key) => values[key]);
}

/// The defaults as last read, watched.
final eventDefaultsProvider = StreamProvider<EventDefaults>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where(
        (m) => m.key.isIn(const [
          eventRemindersKey,
          eventAssignMeKey,
          eventLengthKey,
          eventTargetKey,
        ]),
      ))
      .watch()
      .map(
        (rows) => eventDefaultsOf(
          (key) => rows
              .where((row) => row.key == key)
              .map((row) => row.value)
              .firstOrNull,
        ),
      );
});

/// Changes the own defaults for new appointments, with the device's
/// sign-in; they apply to the own account only.
class OwnDefaults {
  OwnDefaults(this._ref);

  final Ref _ref;

  /// Sends the [leads], [assignMe] or [target] that change, and the
  /// defaults for new tasks; keeps what the server answers.
  Future<void> save({
    List<Duration>? leads,
    bool? assignMe,
    String? target,
    String? taskVisibility,
    bool? taskLocked,
    String? taskTarget,
  }) async {
    final api = _ref.read(apiClientProvider);
    if (api == null) throw const AccountException(AccountFailure.ended);
    final Object? answer;
    try {
      answer = await api.put(
        '/preferences',
        body: {
          if (leads != null)
            'calendar_default_reminders': [
              for (final lead in leads) lead.inMinutes,
            ],
          'calendar_default_assign_me': ?assignMe,
          eventTargetKey: ?target,
          taskVisibilityKey: ?taskVisibility,
          taskLockedKey: ?taskLocked,
          taskTargetKey: ?taskTarget,
        },
      );
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const AccountException(AccountFailure.ended);
      }
      throw AccountException.of(e);
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final kept = data is Map<String, dynamic> ? data : const {};
    final db = _ref.read(databaseProvider);
    final reminders =
        kept['calendar_default_reminders'] ??
        (leads == null ? null : [for (final lead in leads) lead.inMinutes]);
    if (reminders is List) {
      await db.writeMeta(eventRemindersKey, jsonEncode(reminders));
    }
    if ((kept['calendar_default_assign_me'] ?? assignMe) case final bool on) {
      await db.writeMeta(eventAssignMeKey, on ? '1' : '0');
    }
    if ((kept[eventTargetKey] ?? target) case final String chosen) {
      await db.writeMeta(eventTargetKey, chosen);
    }
    if ((kept[taskVisibilityKey] ?? taskVisibility) case final String seen) {
      await db.writeMeta(taskVisibilityKey, TaskVisibility.of(seen));
    }
    if ((kept[taskLockedKey] ?? taskLocked) case final bool on) {
      await db.writeMeta(taskLockedKey, on ? '1' : '0');
    }
    if ((kept[taskTargetKey] ?? taskTarget) case final String chosen) {
      await db.writeMeta(taskTargetKey, chosen);
    }
  }
}

final ownDefaultsProvider = Provider<OwnDefaults>(OwnDefaults.new);

/// The reminder lists a task may be written into, for the task form and
/// the own default; read with the device's sign-in.
final taskSyncTargetsProvider =
    FutureProvider.autoDispose<List<SyncTargetChoice>>((ref) async {
      final api = ref.read(apiClientProvider);
      if (api == null) throw const AccountException(AccountFailure.ended);
      try {
        return taskSyncTargetsOf(await api.get('/tasks/sync-targets'));
      } on ApiException catch (e) {
        throw AccountException.of(e);
      }
    });

/// What the own default sync target may be; read when the page opens.
final ownSyncTargetsProvider =
    FutureProvider.autoDispose<List<SyncTargetChoice>>((ref) async {
      final api = ref.read(apiClientProvider);
      if (api == null) throw const AccountException(AccountFailure.ended);
      try {
        return syncTargetsOf(await api.get('/calendar/sync-targets'));
      } on ApiException catch (e) {
        throw AccountException.of(e);
      }
    });
