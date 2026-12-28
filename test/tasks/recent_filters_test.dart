import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/tasks/recent_filters.dart';
import 'package:yuvomi_mobile/core/tasks/task_filter.dart';

/// The filters of the task list used last.
void main() {
  const high = TaskFilter(priorities: {'high'});
  const mine = TaskFilter(people: {2}, statuses: {'open'});
  const garden = TaskFilter(categories: {'garden'});
  const byAda = TaskFilter(creator: 1);

  test('the newest first, each once, three at most', () {
    var kept = rememberTaskFilter(const [], high);
    kept = rememberTaskFilter(kept, mine);
    kept = rememberTaskFilter(kept, garden);
    expect(kept.map((f) => f.active), [1, 2, 1]);
    expect(sameTaskGroups(kept.first, garden), isTrue);

    // Used again: to the front, not twice.
    kept = rememberTaskFilter(kept, high);
    expect(kept.length, 3);
    expect(sameTaskGroups(kept.first, high), isTrue);

    kept = rememberTaskFilter(kept, byAda);
    expect(kept.length, recentTaskFiltersMax);
    expect(sameTaskGroups(kept.first, byAda), isTrue);
    expect(kept.any((f) => sameTaskGroups(f, mine)), isFalse);
  });

  test('the search and the two switches are not part of it; a filter '
      'without a group is not kept', () {
    const known = [high];
    expect(
      identical(
        rememberTaskFilter(
          known,
          const TaskFilter(query: 'müll', dueToday: true, showPlanned: true),
        ),
        known,
      ),
      isTrue,
    );
    final kept = rememberTaskFilter(
      const [],
      const TaskFilter(query: 'müll', dueToday: true, priorities: {'high'}),
    );
    expect(kept.single.query, '');
    expect(kept.single.dueToday, isFalse);
    expect(kept.single.priorities, {'high'});
  });

  test('kept as text and read again; what cannot be read is nothing', () {
    final text = encodeRecentTaskFilters(const [mine, byAda]);
    final read = decodeRecentTaskFilters(text);
    expect(read.length, 2);
    expect(sameTaskGroups(read[0], mine), isTrue);
    expect(sameTaskGroups(read[1], byAda), isTrue);
    expect(decodeRecentTaskFilters(null), isEmpty);
    expect(decodeRecentTaskFilters('nonsense'), isEmpty);
    expect(decodeRecentTaskFilters('{"a":1}'), isEmpty);
    expect(decodeRecentTaskFilters('[{"status":[]}]'), isEmpty);
  });
}
