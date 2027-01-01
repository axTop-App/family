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
import 'package:yuvomi_mobile/core/tasks/task_archive.dart';
import 'package:yuvomi_mobile/core/tasks/task_documents.dart';
import 'package:yuvomi_mobile/core/comments/comments.dart';
import 'package:yuvomi_mobile/core/tasks/task_history.dart';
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

/// The archive in the menu of a task, and "Last done" of a series.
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
    bool recurring = false,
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
    isRecurring: recurring,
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
    _Archive? archive,
    Future<List<TaskCompletion>> Function()? series,
    String access = 'write',
    String? documents,
    List<TaskDocument> linked = const [],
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
        GoRoute(
          path: '/more/documents/:id',
          builder: (context, state) =>
              Text('Dokument ${state.pathParameters['id']}'),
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
        modules: {'tasks': access, 'documents': ?documents},
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
          databaseProvider.overrideWithValue(db),
          tasksRepositoryProvider.overrideWithValue(tasks),
          taskCommentsProvider.overrideWithValue(_Comments()),
          taskArchiveProvider.overrideWithValue(archive ?? _Archive()),
          taskDocumentsProvider.overrideWith((ref, serverId) async => linked),
          taskSeriesHistoryProvider.overrideWith(
            (ref, serverId) => (series ?? () async => const [])(),
          ),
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

  Future<void> menu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Mehr'));
    await tester.pumpAndSettle();
  }

  group('documents', () {
    const bill = TaskDocument(
      id: 5,
      name: 'Rechnung Heizung',
      mimeType: 'application/pdf',
      fileSize: 2048,
    );

    testWidgets('stand on the task and open', (tester) async {
      await open(tester, task: row(), documents: 'read', linked: [bill]);

      expect(find.text('Dokumente'), findsOneWidget);
      expect(find.text('Rechnung Heizung'), findsOneWidget);
      expect(find.text('Dokument anhängen'), findsOneWidget);

      await tester.tap(find.text('Rechnung Heizung'));
      await tester.pumpAndSettle();
      expect(find.text('Dokument 5'), findsOneWidget);
    });

    testWidgets('are not there without the right to read documents', (
      tester,
    ) async {
      await open(tester, task: row(), linked: [bill]);

      expect(find.text('Rechnung Heizung'), findsNothing);
      expect(find.text('Dokument anhängen'), findsNothing);
    });

    testWidgets('of somebody else locked task are only shown', (tester) async {
      await open(
        tester,
        task: row(locked: true, by: 2),
        documents: 'write',
        linked: [bill],
      );

      expect(find.text('Rechnung Heizung'), findsOneWidget);
      expect(find.text('Dokument anhängen'), findsNothing);
      expect(find.byTooltip('Rechnung Heizung entfernen'), findsNothing);
    });
  });

  testWidgets('archiving from the menu closes the task', (tester) async {
    final archive = _Archive();
    await open(tester, task: row(), archive: archive);

    await menu(tester);
    await tester.tap(find.text('Aufgabe archivieren'));
    await tester.pumpAndSettle();

    expect(archive.archivedIds, [70]);
    expect(find.text('Aufgabe archiviert.'), findsOneWidget);
    expect(find.text('Aufgaben'), findsOneWidget);
  });

  testWidgets('without a connection the task stays open', (tester) async {
    final archive = _Archive()
      ..refusal = const TaskArchiveException(TaskArchiveFailure.offline);
    await open(tester, task: row(), archive: archive);

    await menu(tester);
    await tester.tap(find.text('Aufgabe archivieren'));
    await tester.pumpAndSettle();

    expect(
      find.text('Das geht nur mit Verbindung zum Server.'),
      findsOneWidget,
    );
    expect(find.text('Speichern'), findsOneWidget);
  });

  testWidgets('a subtask has no archive in its menu', (tester) async {
    await open(tester, task: row(parent: 3));

    await menu(tester);
    expect(find.text('Aufgabe archivieren'), findsNothing);
    expect(find.text('Aufgabe löschen'), findsOneWidget);
  });

  testWidgets('locked by somebody else: no menu', (tester) async {
    await open(tester, task: row(locked: true, by: 2));

    expect(find.byTooltip('Mehr'), findsNothing);
  });

  testWidgets('a series shows when it was last done', (tester) async {
    final now = DateTime.now();
    await open(
      tester,
      task: row(recurring: true),
      series: () async => [
        TaskCompletion(
          id: 2,
          taskId: 70,
          title: 'Geschenk',
          completedAt: now,
          personId: 2,
          personName: 'Ben',
          userId: 1,
          userName: 'Ada',
          doneById: 2,
        ),
        TaskCompletion(
          id: 1,
          taskId: 69,
          title: 'Geschenk',
          completedAt: now.subtract(const Duration(days: 1)),
          source: 'caldav',
        ),
      ],
    );

    expect(find.text('Zuletzt erledigt'), findsOneWidget);
    expect(
      find.textContaining(RegExp(r'^Heute, .+ · Ben · abgehakt von Ada$')),
      findsOneWidget,
    );
    expect(
      find.textContaining(RegExp(r'^Gestern, .+ · Per Synchronisierung$')),
      findsOneWidget,
    );
  });

  testWidgets('a series never done says so', (tester) async {
    await open(tester, task: row(recurring: true));

    expect(find.text('Noch nie erledigt'), findsOneWidget);
  });

  testWidgets('a series without a connection says so', (tester) async {
    await open(
      tester,
      task: row(recurring: true),
      series: () async =>
          throw const TaskHistoryException(TaskHistoryFailure.offline),
    );

    expect(find.text('Konnte nicht geladen werden'), findsOneWidget);
  });

  testWidgets('a one-off task has no last done', (tester) async {
    await open(tester, task: row());

    expect(find.text('Zuletzt erledigt'), findsNothing);
  });

  testWidgets('the list leads to the history and the archive', (tester) async {
    await open(tester, list: true);

    await menu(tester);
    expect(find.text('Verlauf'), findsOneWidget);
    expect(find.text('Archiviert'), findsOneWidget);
    expect(find.text('Tags verwalten'), findsOneWidget);
    expect(find.text('Kategorien verwalten'), findsOneWidget);
  });

  testWidgets('who may only read manages no tags', (tester) async {
    await open(tester, list: true, access: 'read');

    await menu(tester);
    expect(find.text('Verlauf'), findsOneWidget);
    expect(find.text('Tags verwalten'), findsNothing);
    expect(find.text('Kategorien verwalten'), findsNothing);
  });
}

class _Archive implements TaskArchive {
  final archivedIds = <int>[];
  TaskArchiveException? refusal;

  @override
  Future<void> archive(int serverId) async {
    if (refusal case final refused?) throw refused;
    archivedIds.add(serverId);
  }

  @override
  Future<void> restore(int serverId) async {}

  @override
  Future<List<ArchivedTask>> archived() async => const [];
}
