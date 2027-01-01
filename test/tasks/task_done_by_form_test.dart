import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/reminders_controller.dart';
import 'package:yuvomi_mobile/features/tasks/task_done_by.dart';
import 'package:yuvomi_mobile/features/tasks/task_reminder.dart';
import 'package:yuvomi_mobile/features/tasks/task_screen.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/memory_session_store.dart';

const _ada = MemberRow(id: 1, displayName: 'Ada', avatarColor: '#FF2D55');
const _ben = MemberRow(id: 2, displayName: 'Ben', avatarColor: '#0A84FF');

class _Tasks implements TasksRepository {
  _Tasks(this.task, this.members);

  final TaskRow task;
  final List<MemberRow> members;

  /// Every status set, with the person named for it.
  final statuses = <(String, int?)>[];

  @override
  Stream<TaskRow?> watchTask(int id) => Stream.value(task);

  @override
  Stream<List<TaskRow>> watchSubtasks(int id) => Stream.value(const []);

  @override
  Stream<TaskReminderState> watchReminder(int id) =>
      Stream.value(const TaskReminderState(known: true));

  @override
  Stream<List<MemberRow>> watchMembers() => Stream.value(members);

  @override
  Stream<List<TaskCategoryRow>> watchCategories() => Stream.value(const []);

  @override
  Future<void> setStatus(int taskId, String status, {int? doneBy}) async =>
      statuses.add((status, doneBy));

  @override
  Future<List<TaskRow>> openSubtasks(int taskId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

TaskRow _row({String status = 'open', bool locked = false, int by = 1}) =>
    TaskRow(
      id: 7,
      serverId: 70,
      title: 'Zimmer aufräumen',
      category: 'misc',
      priority: 'none',
      status: status,
      assigneeIds: '[]',
      createdBy: by,
      isRecurring: false,
      recurrenceFromCompletion: false,
      rotationPool: '[]',
      points: 5,
      visibility: 'all',
      locked: locked,
      countdown: false,
      isRoutine: false,
      tags: '[]',
      externalSource: 'local',
      pendingDelete: false,
    );

/// Ticking a task off for somebody else, from the list and from its page.
void main() {
  setUpAll(initializeDateFormatting);

  Future<_Tasks> pump(
    WidgetTester tester, {
    required Widget Function() page,
    required TaskRow task,
    List<MemberRow> members = const [_ada, _ben],
    String right = 'write',
  }) async {
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final tasks = _Tasks(task, members);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: Text('Start')),
        ),
        GoRoute(path: '/page', builder: (context, state) => page()),
      ],
    );
    final session = Session(
      server: Uri.parse('https://yuvomi.test'),
      credential: 'secret',
      account: Account(
        user: const SessionUser(
          id: 1,
          username: 'ada',
          displayName: 'Ada',
          avatarColor: '#FF2D55',
        ),
        modules: {'tasks': right},
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
          databaseProvider.overrideWithValue(db),
          tasksRepositoryProvider.overrideWithValue(tasks),
          householdZoneProvider.overrideWith((ref) => Stream.value(null)),
          reminderStatusProvider.overrideWith(
            (ref) async => ReminderStatus.off,
          ),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pump();
    unawaited(router.push('/page'));
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
    return tasks;
  }

  Widget tile(TaskRow task, List<MemberRow> members, {bool canWrite = true}) =>
      Scaffold(
        body: TaskTile(
          task: task,
          subtasks: const [],
          members: {for (final m in members) m.id: m},
          canWrite: canWrite,
          today: '2026-12-19',
        ),
      );

  final tick = find.byIcon(Icons.radio_button_unchecked);
  final sheet = find.byType(BottomSheet);

  group('in the list', () {
    testWidgets('a long press asks who did it and ticks it off for them', (
      tester,
    ) async {
      final task = _row();
      final tasks = await pump(
        tester,
        page: () => tile(task, const [_ada, _ben]),
        task: task,
      );

      await tester.longPress(tick);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: sheet,
          matching: find.text('Wer hat „Zimmer aufräumen“ erledigt?'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.descendant(of: sheet, matching: find.text('Ben')));
      await tester.pumpAndSettle();

      expect(tasks.statuses, [('done', 2)]);
      expect(find.text('Erledigt von Ben.'), findsOneWidget);
    });

    testWidgets('„Rückgängig“ puts the status back', (tester) async {
      final task = _row(status: 'in_progress');
      final tasks = await pump(
        tester,
        page: () => tile(task, const [_ada, _ben]),
        task: task,
      );
      await tester.longPress(tick);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: sheet, matching: find.text('Ben')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Rückgängig'));
      await tester.pumpAndSettle();
      expect(tasks.statuses, [('done', 2), ('in_progress', null)]);
    });

    testWidgets('the message goes after five seconds', (tester) async {
      final task = _row();
      await pump(
        tester,
        page: () => tile(task, const [_ada, _ben]),
        task: task,
      );
      await tester.longPress(tick);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: sheet, matching: find.text('Ada')));
      await tester.pumpAndSettle();
      expect(find.text('Erledigt von Ada.'), findsOneWidget);

      await tester.pump(taskDoneByUndoTime);
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('closing the sheet changes nothing', (tester) async {
      final task = _row();
      final tasks = await pump(
        tester,
        page: () => tile(task, const [_ada, _ben]),
        task: task,
      );
      await tester.longPress(tick);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(tasks.statuses, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('with one member a long press does nothing', (tester) async {
      final task = _row();
      await pump(tester, page: () => tile(task, const [_ada]), task: task);
      await tester.longPress(tick);
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
    });

    testWidgets('a short tap still just ticks it off', (tester) async {
      final task = _row();
      final tasks = await pump(
        tester,
        page: () => tile(task, const [_ada, _ben]),
        task: task,
      );
      await tester.tap(tick);
      await tester.pumpAndSettle();
      expect(tasks.statuses, [('done', null)]);
      expect(sheet, findsNothing);
    });
  });

  group('on the page of the task', () {
    final button = find.widgetWithText(TextButton, 'Erledigt von …');

    testWidgets('„Erledigt von …“ ticks it off for the person', (tester) async {
      final tasks = await pump(
        tester,
        page: () => const TaskScreen(taskId: 7),
        task: _row(),
      );
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: sheet, matching: find.text('Ben')));
      await tester.pumpAndSettle();
      expect(tasks.statuses, [('done', 2)]);
      expect(find.text('Erledigt von Ben.'), findsOneWidget);
    });

    testWidgets('also on a locked task of somebody else', (tester) async {
      await pump(
        tester,
        page: () => const TaskScreen(taskId: 7),
        task: _row(locked: true, by: 2),
      );
      expect(button, findsOneWidget);
    });

    testWidgets('not once it is done', (tester) async {
      await pump(
        tester,
        page: () => const TaskScreen(taskId: 7),
        task: _row(status: 'done'),
      );
      expect(button, findsNothing);
    });

    testWidgets('not with one member', (tester) async {
      await pump(
        tester,
        page: () => const TaskScreen(taskId: 7),
        task: _row(),
        members: const [_ada],
      );
      expect(button, findsNothing);
    });

    testWidgets('not with the right to read only', (tester) async {
      await pump(
        tester,
        page: () => const TaskScreen(taskId: 7),
        task: _row(),
        right: 'read',
      );
      expect(button, findsNothing);
    });
  });
}
