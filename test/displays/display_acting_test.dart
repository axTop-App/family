import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/own_account.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/displays/display_people.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/reminders_controller.dart';
import 'package:yuvomi_mobile/features/rewards/redeem_sheet.dart';
import 'package:yuvomi_mobile/features/tasks/task_reminder.dart';
import 'package:yuvomi_mobile/features/tasks/task_screen.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

const _ada = MemberRow(id: 1, displayName: 'Ada', avatarColor: '#FF2D55');
const _ben = MemberRow(id: 2, displayName: 'Ben', avatarColor: '#0A84FF');
const _clara = MemberRow(id: 3, displayName: 'Clara', avatarColor: '#34C759');

class _Tasks implements TasksRepository {
  _Tasks(this.task);

  final TaskRow task;
  final statuses = <(String, int?)>[];

  @override
  Stream<TaskRow?> watchTask(int id) => Stream.value(task);

  @override
  Stream<List<TaskRow>> watchSubtasks(int id) => Stream.value(const []);

  @override
  Stream<TaskReminderState> watchReminder(int id) =>
      Stream.value(const TaskReminderState(known: true));

  @override
  Stream<List<MemberRow>> watchMembers() =>
      Stream.value(const [_ada, _ben, _clara]);

  @override
  Stream<List<TaskCategoryRow>> watchCategories() => Stream.value(const []);

  @override
  Future<void> setStatus(int taskId, String status, {int? doneBy}) async =>
      statuses.add((status, doneBy));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

TaskRow _row({String status = 'open'}) => TaskRow(
  id: 7,
  serverId: 70,
  title: 'Geschenk kaufen',
  category: 'misc',
  priority: 'none',
  status: status,
  assigneeIds: '[]',
  createdBy: 1,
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

Session _display(String credential) => Session(
  server: Uri.parse('https://yuvomi.test'),
  credential: credential,
  display: true,
  account: const Account(
    user: SessionUser(
      id: 9,
      username: 'display-9',
      displayName: 'Küche',
      avatarColor: '#007AFF',
    ),
    modules: {'tasks': 'read', 'calendar': 'read', 'rewards': 'read'},
  ),
);

/// What a wall display does for a person: tick a task off and redeem.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;
  late String credential;

  setUp(() async {
    server = FakeServer()..displayCodes.add('37NHJ9RNX3');
    db = AppDatabase(NativeDatabase.memory());
    credential = await pairDisplay(
      Uri.parse('https://yuvomi.test'),
      code: '37NHJ9RNX3',
      httpClient: server.client,
    );
  });

  Future<void> pump(
    WidgetTester tester,
    Widget Function() page, {
    TasksRepository? tasks,
    DisplayPeople people = const DisplayPeople(tickOff: {1, 2}, redeem: {1, 2}),
  }) async {
    tester.view
      ..physicalSize = const Size(1080, 3000)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: Text('Start')),
        ),
        GoRoute(path: '/page', builder: (context, state) => page()),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            MemorySessionStore(_display(credential)),
          ),
          databaseProvider.overrideWithValue(db),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
          accountSyncProvider.overrideWithValue(() {}),
          if (tasks != null) tasksRepositoryProvider.overrideWithValue(tasks),
          householdZoneProvider.overrideWith((ref) => Stream.value(null)),
          reminderStatusProvider.overrideWith(
            (ref) async => ReminderStatus.off,
          ),
          displayPeopleProvider.overrideWithValue(people),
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
      await db.close();
    });
  }

  Widget tile(TaskRow task) => Scaffold(
    body: TaskTile(
      task: task,
      subtasks: const [],
      members: {
        for (final m in const [_ada, _ben, _clara]) m.id: m,
      },
      canWrite: false,
      today: '2026-12-20',
    ),
  );

  final sheet = find.byType(BottomSheet);

  group('ticking off', () {
    testWidgets('a tap on the person button asks who did it, from those '
        'who may, and ticks it off for them without a way back', (
      tester,
    ) async {
      final tasks = _Tasks(_row());
      await pump(tester, () => tile(tasks.task), tasks: tasks);
      expect(find.byIcon(Icons.radio_button_unchecked), findsNothing);

      await tester.tap(find.byKey(const ValueKey('task display done 7')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: sheet,
          matching: find.text('Wer hat „Geschenk kaufen“ erledigt?'),
        ),
        findsOneWidget,
      );
      expect(find.descendant(of: sheet, matching: find.text('Ada')), findsOne);
      expect(
        find.descendant(of: sheet, matching: find.text('Clara')),
        findsNothing,
      );
      await tester.tap(find.descendant(of: sheet, matching: find.text('Ben')));
      await tester.pumpAndSettle();

      expect(tasks.statuses, [('done', 2)]);
      expect(find.text('Erledigt von Ben.'), findsOneWidget);
      expect(find.text('Rückgängig'), findsNothing);
    });

    testWidgets('a task that is done stays done', (tester) async {
      final tasks = _Tasks(_row(status: 'done'));
      await pump(tester, () => tile(tasks.task), tasks: tasks);
      await tester.tap(find.byKey(const ValueKey('task display done 7')));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(tasks.statuses, isEmpty);
    });

    testWidgets('nobody who may: nothing to tick', (tester) async {
      final tasks = _Tasks(_row());
      await pump(
        tester,
        () => tile(tasks.task),
        tasks: tasks,
        people: const DisplayPeople(),
      );
      await tester.tap(find.byKey(const ValueKey('task display done 7')));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
    });

    testWidgets('the page of the task offers it, without the status', (
      tester,
    ) async {
      final tasks = _Tasks(_row());
      await pump(tester, () => const TaskScreen(taskId: 7), tasks: tasks);
      expect(find.byType(SegmentedButton<String>), findsNothing);
      expect(find.text('Du hast hier nur Leserechte.'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('task display done')));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: sheet, matching: find.text('Ada')));
      await tester.pumpAndSettle();
      expect(tasks.statuses, [('done', 1)]);
    });
  });

  group('redeeming', () {
    late int cinema;

    setUp(() async {
      cinema = server.addReward('Kinoabend', 20);
      for (final (index, (id, name, balance)) in const [
        (1, 'Ada', 30),
        (2, 'Ben', 45),
        (3, 'Clara', 50),
      ].indexed) {
        if (id != 3) {
          server
            ..setParticipant(id, true)
            ..addBonus(id, balance);
        }
        await db
            .into(db.rewardStandings)
            .insert(
              RewardStandingRow(
                userId: id,
                name: name,
                color: '#0A84FF',
                balance: balance,
                position: index,
              ),
            );
      }
    });

    testWidgets('the display chooses among those who may and sends a '
        'request with its own credential', (tester) async {
      var key = 0;
      await pump(
        tester,
        () => Scaffold(
          body: RedeemSheet(
            item: RewardItemRow(
              id: cinema,
              name: 'Kinoabend',
              cost: 20,
              position: 0,
            ),
            newKey: () => 'key-${++key}',
          ),
        ),
      );
      expect(find.text('Ada · 30 Punkte'), findsOneWidget);
      await tester.tap(find.byType(DropdownMenu<int>));
      await tester.pumpAndSettle();
      expect(find.text('Clara · 50 Punkte'), findsNothing);
      await tester.tap(find.text('Ben · 45 Punkte').last);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Anfrage senden'));
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pumpAndSettle();

      final filed = server.redemptions.values.single;
      expect(filed['user_id'], 2);
      expect(server.bodies['POST /rewards/redemptions']!['user_id'], 2);
      expect(
        server.headers['POST /rewards/redemptions']!['Cookie'],
        contains('yuvomi.display=$credential'),
      );
      expect(
        find.text('Anfrage für Ben gestellt. Sie wartet auf Zustimmung.'),
        findsOneWidget,
      );
      expect(await db.readMeta('rewards_due'), isNotNull);
    });
  });
}
