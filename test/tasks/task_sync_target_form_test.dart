import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/own_account.dart';
import 'package:yuvomi_mobile/core/account/own_defaults.dart';
import 'package:yuvomi_mobile/core/calendar/sync_targets.dart';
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

/// The reminder list in the form of a task.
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
    String source = 'local',
    String? target,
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
    externalSource: source,
    syncTarget: target,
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
    List<SyncTargetChoice>? lists = const [],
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
          taskSyncTargetsProvider.overrideWith(
            (ref) async =>
                lists ?? (throw const AccountException(AccountFailure.offline)),
          ),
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

  const list = 'http://radicale/anna/aufgaben/';
  const erledigen = 'caldav:1|$list';
  const offered = [
    SyncTargetChoice(
      target: CaldavTarget(1, list),
      name: 'Erledigen',
      kind: SyncTargetKind.caldav,
      account: 'Radicale',
    ),
  ];
  const ownDefault = {taskTargetKey: erledigen};

  DropdownButtonFormField<String> field(WidgetTester tester) =>
      tester.widget<DropdownButtonFormField<String>>(
        find.ancestor(
          of: find.text('Erinnerungsliste'),
          matching: find.byType(DropdownButtonFormField<String>),
        ),
      );

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
  }

  testWidgets('a new task starts with the own default list', (tester) async {
    final tasks = await open(tester, lists: offered, kept: ownDefault);
    await tester.enterText(find.byType(TextField).first, 'Fenster');

    expect(find.text('Erledigen · Radicale'), findsOneWidget);
    expect(
      find.text(
        'Wähle eine Erinnerungsliste, in die diese Aufgabe geschrieben wird.',
      ),
      findsOneWidget,
    );
    await save(tester);
    expect(tasks.created.single.syncTarget, erledigen);
  });

  testWidgets('a default no longer on offer: only local', (tester) async {
    final tasks = await open(
      tester,
      lists: offered,
      kept: const {taskTargetKey: 'caldav:1|http://alt/'},
    );
    await tester.enterText(find.byType(TextField).first, 'Fenster');

    expect(find.text('Nur lokal speichern'), findsOneWidget);
    await save(tester);
    expect(tasks.created.single.syncTarget, '');
  });

  testWidgets('a list chosen for a task of its own', (tester) async {
    final tasks = await open(tester, task: row(), lists: offered);

    await tester.tap(find.text('Nur lokal speichern'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Erledigen · Radicale').last);
    await tester.pumpAndSettle();
    await save(tester);

    expect(tasks.saved.single.syncTarget, erledigen);
  });

  testWidgets('mirrored already: says it cannot move', (tester) async {
    await open(
      tester,
      task: row(source: 'caldav'),
      lists: offered,
    );

    expect(
      find.text(
        'Diese Aufgabe wird bereits mit einer Erinnerungsliste abgeglichen. '
        'Die Liste lässt sich nachträglich nicht wechseln.',
      ),
      findsOneWidget,
    );
    expect(find.text('Nur lokal speichern'), findsNothing);
  });

  testWidgets('waiting for a list no longer on offer', (tester) async {
    await open(
      tester,
      task: row(target: 'caldav:1|http://alt/'),
      lists: offered,
    );

    expect(
      find.text('Zuletzt gewählte Liste (nicht mehr verfügbar)'),
      findsOneWidget,
    );
  });

  testWidgets('without a connection no field, and the list stays', (
    tester,
  ) async {
    final tasks = await open(tester, task: row(target: erledigen), lists: null);

    expect(find.text('Erinnerungsliste'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'Geschenk kaufen');
    await save(tester);
    expect(tasks.saved.single.syncTarget, erledigen);
  });

  testWidgets('no list on offer and none chosen: no field', (tester) async {
    await open(tester, task: row());

    expect(find.text('Erinnerungsliste'), findsNothing);
  });

  testWidgets('locked by somebody else: shown, not changed', (tester) async {
    await open(
      tester,
      task: row(locked: true, by: 2, target: erledigen),
      lists: offered,
    );

    expect(find.text('Erledigen · Radicale'), findsOneWidget);
    expect(field(tester).onChanged, isNull);
  });

  testWidgets('a subtask has none', (tester) async {
    await open(tester, task: row(parent: 3), lists: offered);

    expect(find.text('Erinnerungsliste'), findsNothing);
  });
}
