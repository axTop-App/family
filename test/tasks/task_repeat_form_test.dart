import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/look/clock.dart';
import 'package:yuvomi_mobile/core/tasks/task_repeat.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/reminders_controller.dart';
import 'package:yuvomi_mobile/features/tasks/task_reminder.dart';
import 'package:yuvomi_mobile/features/tasks/task_screen.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/memory_session_store.dart';

const _ada = MemberRow(id: 1, displayName: 'Ada', avatarColor: '#FF2D55');
const _ben = MemberRow(id: 2, displayName: 'Ben', avatarColor: '#0A84FF');

/// The tasks of the device as far as the form asks for them.
class _Tasks implements TasksRepository {
  _Tasks(this.task);

  final TaskRow? task;

  /// What a save handed over.
  final created = <TaskDraft>[];
  final saved = <TaskDraft>[];

  @override
  Stream<TaskRow?> watchTask(int id) => Stream.value(task);

  @override
  Stream<List<TaskRow>> watchSubtasks(int id) => Stream.value(const []);

  @override
  Stream<TaskReminderState> watchReminder(int id) =>
      Stream.value(const TaskReminderState(known: true));

  @override
  Stream<List<MemberRow>> watchMembers() => Stream.value(const [_ada, _ben]);

  @override
  Stream<List<TaskCategoryRow>> watchCategories() => Stream.value(const []);

  @override
  Future<int> createTask(
    TaskDraft draft, {
    int? parentId,
    ReminderChange reminder = const KeepReminder(),
    int suggestedPoints = 0,
  }) async {
    created.add(draft);
    return 1;
  }

  @override
  Future<void> updateTask(
    TaskRow before,
    TaskDraft draft, {
    ReminderChange reminder = const KeepReminder(),
  }) async => saved.add(draft);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// How a task repeats, in the form of a task and its sheet.
void main() {
  setUpAll(initializeDateFormatting);

  TaskRow row({
    String visibility = 'all',
    bool locked = false,
    int by = 1,
    int? parent,
    String assignees = '[]',
    String? rule,
    bool fromCompletion = false,
    String? due,
  }) => TaskRow(
    id: 7,
    serverId: 70,
    parentId: parent,
    title: 'Geschenk',
    category: 'misc',
    priority: 'none',
    status: 'open',
    assigneeIds: assignees,
    createdBy: by,
    isRecurring: rule != null,
    recurrenceRule: rule,
    recurrenceFromCompletion: fromCompletion,
    rotationPool: '[]',
    dueDate: due,
    points: 0,
    visibility: visibility,
    locked: locked,
    countdown: false,
    isRoutine: false,
    tags: '[]',
    externalSource: 'local',
    pendingDelete: false,
  );

  /// Opens the form of [task], or a new one, over the list.
  Future<_Tasks> open(
    WidgetTester tester, {
    TaskRow? task,
    Map<String, String> kept = const {},
    String locale = 'de',
  }) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final tasks = _Tasks(task);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    for (final MapEntry(:key, :value) in kept.entries) {
      await db.writeMeta(key, value);
    }
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: Text('Aufgaben')),
        ),
        GoRoute(
          path: '/task',
          builder: (context, state) => TaskScreen(taskId: task?.id),
        ),
      ],
    );
    final session = Session(
      server: Uri.parse('https://yuvomi.test'),
      credential: 'secret',
      account: const Account(
        user: SessionUser(
          id: 1,
          username: 'ada',
          displayName: 'Ada',
          avatarColor: '#FF2D55',
        ),
        modules: {'tasks': 'write'},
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
          locale: Locale(locale),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pump();
    unawaited(router.push('/task'));
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
    return tasks;
  }

  ListTile repeatRow(WidgetTester tester) =>
      tester.widget<ListTile>(find.widgetWithText(ListTile, 'Wiederholung'));
  String shownRepeat(WidgetTester tester) =>
      (repeatRow(tester).subtitle! as Text).data!;

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(ListTile, 'Wiederholung'));
    await tester.pumpAndSettle();
  }

  Future<void> chooseFreq(WidgetTester tester, String label) async {
    await tester.tap(find.text('Keine Wiederholung').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  Future<void> apply(WidgetTester tester) async {
    await tester.tap(find.text('Übernehmen'));
    await tester.pumpAndSettle();
  }

  testWidgets('a new task does not repeat', (tester) async {
    await open(tester);

    expect(shownRepeat(tester), 'Keine Wiederholung');
    expect(repeatRow(tester).trailing, isNull);
  });

  testWidgets('every three days from completion, saved', (tester) async {
    final tasks = await open(tester);
    await tester.enterText(find.byType(TextField).first, 'Gießen');

    await openSheet(tester);
    await chooseFreq(tester, 'Täglich');
    await tester.enterText(find.byKey(const ValueKey('repeat interval')), '3');
    await tester.pumpAndSettle();
    expect(find.text('Tage'), findsOneWidget);
    await tester.tap(find.text('Ab Erledigung wiederholen'));
    await tester.pumpAndSettle();
    await apply(tester);

    expect(shownRepeat(tester), 'Alle 3 Tage · ab Erledigung');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    final draft = tasks.created.single;
    expect(draft.repeat, const TaskRule(TaskRepeatFreq.daily, interval: 3));
    expect(draft.fromCompletion, isTrue);
  });

  testWidgets('weekly on two days', (tester) async {
    await open(tester);

    await openSheet(tester);
    await chooseFreq(tester, 'Wöchentlich');
    expect(find.text('An diesen Tagen'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'Do'));
    await tester.tap(find.widgetWithText(FilterChip, 'Mo'));
    await tester.pumpAndSettle();
    await apply(tester);

    expect(shownRepeat(tester), 'Wöchentlich (Mo, Do)');
  });

  testWidgets('monthly on the last day, with the hint for tasks', (
    tester,
  ) async {
    await open(tester);

    await openSheet(tester);
    await chooseFreq(tester, 'Monatlich');
    const hint =
        'Diese Aufgabe bleibt am eingetragenen Datum fällig; erst der '
        'nächste Durchlauf fällt auf den Monatsletzten.';
    expect(find.text(hint), findsNothing);
    await tester.tap(find.text('Am letzten Tag des Monats'));
    await tester.pumpAndSettle();
    expect(find.text(hint), findsOneWidget);
    await apply(tester);

    expect(shownRepeat(tester), 'Monatlich (Am letzten Tag des Monats)');
  });

  testWidgets('an interval the server does not take cannot be applied', (
    tester,
  ) async {
    await open(tester);

    await openSheet(tester);
    await chooseFreq(tester, 'Täglich');
    await tester.enterText(find.byKey(const ValueKey('repeat interval')), '0');
    await tester.pumpAndSettle();

    expect(find.text('1 bis 99'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Übernehmen'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('an end on a date, from the due date', (tester) async {
    final tasks = await open(tester, task: row(due: '2026-12-14'));

    await openSheet(tester);
    await chooseFreq(tester, 'Jährlich');
    await tester.tap(find.text('An Datum'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Endet am'), findsOneWidget);
    await apply(tester);

    final end = numericDate(DateTime(2026, 12, 14));
    expect(shownRepeat(tester), 'Jährlich · bis $end');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(
      tasks.saved.single.repeat,
      const TaskRule(TaskRepeatFreq.yearly, until: '2026-12-14'),
    );
  });

  testWidgets('a series shows its rule and the cross takes it away', (
    tester,
  ) async {
    final tasks = await open(
      tester,
      task: row(rule: 'FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TH;UNTIL=20270301'),
    );

    final end = numericDate(DateTime(2027, 3, 1));
    expect(shownRepeat(tester), 'Alle 2 Wochen (Mo, Do) · bis $end');

    await tester.tap(find.byTooltip('Wiederholung entfernen'));
    await tester.pumpAndSettle();
    expect(shownRepeat(tester), 'Keine Wiederholung');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    expect(tasks.saved.single.repeat, const NoTaskRepeat());
    expect(tasks.saved.single.fromCompletion, isFalse);
  });

  testWidgets('the sheet opens with what the task has', (tester) async {
    await open(
      tester,
      task: row(rule: 'FREQ=MONTHLY;BYMONTHDAY=-1', fromCompletion: true),
    );

    expect(
      shownRepeat(tester),
      'Monatlich (Am letzten Tag des Monats) · ab Erledigung',
    );
    await openSheet(tester);
    final last = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Am letzten Tag des Monats'),
    );
    expect(last.value, isTrue);
    final anchor = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Ab Erledigung wiederholen'),
    );
    expect(anchor.value, isTrue);
  });

  testWidgets('a rule from another app is shown and left alone', (
    tester,
  ) async {
    final tasks = await open(tester, task: row(rule: 'FREQ=WEEKLY;COUNT=5'));

    expect(
      find.textContaining('Regel aus einer anderen App', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'lässt sich in der App nicht ändern',
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(repeatRow(tester).onTap, isNull);
    expect(repeatRow(tester).trailing, isNull);

    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(
      tasks.saved.single.repeat,
      const ForeignTaskRule('FREQ=WEEKLY;COUNT=5'),
    );
  });

  testWidgets('locked by somebody else: the series cannot be changed', (
    tester,
  ) async {
    await open(tester, task: row(rule: 'FREQ=DAILY', locked: true, by: 2));

    expect(shownRepeat(tester), 'Täglich');
    expect(repeatRow(tester).onTap, isNull);
    expect(repeatRow(tester).trailing, isNull);
  });

  testWidgets('a subtask has no repetition', (tester) async {
    await open(tester, task: row(parent: 3));

    expect(find.text('Wiederholung'), findsNothing);
  });

  testWidgets('in English', (tester) async {
    await open(
      tester,
      task: row(rule: 'FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TH'),
      locale: 'en',
    );

    expect(find.text('Every 2 weeks (Mo, Th)'), findsOneWidget);
  });
}
