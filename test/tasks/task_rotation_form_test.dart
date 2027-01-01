import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/tasks/task_repeat.dart';
import 'package:yuvomi_mobile/core/tasks/task_rotation.dart';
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
const _cleo = MemberRow(id: 3, displayName: 'Cleo', avatarColor: '#34C759');

class _Tasks implements TasksRepository {
  _Tasks(this.task, this.members);

  final TaskRow? task;
  final List<MemberRow> members;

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
  Stream<List<MemberRow>> watchMembers() => Stream.value(members);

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

/// Who gets the next one of a series, in the form of a task and its sheet.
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
    List<int>? pool,
    int? next,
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
    rotationMode: pool == null ? null : roundRobin,
    rotationPool: pool == null ? '[]' : '$pool'.replaceAll(' ', ''),
    rotationNextUser: next,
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
    List<MemberRow> members = const [_ada, _ben, _cleo],
  }) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final tasks = _Tasks(task, members);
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

  ListTile rotationRow(WidgetTester tester) =>
      tester.widget<ListTile>(find.widgetWithText(ListTile, 'Rotation'));
  String shownRotation(WidgetTester tester) =>
      switch (rotationRow(tester).subtitle) {
        final Text text when text.data != null => text.data!,
        final Text text => text.textSpan!.toPlainText(),
        _ => '',
      };

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(ListTile, 'Rotation'));
    await tester.pumpAndSettle();
  }

  Future<void> apply(WidgetTester tester) async {
    await tester.tap(find.text('Übernehmen'));
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester, String name) async {
    await tester.tap(find.widgetWithText(ListTile, name).last);
    await tester.pumpAndSettle();
  }

  testWidgets('a task without a series has no rotation', (tester) async {
    await open(tester);

    expect(find.widgetWithText(ListTile, 'Rotation'), findsNothing);
  });

  testWidgets('taking turns between two, saved', (tester) async {
    final tasks = await open(tester, task: row(rule: 'FREQ=WEEKLY'));

    expect(shownRotation(tester), 'Ohne Rotation');
    await openSheet(tester);
    await tester.tap(find.text('Ablösung'));
    await tester.pumpAndSettle();
    expect(
      find.text('Rotation braucht mindestens zwei Personen.'),
      findsOneWidget,
    );
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Übernehmen'),
    );
    expect(button.onPressed, isNull);

    await pick(tester, 'Ada');
    await pick(tester, 'Ben');
    expect(
      find.text('Rotation braucht mindestens zwei Personen.'),
      findsNothing,
    );
    await apply(tester);

    expect(shownRotation(tester), 'Ablösung: Ada, Ben');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(
      tasks.saved.single.rotation,
      const TaskRotation(mode: roundRobin, pool: [1, 2]),
    );
  });

  testWidgets('the order changes with the arrows', (tester) async {
    final tasks = await open(
      tester,
      task: row(rule: 'FREQ=WEEKLY', pool: [1, 2, 3]),
    );

    await openSheet(tester);
    await tester.tap(find.byTooltip('Cleo nach oben verschieben'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Cleo nach oben verschieben'));
    await tester.pumpAndSettle();
    final top = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.keyboard_arrow_up).first,
    );
    expect(top.onPressed, isNull);
    await apply(tester);

    expect(shownRotation(tester), 'Ablösung: Cleo, Ada, Ben');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(tasks.saved.single.rotation!.pool, [3, 1, 2]);
  });

  testWidgets('who is next, as the server says, until it changes here', (
    tester,
  ) async {
    await open(
      tester,
      task: row(rule: 'FREQ=WEEKLY', pool: [1, 2], next: 2),
    );

    expect(shownRotation(tester), 'Ablösung: Ada, Ben\nals nächstes: Ben');

    await openSheet(tester);
    await pick(tester, 'Cleo');
    await apply(tester);
    expect(shownRotation(tester), 'Ablösung: Ada, Ben, Cleo');
  });

  testWidgets('the cross takes the rotation away', (tester) async {
    final tasks = await open(
      tester,
      task: row(rule: 'FREQ=WEEKLY', pool: [1, 2]),
    );

    await tester.tap(find.byTooltip('Rotation entfernen'));
    await tester.pumpAndSettle();
    expect(shownRotation(tester), 'Ohne Rotation');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(tasks.saved.single.rotation, TaskRotation.none);
  });

  testWidgets('ending the series ends the rotation', (tester) async {
    final tasks = await open(
      tester,
      task: row(rule: 'FREQ=WEEKLY', pool: [1, 2]),
    );

    await tester.tap(find.byTooltip('Wiederholung entfernen'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Rotation'), findsNothing);
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(tasks.saved.single.repeat, const NoTaskRepeat());
    expect(tasks.saved.single.rotation, TaskRotation.none);
  });

  testWidgets('a new series can go round', (tester) async {
    final tasks = await open(tester);
    await tester.enterText(find.byType(TextField).first, 'Bad');

    await tester.tap(find.widgetWithText(ListTile, 'Wiederholung'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keine Wiederholung').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wöchentlich').last);
    await tester.pumpAndSettle();
    await apply(tester);

    await openSheet(tester);
    await tester.tap(find.text('Ablösung'));
    await tester.pumpAndSettle();
    await pick(tester, 'Ben');
    await pick(tester, 'Ada');
    await apply(tester);
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    expect(
      tasks.created.single.rotation,
      const TaskRotation(mode: roundRobin, pool: [1, 2]),
    );
  });

  testWidgets('a household of one has nobody to hand it to', (tester) async {
    await open(
      tester,
      task: row(rule: 'FREQ=WEEKLY'),
      members: const [_ada],
    );

    expect(find.widgetWithText(ListTile, 'Rotation'), findsNothing);
  });

  testWidgets('locked by somebody else: the rotation cannot be changed', (
    tester,
  ) async {
    await open(
      tester,
      task: row(rule: 'FREQ=DAILY', pool: [1, 2], locked: true, by: 2),
    );

    expect(shownRotation(tester), 'Ablösung: Ada, Ben');
    expect(rotationRow(tester).onTap, isNull);
    expect(rotationRow(tester).trailing, isNull);
  });

  testWidgets('a subtask has no rotation', (tester) async {
    await open(tester, task: row(parent: 3));

    expect(find.widgetWithText(ListTile, 'Rotation'), findsNothing);
  });

  testWidgets('in English', (tester) async {
    await open(
      tester,
      task: row(rule: 'FREQ=WEEKLY', pool: [2, 1], next: 1),
      locale: 'en',
    );

    expect(
      find.textContaining('Take turns: Ben, Ada', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('next up: Ada', findRichText: true),
      findsOneWidget,
    );
  });
}
