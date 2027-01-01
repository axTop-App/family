import 'dart:convert';

import 'package:clock/clock.dart' as system;
import 'package:drift/drift.dart';

import '../../core/account/own_defaults.dart';
import '../../core/tasks/task_repeat.dart';
import '../../core/tasks/task_rotation.dart';
import '../../core/tasks/task_tags.dart';
import '../../core/db/database.dart';
import '../../core/notes/notes.dart' show noteLines, noteWithCheck;
import '../../core/reminders/reminder_planner.dart' show ReminderState;
import '../../core/areas/day_keys.dart' show dayKey;
import '../../core/reminders/reminder_service.dart';
import '../../core/sync/outbox.dart';
import 'task_reminder.dart';

abstract final class TaskStatus {
  static const open = 'open';
  static const inProgress = 'in_progress';
  static const done = 'done';
}

const taskPriorities = ['none', 'low', 'medium', 'high', 'urgent'];

/// The most points a task can carry; the server cuts anything above.
const maxTaskPoints = 10000;

/// What the points field of the form comes to: nothing entered is no
/// points. `null` for what a task cannot carry, which is not saved.
int? taskPointsOf(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return 0;
  final points = int.tryParse(trimmed);
  if (points == null || points < 0 || points > maxTaskPoints) return null;
  return points;
}

/// What a person can set on a task in this app.
class TaskDraft {
  const TaskDraft({
    required this.title,
    this.description,
    this.category = 'misc',
    this.priority = 'none',
    this.startDate,
    this.dueDate,
    this.dueTime,
    this.assigneeIds = const [],
    this.points = 0,
    this.visibility,
    this.locked,
    this.countdown,
    this.repeat,
    this.fromCompletion,
    this.rotation,
    this.tags,
    this.syncTarget,
    this.routine,
  });

  factory TaskDraft.of(TaskRow task) => TaskDraft(
    title: task.title,
    description: task.description,
    category: task.category,
    priority: task.priority,
    startDate: task.startDate,
    dueDate: task.dueDate,
    dueTime: task.dueTime,
    assigneeIds: decodeIds(task.assigneeIds),
    points: task.points,
    visibility: TaskVisibility.of(task.visibility),
    locked: task.locked,
    countdown: task.countdown,
    // A rule without the flag is kept but not followed.
    repeat: task.isRecurring
        ? taskRepeatOf(task.recurrenceRule)
        : const NoTaskRepeat(),
    fromCompletion: task.recurrenceFromCompletion,
    rotation: TaskRotation.of(task.rotationMode, task.rotationPool),
    tags: decodeTags(task.tags),
    syncTarget: task.syncTarget ?? '',
    routine: task.isRoutine,
  );

  /// The same draft under another title, for renaming alone.
  TaskDraft withTitle(String title) => TaskDraft(
    title: title,
    description: description,
    category: category,
    priority: priority,
    startDate: startDate,
    dueDate: dueDate,
    dueTime: dueTime,
    assigneeIds: assigneeIds,
    points: points,
    visibility: visibility,
    locked: locked,
    countdown: countdown,
    repeat: repeat,
    fromCompletion: fromCompletion,
    rotation: rotation,
    tags: tags,
    syncTarget: syncTarget,
    routine: routine,
  );

  /// The same draft due on [date] at [time], or not due at all; without a
  /// due date nothing is counted down to.
  TaskDraft withDue(String? date, String? time, {bool? countdown}) => TaskDraft(
    title: title,
    description: description,
    category: category,
    priority: priority,
    startDate: startDate,
    dueDate: date,
    dueTime: date == null ? null : time,
    assigneeIds: assigneeIds,
    points: points,
    visibility: visibility,
    locked: locked,
    countdown: date == null ? false : countdown ?? this.countdown,
    repeat: repeat,
    fromCompletion: fromCompletion,
    rotation: rotation,
    tags: tags,
    syncTarget: syncTarget,
    routine: routine,
  );

  final String title;
  final String? description;
  final String category;
  final String priority;

  /// `YYYY-MM-DD`: from when the task shows up in the list, `null` for at
  /// once. Only a top-level task has one here.
  final String? startDate;

  /// `YYYY-MM-DD`.
  final String? dueDate;

  /// `HH:MM`; only meaningful together with [dueDate].
  final String? dueTime;
  final List<int> assigneeIds;

  /// What finishing the task earns, 0 to [maxTaskPoints]; 0 is none. Only a
  /// top-level task carries points.
  final int points;

  /// Who sees the task, one of [TaskVisibility.values]. `null` keeps what a
  /// task has, and gives a new one the own default.
  final String? visibility;

  /// Whether only the creator and administrators may change the task.
  /// `null` as for [visibility].
  final bool? locked;

  /// Whether the overview counts down to the due date; never without one.
  /// `null` keeps what a task has and gives a new one none.
  final bool? countdown;

  /// How the task repeats; `null` keeps what a task has and gives a new one
  /// none.
  final TaskRepeat? repeat;

  /// Whether the next one counts from the day it is ticked off; `null` as
  /// for [repeat].
  final bool? fromCompletion;

  /// Who gets the next one of the series; `null` as for [repeat].
  final TaskRotation? rotation;

  /// The task's tags; `null` keeps what a task has and gives a new one none.
  final List<String>? tags;

  /// The reminder list the server writes the task into, as the web app
  /// names it (`caldav:<account>|<url>`), empty for none; `null` keeps what
  /// a task has and gives a new one none.
  final String? syncTarget;

  /// Whether it is a routine: only a series can be one. `null` as for
  /// [repeat].
  final bool? routine;

  /// The fields as the API names them.
  Map<String, dynamic> toFields() => {
    'title': title,
    'description': description,
    'category': category,
    'priority': priority,
    'start_date': startDate,
    'due_date': dueDate,
    'due_time': dueDate == null ? null : dueTime,
    'assigned_to': assigneeIds,
    'points': points,
    'visibility': visibility,
    'locked': locked,
    'countdown': countdown,
    'is_recurring': switch (repeat) {
      null => null,
      final repeat => ruleOf(repeat) != null,
    },
    'recurrence_rule': switch (repeat) {
      null => null,
      final repeat => ruleOf(repeat),
    },
    'recurrence_from_completion': fromCompletion,
    'rotation_mode': rotation?.mode,
    'rotation_pool': (rotation?.isOn ?? false) ? rotation!.pool : null,
    'tags': tags,
    'sync_target': syncTarget,
    'is_routine': routine,
  };
}

List<int> decodeIds(String json) {
  final decoded = jsonDecode(json);
  return decoded is List ? decoded.whereType<int>().toList() : const [];
}

class TasksRepository {
  TasksRepository({
    required this.db,
    required this.queue,
    required this.onChanged,
    this.reminders,
  });

  final AppDatabase db;
  final OutboxQueue queue;
  final void Function() onChanged;

  /// Hears about tasks that are finished or deleted here and about
  /// reminders that are changed here, so that nothing reminds of what no
  /// longer applies.
  final ReminderService? reminders;

  /// Top-level tasks and subtasks alike; the screens build the tree.
  Stream<List<TaskRow>> watchAll() {
    return (db.select(db.tasks)
          ..where((t) => t.pendingDelete.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .watch();
  }

  Stream<TaskRow?> watchTask(int id) {
    return (db.select(db.tasks)
          ..where((t) => t.id.equals(id) & t.pendingDelete.equals(false)))
        .watchSingleOrNull();
  }

  Stream<List<TaskRow>> watchSubtasks(int parentId) {
    return (db.select(db.tasks)
          ..where(
            (t) => t.parentId.equals(parentId) & t.pendingDelete.equals(false),
          )
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .watch();
  }

  Stream<List<MemberRow>> watchMembers() {
    return (db.select(db.members)..orderBy([
          (m) => OrderingTerm.asc(m.sortOrder),
          (m) => OrderingTerm.asc(m.displayName),
        ]))
        .watch();
  }

  Stream<List<TaskCategoryRow>> watchCategories() {
    return (db.select(
      db.taskCategories,
    )..orderBy([(c) => OrderingTerm.asc(c.sortOrder)])).watch();
  }

  /// The signed-in person's own reminder of a task as far as this device
  /// knows it, with whether a change of it still waits for the server.
  Stream<TaskReminderState> watchReminder(int taskId) {
    // The answer draws on four tables; a change in any of them asks again.
    return db
        .customSelect(
          'SELECT 1',
          readsFrom: {db.taskReminders, db.outbox, db.reminderPlan, db.tasks},
        )
        .watch()
        .asyncMap((_) => reminderOf(taskId))
        .distinct();
  }

  Future<TaskReminderState> reminderOf(int taskId) async {
    final row = await (db.select(
      db.taskReminders,
    )..where((r) => r.taskId.equals(taskId))).getSingleOrNull();
    return _reminderState(taskId, row);
  }

  Future<TaskReminderState> _reminderState(
    int taskId,
    TaskReminderRow? row,
  ) async {
    final waiting = (await queue.dirtyIds(OutboxEntity.taskReminder))
        .contains(taskId);
    if (row != null) {
      return TaskReminderState(
        known: true,
        remindAt: row.remindAt?.toUtc(),
        waiting: waiting,
      );
    }
    // Not asked about yet. A reminder the device has planned or shown for
    // the task tells as much without the server.
    final serverId =
        (await (db.selectOnly(db.tasks)
                  ..addColumns([db.tasks.serverId])
                  ..where(db.tasks.id.equals(taskId)))
                .getSingleOrNull())
            ?.read(db.tasks.serverId);
    if (serverId == null) return TaskReminderState(waiting: waiting);
    final planned =
        await (db.select(db.reminderPlan)
              ..where(
                (r) =>
                    r.entityType.equals('task') &
                    r.entityId.equals(serverId) &
                    // Answered here means dismissed there, and a dismissed
                    // reminder is none.
                    r.state.equals(ReminderState.dismissed).not(),
              )
              ..orderBy([(r) => OrderingTerm.desc(r.firesAt)])
              ..limit(1))
            .getSingleOrNull();
    return TaskReminderState(
      known: planned != null,
      remindAt: planned?.firesAt.toUtc(),
      waiting: waiting,
    );
  }

  /// The tasks, by local id, for which a reminder of the signed-in person
  /// will go off: the bell of the lists.
  Stream<Set<int>> watchReminderMarks() {
    return db
        .customSelect(
          'SELECT 1',
          readsFrom: {db.tasks, db.taskReminders, db.outbox},
        )
        .watch()
        .asyncMap((_) => reminderMarks())
        .distinct((a, b) => a.length == b.length && a.containsAll(b));
  }

  /// What the server said with the list (`has_reminder`), and for a task
  /// whose reminder the person changed here and the server has not heard
  /// of, what they chose. Empty at a server that does not say.
  Future<Set<int>> reminderMarks() async {
    final said = await (db.select(
      db.tasks,
    )..where((t) => t.hasReminder.isNotNull())).get();
    if (said.isEmpty) return const {};
    final marks = {
      for (final task in said)
        if (task.hasReminder == true) task.id,
    };
    final waiting = await queue.dirtyIds(OutboxEntity.taskReminder);
    if (waiting.isEmpty) return marks;
    final wishes = await (db.select(
      db.taskReminders,
    )..where((r) => r.taskId.isIn(waiting))).get();
    for (final wish in wishes) {
      if (wish.remindAt == null) {
        marks.remove(wish.taskId);
      } else {
        marks.add(wish.taskId);
      }
    }
    return marks;
  }

  /// Writes a change of the reminder next to the task and queues it. Call
  /// inside the transaction that saves the task. Returns the notifications
  /// to take back once the transaction is through.
  Future<List<int>> _changeReminder(int taskId, ReminderChange change) async {
    final DateTime? at;
    switch (change) {
      case KeepReminder():
        return const [];
      case SetReminder(at: final moment):
        at = moment;
      case ClearReminder():
        at = null;
    }
    final task = await (db.select(
      db.tasks,
    )..where((t) => t.id.equals(taskId))).getSingle();
    await db
        .into(db.taskReminders)
        .insertOnConflictUpdate(
          TaskRemindersCompanion.insert(
            taskId: Value(taskId),
            remindAt: Value(at),
          ),
        );
    if (at == null && task.serverId == null) {
      // The server never heard of this task, let alone of a reminder.
      await queue.dropWaiting(OutboxEntity.taskReminder, taskId);
    } else if (at == null) {
      await queue.replace(OutboxEntity.taskReminder, taskId, OutboxOp.clear);
    } else {
      await queue.replace(OutboxEntity.taskReminder, taskId, OutboxOp.set, {
        'remind_at': '${at.toIso8601String().substring(0, 19)}Z',
      });
    }
    final serverId = task.serverId;
    if (serverId == null) return const [];
    return await reminders?.replaceTaskReminders([serverId]) ?? const [];
  }

  /// [reminder] is what to tell the server about the person's own reminder
  /// of the new task, see `reminderChangeOnSave`.
  ///
  /// [suggestedPoints] is what the form proposed as the points of the task:
  /// the household's default as far as the device knows it. Points that are
  /// still the proposal are not sent, so that the server puts in its own
  /// default, which may be a newer one; the task shows what it took once it
  /// is synced.
  Future<int> createTask(
    TaskDraft draft, {
    int? parentId,
    ReminderChange reminder = const KeepReminder(),
    int suggestedPoints = 0,
  }) async {
    final fields = draft.toFields();
    // Only a top-level task carries them; one without says nothing, and
    // the server makes it visible to all and unlocked.
    final defaults =
        parentId == null && (draft.visibility == null || draft.locked == null)
        ? await readTaskDefaults(db)
        : null;
    final visibility = parentId == null
        ? TaskVisibility.of(draft.visibility ?? defaults?.visibility)
        : TaskVisibility.all;
    final locked =
        parentId == null && (draft.locked ?? defaults?.locked ?? false);
    // Only a top-level task repeats; the server files the next one when it
    // is ticked off.
    final rule = parentId == null
        ? ruleOf(draft.repeat ?? const NoTaskRepeat())
        : null;
    final fromCompletion = rule != null && (draft.fromCompletion ?? false);
    // Only a series goes round.
    final rotation = rule == null
        ? TaskRotation.none
        : draft.rotation ?? TaskRotation.none;
    // Only a top-level task carries tags here, as in the web app's form.
    final tags = parentId == null
        ? normalizeTags(draft.tags ?? const [])
        : const <String>[];
    final routine = rule != null && (draft.routine ?? false);
    // A subtask belongs to its parent and has no list of its own; a routine
    // is kept in none, where it would turn overdue.
    final target = parentId == null && !routine ? draft.syncTarget ?? '' : '';
    // The server gives a routine without a day its turn today.
    final dueDate =
        draft.dueDate ?? (routine ? dayKey(system.clock.now()) : null);
    // Only a top-level task counts down, and only to a due date.
    final countdown =
        parentId == null && (draft.countdown ?? false) && draft.dueDate != null;
    final id = await db.transaction(() async {
      final id = await db
          .into(db.tasks)
          .insert(
            TasksCompanion.insert(
              title: draft.title.trim(),
              parentId: Value(parentId),
              description: Value(_blankToNull(draft.description)),
              category: Value(draft.category),
              priority: Value(draft.priority),
              startDate: Value(parentId == null ? draft.startDate : null),
              dueDate: Value(dueDate),
              dueTime: Value(draft.dueDate == null ? null : draft.dueTime),
              assigneeIds: Value(jsonEncode(draft.assigneeIds)),
              // A subtask carries no points on the server.
              points: Value(parentId == null ? draft.points : 0),
              // After the rows the server already ordered.
              sortOrder: Value(parentId == null ? null : 1 << 20),
              visibility: Value(visibility),
              locked: Value(locked),
              countdown: Value(countdown),
              isRecurring: Value(rule != null),
              recurrenceRule: Value(rule),
              recurrenceFromCompletion: Value(fromCompletion),
              rotationMode: Value(rotation.mode),
              rotationPool: Value(jsonEncode(rotation.pool)),
              tags: Value(jsonEncode(tags)),
              syncTarget: Value(target.isEmpty ? null : target),
              isRoutine: Value(routine),
            ),
          );
      await queue.add(OutboxEntity.task, id, OutboxOp.create, {
        'title': draft.title.trim(),
        'description': ?_blankToNull(draft.description),
        if (parentId == null) ...{
          'category': draft.category,
          'priority': draft.priority,
          'start_date': ?fields['start_date'],
          'due_date': ?dueDate,
          'due_time': ?fields['due_time'],
          if (draft.assigneeIds.isNotEmpty) 'assigned_to': draft.assigneeIds,
          if (draft.points != suggestedPoints) 'points': draft.points,
          'visibility': visibility,
          'locked': locked,
          if (countdown) 'countdown': true,
          if (tags.isNotEmpty) 'tags': tags,
          if (target.isNotEmpty) 'sync_target': target,
          if (rule != null) ...{
            'is_recurring': true,
            'recurrence_rule': rule,
            'recurrence_from_completion': fromCompletion,
            if (routine) 'is_routine': true,
            if (rotation.isOn) ...{
              'rotation_mode': rotation.mode,
              'rotation_pool': rotation.pool,
            },
          },
        },
      });
      if (parentId == null) {
        // Nobody can have set a reminder on a task that did not exist, so
        // "none" is known without asking.
        await db
            .into(db.taskReminders)
            .insert(TaskRemindersCompanion.insert(taskId: Value(id)));
        // After the task itself, so the server knows it when the reminder
        // arrives.
        await _changeReminder(id, reminder);
      }
      return id;
    });
    onChanged();
    return id;
  }

  /// Sends only what differs from [task], so two people editing different
  /// fields of the same task do not undo each other. The same goes for
  /// [reminder]: it is a change of its own and sent on its own.
  Future<void> updateTask(
    TaskRow task,
    TaskDraft draft, {
    ReminderChange reminder = const KeepReminder(),
  }) async {
    final kept = TaskDraft.of(task);
    final before = kept.toFields();
    final repeat = draft.repeat ?? kept.repeat!;
    // Where the series ends, nothing is left to hand on; the server would
    // keep the rotation on a task that no longer repeats.
    final endsSeries = ruleOf(kept.repeat!) != null && ruleOf(repeat) == null;
    final rotation = endsSeries
        ? TaskRotation.none
        : draft.rotation ?? kept.rotation!;
    final routine = ruleOf(repeat) != null && (draft.routine ?? kept.routine!);
    // Another order or spelling alone is no change of the tags.
    final tags = switch (draft.tags) {
      final tags? when !sameTags(normalizeTags(tags), kept.tags!) =>
        normalizeTags(tags),
      _ => kept.tags!,
    };
    final after = TaskDraft(
      title: draft.title.trim(),
      description: _blankToNull(draft.description),
      category: draft.category,
      priority: draft.priority,
      // A subtask keeps what it has: the form has no field for it.
      startDate: task.parentId == null ? draft.startDate : task.startDate,
      // A routine always has a turn, as the server sees to.
      dueDate: draft.dueDate ?? (routine ? dayKey(system.clock.now()) : null),
      dueTime: draft.dueTime,
      assigneeIds: draft.assigneeIds,
      points: draft.points,
      visibility: TaskVisibility.of(draft.visibility ?? task.visibility),
      locked: draft.locked ?? task.locked,
      // Without a due date there is nothing to count down to; the server
      // would keep the flag and never show the task.
      countdown: (draft.countdown ?? task.countdown) && draft.dueDate != null,
      repeat: repeat,
      fromCompletion: draft.fromCompletion ?? kept.fromCompletion,
      rotation: rotation,
      tags: tags,
      // Once mirrored the list cannot change (the server passes over it),
      // and a subtask has none.
      syncTarget: task.externalSource == 'caldav' || task.parentId != null
          ? kept.syncTarget
          // The server drops the list a routine was still waiting for.
          : routine
          ? ''
          : draft.syncTarget ?? kept.syncTarget,
      routine: routine,
    ).toFields();
    final patch = <String, dynamic>{
      for (final entry in after.entries)
        if (jsonEncode(entry.value) != jsonEncode(before[entry.key]))
          entry.key: entry.value,
    };
    final rotationChanged =
        patch.containsKey('rotation_mode') ||
        patch.containsKey('rotation_pool');
    if (rotationChanged) {
      // The server takes a pool only with its mode and refuses a pool of
      // null, so the two go together and the pool only where there is one.
      patch['rotation_mode'] = rotation.mode;
      if (rotation.isOn) {
        patch['rotation_pool'] = rotation.pool;
      } else {
        patch.remove('rotation_pool');
      }
    }
    if (patch.containsKey('tags') &&
        !await queue.names(
          OutboxEntity.task,
          task.id,
          OutboxOp.update,
          taskTagsBaseKey,
        )) {
      patch[taskTagsBaseKey] = kept.tags;
    }
    if (patch.isEmpty && reminder is KeepReminder) return;
    var replaced = const <int>[];
    await db.transaction(() async {
      if (patch.isNotEmpty) {
        await (db.update(db.tasks)..where((t) => t.id.equals(task.id))).write(
          TasksCompanion(
            title: Value(after['title'] as String),
            description: Value(after['description'] as String?),
            category: Value(draft.category),
            priority: Value(draft.priority),
            startDate: Value(after['start_date'] as String?),
            dueDate: Value(after['due_date'] as String?),
            dueTime: Value(after['due_time'] as String?),
            assigneeIds: Value(jsonEncode(draft.assigneeIds)),
            points: Value(draft.points),
            visibility: Value(after['visibility'] as String),
            locked: Value(after['locked'] as bool),
            countdown: Value(after['countdown'] as bool),
            isRecurring: Value(after['is_recurring'] as bool),
            // A rule kept without the flag stays as it was.
            recurrenceRule: Value(
              patch.containsKey('recurrence_rule')
                  ? after['recurrence_rule'] as String?
                  : task.recurrenceRule,
            ),
            recurrenceFromCompletion: Value(
              after['recurrence_from_completion'] as bool,
            ),
            rotationMode: Value(rotation.mode),
            rotationPool: Value(jsonEncode(rotation.pool)),
            tags: Value(jsonEncode(tags)),
            syncTarget: Value(switch (after['sync_target']) {
              final String target when target.isNotEmpty => target,
              _ => null,
            }),
            isRoutine: Value(routine),
            // Another category takes the task out of the household's order,
            // as the server does.
            sortOrder: draft.category == task.category
                ? Value(task.sortOrder)
                : const Value(null),
            // The server names who is next once it has the change.
            rotationNextUser: rotationChanged
                ? const Value(null)
                : const Value.absent(),
          ),
        );
        await queue.addMerged(
          OutboxEntity.task,
          task.id,
          OutboxOp.update,
          patch,
        );
      }
      replaced = await _changeReminder(task.id, reminder);
    });
    await reminders?.cancel(replaced);
    onChanged();
  }

  /// Ticks or clears the entry of a checklist in line [line] of the
  /// description of [task]: on the device at once, on the server through
  /// the route that changes this one line. That route is open to everybody
  /// who may write tasks, also where the task is locked for the person.
  /// Returns whether there was anything to change.
  Future<bool> checkDescription(TaskRow task, int line, bool checked) async {
    final before = task.description ?? '';
    final after = noteWithCheck(before, line, checked);
    if (after == null || after == before) return false;
    await db.transaction(() async {
      await (db.update(db.tasks)..where((t) => t.id.equals(task.id))).write(
        TasksCompanion(description: Value(after)),
      );
      // Where the whole text is still to reach the server, it carries the
      // tick: sent after it as a line of its own, the tick would name a
      // line the server no longer has that way.
      final whole =
          task.serverId == null ||
          await queue.names(
            OutboxEntity.task,
            task.id,
            OutboxOp.update,
            'description',
          );
      if (whole) {
        await queue.addMerged(OutboxEntity.task, task.id, OutboxOp.update, {
          'description': after,
        });
      } else {
        await queue.add(OutboxEntity.task, task.id, OutboxOp.check, {
          'line': line,
          'checked': checked,
          'expect': noteLines(before)[line].raw,
        });
      }
    });
    onChanged();
    return true;
  }

  /// Sets the status of a task, on the device at once and on the server with
  /// the next sync. [doneBy] names who did it when it is finished for
  /// somebody else; without it the change says so outright, so that a choice
  /// still waiting in the outbox does not stick to a later tick.
  Future<void> setStatus(int taskId, String status, {int? doneBy}) async {
    var settled = const <int>[];
    await db.transaction(() async {
      await (db.update(db.tasks)..where((t) => t.id.equals(taskId))).write(
        TasksCompanion(status: Value(status)),
      );
      await queue.addMerged(OutboxEntity.task, taskId, OutboxOp.status, {
        'status': status,
        'done_by_user_id': status == TaskStatus.done ? doneBy : null,
      });
      if (status == TaskStatus.done) settled = await _closeReminders([taskId]);
    });
    await reminders?.cancel(settled);
    onChanged();
  }

  /// The subtasks of a task that are not done, as the device holds them.
  Future<List<TaskRow>> openSubtasks(int taskId) =>
      (db.select(db.tasks)..where(
            (t) =>
                t.parentId.equals(taskId) &
                t.status.equals(TaskStatus.done).not() &
                t.pendingDelete.equals(false),
          ))
          .get();

  Future<void> deleteTask(int taskId) async {
    var settled = const <int>[];
    await db.transaction(() async {
      final task = await (db.select(
        db.tasks,
      )..where((t) => t.id.equals(taskId))).getSingleOrNull();
      if (task == null) return;
      final subtasks = await (db.select(
        db.tasks,
      )..where((t) => t.parentId.equals(taskId))).get();
      if (task.serverId == null &&
          await queue.cancelUnsent(OutboxEntity.task, taskId)) {
        for (final sub in subtasks) {
          await queue.removeAllFor(OutboxEntity.task, sub.id);
        }
        await queue.removeAllFor(OutboxEntity.taskReminder, taskId);
        await (db.delete(db.tasks)..where((t) => t.id.equals(taskId))).go();
        return;
      }
      // The server removes the subtasks together with their parent.
      final ids = [taskId, ...subtasks.map((s) => s.id)];
      await (db.update(db.tasks)..where((t) => t.id.isIn(ids))).write(
        const TasksCompanion(pendingDelete: Value(true)),
      );
      for (final id in ids) {
        await queue.dropPendingEdits(OutboxEntity.task, id);
      }
      // The server deletes the reminder with the task. Should the deletion
      // be refused, the reminder is asked about again rather than believed.
      await queue.dropWaiting(OutboxEntity.taskReminder, taskId);
      await (db.delete(
        db.taskReminders,
      )..where((r) => r.taskId.equals(taskId))).go();
      // Before the deletion: once the task is gone on the server, so are
      // its reminders, and there would be nothing left to dismiss.
      settled = await _closeReminders(ids);
      await queue.add(OutboxEntity.task, taskId, OutboxOp.delete);
    });
    await reminders?.cancel(settled);
    onChanged();
  }

  /// Tells the reminders that these tasks no longer need any, in the same
  /// transaction that closes them. Returns the notifications to take back.
  Future<List<int>> _closeReminders(List<int> taskIds) async {
    final reminders = this.reminders;
    if (reminders == null) return const [];
    final rows =
        await (db.selectOnly(db.tasks)
              ..addColumns([db.tasks.serverId])
              ..where(
                db.tasks.id.isIn(taskIds) & db.tasks.serverId.isNotNull(),
              ))
            .get();
    return reminders.closeTasks([
      for (final row in rows) row.read(db.tasks.serverId)!,
    ]);
  }
}

String? _blankToNull(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}
