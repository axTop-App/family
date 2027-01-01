import 'package:collection/collection.dart';

import '../../core/db/database.dart';
import '../../core/tasks/routine.dart';

const _priorityRank = {
  'urgent': 0,
  'high': 1,
  'medium': 2,
  'low': 3,
  'none': 4,
};

/// The order of tasks wherever they are listed by when they are due: by
/// date with the ones without one last, then by time with the ones without
/// a time last, then by priority.
int compareTasksByDue(TaskRow a, TaskRow b) {
  // Without a date at the end, as the web app's `sortTasks`.
  if ((a.dueDate == null) != (b.dueDate == null)) {
    return a.dueDate == null ? 1 : -1;
  }
  return compareAsciiUpperCase(
    '${a.dueDate ?? ''} ${a.dueTime ?? '99'} ${_priorityRank[a.priority] ?? 4}',
    '${b.dueDate ?? ''} ${b.dueTime ?? '99'} ${_priorityRank[b.priority] ?? 4}',
  );
}

/// [compareTasksByDue] on [today] (`YYYY-MM-DD`), but what is overdue leads:
/// a routine whose day has passed waits behind it.
int Function(TaskRow, TaskRow) tasksByDueOn(String today) => (a, b) {
  final left = isOverdueTask(a, today: today);
  final right = isOverdueTask(b, today: today);
  if (left != right) return left ? -1 : 1;
  return compareTasksByDue(a, b);
};

/// The order within a category, as the web app's `sortTasksManual`: the
/// ones the household put in order first by their rank, then the rest by
/// when they are due.
int compareTasksByRank(TaskRow a, TaskRow b) {
  final left = a.sortOrder;
  final right = b.sortOrder;
  if (left != null && right != null && left != right) {
    return left.compareTo(right);
  }
  if ((left == null) != (right == null)) return left == null ? 1 : -1;
  return compareTasksByDue(a, b);
}
