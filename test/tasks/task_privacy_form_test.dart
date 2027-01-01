import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/own_defaults.dart';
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

/// Who sees a task and whether it is locked, in the form of a task.
void main() {
  setUpAll(initializeDateFormatting);

  TaskRow row({
    String visibility = 'all',
    bool locked = false,
    int by = 1,
    int? parent,
    String assignees = '[]',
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
    isRecurring: false,
    recurrenceFromCompletion: false,
    rotationPool: '[]',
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

  final visibilityField = find.byWidgetPredicate(
    (w) => w is DropdownButtonFormField<String>,
  );
  DropdownButtonFormField<String> shownVisibility(WidgetTester tester) => tester
      .widgetList<DropdownButtonFormField<String>>(visibilityField)
      .firstWhere((w) => TaskVisibility.values.contains(w.initialValue));
  SwitchListTile lock(WidgetTester tester) => tester.widget<SwitchListTile>(
    find.widgetWithText(SwitchListTile, 'Bearbeiten sperren'),
  );

  Future<void> choose(WidgetTester tester, String label) async {
    await tester.tap(find.text('Alle Familienmitglieder').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  const nobody = 'Ohne Zuweisung sieht diesen Eintrag nur du.';
  const othersLeftOut =
      'Diesen Eintrag sieht nur, wer ihn angelegt hat, die anderen '
      'Zugewiesenen nicht. Wähle „Nur Zugewiesene“, wenn sie ihn sehen '
      'sollen.';

  group('a new task', () {
    testWidgets('starts visible to all and unlocked without defaults', (
      tester,
    ) async {
      await open(tester);

      expect(find.text('Sichtbarkeit'), findsOneWidget);
      expect(
        find.text('Legt fest, wer diesen Eintrag in Yuvomi sieht.'),
        findsOneWidget,
      );
      expect(shownVisibility(tester).initialValue, 'all');
      expect(lock(tester).value, isFalse);
      expect(find.text(nobody), findsNothing);
    });

    testWidgets('starts with the own defaults and warns that nobody '
        'is assigned', (tester) async {
      await open(
        tester,
        kept: {taskVisibilityKey: 'assignees', taskLockedKey: '1'},
      );

      expect(shownVisibility(tester).initialValue, 'assignees');
      expect(find.text('Nur Zugewiesene'), findsOneWidget);
      expect(lock(tester).value, isTrue);
      expect(find.text(nobody), findsOneWidget);

      // Assigning somebody takes the warning away.
      await tester.tap(find.widgetWithText(FilterChip, 'Ben'));
      await tester.pumpAndSettle();
      expect(find.text(nobody), findsNothing);
    });

    testWidgets('saves what the person chose', (tester) async {
      final tasks = await open(tester);

      await tester.enterText(find.byType(TextField).first, 'Geschenk');
      await choose(tester, 'Nur ich');
      await tester.tap(find.text('Bearbeiten sperren'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(tasks.created.single.visibility, 'private');
      expect(tasks.created.single.locked, isTrue);
    });

    testWidgets('only me with somebody else assigned warns', (tester) async {
      await open(tester);

      await choose(tester, 'Nur ich');
      // Assigning oneself hides it from nobody.
      await tester.tap(find.widgetWithText(FilterChip, 'Ada'));
      await tester.pumpAndSettle();
      expect(find.text(othersLeftOut), findsNothing);

      await tester.tap(find.widgetWithText(FilterChip, 'Ben'));
      await tester.pumpAndSettle();
      expect(find.text(othersLeftOut), findsOneWidget);
    });
  });

  group('a task that exists', () {
    testWidgets('shows what it has and saves a change', (tester) async {
      final tasks = await open(tester, task: row(visibility: 'private'));

      expect(shownVisibility(tester).initialValue, 'private');
      await tester.tap(find.text('Nur ich').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nur Zugewiesene').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(tasks.saved.single.visibility, 'assignees');
      expect(tasks.saved.single.locked, isFalse);
    });

    testWidgets('locked by somebody else: neither can be changed', (
      tester,
    ) async {
      await open(tester, task: row(locked: true, by: 2));

      expect(
        find.text(
          'Diese Aufgabe ist gesperrt. Du kannst sie abhaken und kommentieren.',
        ),
        findsOneWidget,
      );
      expect(shownVisibility(tester).onChanged, isNull);
      expect(lock(tester).value, isTrue);
      expect(lock(tester).onChanged, isNull);
    });

    testWidgets('locked by oneself: both can be changed', (tester) async {
      await open(tester, task: row(locked: true));

      expect(shownVisibility(tester).onChanged, isNotNull);
      expect(lock(tester).onChanged, isNotNull);
    });

    testWidgets('a subtask has neither', (tester) async {
      await open(tester, task: row(parent: 3));

      expect(find.text('Sichtbarkeit'), findsNothing);
      expect(find.text('Bearbeiten sperren'), findsNothing);
    });
  });

  testWidgets('in English', (tester) async {
    await open(tester, locale: 'en');

    expect(find.text('Visibility'), findsOneWidget);
    expect(find.text('All family members'), findsOneWidget);
    expect(find.text('Lock editing'), findsOneWidget);
  });

  group('the list', () {
    Future<void> tile(WidgetTester tester, TaskRow task) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            taskCreatorShownProvider.overrideWith((ref) => Stream.value(false)),
          ],
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: TaskTile(
                task: task,
                subtasks: const [],
                members: const {1: _ada, 2: _ben},
                canWrite: true,
                today: '2026-12-12',
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('marks a private and locked task as the web app does', (
      tester,
    ) async {
      await tile(tester, row(visibility: 'private', locked: true));

      expect(find.text('Nur ich'), findsOneWidget);
      expect(find.text('Gesperrt'), findsOneWidget);
    });

    testWidgets('marks a task for the assignees only', (tester) async {
      await tile(tester, row(visibility: 'assignees'));

      expect(find.text('Nur Zugewiesene'), findsOneWidget);
      expect(find.text('Gesperrt'), findsNothing);
    });

    testWidgets('says nothing for a task all see', (tester) async {
      await tile(tester, row());

      expect(find.text('Alle Familienmitglieder'), findsNothing);
      expect(find.text('Gesperrt'), findsNothing);
    });
  });
}
