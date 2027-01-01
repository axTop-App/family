import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/waste/waste_held.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_held.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart'
    show calendarWindowKey;
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_layers.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_person_filter.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/events.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = () {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, 12);
}();

/// The day [ahead] days after today, `YYYY-MM-DD`.
String _day(int ahead) => dayOfClock(_now.add(Duration(days: ahead)));

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

TaskRow _task(
  int id,
  String title, {
  String? due,
  String? time,
  String status = 'open',
  String priority = 'none',
  int? parent,
  List<int> people = const [],
}) => TaskRow(
  id: id,
  serverId: id,
  parentId: parent,
  title: title,
  category: 'misc',
  priority: priority,
  status: status,
  dueDate: due,
  dueTime: time,
  assigneeIds: jsonEncode(people),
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

void main() {
  group('the choice', () {
    final tasks = [
      _task(1, 'Steuer abgeben', due: '2026-12-10', time: '14:30'),
      _task(2, 'Erledigt', due: '2026-12-10', status: 'done'),
      _task(3, 'Ohne Datum'),
      _task(4, 'Teilaufgabe', due: '2026-12-10', parent: 1),
      _task(5, 'Blumen gießen', due: '2026-12-10'),
      _task(6, 'Angefangen', due: '2026-12-11', status: 'in_progress'),
      _task(7, 'Anrufen', due: '2026-12-10', time: '09:00'),
    ];

    test('open tasks of the top level with a due date, without a time '
        'first, then by time', () {
      expect(
        [for (final t in calendarTasks(tasks)) t.title],
        ['Angefangen', 'Blumen gießen', 'Anrufen', 'Steuer abgeben'],
      );
    });

    test('by the day they are due', () {
      final days = layerDays(
        schedule: ScheduleHeld(const []),
        waste: WasteHeld(const []),
        tasks: tasks,
      );
      expect(days.keys, {'2026-12-10', '2026-12-11'});
      expect(
        [for (final t in days['2026-12-10']!.tasks) t.title],
        ['Blumen gießen', 'Anrufen', 'Steuer abgeben'],
      );
      expect(days['2026-12-11']!.isEmpty, isFalse);
    });

    test('stand between the appointments by time: without one last, at the '
        'same time the appointment first', () {
      List<String> order(String day, List<(String, String, String?)> events) =>
          dayEntries(
            events: eventsOn(
              day,
              placeEvents([
                for (final (title, start, end) in events)
                  event(title, start, end: end, allDay: start.length == 10),
              ]),
            ),
            tasks: calendarTasks([
              for (final t in tasks)
                if (t.dueDate == day) t,
              _task(8, 'Um Mitternacht', due: day, time: '00:00'),
            ]),
            day: day,
            event: (e) => e.event.title,
            task: (t) => t.title,
          );
      expect(
        order('2026-12-10', [
          ('Sitzung', '2026-12-10T14:30', null),
          ('Frühstück', '2026-12-10T08:00', null),
          ('Nacht', '2026-12-09T22:00', '2026-12-10T06:00'),
          ('Ferien', '2026-12-10', null),
        ]),
        [
          'Ferien',
          'Nacht',
          'Um Mitternacht',
          'Frühstück',
          'Anrufen',
          'Sitzung',
          'Steuer abgeben',
          'Blumen gießen',
        ],
      );
    });

    test('the people filter holds for tasks', () {
      final day = LayerDay(
        tasks: [
          _task(1, 'Von Ben', due: '2026-12-10', people: [2]),
          _task(2, 'Von niemandem', due: '2026-12-10'),
          _task(3, 'Von beiden', due: '2026-12-10', people: [1, 2]),
        ],
      );
      List<String> shown(CalendarPersonFilter filter, {int? me = 1}) => [
        for (final t
            in day.visible(const CalendarLayers(), filter, me: me).tasks)
          t.title,
      ];
      expect(shown(const CalendarPersonFilter()), hasLength(3));
      expect(shown(const CalendarPersonFilter(mine: true)), ['Von beiden']);
      expect(shown(const CalendarPersonFilter(people: {1})), ['Von beiden']);
      expect(shown(const CalendarPersonFilter(people: {1}, unassigned: true)), [
        'Von niemandem',
        'Von beiden',
      ]);
      // Tasks have no layer: switching every layer off leaves them.
      expect(
        day
            .visible(
              const CalendarLayers(schedule: false, waste: false),
              const CalendarPersonFilter(),
              me: 1,
            )
            .tasks,
        hasLength(3),
      );
    });
  });

  group('the page', () {
    late FakeServer server;
    late AppDatabase db;
    late ApiClient api;

    setUp(() {
      server = FakeServer()..clock = () => _now.toUtc();
      db = AppDatabase(NativeDatabase.memory());
      api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      );
      server.addEvent('Elternabend', '${_day(1)}T19:00');
      // The page starts a sync, so the server holds the tasks as well.
      for (final (title, due, time, status, priority, assignee) in [
        ('Steuer abgeben', _day(1), '14:30', 'open', 'high', 2),
        ('Blumen gießen', _day(1), null, 'open', 'none', null),
        ('Schon erledigt', _day(1), null, 'done', 'none', null),
        ('Nur eine Aufgabe', _day(3), null, 'open', 'none', null),
      ]) {
        final id = server.addTask(title, status: status, assignee: assignee);
        server.tasks[id]!
          ..['due_date'] = due
          ..['due_time'] = time
          ..['priority'] = priority;
      }
    });

    /// The number the device gave the task with [title].
    Future<int> local(WidgetTester tester, String title) async {
      final row = await tester.runAsync(
        () => (db.select(
          db.tasks,
        )..where((t) => t.title.equals(title))).getSingle(),
      );
      return row!.id;
    }

    tearDown(() => db.close());

    Future<void> pump(
      WidgetTester tester, {
      Map<String, String> modules = const {'calendar': 'read', 'tasks': 'read'},
      double width = 1080,
    }) async {
      tester.view.physicalSize = Size(width, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        // The month is not kept, so the page reads it from the server.
        await db.writeMeta(calendarWindowKey, '2030-01-01..2030-12-31');
        for (final (id, name) in [(1, 'Ada'), (2, 'Ben')]) {
          await db
              .into(db.members)
              .insertOnConflictUpdate(
                MembersCompanion.insert(
                  id: Value(id),
                  displayName: name,
                  avatarColor: '#0A84FF',
                ),
              );
        }
        for (final task in server.tasks.values) {
          await db
              .into(db.tasks)
              .insert(
                TasksCompanion.insert(
                  serverId: Value(task['id'] as int),
                  title: task['title'] as String,
                  status: Value(task['status'] as String),
                  priority: Value(task['priority'] as String),
                  dueDate: Value(task['due_date'] as String?),
                  dueTime: Value(task['due_time'] as String?),
                  assigneeIds: Value(
                    jsonEncode([
                      for (final user in task['assigned_users'] as List)
                        (user as Map)['id'],
                    ]),
                  ),
                ),
              );
        }
      });
      final router = GoRouter(
        initialLocation: '/calendar?day=${_day(1)}',
        routes: [
          GoRoute(
            path: '/calendar',
            builder: (context, state) =>
                CalendarScreen(day: state.uri.queryParameters['day']),
          ),
          GoRoute(
            path: '/tasks/:id',
            builder: (context, state) =>
                Text('Aufgabenseite ${state.pathParameters['id']}'),
          ),
        ],
      );
      addTearDown(router.dispose);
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
          modules: modules,
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
            apiClientProvider.overrideWithValue(api),
            clockProvider.overrideWith(_FixedClock.new),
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
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      await settle(tester);
    }

    Future<void> tap(WidgetTester tester, String key) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(key)));
      await settle(tester);
    }

    Future<void> close(WidgetTester tester) async {
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);
    }

    testWidgets('the month marks the day and lists the open tasks under '
        'it; a tap opens the task', (tester) async {
      await pump(tester);
      expect(find.byKey(ValueKey('task mark ${_day(1)}')), findsOneWidget);
      expect(find.byKey(ValueKey('task mark ${_day(3)}')), findsOneWidget);
      expect(find.byKey(ValueKey('task mark ${_day(2)}')), findsNothing);
      expect(find.text('Steuer abgeben'), findsOneWidget);
      expect(find.text('Aufgabe · 14:30 · Priorität: Hoch'), findsOneWidget);
      expect(find.text('Blumen gießen'), findsOneWidget);
      expect(find.text('Aufgabe'), findsOneWidget);
      expect(find.text('Schon erledigt'), findsNothing);
      expect(find.text('Elternabend'), findsOneWidget);
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(top('Steuer abgeben'), lessThan(top('Elternabend')));
      expect(top('Elternabend'), lessThan(top('Blumen gießen')));
      // The cell names what is due.
      expect(
        find.bySemanticsLabel(RegExp('2 Aufgaben fällig, 1 Termin')),
        findsOneWidget,
      );

      final id = await local(tester, 'Steuer abgeben');
      await tester.tap(find.text('Steuer abgeben'));
      await settle(tester);
      expect(find.text('Aufgabenseite $id'), findsOneWidget);
    });

    testWidgets('the people filter holds for tasks', (tester) async {
      await pump(tester);
      await tap(tester, 'calendar filter');
      await tap(tester, 'calendar person 1');
      await close(tester);
      expect(find.text('Steuer abgeben'), findsNothing);
      expect(find.text('Blumen gießen'), findsNothing);

      await tap(tester, 'calendar filter');
      await tap(tester, 'calendar person none');
      await close(tester);
      expect(find.text('Steuer abgeben'), findsNothing);
      expect(find.text('Blumen gießen'), findsOneWidget);
    });

    testWidgets('the list gives a day with only a task its section', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.byTooltip('Liste'));
      await settle(tester);
      expect(find.text('Nur eine Aufgabe'), findsOneWidget);
      expect(find.text('Steuer abgeben'), findsOneWidget);
      expect(find.text('Schon erledigt'), findsNothing);
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(top('Steuer abgeben'), lessThan(top('Elternabend')));
      expect(top('Elternabend'), lessThan(top('Blumen gießen')));
    });

    testWidgets('the week shows a task with the whole-day entries; a tap '
        'opens it', (tester) async {
      // A tablet's width, so the days of the week have room.
      await pump(tester, width: 2400);
      await tester.tap(find.byTooltip('Tag'));
      await settle(tester);
      final id = await local(tester, 'Steuer abgeben');
      final chip = find.byKey(ValueKey('grid task $id ${_day(1)}'));
      expect(chip, findsOneWidget);
      expect(find.text('Steuer abgeben · 14:30'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          'Aufgabe: Steuer abgeben, Priorität: Hoch, 14:30',
        ),
        findsOneWidget,
      );
      await tester.tap(chip);
      await settle(tester);
      expect(find.text('Aufgabenseite $id'), findsOneWidget);
    });

    testWidgets('an account that may not read tasks sees none', (tester) async {
      await pump(tester, modules: const {'calendar': 'read'});
      expect(find.text('Elternabend'), findsOneWidget);
      expect(find.text('Steuer abgeben'), findsNothing);
      expect(find.byKey(ValueKey('task mark ${_day(1)}')), findsNothing);
    });
  });
}

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}
