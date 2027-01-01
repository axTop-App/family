import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/comments/comments.dart';
import 'package:yuvomi_mobile/core/tasks/task_ordering.dart';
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

class _Ordering implements TaskOrdering {
  final reordered = <List<int>>[];
  final resets = <List<int>>[];
  TaskOrderException? fail;

  @override
  Future<void> reorder(List<int> serverIds) async {
    if (fail case final fail?) throw fail;
    reordered.add(serverIds);
  }

  @override
  Future<void> reset(List<int> serverIds) async {
    if (fail case final fail?) throw fail;
    resets.add(serverIds);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

late AppDatabase _db;
late _Ordering _ordering;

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
  Stream<List<TaskCategoryRow>> watchCategories() => Stream.value(const [
    TaskCategoryRow(key: 'household', sortOrder: 0),
    TaskCategoryRow(key: 'garden', name: 'Garten', sortOrder: 1),
    TaskCategoryRow(key: 'misc', sortOrder: 7),
  ]);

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

/// The list grouped by category and the household's own order in it.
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
    String category = 'misc',
    int? rank,
    String? due,
    bool known = true,
  }) => TaskRow(
    id: id,
    serverId: known ? id * 10 : null,
    sortOrder: rank,
    dueDate: due,
    parentId: parent,
    title: title,
    category: category,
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
    bool list = true,
    Map<String, String> capabilities = const {},
    String access = 'write',
  }) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final tasks = _Tasks(task, others);
    final db = _db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    _ordering = _Ordering();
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
      account: Account(
        user: const SessionUser(
          id: 1,
          username: 'ada',
          displayName: 'Ada',
          avatarColor: '#FF2D55',
        ),
        modules: {'tasks': access},
        capabilities: capabilities,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
          databaseProvider.overrideWithValue(db),
          tasksRepositoryProvider.overrideWithValue(tasks),
          taskCommentsProvider.overrideWithValue(_Comments()),
          taskOrderingProvider.overrideWithValue(_ordering),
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

  const byCategory = {'tasks_group_mode': 'category'};

  double top(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  /// Drags the handle of [title] in the sheet down by [dy].
  Future<void> drag(WidgetTester tester, String title, double dy) async {
    final handle = find.descendant(
      of: find.ancestor(
        of: find.text(title).last,
        matching: find.byType(ListTile),
      ),
      matching: find.byIcon(Icons.drag_handle),
    );
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(Offset(0, dy / 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();
  }

  testWidgets('grouped by category, kept on the device', (tester) async {
    await open(
      tester,
      others: [
        row(id: 1, title: 'Fenster'),
        row(id: 2, title: 'Beet', category: 'garden'),
        row(id: 3, title: 'Wäsche', category: 'household'),
      ],
    );
    expect(find.text('Haushalt'), findsNothing);

    await tester.tap(find.byTooltip('Ansicht'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Liste nach Kategorie'));
    await tester.pumpAndSettle();

    expect(top(tester, 'Haushalt'), lessThan(top(tester, 'Garten')));
    expect(top(tester, 'Garten'), lessThan(top(tester, 'Sonstiges')));
    expect(top(tester, 'Beet'), lessThan(top(tester, 'Sonstiges')));
    expect(await _db.readMeta('tasks_group_mode'), 'category');
  });

  testWidgets('back to when due', (tester) async {
    await open(
      tester,
      kept: byCategory,
      others: [row(id: 1, title: 'Fenster')],
    );
    expect(find.text('Sonstiges'), findsOneWidget);

    await tester.tap(find.byTooltip('Ansicht'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Liste nach Fälligkeit'));
    await tester.pumpAndSettle();

    expect(find.text('Sonstiges'), findsNothing);
    expect(find.text('Ohne Datum'), findsOneWidget);
    expect(await _db.readMeta('tasks_group_mode'), 'due');
  });

  testWidgets('within a category the own order first', (tester) async {
    await open(
      tester,
      kept: byCategory,
      others: [
        row(id: 1, title: 'Früh', due: '2026-01-01'),
        row(id: 2, title: 'Eingeordnet', rank: 3),
      ],
    );

    expect(top(tester, 'Eingeordnet'), lessThan(top(tester, 'Früh')));
  });

  testWidgets('the sheet sends the new order', (tester) async {
    await open(
      tester,
      kept: byCategory,
      others: [
        row(id: 1, title: 'Erstens', rank: 1),
        row(id: 2, title: 'Zweitens', rank: 2),
        row(id: 3, title: 'Drittens', rank: 3),
        row(id: 4, title: 'Neu', known: false),
      ],
    );

    await tester.tap(find.byTooltip('Reihenfolge ändern'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Am Griff halten und an den neuen Platz ziehen. Die Reihenfolge gilt '
        'für die ganze Familie.',
      ),
      findsOneWidget,
    );
    // A task the server does not know yet cannot be put in order.
    expect(find.byIcon(Icons.drag_handle), findsNWidgets(3));

    await drag(tester, 'Erstens', 80);
    await tester.tap(find.text('Übernehmen'));
    await tester.pumpAndSettle();

    expect(_ordering.reordered, [
      [20, 10, 30],
    ]);
    expect(find.text('Übernehmen'), findsNothing);
  });

  testWidgets('unchanged, nothing is sent', (tester) async {
    await open(
      tester,
      kept: byCategory,
      others: [
        row(id: 1, title: 'A'),
        row(id: 2, title: 'B'),
      ],
    );

    await tester.tap(find.byTooltip('Reihenfolge ändern'));
    await tester.pumpAndSettle();
    expect(find.text('Automatisch sortieren'), findsNothing);
    await tester.tap(find.text('Übernehmen'));
    await tester.pumpAndSettle();

    expect(_ordering.reordered, isEmpty);
    expect(find.text('Übernehmen'), findsNothing);
  });

  testWidgets('back to the automatic order', (tester) async {
    await open(
      tester,
      kept: byCategory,
      others: [
        row(id: 1, title: 'A', rank: 1),
        row(id: 2, title: 'B'),
        row(id: 3, title: 'Beet', category: 'garden', rank: 2),
      ],
    );

    await tester.tap(find.byTooltip('Reihenfolge ändern').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Automatisch sortieren'));
    await tester.pumpAndSettle();

    expect(_ordering.resets, [
      [10],
    ]);
    expect(
      find.text('„Sonstiges“ ist wieder automatisch sortiert.'),
      findsOneWidget,
    );
  });

  testWidgets('without a connection the sheet says so and stays', (
    tester,
  ) async {
    await open(
      tester,
      kept: byCategory,
      others: [
        row(id: 1, title: 'A'),
        row(id: 2, title: 'B'),
      ],
    );
    _ordering.fail = const TaskOrderException(TaskOrderFailure.offline);

    await tester.tap(find.byTooltip('Reihenfolge ändern'));
    await tester.pumpAndSettle();
    await drag(tester, 'A', 80);
    await tester.tap(find.text('Übernehmen'));
    await tester.pumpAndSettle();

    expect(
      find.text('Das geht nur mit Verbindung zum Server.'),
      findsOneWidget,
    );
    expect(find.text('Übernehmen'), findsOneWidget);
  });

  testWidgets('refused by the server: told why', (tester) async {
    await open(
      tester,
      kept: byCategory,
      others: [
        row(id: 1, title: 'A'),
        row(id: 2, title: 'B'),
      ],
    );
    _ordering.fail = const TaskOrderException(TaskOrderFailure.notAllowed);

    await tester.tap(find.byTooltip('Reihenfolge ändern'));
    await tester.pumpAndSettle();
    await drag(tester, 'A', 80);
    await tester.tap(find.text('Übernehmen'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Die Reihenfolge der Familie kannst du ansehen, aber nicht ändern.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('without the right or only reading: no button', (tester) async {
    final others = [row(id: 1, title: 'A', rank: 1), row(id: 2, title: 'B')];
    await open(
      tester,
      kept: byCategory,
      others: others,
      capabilities: const {'tasks_reorder_family': 'none'},
    );
    expect(find.text('Sonstiges'), findsOneWidget);
    expect(find.byTooltip('Reihenfolge ändern'), findsNothing);

    await open(tester, kept: byCategory, others: others, access: 'read');
    expect(find.byTooltip('Reihenfolge ändern'), findsNothing);
  });

  testWidgets('when due, no button', (tester) async {
    await open(
      tester,
      others: [
        row(id: 1, title: 'A'),
        row(id: 2, title: 'B'),
      ],
    );

    expect(find.byTooltip('Reihenfolge ändern'), findsNothing);
  });
}
