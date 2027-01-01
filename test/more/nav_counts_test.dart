import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/features/more/nav_counts.dart';
import 'package:yuvomi_mobile/features/today/quick_create.dart';

var _nextTaskId = 1;

TaskRow _task(
  String title, {
  String? due,
  String status = 'open',
  int? parent,
  bool pendingDelete = false,
}) => TaskRow(
  id: _nextTaskId++,
  parentId: parent,
  title: title,
  category: 'misc',
  priority: 'none',
  status: status,
  dueDate: due,
  assigneeIds: jsonEncode(const <int>[]),
  isRecurring: false,
  recurrenceFromCompletion: false,
  rotationPool: '[]',
  points: 0,
  visibility: 'all',
  locked: false,
  countdown: false,
  isRoutine: false,
  tags: '[]',
  externalSource: 'local',
  pendingDelete: pendingDelete,
);

Session _session(Map<String, String> modules) => Session(
  server: Uri.parse('https://yuvomi.test'),
  credential: 'device',
  account: Account(
    user: const SessionUser(
      id: 2,
      username: 'ben',
      displayName: 'Ben',
      avatarColor: '#0A84FF',
    ),
    modules: modules,
  ),
);

/// The numbers at the navigation and what "Today" lets somebody make.
void main() {
  test('overdue are open tasks due before today, without subtasks and '
      'what waits to be deleted', () {
    final tasks = [
      _task('Gestern', due: '2026-12-19'),
      _task('Lange her', due: '2026-11-01'),
      _task('Heute', due: '2026-12-20'),
      _task('Morgen', due: '2026-12-21'),
      _task('Ohne Datum'),
      _task('Erledigt', due: '2026-12-01', status: 'done'),
      _task('Unteraufgabe', due: '2026-12-01', parent: 1),
      _task('Wird gelöscht', due: '2026-12-01', pendingDelete: true),
    ];
    expect(overdueTaskCount(tasks, '2026-12-20'), 2);
    expect(overdueTaskCount(const [], '2026-12-20'), 0);
  });

  test('what somebody may make goes by the right to write the area', () {
    expect(quickCreateChoices(null), isEmpty);
    expect(
      quickCreateChoices(
        _session({
          'tasks': 'write',
          'calendar': 'write',
          'shopping': 'write',
          'notes': 'write',
        }),
      ),
      QuickCreate.values,
    );
    expect(
      quickCreateChoices(
        _session({
          'tasks': 'read',
          'calendar': 'write',
          'shopping': 'read',
          'notes': 'none',
        }),
      ),
      [QuickCreate.event],
    );
    expect(
      quickCreateChoices(_session({'tasks': 'read', 'calendar': 'read'})),
      isEmpty,
    );
  });
}
