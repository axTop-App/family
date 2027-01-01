import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/features/today/today_overview.dart';

import '../support/events.dart';
import '../support/zones.dart';

var _nextTaskId = 1;

TaskRow _task(
  String title, {
  String? due,
  String status = 'open',
  List<int> assignees = const [],
  int? parent,
}) => TaskRow(
  id: _nextTaskId++,
  parentId: parent,
  title: title,
  category: 'misc',
  priority: 'none',
  status: status,
  dueDate: due,
  assigneeIds: jsonEncode(assignees),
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
  pendingDelete: false,
);

/// What "Today" shows beyond today and tomorrow, and the numbers of its
/// budget row.
void main() {
  const berlin = 'Europe/Berlin';
  const today = '2026-12-20';
  final inBerlin = deviceIn(berlin);

  TodayAhead ahead({
    List<CalendarEventRow> events = const [],
    List<TaskRow> tasks = const [],
    bool onlyMine = false,
    bool calendar = true,
    bool canTasks = true,
  }) => composeAhead(
    today: today,
    events: placeEvents(events, zone: berlin, clock: inBerlin),
    tasks: tasks,
    onlyMine: onlyMine,
    me: 2,
    canReadCalendar: calendar,
    canReadTasks: canTasks,
  );

  test('appointments from the day after tomorrow on, within a week, each '
      'once; today and tomorrow are not repeated', () {
    final model = ahead(
      events: [
        event('Heute', '2026-12-20T10:00', end: '2026-12-20T11:00', id: 1),
        event('Morgen', '2026-12-21T10:00', end: '2026-12-21T11:00', id: 2),
        event('Zahnarzt', '2026-12-22T09:00', end: '2026-12-22T10:00', id: 3),
        event('Ferien', '2026-12-21', end: '2026-12-24', allDay: true, id: 4),
        event('Feier', '2026-12-24T18:00', end: '2026-12-24T22:00', id: 5),
        event('Weit weg', '2026-12-30T18:00', end: '2026-12-30T22:00', id: 6),
      ],
    );
    expect(
      [for (final e in model.events) (e.day, e.event.event.title)],
      [('2026-12-22', 'Zahnarzt'), ('2026-12-24', 'Feier')],
    );
    expect(
      ahead(
        calendar: false,
        events: [
          event('Zahnarzt', '2026-12-22T09:00', end: '2026-12-22T10:00', id: 3),
        ],
      ).events,
      isEmpty,
    );
  });

  test('tasks due later, the nearest first and five at most; what has no '
      'date is counted', () {
    final model = ahead(
      tasks: [
        _task('Heute', due: today),
        _task('Überfällig', due: '2026-12-01'),
        for (var day = 28; day >= 22; day--)
          _task('Später $day', due: '2026-12-$day'),
        _task('Irgendwann'),
        _task('Auch irgendwann'),
        _task('Erledigt', due: '2026-12-23', status: 'done'),
        _task('Unteraufgabe', due: '2026-12-23', parent: 1),
      ],
    );
    expect(
      [for (final t in model.tasks) t.title],
      ['Später 22', 'Später 23', 'Später 24', 'Später 25', 'Später 26'],
    );
    expect(model.moreTasks, 2);
    expect(model.undated, 2);
  });

  test('"mine" keeps to what is assigned to me; without the right to read '
      'tasks there are none', () {
    final tasks = [
      _task('Meins', due: '2026-12-23', assignees: [2]),
      _task('Fremd', due: '2026-12-23', assignees: [3]),
      _task('Ohne Datum, meins', assignees: [2]),
      _task('Ohne Datum, fremd'),
    ];
    final mine = ahead(tasks: tasks, onlyMine: true);
    expect([for (final t in mine.tasks) t.title], ['Meins']);
    expect(mine.undated, 1);
    expect(ahead(tasks: tasks, canTasks: false).isEmpty, isTrue);
  });

  test('the savings rate is what of the income was not spent', () {
    expect(
      savingsRate(
        const BudgetSummary(
          month: '2026-12',
          income: 300000,
          expenses: -240000,
          balance: 60000,
        ),
      ),
      20,
    );
    expect(
      savingsRate(
        const BudgetSummary(
          month: '2026-12',
          income: 100000,
          expenses: -150000,
          balance: -50000,
        ),
      ),
      -50,
    );
    expect(
      savingsRate(const BudgetSummary(month: '2026-12', expenses: -100)),
      isNull,
    );
  });

  test('the largest expense is the entry with the most spent', () {
    BudgetEntry entry(String title, int cents) => BudgetEntry(
      title: title,
      cents: cents,
      date: '2026-12-10',
      category: 'other',
    );
    expect(
      largestExpense([
        entry('Gehalt', 300000),
        entry('Miete', -120000),
        entry('Brot', -350),
      ])!.title,
      'Miete',
    );
    expect(largestExpense([entry('Gehalt', 300000)]), isNull);
    // By what each counts in the currency of the household.
    final foreign = {'Kronen': -900, 'Yen': null};
    expect(
      largestExpense(
        [entry('Yen', -500000), entry('Kronen', -10000), entry('Brot', -1000)],
        cents: (e) => foreign.containsKey(e.title) ? foreign[e.title] : e.cents,
      )!.title,
      'Brot',
    );
  });
}
