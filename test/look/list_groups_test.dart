import 'package:clock/clock.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/theme/app_theme.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/core/widgets/row_group.dart';
import 'package:yuvomi_mobile/features/calendar/event_tile.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_list_screen.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/router.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// Thursday, 14 January 2027, in the morning.
final _now = DateTime(2027, 1, 14, 9, 30);
const _today = '2027-01-14';
const _width = 420.0;

class _Day extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// The rows of a section share one surface: on "Heute", in the list of
/// tasks, under a day of the calendar and in a shopping list.
void main() {
  setUpAll(() => initializeDateFormatting('de'));

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.pumpAndSettle();
  }

  /// The app with what [fill] wrote to the server, already fetched; with
  /// [page], that page alone instead of the app's own pages.
  Future<GoRouter> boot(
    WidgetTester tester,
    Future<void> Function(ApiClient api) fill, {
    Future<Widget> Function(AppDatabase db)? page,
  }) async {
    tester.view
      ..physicalSize = const Size(_width, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = FakeServer()
      ..userId = 1
      ..role = 'admin'
      ..clock = (() => _now);
    final db = AppDatabase(NativeDatabase.memory());
    const modules = {
      'calendar': 'write',
      'tasks': 'write',
      'shopping': 'write',
    };
    final session = Session(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      account: const Account(
        user: SessionUser(
          id: 1,
          username: 'ada',
          displayName: 'Ada',
          avatarColor: '#D9722B',
          role: 'admin',
        ),
        modules: modules,
      ),
    );
    await tester.runAsync(() async {
      final api = ApiClient(
        server: session.server,
        credential: server.credential,
        httpClient: server.client,
      );
      await fill(api);
      final engine = SyncEngine(
        db: db,
        queue: OutboxQueue(db),
        api: api,
        clock: () => _now,
      )..readableModules = modules.keys.toSet();
      await engine.run();
    });
    final container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
        databaseProvider.overrideWithValue(db),
        httpClientFactoryProvider.overrideWithValue(() => server.client),
        reminderNotifierProvider.overrideWithValue(FakeNotifier()),
        backgroundJobsProvider.overrideWithValue(FakeJobs()),
        clockProvider.overrideWith(_Day.new),
      ],
    );
    final alone = await page?.call(db);
    final router = alone == null
        ? container.read(routerProvider)
        : GoRouter(
            routes: [GoRoute(path: '/', builder: (context, state) => alone)],
          );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: appTheme(Brightness.light),
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      container.dispose();
      await db.close();
    });
    return router;
  }

  Future<void> events(ApiClient api) async {
    for (final (title, from, until) in const [
      ('Zahnarzt', '15:30', '16:15'),
      ('Elternabend', '19:30', '21:00'),
    ]) {
      await api.post(
        '/calendar',
        body: {
          'title': title,
          'assigned_to': [1],
          'icon': 'calendar',
          'all_day': false,
          'start_datetime': '${_today}T$from',
          'end_datetime': '${_today}T$until',
        },
      );
    }
  }

  Future<void> tasks(ApiClient api) async {
    for (final (title, time) in const [
      ('Sportsachen packen', '18:00'),
      ('Biotonne rausstellen', '20:00'),
    ]) {
      await api.post(
        '/tasks',
        body: {
          'title': title,
          'category': 'household',
          'priority': 'none',
          'assigned_to': [1],
          'due_date': _today,
          'due_time': time,
        },
      );
    }
  }

  Finder groupOf(String text) =>
      find.ancestor(of: find.text(text), matching: find.byType(RowGroup));

  /// The surface itself, inside the room the group keeps around it.
  Finder surfaceOf(String text) =>
      find.descendant(of: groupOf(text), matching: find.byType(Material)).first;

  /// The piece of surface a row of a long list carries.
  Finder sliceOf(String text) =>
      find.ancestor(of: find.text(text), matching: find.byType(Material)).first;

  BorderRadius corners(WidgetTester tester, Finder slice) =>
      (tester.widget<Material>(slice).shape! as RoundedRectangleBorder)
              .borderRadius
          as BorderRadius;

  /// Two rows of one section, the upper one first: one surface without a
  /// gap, round at its ends only, a line at [indent] between them.
  void expectOneSurface(
    WidgetTester tester,
    Finder upper,
    Finder lower, {
    required double indent,
  }) {
    expect(corners(tester, upper).topLeft, const Radius.circular(18));
    expect(corners(tester, upper).bottomLeft, Radius.zero);
    expect(corners(tester, lower).topRight, Radius.zero);
    expect(corners(tester, lower).bottomRight, const Radius.circular(18));
    expect(tester.getBottomLeft(upper).dy, tester.getTopLeft(lower).dy);
    expect(tester.getTopLeft(upper).dx, 16);
    expect(tester.getTopRight(upper).dx, _width - 16);
    expect(
      find.descendant(of: upper, matching: find.byType(Divider)),
      findsNothing,
    );
    final line = find.descendant(of: lower, matching: find.byType(Divider));
    expect(tester.widget<Divider>(line).indent, indent);
  }

  testWidgets('the slices of a group join to one surface', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        home: Scaffold(
          body: ListView(
            children: rowGroupSlices([
              for (final name in const ['a', 'b', 'c'])
                ListTile(key: ValueKey(name), title: Text(name)),
            ], indent: 40),
          ),
        ),
      ),
    );
    // A row is still found by its own key, once.
    for (final name in const ['a', 'b', 'c']) {
      expect(find.byKey(ValueKey(name)), findsOneWidget);
    }
    expect(corners(tester, sliceOf('a')).topLeft, const Radius.circular(18));
    expect(corners(tester, sliceOf('a')).bottomLeft, Radius.zero);
    expect(corners(tester, sliceOf('b')), BorderRadius.zero);
    expect(corners(tester, sliceOf('c')).topLeft, Radius.zero);
    expect(corners(tester, sliceOf('c')).bottomLeft, const Radius.circular(18));
    expect(find.byType(Divider), findsNWidgets(2));
    expect(
      tester.getBottomLeft(sliceOf('a')).dy,
      tester.getTopLeft(sliceOf('b')).dy,
    );
    expect(
      tester.widget<Material>(sliceOf('a')).color,
      appTheme(Brightness.light).cardTheme.color,
    );
  });

  testWidgets('a single row is round at both ends', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        home: Scaffold(
          body: ListView(
            children: rowGroupSlices([const ListTile(title: Text('a'))]),
          ),
        ),
      ),
    );
    expect(
      corners(tester, sliceOf('a')),
      const BorderRadius.all(Radius.circular(18)),
    );
    expect(find.byType(Divider), findsNothing);
  });

  testWidgets('today: appointments and tasks each on their surface', (
    tester,
  ) async {
    await withClock(Clock.fixed(_now), () async {
      final router = await boot(tester, (api) async {
        await events(api);
        await tasks(api);
      });
      router.go('/today');
      await settle(tester);

      expect(groupOf('Zahnarzt'), findsOneWidget);
      expect(
        tester.widget(groupOf('Zahnarzt')),
        same(tester.widget(groupOf('Elternabend'))),
      );
      expect(
        tester.widget(groupOf('Sportsachen packen')),
        same(tester.widget(groupOf('Biotonne rausstellen'))),
      );
      expect(
        tester.widget(groupOf('Zahnarzt')),
        isNot(same(tester.widget(groupOf('Sportsachen packen')))),
      );
      // The surface keeps its distance from the edge of the page.
      expect(tester.getTopLeft(surfaceOf('Zahnarzt')).dx, 16);
      expect(tester.getTopRight(surfaceOf('Zahnarzt')).dx, _width - 16);
      // One line between two rows, beginning where the titles begin.
      for (final (text, indent) in const [
        ('Zahnarzt', eventTileIndent),
        ('Sportsachen packen', taskTileIndent),
      ]) {
        final line = find.descendant(
          of: groupOf(text),
          matching: find.byType(Divider),
        );
        expect(line, findsOneWidget);
        expect(tester.widget<Divider>(line).indent, indent);
        expect(tester.getTopLeft(find.text(text)).dx, 16 + indent);
      }
    });
  });

  testWidgets('tasks: a section is one surface, built row by row', (
    tester,
  ) async {
    await withClock(Clock.fixed(_now), () async {
      final router = await boot(tester, tasks);
      router.go('/tasks');
      await settle(tester);

      expectOneSurface(
        tester,
        sliceOf('Sportsachen packen'),
        sliceOf('Biotonne rausstellen'),
        indent: taskTileIndent,
      );
      expect(
        tester.getTopLeft(find.text('Biotonne rausstellen')).dx,
        16 + taskTileIndent,
      );
    });
  });

  testWidgets('calendar: what a day holds is on one surface', (tester) async {
    await withClock(Clock.fixed(_now), () async {
      final router = await boot(tester, (api) async {
        await events(api);
        await tasks(api);
      });
      router.go('/calendar');
      await settle(tester);

      expect(groupOf('Zahnarzt'), findsOneWidget);
      expect(
        tester.widget(groupOf('Zahnarzt')),
        same(tester.widget(groupOf('Elternabend'))),
      );
      // The day's tasks stand with its appointments.
      expect(
        tester.widget(groupOf('Sportsachen packen')),
        same(tester.widget(groupOf('Zahnarzt'))),
      );
      expect(tester.getTopLeft(surfaceOf('Zahnarzt')).dx, 16);
      expect(
        find.descendant(
          of: groupOf('Zahnarzt'),
          matching: find.byType(Divider),
        ),
        findsNWidgets(3),
      );
    });
  });

  testWidgets('shopping: the items of a category are one surface', (
    tester,
  ) async {
    await boot(
      tester,
      (api) async {
        final list = await api.post('/shopping', body: {'name': 'Woche'});
        final id = (list as Map)['data']['id'];
        for (final name in const ['Äpfel', 'Möhren']) {
          await api.post(
            '/shopping/$id/items',
            body: {'name': name, 'category': 'Obst & Gemüse'},
          );
        }
      },
      page: (db) async {
        final list = await tester.runAsync(
          () => db.select(db.shoppingLists).getSingle(),
        );
        return ShoppingListScreen(listId: list!.id);
      },
    );
    await settle(tester);

    expectOneSurface(tester, sliceOf('Äpfel'), sliceOf('Möhren'), indent: 72);
    expect(tester.getTopLeft(find.text('Möhren')).dx, 16 + 72);
    // A row is still wiped away on its own.
    expect(find.byType(Dismissible), findsNWidgets(2));
  });
}
