import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/comments/comments.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/reminders_controller.dart';
import 'package:yuvomi_mobile/features/tasks/task_reminder.dart';
import 'package:yuvomi_mobile/features/tasks/task_screen.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/memory_session_store.dart';

const _ada = MemberRow(id: 1, displayName: 'Ada', avatarColor: '#FF2D55');
const _ben = MemberRow(id: 2, displayName: 'Ben', avatarColor: '#0A84FF');

/// The tasks of the device as far as the form asks for them.
class _Comments implements Comments {
  @override
  Future<List<Comment>> list(int taskId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Tasks implements TasksRepository {
  _Tasks(this.task, this.others);

  final TaskRow? task;
  final List<TaskRow> others;

  @override
  Stream<List<TaskRow>> watchAll() => Stream.value([?task, ...others]);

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

/// Tags of a task in its form, its line and the filter of the list.
void main() {
  setUpAll(initializeDateFormatting);

  TaskRow row({
    String visibility = 'all',
    bool locked = false,
    int by = 1,
    int? parent,
    String assignees = '[]',
    int id = 7,
    String title = 'Geschenk',
    String tags = '[]',
    String priority = 'none',
  }) => TaskRow(
    id: id,
    serverId: 70,
    parentId: parent,
    title: title,
    category: 'misc',
    priority: priority,
    status: 'open',
    assigneeIds: assignees,
    createdBy: by,
    isRecurring: false,
    recurrenceFromCompletion: false,
    rotationPool: '[]',
    points: 0,
    visibility: visibility,
    locked: locked,
    countdown: false,
    isRoutine: false,
    tags: tags,
    externalSource: 'local',
    pendingDelete: false,
  );

  /// Opens the form of [task], or a new one, over the list.
  Future<_Tasks> open(
    WidgetTester tester, {
    TaskRow? task,
    Map<String, String> kept = const {},
    String locale = 'de',
    List<TaskRow> others = const [],
    bool list = false,
  }) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final tasks = _Tasks(task, others);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    for (final MapEntry(:key, :value) in kept.entries) {
      await db.writeMeta(key, value);
    }
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => list
              ? const TasksScreen()
              : const Scaffold(body: Text('Aufgaben')),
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
          taskCommentsProvider.overrideWithValue(_Comments()),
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
    if (!list) unawaited(router.push('/task'));
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
    return tasks;
  }

  Future<void> addTag(WidgetTester tester, String text) async {
    await tester.enterText(
      find.widgetWithText(TextField, 'Tag hinzufügen'),
      text,
    );
    await tester.pumpAndSettle();
  }

  List<String> chips(WidgetTester tester) => [
    for (final chip in tester.widgetList<InputChip>(find.byType(InputChip)))
      (chip.label as Text).data!,
  ];

  group('the form', () {
    testWidgets('tags are added with Enter and comma and saved', (
      tester,
    ) async {
      final tasks = await open(tester);
      await tester.enterText(find.byType(TextField).first, 'Rasen');

      await addTag(tester, 'Garten');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await addTag(tester, 'Wochenende,');
      expect(chips(tester), ['Garten', 'Wochenende']);
      expect(
        find.text(
          'Mit Enter oder Komma bestätigen. Tags werden mit '
          'CalDAV-Aufgabenlisten abgeglichen.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(tasks.created.single.tags, ['Garten', 'Wochenende']);
    });

    testWidgets('another spelling of a tag it has is not added', (
      tester,
    ) async {
      await open(tester, task: row(tags: '["Garten"]'));

      await addTag(tester, 'garten,');
      expect(chips(tester), ['Garten']);
    });

    testWidgets('a tag of another task is suggested', (tester) async {
      final tasks = await open(
        tester,
        task: row(tags: '["Garten"]'),
        others: [row(id: 8, title: 'Ausflug', tags: '["Wochenende","Garten"]')],
      );

      await addTag(tester, 'wo');
      expect(find.widgetWithText(ActionChip, 'Garten'), findsNothing);
      await tester.tap(find.widgetWithText(ActionChip, 'Wochenende'));
      await tester.pumpAndSettle();
      expect(chips(tester), ['Garten', 'Wochenende']);

      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(tasks.saved.single.tags, ['Garten', 'Wochenende']);
    });

    testWidgets('the cross takes a tag away', (tester) async {
      final tasks = await open(tester, task: row(tags: '["Garten","Haus"]'));

      await tester.tap(find.byTooltip('Tag Garten entfernen'));
      await tester.pumpAndSettle();
      expect(chips(tester), ['Haus']);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(tasks.saved.single.tags, ['Haus']);
    });

    testWidgets('locked by somebody else: shown, not changed', (tester) async {
      await open(tester, task: row(tags: '["Garten"]', locked: true, by: 2));

      expect(chips(tester), ['Garten']);
      expect(find.byTooltip('Tag Garten entfernen'), findsNothing);
      expect(find.widgetWithText(TextField, 'Tag hinzufügen'), findsNothing);
    });

    testWidgets('a subtask has no tags', (tester) async {
      await open(tester, task: row(parent: 3));

      expect(find.text('Tags'), findsNothing);
    });
  });

  group('the list', () {
    testWidgets('a line shows the first tag and how many more', (tester) async {
      await open(
        tester,
        list: true,
        others: [
          row(id: 8, title: 'Rasen', tags: '["Garten","Haus","Wochenende"]'),
        ],
      );

      expect(find.text('Garten +2'), findsOneWidget);
    });

    testWidgets('a tag named like its own priority is left out', (
      tester,
    ) async {
      await open(
        tester,
        list: true,
        others: [
          row(id: 8, title: 'Steuer', tags: '["Hoch","Amt"]', priority: 'high'),
        ],
      );

      expect(find.text('Amt'), findsWidgets);
      expect(find.text('Hoch +1'), findsNothing);
    });

    testWidgets('the filter shows the tasks with all chosen tags', (
      tester,
    ) async {
      await open(
        tester,
        list: true,
        others: [
          row(id: 8, title: 'Rasen', tags: '["Garten","Wochenende"]'),
          row(id: 9, title: 'Beet', tags: '["Garten"]'),
          row(id: 10, title: 'Steuer'),
        ],
      );

      final filter = find.byType(FilterChip);
      expect(
        tester
            .widgetList<FilterChip>(filter)
            .map((c) => (c.label as Text).data),
        ['Garten', 'Wochenende'],
      );
      await tester.tap(find.widgetWithText(FilterChip, 'Garten'));
      await tester.pumpAndSettle();
      expect(find.text('Rasen'), findsOneWidget);
      expect(find.text('Beet'), findsOneWidget);
      expect(find.text('Steuer'), findsNothing);

      await tester.tap(find.widgetWithText(FilterChip, 'Wochenende'));
      await tester.pumpAndSettle();
      expect(find.text('Rasen'), findsOneWidget);
      expect(find.text('Beet'), findsNothing);

      await tester.tap(find.widgetWithText(FilterChip, 'Garten'));
      await tester.tap(find.widgetWithText(FilterChip, 'Wochenende'));
      await tester.pumpAndSettle();
      expect(find.text('Steuer'), findsOneWidget);
    });

    testWidgets('no task with all of them', (tester) async {
      await open(
        tester,
        list: true,
        others: [
          row(id: 8, title: 'Rasen', tags: '["Garten"]'),
          row(id: 9, title: 'Amt', tags: '["Steuer"]'),
        ],
      );

      await tester.tap(find.widgetWithText(FilterChip, 'Garten'));
      await tester.tap(find.widgetWithText(FilterChip, 'Steuer'));
      await tester.pumpAndSettle();
      expect(
        find.text('Keine Aufgabe trägt alle gewählten Tags.'),
        findsOneWidget,
      );
    });

    testWidgets('no tags, no filter', (tester) async {
      await open(tester, list: true, others: [row(id: 8, title: 'Rasen')]);

      expect(find.byType(FilterChip), findsNothing);
    });
  });
}
