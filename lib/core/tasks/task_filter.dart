import 'dart:convert';

import '../db/database.dart';
import 'task_tags.dart';

/// Whether [task] only starts after [today] (`YYYY-MM-DD`): the list leaves
/// it out until then, as the server's does without `include_future`.
bool isPlannedTask(TaskRow task, {required String today}) {
  final start = task.startDate;
  if (start == null) return false;
  return start.substring(0, start.length.clamp(0, 10)).compareTo(today) > 0;
}

/// A reminder list tasks are kept in; [account] only where another list
/// has the same name.
class TaskReminderList {
  const TaskReminderList(this.id, this.name, this.account);

  final int id;
  final String name;
  final String? account;

  String get label => account == null ? name : '$name · $account';

  /// The list of [task], or `null` where it is in none.
  static TaskReminderList? of(TaskRow task) =>
      switch ((task.syncedListId, task.syncedListName)) {
        (final id?, final name?) => TaskReminderList(
          id,
          name,
          task.syncedListAccount,
        ),
        _ => null,
      };
}

/// The reminder lists of [tasks], by name.
List<TaskReminderList> taskReminderLists(Iterable<TaskRow> tasks) {
  final lists = <int, TaskReminderList>{};
  for (final task in tasks) {
    if (task.parentId != null) continue;
    if (TaskReminderList.of(task) case final list?) lists[list.id] = list;
  }
  return lists.values.toList()..sort((a, b) {
    final byName = a.label.toLowerCase().compareTo(b.label.toLowerCase());
    return byName != 0 ? byName : a.id.compareTo(b.id);
  });
}

/// What the list of tasks is narrowed to, as the web app's search and
/// filter sheet narrow it: several values of a group count with OR, the
/// groups together with AND. Kept for the visit only, but for
/// [showPlanned], which the device keeps.
class TaskFilter {
  const TaskFilter({
    this.query = '',
    this.dueToday = false,
    this.showPlanned = false,
    this.statuses = const {},
    this.priorities = const {},
    this.people = const {},
    this.categories = const {},
    this.creator,
    this.lists = const {},
  });

  /// Found in the title, the description or a tag, in any case.
  final String query;

  /// Not done and due today or earlier, the overdue ones included.
  final bool dueToday;

  /// Whether tasks that only start later are listed as well (the web app's
  /// "Geplante anzeigen"). The list applies it, not [matches].
  final bool showPlanned;
  final Set<String> statuses;
  final Set<String> priorities;

  /// Assigned to one of them.
  final Set<int> people;

  /// By key.
  final Set<String> categories;

  /// Set up by this member; `null` for anybody.
  final int? creator;

  /// Kept in one of these reminder lists, by the id of the server.
  final Set<int> lists;

  /// How many groups of the sheet narrow the list; the search is not one.
  int get active => [
    dueToday,
    showPlanned,
    statuses.isNotEmpty,
    priorities.isNotEmpty,
    people.isNotEmpty,
    categories.isNotEmpty,
    creator != null,
    lists.isNotEmpty,
  ].where((on) => on).length;

  bool get isEmpty => query.trim().isEmpty && active == 0;

  TaskFilter copyWith({
    String? query,
    bool? dueToday,
    bool? showPlanned,
    Set<String>? statuses,
    Set<String>? priorities,
    Set<int>? people,
    Set<String>? categories,
    Set<int>? lists,
  }) => TaskFilter(
    query: query ?? this.query,
    dueToday: dueToday ?? this.dueToday,
    showPlanned: showPlanned ?? this.showPlanned,
    statuses: statuses ?? this.statuses,
    priorities: priorities ?? this.priorities,
    people: people ?? this.people,
    categories: categories ?? this.categories,
    creator: creator,
    lists: lists ?? this.lists,
  );

  /// The same filter for what [member] set up, or anybody for `null`.
  TaskFilter withCreator(int? member) => TaskFilter(
    query: query,
    dueToday: dueToday,
    showPlanned: showPlanned,
    statuses: statuses,
    priorities: priorities,
    people: people,
    categories: categories,
    creator: member,
    lists: lists,
  );

  /// The same filter with the sheet's groups taken away, the search kept.
  TaskFilter get withoutGroups => TaskFilter(query: query);

  /// Whether [task] stays in the list; [today] as `YYYY-MM-DD`.
  bool matches(TaskRow task, {required String today}) {
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty &&
        !task.title.toLowerCase().contains(q) &&
        !(task.description ?? '').toLowerCase().contains(q) &&
        !decodeTags(task.tags).any((tag) => tag.toLowerCase().contains(q))) {
      return false;
    }
    if (dueToday) {
      final due = task.dueDate;
      if (task.status == 'done' || due == null) return false;
      if (due.substring(0, due.length.clamp(0, 10)).compareTo(today) > 0) {
        return false;
      }
    }
    if (statuses.isNotEmpty && !statuses.contains(task.status)) return false;
    if (priorities.isNotEmpty && !priorities.contains(task.priority)) {
      return false;
    }
    if (people.isNotEmpty && !_assignees(task).any(people.contains)) {
      return false;
    }
    if (categories.isNotEmpty && !categories.contains(task.category)) {
      return false;
    }
    if (creator != null && task.createdBy != creator) return false;
    if (lists.isNotEmpty && !lists.contains(task.syncedListId)) return false;
    return true;
  }

  static Iterable<int> _assignees(TaskRow task) {
    final decoded = jsonDecode(task.assigneeIds);
    return decoded is List ? decoded.whereType<int>() : const [];
  }
}

/// What the page of the tasks lists: its filter, the own tasks alone, and
/// the tags a task must all carry. [routines] asks for the open routines
/// instead, whatever their status and start.
class TaskSelection {
  const TaskSelection({
    this.filter = const TaskFilter(),
    this.onlyMine = false,
    this.tags = const [],
    this.routines = false,
  });

  final TaskFilter filter;
  final bool onlyMine;
  final List<String> tags;
  final bool routines;

  /// Whether [task] is one of the list before it is narrowed: no subtask,
  /// none that only starts later unless asked for, and one of [me] where
  /// only the own ones are shown. Routines have a view of their own; only
  /// among what is due by today do they stand with the rest.
  bool inScope(TaskRow task, {required String today, required int? me}) {
    if (task.parentId != null) return false;
    if (routines) {
      if (!task.isRoutine || task.status == 'done') return false;
    } else {
      if (task.isRoutine && !filter.dueToday) return false;
      if (!filter.showPlanned && isPlannedTask(task, today: today)) {
        return false;
      }
    }
    return !onlyMine || TaskFilter._assignees(task).contains(me);
  }

  bool matches(TaskRow task, {required String today, required int? me}) =>
      inScope(task, today: today, me: me) &&
      (tags.isEmpty || hasAllTags(decodeTags(task.tags), tags)) &&
      filter.matches(task, today: today);

  /// Whether anything but the status and the planned ones, which take
  /// nothing away, narrows the list.
  bool get narrows =>
      onlyMine ||
      tags.isNotEmpty ||
      !filter.copyWith(statuses: const {}, showPlanned: false).isEmpty;

  /// What the list itself shows of this, away from the view of the routines.
  TaskSelection get listed =>
      TaskSelection(filter: filter, onlyMine: onlyMine, tags: tags);

  /// The same list with every status.
  TaskSelection get anyStatus => TaskSelection(
    filter: filter.copyWith(statuses: const {}),
    onlyMine: onlyMine,
    tags: tags,
  );
}
