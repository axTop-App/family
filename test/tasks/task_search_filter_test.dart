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
import 'package:yuvomi_mobile/core/tasks/task_filter.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/memory_session_store.dart';

const _ada = MemberRow(id: 1, displayName: 'Ada', avatarColor: '#FF2D55');
const _ben = MemberRow(id: 2, displayName: 'Ben', avatarColor: '#0A84FF');

var _nextId = 1;

TaskRow _task(
  String title, {
  String? description,
  String status = 'open',
  String priority = 'none',
  String category = 'misc',
  String? due,
  List<int> assignees = const [],
  List<String> tags = const [],
}) => TaskRow(
  id: _nextId,
  serverId: 100 + _nextId++,
  title: title,
  description: description,
  category: category,
  priority: priority,
  status: status,
  dueDate: due,
  assigneeIds: '$assignees',
  createdBy: 1,
  isRecurring: false,
  recurrenceFromCompletion: false,
  rotationPool: '[]',
  points: 0,
  visibility: 'all',
  locked: false,
  countdown: false,
  isRoutine: false,
  tags: tags.isEmpty ? '[]' : '["${tags.join('","')}"]',
  externalSource: 'local',
  pendingDelete: false,
);

class _Tasks implements TasksRepository {
  _Tasks(this.all);

  final List<TaskRow> all;

  @override
  Stream<List<TaskRow>> watchAll() => Stream.value(all);

  @override
  Stream<List<MemberRow>> watchMembers() => Stream.value(const [_ada, _ben]);

  @override
  Stream<List<TaskCategoryRow>> watchCategories() => Stream.value(const [
    TaskCategoryRow(key: 'household', sortOrder: 0),
    TaskCategoryRow(key: 'finance', sortOrder: 1),
    TaskCategoryRow(key: 'misc', sortOrder: 2),
  ]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Searching and filtering the list of tasks, as the web app's toolbar and
/// filter sheet do, on what the device holds.
void main() {
  const today = '2026-12-19';
  final tax = _task(
    'Steuer abgeben',
    priority: 'high',
    category: 'finance',
    due: '2026-12-18',
    assignees: [2],
  );
  final windows = _task(
    'Fenster putzen',
    description: 'Auch die Steuerung der Rollläden ölen',
    priority: 'low',
    category: 'household',
    due: '2026-12-19',
    assignees: [1],
    status: 'in_progress',
  );
  final gift = _task(
    'Geschenk kaufen',
    priority: 'urgent',
    due: '2026-12-24',
    assignees: [1, 2],
    tags: ['Weihnachten'],
  );
  final done = _task('Müll rausbringen', status: 'done', due: '2026-12-10');

  group('the filter', () {
    bool keeps(TaskFilter filter, TaskRow task) =>
        filter.matches(task, today: today);

    test('without anything keeps all', () {
      const filter = TaskFilter();
      expect(filter.isEmpty, isTrue);
      expect(filter.active, 0);
      expect([tax, windows, gift, done].every((t) => keeps(filter, t)), true);
    });

    test('the search looks in title, description and tags, in any case', () {
      const steuer = TaskFilter(query: ' STEUER ');
      expect(keeps(steuer, tax), isTrue);
      expect(keeps(steuer, windows), isTrue);
      expect(keeps(steuer, gift), isFalse);
      expect(keeps(const TaskFilter(query: 'weihn'), gift), isTrue);
      expect(steuer.active, 0);
      expect(steuer.isEmpty, isFalse);
    });

    test('due by today takes the overdue ones and leaves the done', () {
      const filter = TaskFilter(dueToday: true);
      expect(keeps(filter, tax), isTrue);
      expect(keeps(filter, windows), isTrue);
      expect(keeps(filter, gift), isFalse);
      expect(keeps(filter, done), isFalse);
      expect(keeps(filter, _task('Ohne Termin')), isFalse);
    });

    test('values of a group count with or, groups with and', () {
      const filter = TaskFilter(priorities: {'high', 'urgent'}, people: {2});
      expect(filter.active, 2);
      expect(keeps(filter, tax), isTrue);
      expect(keeps(filter, gift), isTrue);
      expect(keeps(filter, windows), isFalse);
      expect(
        keeps(const TaskFilter(statuses: {'in_progress'}), windows),
        isTrue,
      );
      expect(keeps(const TaskFilter(statuses: {'in_progress'}), tax), isFalse);
      expect(keeps(const TaskFilter(categories: {'finance'}), tax), isTrue);
      expect(keeps(const TaskFilter(categories: {'finance'}), gift), isFalse);
    });

    test('who set it up: one member, and counted as a group', () {
      final filter = const TaskFilter(people: {1}).withCreator(1);
      expect(filter.active, 2);
      expect(filter.people, {1});
      expect(keeps(const TaskFilter().withCreator(tax.createdBy), tax), true);
      expect(keeps(const TaskFilter().withCreator(99), tax), isFalse);
      expect(filter.withCreator(null).active, 1);
      expect(filter.copyWith(dueToday: true).creator, 1);
    });

    test('without the groups the search stays', () {
      const filter = TaskFilter(query: 'x', dueToday: true, people: {1});
      expect(filter.withoutGroups.query, 'x');
      expect(filter.withoutGroups.active, 0);
    });
  });

  group('the list', () {
    setUpAll(initializeDateFormatting);

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (context, state) => const TasksScreen()),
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
            tasksRepositoryProvider.overrideWithValue(
              _Tasks([tax, windows, gift, done]),
            ),
            householdZoneProvider.overrideWith((ref) => Stream.value(null)),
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
      await tester.pumpAndSettle();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
    }

    final search = find.byKey(const ValueKey('task search'));
    final filterButton = find.byKey(const ValueKey('task filter'));

    Future<void> chip(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(ValueKey('filter $key')));
      await tester.pumpAndSettle();
    }

    Future<void> closeSheet(WidgetTester tester) async {
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
    }

    int badge(WidgetTester tester) {
      final shown = tester.widget<Badge>(
        find.descendant(of: filterButton, matching: find.byType(Badge)),
      );
      if (!shown.isLabelVisible) return 0;
      return int.parse(
        ((shown.label! as ExcludeSemantics).child! as Text).data!,
      );
    }

    testWidgets('the search narrows the list and the cross clears it', (
      tester,
    ) async {
      await open(tester);
      expect(search, findsNothing);

      await tester.tap(find.byKey(const ValueKey('task search open')));
      await tester.pumpAndSettle();
      await tester.enterText(search, 'steuer');
      await tester.pumpAndSettle();

      expect(find.text('Steuer abgeben'), findsOneWidget);
      expect(find.text('Fenster putzen'), findsOneWidget);
      expect(find.text('Geschenk kaufen'), findsNothing);

      await tester.tap(find.byTooltip('Suche leeren'));
      await tester.pumpAndSettle();
      expect(find.text('Geschenk kaufen'), findsOneWidget);
      // An empty field closes with the cross.
      await tester.tap(find.byTooltip('Suche leeren'));
      await tester.pumpAndSettle();
      expect(search, findsNothing);
    });

    testWidgets('nothing found offers to reset', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('task search open')));
      await tester.pumpAndSettle();
      await tester.enterText(search, 'Zahnarzt');
      await tester.pumpAndSettle();

      expect(find.text('Keine Treffer'), findsOneWidget);
      expect(
        find.text('Nichts passt zu deiner Suche und den Filtern.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('task filter reset')));
      await tester.pumpAndSettle();
      expect(find.text('Steuer abgeben'), findsOneWidget);
    });

    testWidgets('priority and person narrow it, the button counts the groups', (
      tester,
    ) async {
      await open(tester);
      expect(badge(tester), 0);

      await tester.tap(filterButton);
      await tester.pumpAndSettle();
      expect(find.text('Bis heute fällig'), findsOneWidget);
      await chip(tester, 'priority high');
      await chip(tester, 'priority urgent');
      await chip(tester, 'person 2');
      await closeSheet(tester);

      expect(badge(tester), 2);
      expect(
        tester.getSemantics(filterButton),
        matchesSemantics(
          tooltip: 'Filter öffnen',
          value: '2 Filter aktiv',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
          hasSelectedState: true,
          isSelected: true,
        ),
      );
      expect(find.text('Steuer abgeben'), findsOneWidget);
      expect(find.text('Geschenk kaufen'), findsOneWidget);
      expect(find.text('Fenster putzen'), findsNothing);

      await tester.tap(filterButton);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('filter reset')));
      await tester.pumpAndSettle();
      await closeSheet(tester);
      expect(badge(tester), 0);
      expect(find.text('Fenster putzen'), findsOneWidget);
    });

    testWidgets('"Bis heute fällig" stands over the list and goes with its '
        'cross', (tester) async {
      await open(tester);
      final shown = find.byKey(const ValueKey('due today chip'));
      expect(shown, findsNothing);
      await tester.tap(filterButton);
      await tester.pumpAndSettle();
      await chip(tester, 'due today');
      await closeSheet(tester);
      expect(shown, findsOneWidget);
      expect(badge(tester), 1);

      await tester.tap(
        find.descendant(of: shown, matching: find.byIcon(Icons.clear)),
      );
      await tester.pumpAndSettle();
      expect(shown, findsNothing);
      expect(badge(tester), 0);
      expect(find.text('Geschenk kaufen'), findsOneWidget);
    });

    testWidgets('a category narrows it', (tester) async {
      await open(tester);
      await tester.tap(filterButton);
      await tester.pumpAndSettle();
      await chip(tester, 'category finance');
      await closeSheet(tester);

      expect(find.text('Steuer abgeben'), findsOneWidget);
      expect(find.text('Geschenk kaufen'), findsNothing);
    });

    testWidgets('"Erledigt" shows only the done ones, open', (tester) async {
      await open(tester);
      expect(find.text('Müll rausbringen'), findsNothing);

      await tester.tap(filterButton);
      await tester.pumpAndSettle();
      await chip(tester, 'status done');
      await closeSheet(tester);

      expect(find.text('Müll rausbringen'), findsOneWidget);
      expect(find.text('Steuer abgeben'), findsNothing);
    });
  });
}
