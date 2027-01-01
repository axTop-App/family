import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/day_keys.dart' show dayKey;
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/tasks/routine.dart';
import 'package:yuvomi_mobile/core/tasks/task_filter.dart';
import 'package:yuvomi_mobile/core/tasks/task_repeat.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_layers.dart';
import 'package:yuvomi_mobile/features/more/nav_counts.dart';
import 'package:yuvomi_mobile/features/tasks/task_order.dart';
import 'package:yuvomi_mobile/features/tasks/task_screen.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart';

import '../account/account_pages.dart';

String _day(int days) {
  final now = DateTime.now();
  return dayKey(DateTime(now.year, now.month, now.day + days));
}

var _next = 1;

TaskRow _task(
  String title, {
  String? due = '2026-12-20',
  String rule = 'FREQ=DAILY',
  bool routine = true,
  String status = 'open',
  String? start,
}) => TaskRow(
  id: _next++,
  title: title,
  category: 'misc',
  priority: 'none',
  status: status,
  startDate: start,
  dueDate: due,
  assigneeIds: '[]',
  isRecurring: true,
  recurrenceRule: rule,
  recurrenceFromCompletion: false,
  rotationPool: '[]',
  points: 0,
  visibility: 'all',
  locked: false,
  countdown: false,
  isRoutine: routine,
  tags: '[]',
  externalSource: 'local',
  pendingDelete: false,
);

/// Routines (Yuvomi 2.104.0): never overdue, with a view of their own.
void main() {
  setUpAll(initializeDateFormatting);

  group('the rules', () {
    test('what comes round at least weekly moves on, a longer one waits', () {
      for (final (rule, moves) in [
        ('FREQ=DAILY', true),
        ('FREQ=DAILY;INTERVAL=7', true),
        ('FREQ=DAILY;INTERVAL=8', false),
        ('FREQ=DAILY;INTERVAL=9;BYDAY=MO', true),
        ('RRULE:FREQ=WEEKLY;BYDAY=MO,TH', true),
        ('FREQ=WEEKLY;INTERVAL=2', false),
        ('FREQ=MONTHLY', false),
        ('FREQ=YEARLY', false),
      ]) {
        expect(routineMovesOn(rule), moves, reason: rule);
      }
    });

    test('a reminder rings only with a lead shorter than the gap', () {
      for (final (rule, days) in [
        ('FREQ=DAILY', 1),
        ('FREQ=DAILY;INTERVAL=3', 3),
        ('FREQ=WEEKLY', 7),
        ('FREQ=WEEKLY;BYDAY=MO', 7),
        // Thursday to Monday, across the end of the week.
        ('FREQ=WEEKLY;BYDAY=MO,TH', 4),
        ('FREQ=MONTHLY', null),
      ]) {
        expect(routineLeadLimitDays(rule), days, reason: rule);
      }
    });

    test('first what has waited longest for how often it comes round, then '
        'what is next', () {
      final groups = sortRoutines([
        _task('In drei Tagen', due: '2026-12-23'),
        _task('Fünf Tage, monatlich', due: '2026-12-15', rule: 'FREQ=MONTHLY'),
        _task('Heute b'),
        _task('Heute a'),
        _task(
          'Zwei Tage, alle 8',
          due: '2026-12-18',
          rule: 'FREQ=DAILY;INTERVAL=8',
        ),
        _task('Morgen', due: '2026-12-21'),
      ], today: '2026-12-20');
      expect(
        [for (final t in groups.now) t.title],
        ['Zwei Tage, alle 8', 'Fünf Tage, monatlich', 'Heute a', 'Heute b'],
      );
      expect(
        [for (final t in groups.later) t.title],
        ['Morgen', 'In drei Tagen'],
      );
    });

    test('one whose day has passed is not overdue', () {
      final late = _task('Filter', due: '2026-12-01', rule: 'FREQ=MONTHLY');
      final task = _task('Müll', due: '2026-12-19', routine: false);
      expect(isOverdueTask(late, today: '2026-12-20'), isFalse);
      expect(isOverdueTask(task, today: '2026-12-20'), isTrue);
      expect(overdueTaskCount([late, task], '2026-12-20'), 1);
      expect(
        ([late, task]..sort(tasksByDueOn('2026-12-20'))).first.title,
        'Müll',
      );
    });

    test('the list leaves them out, their view shows only them, and what is '
        'due by today shows both', () {
      final all = [
        _task('Lüften'),
        _task('Geplant', due: '2026-12-25', start: '2026-12-24'),
        _task('Fertig', status: 'done'),
        _task('Müll', routine: false),
      ];
      List<String> shown(TaskSelection selection) => [
        for (final t in all)
          if (selection.matches(t, today: '2026-12-20', me: 1)) t.title,
      ];
      expect(shown(const TaskSelection()), ['Müll']);
      const routines = TaskSelection(routines: true);
      expect(shown(routines), ['Lüften', 'Geplant']);
      expect(shown(routines.listed), ['Müll']);
      expect(shown(const TaskSelection(filter: TaskFilter(dueToday: true))), [
        'Lüften',
        'Müll',
      ]);
    });
  });

  group('with a server', () {
    late AccountPages pages;
    late OutboxQueue queue;
    late SyncEngine engine;
    late TasksRepository tasks;

    setUp(() {
      pages = AccountPages(
        modules: const {'tasks': 'write', 'calendar': 'write'},
      );
      queue = OutboxQueue(pages.db);
      engine = SyncEngine(
        db: pages.db,
        queue: queue,
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: pages.server.credential,
          httpClient: pages.server.client,
        ),
      )..readableModules = const {'tasks'};
      tasks = TasksRepository(db: pages.db, queue: queue, onChanged: () {});
    });

    Future<TaskRow> local(int serverId) => (pages.db.select(
      pages.db.tasks,
    )..where((t) => t.serverId.equals(serverId))).getSingle();

    group('the device', () {
      tearDown(() => pages.db.close());

      test('the sync reads the kind and who did it last', () async {
        final id = pages.server.addTask(
          'Lüften',
          rule: 'FREQ=DAILY',
          due: _day(0),
          routine: true,
        );
        pages.server.addCompletion(id, person: 2, at: '2026-12-12T09:30:00Z');
        final plain = pages.server.addTask('Müll');
        await engine.run();

        final routine = await local(id);
        expect(
          (routine.isRoutine, routine.lastDoneAt, routine.lastDoneBy),
          (true, '2026-12-12T09:30:00Z', 'Ben'),
        );
        expect(TaskDraft.of(routine).routine, isTrue);
        expect((await local(plain)).isRoutine, isFalse);
      });

      test('a new one starts today and goes into no reminder list', () async {
        final id = await tasks.createTask(
          const TaskDraft(
            title: 'Lüften',
            repeat: TaskRule(TaskRepeatFreq.daily),
            routine: true,
            syncTarget: 'caldav:1|https://dav.test/a/',
          ),
        );
        final row = await (pages.db.select(
          pages.db.tasks,
        )..where((t) => t.id.equals(id))).getSingle();
        expect((row.isRoutine, row.dueDate), (true, _day(0)));
        await engine.run();
        final sent = pages.server.bodies['POST /tasks']!;
        expect((sent['is_routine'], sent['due_date']), (true, _day(0)));
        expect(sent['sync_target'] ?? '', '');
        expect(
          pages.server.tasks[row.serverId ??
              (await local(pages.server.tasks.keys.last))
                  .serverId]!['is_routine'],
          1,
        );
      });

      test(
        'an ordinary one does not name it, not even without a series',
        () async {
          final id = await tasks.createTask(
            const TaskDraft(title: 'Müll', routine: true),
          );
          final row = await (pages.db.select(
            pages.db.tasks,
          )..where((t) => t.id.equals(id))).getSingle();
          expect((row.isRoutine, row.dueDate), (false, null));
          await engine.run();
          expect(
            pages.server.bodies['POST /tasks']!.containsKey('is_routine'),
            isFalse,
          );
        },
      );

      test('it goes on and off, and ends with the series', () async {
        final id = pages.server.addTask('Lüften', rule: 'FREQ=DAILY');
        await engine.run();
        var row = await local(id);
        TaskDraft draft({bool? routine, TaskRepeat? repeat}) => TaskDraft(
          title: row.title,
          category: row.category,
          priority: row.priority,
          dueDate: row.dueDate,
          repeat: repeat ?? taskRepeatOf(row.recurrenceRule),
          routine: routine,
        );
        await tasks.updateTask(row, draft(routine: true));
        await engine.run();
        row = await local(id);
        expect((row.isRoutine, row.dueDate), (true, _day(0)));
        expect(pages.server.tasks[id]!['is_routine'], 1);

        // Without its day too: only a routine is given one.
        row = row.copyWith(dueDate: const Value(null));
        await tasks.updateTask(row, draft(repeat: const NoTaskRepeat()));
        final ended = await local(id);
        expect((ended.isRoutine, ended.dueDate), (false, null));
        await engine.run();
        expect((await local(id)).isRoutine, isFalse);
        expect(pages.server.tasks[id]!['is_routine'], 0);
      });

      test('the calendar leaves them out', () async {
        final wait = _task('Filter', due: _day(-3), rule: 'FREQ=MONTHLY');
        expect(
          calendarTasks([wait, _task('Müll', routine: false)])
              .map((t) => t.title),
          ['Müll'],
        );
      });
    });

    Future<void> list(WidgetTester tester, {String mode = 'routines'}) async {
      await tester.runAsync(() async {
        await engine.run();
        await pages.db.writeMeta('tasks_group_mode', mode);
      });
      await pages.show(
        tester,
        const TasksScreen(),
        signedOut: true,
        routes: {
          '/tasks/new': (_, state) => Text('neu ${state.uri.query}'),
          '/tasks/templates': (_, _) => const Text('Vorlagen'),
          '/tasks/:id': (_, state) =>
              Text('Aufgabe ${state.pathParameters['id']}'),
        },
      );
    }

    group('their view', () {
      testWidgets('stands beside the others and says when and by whom', (
        tester,
      ) async {
        final server = pages.server;
        final air = server.addTask(
          'Lüften',
          rule: 'FREQ=DAILY',
          due: _day(0),
          routine: true,
        );
        server.addCompletion(
          air,
          person: 2,
          at: DateTime.now()
              .subtract(const Duration(days: 1))
              .toUtc()
              .toIso8601String(),
        );
        server
          ..addTask(
            'Filter',
            rule: 'FREQ=MONTHLY',
            due: _day(-3),
            routine: true,
          )
          ..addTask(
            'Fenster',
            rule: 'FREQ=MONTHLY',
            due: _day(4),
            routine: true,
          )
          ..addTask('Müll');
        await list(tester, mode: 'due');
        expect(find.text('Müll'), findsOne);
        expect(find.text('Lüften'), findsNothing);

        await tester.tap(find.byTooltip('Ansicht'));
        await pages.settle(tester);
        await tester.tap(find.byKey(const ValueKey('task view routines')));
        await pages.settle(tester);

        expect(find.text('Müll'), findsNothing);
        expect(find.text('Jetzt dran'), findsOne);
        expect(find.text('Demnächst'), findsOne);
        expect(find.text('Wartet seit 3 Tagen'), findsOne);
        expect(find.text('In 4 Tagen'), findsOne);
        expect(find.text('Zuletzt erledigt: Gestern von Ben'), findsOne);
        expect(find.text('Noch nie erledigt'), findsNWidgets(2));
        expect(
          tester.getTopLeft(find.text('Lüften')).dy,
          lessThan(tester.getTopLeft(find.text('Fenster')).dy),
        );
        expect(
          await tester.runAsync(() => pages.db.readMeta('tasks_group_mode')),
          'routines',
        );
      });

      testWidgets('a new one from there starts as a routine', (tester) async {
        await list(tester);
        expect(find.text('Noch keine Routinen'), findsOne);
        await tester.tap(find.byType(FloatingActionButton));
        await pages.settle(tester);
        expect(find.text('neu routine=1'), findsOne);
      });

      testWidgets('among the tasks a new one is an ordinary one', (
        tester,
      ) async {
        await list(tester, mode: 'due');
        await tester.tap(find.byType(FloatingActionButton));
        await pages.settle(tester);
        expect(find.text('neu '), findsOne);
      });

      testWidgets('a server before 2.104.0 has no such view', (tester) async {
        pages.server.version = '2.95.0';
        await list(tester, mode: 'due');
        await tester.tap(find.byTooltip('Ansicht'));
        await pages.settle(tester);
        expect(find.byKey(const ValueKey('task view kanban')), findsOne);
        expect(find.byKey(const ValueKey('task view routines')), findsNothing);
      });
    });

    group('the form', () {
      final toggle = find.byKey(const ValueKey('task routine'));

      Future<int> form(
        WidgetTester tester, {
        String? rule = 'FREQ=DAILY',
        bool routine = false,
        int? parent,
        String source = 'local',
      }) async {
        final id = pages.server.addTask(
          'Lüften',
          rule: rule,
          due: _day(0),
          routine: routine,
          parent: parent,
        );
        pages.server.tasks[id]!['external_source'] = source;
        final row = await tester.runAsync(() async {
          await engine.run();
          return local(id);
        });
        await pages.show(tester, TaskScreen(taskId: row!.id), signedOut: true);
        return id;
      }

      testWidgets('a series becomes one, and then counts down to nothing', (
        tester,
      ) async {
        final id = await form(tester);
        expect(find.text('Auf der Übersicht herunterzählen'), findsOne);
        await tester.tap(toggle);
        await pages.settle(tester);
        expect(find.text('Auf der Übersicht herunterzählen'), findsNothing);
        await tester.tap(find.text('Speichern'));
        await pages.settle(tester);
        final row = await tester.runAsync(() => local(id));
        expect(row!.isRoutine, isTrue);
      });

      testWidgets('its interval decides from where it counts, and which leads '
          'a reminder can have', (tester) async {
        await form(tester, routine: true);
        await tester.ensureVisible(find.text('Erinnerung').first);
        await tester.tap(find.text('Erinnerung').first);
        await pages.settle(tester);
        expect(find.text('1 Stunde vorher'), findsOne);
        expect(find.text('1 Tag vorher'), findsNothing);
        await tester.tapAt(const Offset(10, 10));
        await pages.settle(tester);

        await tester.ensureVisible(find.text('Wiederholung').first);
        await tester.tap(find.text('Wiederholung').first);
        await pages.settle(tester);
        expect(find.text('Häufigkeit'), findsWidgets);
        expect(find.text('Ab Erledigung wiederholen'), findsNothing);
      });

      testWidgets('an ordinary series may count from the day it was done', (
        tester,
      ) async {
        await form(tester);
        await tester.ensureVisible(find.text('Wiederholung').first);
        await tester.tap(find.text('Wiederholung').first);
        await pages.settle(tester);
        expect(find.text('Ab Erledigung wiederholen'), findsOne);
      });

      testWidgets('without a series there is no switch', (tester) async {
        await form(tester, rule: null);
        expect(toggle, findsNothing);
      });

      testWidgets('nor for a task another app keeps', (tester) async {
        await form(tester, source: 'caldav');
        expect(toggle, findsNothing);
      });

      testWidgets('nor on a server before 2.104.0', (tester) async {
        pages.server.version = '2.95.0';
        await form(tester);
        expect(toggle, findsNothing);
      });

      testWidgets('one from the routines starts daily and as a routine', (
        tester,
      ) async {
        await tester.runAsync(engine.run);
        await pages.show(
          tester,
          const TaskScreen(startsAsRoutine: true),
          signedOut: true,
        );
        expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
        await tester.enterText(find.byType(TextField).first, 'Lüften');
        await tester.tap(find.text('Speichern'));
        await pages.settle(tester);
        final row = await tester.runAsync(
          () => pages.db.select(pages.db.tasks).getSingle(),
        );
        expect(
          (row!.title, row.isRoutine, row.recurrenceRule, row.dueDate),
          ('Lüften', true, 'FREQ=DAILY', _day(0)),
        );
      });
    });
  });
}
