import 'dart:convert';

import 'task_filter.dart';

// The filters of the task list used last, as the web app keeps them
// (`recentTaskFilters`): the groups of the sheet, without the search and
// without its two switches.

/// Where the device keeps them.
const recentTaskFiltersKey = 'tasks_recent_filters';

/// How many are kept.
const recentTaskFiltersMax = 3;

/// The groups of [filter] alone.
TaskFilter recentPartOf(TaskFilter filter) => TaskFilter(
  statuses: filter.statuses,
  priorities: filter.priorities,
  people: filter.people,
  categories: filter.categories,
  creator: filter.creator,
  lists: filter.lists,
);

bool _sameSet<T>(Set<T> a, Set<T> b) =>
    a.length == b.length && a.containsAll(b);

/// Whether [a] and [b] choose the same in every group.
bool sameTaskGroups(TaskFilter a, TaskFilter b) =>
    _sameSet(a.statuses, b.statuses) &&
    _sameSet(a.priorities, b.priorities) &&
    _sameSet(a.people, b.people) &&
    _sameSet(a.categories, b.categories) &&
    a.creator == b.creator &&
    _sameSet(a.lists, b.lists);

/// [known] with [used] in front: once, and no more than three. A filter
/// without a group is not one to come back to.
List<TaskFilter> rememberTaskFilter(List<TaskFilter> known, TaskFilter used) {
  final part = recentPartOf(used);
  if (part.active == 0) return known;
  return [
    part,
    for (final filter in known)
      if (!sameTaskGroups(filter, part)) filter,
  ].take(recentTaskFiltersMax).toList();
}

String encodeRecentTaskFilters(List<TaskFilter> filters) => jsonEncode([
  for (final filter in filters)
    {
      'status': filter.statuses.toList(),
      'priority': filter.priorities.toList(),
      'assigned_to': filter.people.toList(),
      'category': filter.categories.toList(),
      'creator': filter.creator,
      'synced_list': filter.lists.toList(),
    },
]);

/// What [text] keeps; nothing where it cannot be read.
List<TaskFilter> decodeRecentTaskFilters(String? text) {
  if (text == null || text.isEmpty) return const [];
  try {
    final rows = jsonDecode(text);
    if (rows is! List) return const [];
    Set<String> texts(Object? list) => {
      if (list is List)
        for (final value in list)
          if (value is String) value,
    };
    Set<int> ids(Object? list) => {
      if (list is List)
        for (final value in list)
          if (value is int) value,
    };
    return [
      for (final row in rows)
        if (row is Map)
          TaskFilter(
            statuses: texts(row['status']),
            priorities: texts(row['priority']),
            people: ids(row['assigned_to']),
            lists: ids(row['synced_list']),
            categories: texts(row['category']),
            creator: row['creator'] is int ? row['creator'] as int : null,
          ),
    ].where((filter) => filter.active > 0).take(recentTaskFiltersMax).toList();
  } on FormatException {
    return const [];
  }
}
