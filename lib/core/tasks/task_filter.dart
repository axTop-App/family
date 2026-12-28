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

  /// How many groups of the sheet narrow the list; the search is not one.
  int get active => [
    dueToday,
    showPlanned,
    statuses.isNotEmpty,
    priorities.isNotEmpty,
    people.isNotEmpty,
    categories.isNotEmpty,
    creator != null,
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
  }) => TaskFilter(
    query: query ?? this.query,
    dueToday: dueToday ?? this.dueToday,
    showPlanned: showPlanned ?? this.showPlanned,
    statuses: statuses ?? this.statuses,
    priorities: priorities ?? this.priorities,
    people: people ?? this.people,
    categories: categories ?? this.categories,
    creator: creator,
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
    return true;
  }

  static Iterable<int> _assignees(TaskRow task) {
    final decoded = jsonDecode(task.assigneeIds);
    return decoded is List ? decoded.whereType<int>() : const [];
  }
}
