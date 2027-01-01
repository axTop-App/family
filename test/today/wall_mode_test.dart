import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/displays/keep_screen_on.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/core/today/day_notes.dart';
import 'package:yuvomi_mobile/core/today/wall_mode.dart';
import 'package:yuvomi_mobile/core/screensaver/screensaver.dart';
import 'package:yuvomi_mobile/core/today/wall_timer.dart';
import 'package:yuvomi_mobile/features/screensaver/screensaver_host.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_providers.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart';
import 'package:yuvomi_mobile/features/today/today_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/router.dart' show HomeShell;

import '../support/events.dart';
import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

var _clock = DateTime(2026, 12, 20, 15, 30);
var _timerNow = DateTime(2026, 12, 20, 15, 30, 10);

/// As the web app writes it: with a space that does not break.
String _min(int m) => '$m\u00a0Min';

class _Clock extends ClockNotifier {
  @override
  DateTime build() => _clock;
}

TaskRow _task(int id, String title, String due, List<int> assignees) => TaskRow(
  id: id,
  title: title,
  category: 'misc',
  priority: 'none',
  status: 'open',
  dueDate: due,
  assigneeIds: jsonEncode(assignees),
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

const _members = [
  MemberRow(id: 1, displayName: 'Ada Lovelace', avatarColor: '#FF2D55'),
  MemberRow(id: 2, displayName: 'Ben', avatarColor: '#0A84FF'),
];

Session _session({bool display = false}) => Session(
  server: Uri.parse('https://yuvomi.test'),
  credential: 'device',
  display: display,
  account: const Account(
    user: SessionUser(
      id: 2,
      username: 'ben',
      displayName: 'Ben',
      avatarColor: '#0A84FF',
    ),
    modules: {'calendar': 'read', 'tasks': 'write', 'shopping': 'read'},
  ),
);

/// The wall mode of "Today": in and out, the bar, the screen, the night.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;
  late MemorySessionStore store;
  late List<bool> screen;
  late List<bool> bars;
  late int chimes;

  setUp(() {
    _clock = DateTime(2026, 12, 20, 15, 30);
    _timerNow = DateTime(2026, 12, 20, 15, 30, 10);
    chimes = 0;
    server = FakeServer()..userId = 2;
    db = AppDatabase(NativeDatabase.memory());
    store = MemorySessionStore(_session());
    screen = [];
    bars = [];
  });

  List<Override> overrides() => [
    sessionStoreProvider.overrideWithValue(store),
    databaseProvider.overrideWithValue(db),
    httpClientFactoryProvider.overrideWithValue(() => server.client),
    reminderNotifierProvider.overrideWithValue(FakeNotifier()),
    backgroundJobsProvider.overrideWithValue(FakeJobs()),
    clockProvider.overrideWith(_Clock.new),
    screenKeeperProvider.overrideWithValue((on) async => screen.add(on)),
    systemBarsProvider.overrideWithValue((hidden) async => bars.add(hidden)),
    timerNowProvider.overrideWithValue(() => _timerNow),
    chimeProvider.overrideWithValue(() async => chimes++),
    placedEventsProvider.overrideWithValue(
      placeEvents([
        event('Weihnachtsmarkt', '2026-12-20T16:00', end: '2026-12-20T19:00'),
      ]),
    ),
    membersProvider.overrideWith((ref) => Stream.value(_members)),
    allTasksProvider.overrideWith(
      (ref) => Stream.value([
        _task(1, 'Geschenk kaufen', '2026-12-20', [2]),
        _task(2, 'Rechnung prüfen', '2026-12-17', [1]),
      ]),
    ),
    dayNotesProvider.overrideWith((ref) => Stream.value(const DayNotes())),
  ];

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.pumpAndSettle();
  }

  Future<ProviderContainer> show(
    WidgetTester tester, {
    Size size = const Size(1200, 2400),
    bool settled = true,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/today',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) =>
              HomeShell(shell: shell, path: state.uri.path),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/today',
                  builder: (context, state) => const TodayScreen(),
                ),
              ],
            ),
            for (final path in ['/calendar', '/tasks', '/shopping', '/more'])
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: path,
                    builder: (context, state) =>
                        Scaffold(body: Text('Seite $path')),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(),
        child: Consumer(
          builder: (context, ref, _) {
            ref
              ..watch(keepScreenOnProvider)
              ..watch(wallBarsProvider);
            return MaterialApp.router(
              locale: const Locale('de'),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              routerConfig: router,
            );
          },
        ),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      await db.close();
    });
    if (settled) {
      await settle(tester);
    } else {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
    }
    return ProviderScope.containerOf(tester.element(find.byType(HomeShell)));
  }

  final wall = find.byKey(const Key('wall'));
  final bar = find.byType(NavigationBar);

  testWidgets('"Wand-Modus starten" shows the wall without the bar; '
      '"Wand-Modus beenden" brings "Today" back', (tester) async {
    await show(tester);
    expect(wall, findsNothing);
    expect(bar, findsOneWidget);

    await tester.tap(find.byTooltip('Wand-Modus starten'));
    await settle(tester);
    expect(wall, findsOneWidget);
    expect(bar, findsNothing);
    expect(store.wall, isTrue);
    expect(find.textContaining('Wand-Modus: ein festes Programm'), findsOne);
    expect(find.textContaining('»Wand-Modus beenden« unten'), findsOne);
    // The screen stays on and the bars of the system go.
    expect(screen.last, isTrue);
    expect(bars.last, isTrue);

    // The wall: the clock, the program, who, the time of the last sync.
    expect(find.byKey(const Key('wall clock')), findsOneWidget);
    expect(find.text('15:30'), findsOneWidget);
    expect(find.text('Heute wichtig'), findsOneWidget);
    expect(find.text('Weihnachtsmarkt'), findsOneWidget);
    expect(find.text('16:00 – 19:00'), findsOneWidget);
    expect(find.text('Rechnung prüfen'), findsWidgets);
    expect(find.text('Wer heute dran ist'), findsOneWidget);
    expect(find.text('Ada'), findsOneWidget);
    expect(find.text('Ada Lovelace'), findsNothing);
    expect(find.byKey(const Key('wall night')), findsNothing);

    await tester.tap(find.byKey(const Key('wall exit')));
    await settle(tester);
    expect(wall, findsNothing);
    expect(bar, findsOneWidget);
    expect(store.wall, isFalse);
    expect(
      find.text(
        'Wand-Modus beendet. Über »Wand-Modus starten« im Seitenkopf geht '
        'es zurück.',
      ),
      findsOneWidget,
    );
    expect(screen.last, isFalse);
    expect(bars.last, isFalse);
  });

  testWidgets('on a phone a row names the start alone', (tester) async {
    store.wall = true;
    await show(tester, size: const Size(400, 1600));
    expect(find.text('16:00'), findsOneWidget);
    expect(find.text('16:00 – 19:00'), findsNothing);
  });

  testWidgets('back leaves the wall, not the app', (tester) async {
    store.wall = true;
    await show(tester);
    expect(wall, findsOneWidget);
    expect(bar, findsNothing);

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(wall, findsNothing);
    expect(bar, findsOneWidget);
    expect(find.text('Seite /more'), findsNothing);
    expect(store.wall, isFalse);
  });

  testWidgets('in the night hours the wall is dark; the own hours count', (
    tester,
  ) async {
    store.wall = true;
    _clock = DateTime(2026, 12, 20, 22, 30);
    await show(tester);
    expect(find.byKey(const Key('wall night')), findsOneWidget);
    expect(
      Theme.of(tester.element(find.byKey(const Key('wall clock')))).brightness,
      Brightness.dark,
    );
    await tester.pumpWidget(const SizedBox());

    store.night = '23-6';
    final c = await show(tester);
    expect(c.read(nightHoursProvider), (from: 23, until: 6));
    expect(find.byKey(const Key('wall night')), findsNothing);
  });

  testWidgets('the night hours go by the household\'s clock', (tester) async {
    store.wall = true;
    // 15:30 here is the night in Tokyo, wherever the device is.
    await tester.runAsync(
      () => db.writeMeta(householdTimezoneKey, 'Asia/Tokyo'),
    );
    await show(tester);
    expect(find.byKey(const Key('wall night')), findsOneWidget);
  });

  test(
    'a display takes its night hours from its settings on the server',
    () async {
      server.displayCredential = 'yuvomi_display_1';
      server.displayDeviceSettings = {
        'night_from': 21,
        'night_until': 7,
        'idle_seconds': 120,
        'show_clock': true,
        'cover_photo': false,
      };
      final engine = SyncEngine(
        db: db,
        queue: OutboxQueue(db),
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.displayCredential!,
          display: true,
          httpClient: server.client,
        ),
      )..readableModules = const {'tasks'};
      await engine.run();

      final c = ProviderContainer(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            MemorySessionStore(_session(display: true))..night = '23-6',
          ),
          databaseProvider.overrideWithValue(db),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
        ],
      );
      addTearDown(() async {
        c.dispose();
        await db.close();
      });
      await c.read(authProvider.future);
      c.listen(nightHoursProvider, (_, _) {});
      await c.read(displaySettingsProvider.future);
      expect(c.read(nightHoursProvider), (from: 21, until: 7));
      expect(
        isNightHour(DateTime(2026, 12, 20, 21, 30), (from: 21, until: 7)),
        isTrue,
      );

      // When the admin takes them back, the default holds.
      server.displayDeviceSettings = null;
      await engine.run(fresh: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(await db.readMeta(displaySettingsKey), isNull);
      expect(c.read(nightHoursProvider), defaultNightHours);
    },
  );

  test('a display reads what runs out and who is in the house out of the '
      'overview for a wall; a member does not ask for it', () async {
    server
      ..displayCredential = 'yuvomi_display_1'
      ..wallExpiring = ['Milch', 'Quark']
      ..wallExpiringCount = 3
      ..wallHelp = {
        'present': true,
        'presentSince': '2026-12-20T07:30:00Z',
        'workerName': 'Erna',
      };
    SyncEngine engine({required bool display}) => SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: display ? 'yuvomi_display_1' : server.credential,
        display: display,
        httpClient: server.client,
      ),
    )..readableModules = const {'tasks'};

    await engine(display: false).run();
    expect(server.requests.where((r) => r == 'GET /dashboard'), hasLength(1));
    expect(DayNotes.decode(await db.readMeta(dayNotesKey)).wall, isNull);

    server.requests.clear();
    await engine(display: true).run(fresh: true);
    expect(server.requests.where((r) => r == 'GET /dashboard'), hasLength(2));
    expect(server.queries['GET /dashboard'], {'audience': 'household'});
    final wall = DayNotes.decode(await db.readMeta(dayNotesKey)).wall!;
    expect(wall.expiring, ['Milch', 'Quark']);
    expect(wall.expiringCount, 3);
    expect(wall.helpName, 'Erna');
    await db.close();
  });

  group('the screensaver button', () {
    final button = find.byKey(const Key('wall screensaver'));

    testWidgets('only with photos and no timer; says when none can be had', (
      tester,
    ) async {
      store.wall = true;
      await show(tester);
      expect(button, findsNothing);

      var asked = 0;
      final control =
          ProviderScope.containerOf(tester.element(find.byType(HomeShell)))
              .read(screensaverControlProvider)
            ..attach(() async {
              asked++;
              return false;
            });
      await tester.runAsync(() => db.writeMeta(screensaverEnabledKey, '1'));
      await settle(tester);
      expect(button, findsOneWidget);
      await tester.tap(button);
      await settle(tester);
      expect(asked, 1);
      expect(find.text('Bildschirmschoner nicht verfügbar.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);

      // A timer on the wall takes the button away.
      await tester.tap(find.text(_min(3)));
      await tester.pump();
      await tester.pump();
      expect(button, findsNothing);
      await tester.tap(find.byKey(const Key('wall timer stop')));
      await tester.pump();
      await tester.pump();
      expect(button, findsOneWidget);
      control.attach(null);
    });
  });

  group('the kitchen timer', () {
    final timer = find.byKey(const Key('wall timer'));
    final stop = find.byKey(const Key('wall timer stop'));
    final more = find.byKey(const Key('wall timer more'));

    // A running timer ticks and a finished one pulses: no settling there.
    Future<void> seconds(WidgetTester tester, int n) async {
      _timerNow = _timerNow.add(Duration(seconds: n));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
    }

    testWidgets('starts from the foot, counts down and is cancelled', (
      tester,
    ) async {
      store.wall = true;
      await show(tester);
      expect(find.text('Küchentimer'), findsOneWidget);
      for (final m in [3, 5, 10, 15, 30]) {
        expect(find.text(_min(m)), findsOneWidget);
      }
      expect(timer, findsNothing);

      await tester.tap(find.text(_min(5)));
      await tester.pump();
      expect(store.timer, _timerNow.toUtc().millisecondsSinceEpoch + 300000);
      expect(find.text('05:00'), findsOneWidget);
      expect(find.text(_min(5)), findsNothing);
      expect(find.text('Timer abbrechen'), findsOneWidget);

      await seconds(tester, 61);
      expect(find.text('03:59'), findsOneWidget);

      await tester.tap(stop);
      await tester.pump();
      expect(timer, findsNothing);
      expect(store.timer, isNull);
      expect(find.text(_min(5)), findsOneWidget);
      expect(chimes, 0);
    });

    testWidgets('runs out with three tones and is turned off', (tester) async {
      store.wall = true;
      await show(tester);
      await tester.tap(find.text(_min(3)));
      await tester.pump();

      await seconds(tester, 179);
      expect(find.text('00:01'), findsOneWidget);
      expect(chimes, 0);
      await seconds(tester, 1);
      expect(find.text('Fertig'), findsOneWidget);
      expect(chimes, 1);
      expect(find.text('Timer aus'), findsOneWidget);
      await seconds(tester, 5);
      expect(chimes, 1);
      expect(more, findsNothing);

      await tester.tap(stop);
      await tester.pump();
      expect(timer, findsNothing);
      expect(store.timer, isNull);
      expect(find.text(_min(3)), findsOneWidget);
      for (var i = 0; i < 12; i++) {
        await seconds(tester, 1);
      }
      expect(chimes, 1);
    });

    testWidgets('rings every ten seconds until it is turned off', (
      tester,
    ) async {
      store.wall = true;
      await show(tester);
      await tester.tap(find.text(_min(3)));
      await tester.pump();
      await seconds(tester, 180);
      expect(chimes, 1);
      for (var i = 0; i < 9; i++) {
        await seconds(tester, 1);
      }
      expect(chimes, 1);
      await seconds(tester, 1);
      expect(chimes, 2);
      for (var i = 0; i < 10; i++) {
        await seconds(tester, 1);
      }
      expect(chimes, 3);
    });

    testWidgets('is silent behind another page, where no button turns it '
        'off', (tester) async {
      store.wall = true;
      await show(tester);
      await tester.tap(find.text(_min(3)));
      await tester.pump();
      await seconds(tester, 180);
      expect(chimes, 1);

      GoRouter.of(tester.element(timer)).go('/tasks');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      for (var i = 0; i < 15; i++) {
        await seconds(tester, 1);
      }
      expect(chimes, 1);
    });

    testWidgets('a minute more while it runs', (tester) async {
      store.wall = true;
      await show(tester);
      await tester.tap(find.text(_min(5)));
      await tester.pump();
      expect(find.text('+${_min(1)}'), findsOneWidget);
      await tester.tap(more);
      await tester.pump();
      expect(find.text('06:00'), findsOneWidget);
      expect(store.timer, _timerNow.toUtc().millisecondsSinceEpoch + 360000);

      // The time is up, and the tap comes before the wall has noticed.
      _timerNow = _timerNow.add(const Duration(minutes: 7));
      await tester.tap(more);
      await tester.pump();
      expect(find.text('01:00'), findsOneWidget);
      expect(store.timer, _timerNow.toUtc().millisecondsSinceEpoch + 60000);
    });

    testWidgets('outlasts a restart; one that ran out away rings '
        'only after ten seconds', (tester) async {
      store
        ..wall = true
        ..timer = _timerNow
            .add(const Duration(minutes: 6))
            .toUtc()
            .millisecondsSinceEpoch;
      await show(tester, settled: false);
      expect(find.text('06:00'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      store.timer = _timerNow
          .subtract(const Duration(minutes: 1))
          .toUtc()
          .millisecondsSinceEpoch;
      await show(tester, settled: false);
      expect(find.text('Fertig'), findsOneWidget);
      expect(find.text('Timer aus'), findsOneWidget);
      await seconds(tester, 2);
      expect(chimes, 0);
      for (var i = 0; i < 9; i++) {
        await seconds(tester, 1);
      }
      expect(chimes, 1);
    });

    testWidgets('on a phone the word stands above the buttons', (tester) async {
      store.wall = true;
      await show(tester, size: const Size(400, 1600));
      final word = tester.getCenter(find.text('Küchentimer'));
      final button = tester.getCenter(find.text(_min(3)));
      expect(word.dy, lessThan(button.dy));
      expect(
        tester.getCenter(find.byKey(const Key('wall exit'))).dy,
        greaterThan(button.dy),
      );
    });
  });
}
