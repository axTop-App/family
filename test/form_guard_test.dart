import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/health/cycle.dart';
import 'package:yuvomi_mobile/core/health/cycle_forecast.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/local_reminder_notifier.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_notifier.dart';
import 'package:yuvomi_mobile/features/health/activity_form_screen.dart';
import 'package:yuvomi_mobile/features/health/activity_pane.dart';
import 'package:yuvomi_mobile/features/health/cycle_day_form.dart';
import 'package:yuvomi_mobile/features/health/cycle_period_form.dart';
import 'package:yuvomi_mobile/features/health/cycle_settings_form.dart';
import 'package:yuvomi_mobile/features/health/fasting_form_screen.dart';
import 'package:yuvomi_mobile/features/health/lab_form_screen.dart';
import 'package:yuvomi_mobile/features/health/lab_pane.dart';
import 'package:yuvomi_mobile/features/health/nutrition_form_screen.dart';
import 'package:yuvomi_mobile/features/health/nutrition_pane.dart';
import 'package:yuvomi_mobile/features/health/prevention_form_screen.dart';
import 'package:yuvomi_mobile/features/health/prevention_pane.dart';
import 'package:yuvomi_mobile/features/more/quick_link_form_screen.dart';
import 'package:yuvomi_mobile/features/share/share_providers.dart';
import 'package:yuvomi_mobile/features/tasks/task_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/main.dart';
import 'package:yuvomi_mobile/router.dart';

import 'support/fake_jobs.dart';
import 'support/fake_notifier.dart';
import 'support/fake_server.dart';
import 'support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 9);
const _question = 'Eingaben verwerfen?';

/// Every form that asks before what was typed is lost, and what leads out of
/// a form from outside.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;

  setUp(() {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  Session session() => Session(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    account: const Account(
      user: SessionUser(
        id: 1,
        username: 'ada',
        displayName: 'Ada',
        avatarColor: '#FF2D55',
      ),
      modules: {
        'health': 'write',
        'tasks': 'write',
        'calendar': 'write',
        'shopping': 'write',
      },
    ),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 14; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settle(tester);
  }

  final forms = <String, Widget Function()>{
    'prevention': () => PreventionFormScreen(
      args: const PreventionFormArgs(types: []),
      today: _now,
    ),
    'lab report': () => LabFormScreen(args: LabFormArgs(today: _now)),
    'fast': () => FastingFormScreen(
      args: FastFormArgs(kind: FastFormKind.backfill, now: _now.toUtc),
    ),
    'cycle settings': () => CycleSettingsForm(
      args: CycleSettingsArgs(
        settings: const CycleSettings(),
        stats: CycleStats(
          count: 0,
          avgCycle: 28,
          avgPeriod: 5,
          lutealLength: 14,
          minCycle: null,
          maxCycle: null,
          variation: null,
          regular: null,
          trackFertility: true,
          excludedGaps: 0,
          plausibleGapCount: 0,
          source: CycleSource.values.first,
        ),
        today: '2026-12-13',
      ),
    ),
    'cycle day': () => const CycleDayForm(
      args: CycleDayArgs(date: '2026-12-13', defaultVisibility: 'private'),
    ),
    'period': () => const CyclePeriodForm(
      args: CyclePeriodArgs(
        today: '2026-12-13',
        periods: [],
        defaultVisibility: 'private',
      ),
    ),
    'activity': () => ActivityFormScreen(args: ActivityFormArgs(now: _now)),
    'nutrition': () => NutritionFormScreen(args: NutritionFormArgs(now: _now)),
    'quick link': () => const QuickLinkFormScreen(),
    'task': () => const TaskScreen(),
  };

  for (final MapEntry(key: name, value: form) in forms.entries) {
    testWidgets('$name: untouched it closes, with something typed it asks', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(800, 4000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(body: Text('davor')),
          ),
          GoRoute(path: '/form', builder: (context, state) => form()),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(session()),
            ),
            databaseProvider.overrideWithValue(db),
            httpClientFactoryProvider.overrideWithValue(() => server.client),
            reminderNotifierProvider.overrideWithValue(FakeNotifier()),
            backgroundJobsProvider.overrideWithValue(FakeJobs()),
          ],
          child: MaterialApp.router(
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
      });
      await settle(tester);

      Future<void> open() async {
        unawaited(router.push('/form'));
        await settle(tester);
        expect(find.byType(TextField), findsWidgets);
      }

      await open();
      await back(tester);
      expect(find.text(_question), findsNothing);
      expect(find.byType(TextField), findsNothing);

      await open();
      await tester.enterText(find.byType(TextField).first, '7');
      await settle(tester);
      await back(tester);
      expect(find.text(_question), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await settle(tester);
      expect(find.text('7'), findsWidgets);

      await back(tester);
      await tester.tap(find.text('Verwerfen'));
      await settle(tester);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('davor'), findsOneWidget);
    });
  }

  group('from outside', () {
    const links = EventChannel('com.llfbandit.app_links/events');
    late StreamController<ReminderResponse> taps;
    late FakeNotifier notifier;
    late MockStreamHandlerEventSink sink;
    late Directory cache;

    final reminder = ReminderPayload(
      id: 5,
      entityType: 'birthday',
      entityId: 9,
      entityTitle: 'Cleo',
      firesAt: DateTime.utc(2026, 12, 13, 8),
      title: 'Cleo',
      body: 'Heute',
      locale: 'de',
      channel: 'birthdays',
      target: '/birthdays',
    );

    Future<GoRouter> start(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(800, 3000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher
        ..localeTestValue = const Locale('de')
        ..localesTestValue = const [Locale('de')];
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      taps = StreamController();
      notifier = FakeNotifier();
      cache = Directory.systemTemp.createTempSync('share');
      addTearDown(() => cache.deleteSync(recursive: true));
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockStreamHandler(
        links,
        MockStreamHandler.inline(
          onListen: (_, events) {
            sink = events;
          },
        ),
      );
      addTearDown(() => messenger.setMockStreamHandler(links, null));
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session())),
          reminderNotifierProvider.overrideWithValue(notifier),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          shareCacheProvider.overrideWithValue(() async => cache),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: YuvomiApp(reminderTaps: taps.stream),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      await settle(tester);
      final router = container.read(routerProvider);
      unawaited(router.push('/tasks/new'));
      await settle(tester);
      expect(find.byType(TaskScreen), findsOneWidget);
      return router;
    }

    Future<void> type(WidgetTester tester) async {
      await tester.enterText(
        find
            .descendant(
              of: find.byType(TaskScreen),
              matching: find.byType(TextField),
            )
            .first,
        'Halb getippt',
      );
      await settle(tester);
    }

    testWidgets('a reminder asks first, and stays open where the form stays', (
      tester,
    ) async {
      await start(tester);
      await type(tester);
      taps.add(ReminderResponse(payload: reminder));
      await settle(tester);
      expect(find.text(_question), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await settle(tester);
      expect(find.text('Halb getippt'), findsOneWidget);
      expect(notifier.calls, isNot(contains('cancel 5')));

      taps.add(ReminderResponse(payload: reminder));
      await settle(tester);
      await tester.tap(find.text('Verwerfen'));
      await settle(tester);
      expect(find.byType(TaskScreen), findsNothing);
      expect(notifier.calls, contains('cancel 5'));
    });

    testWidgets('a reminder over an untouched form asks nothing', (
      tester,
    ) async {
      await start(tester);
      taps.add(ReminderResponse(payload: reminder));
      await settle(tester);
      expect(find.text(_question), findsNothing);
      expect(find.byType(TaskScreen), findsNothing);
    });

    testWidgets('a shortcut of the icon asks first', (tester) async {
      await start(tester);
      await type(tester);
      sink.success('yuvomi://open/shopping');
      await settle(tester);
      expect(find.text(_question), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await settle(tester);
      expect(find.text('Halb getippt'), findsOneWidget);

      sink.success('yuvomi://open/shopping');
      await settle(tester);
      await tester.tap(find.text('Verwerfen'));
      await settle(tester);
      expect(find.byType(TaskScreen), findsNothing);
    });

    testWidgets('something shared asks first, and is dropped where the form '
        'stays', (tester) async {
      await start(tester);
      await type(tester);
      final id = '0123456789abcdef0123456789abcdef';
      final file = File('${cache.path}/share/$id.json')
        ..createSync(recursive: true)
        ..writeAsStringSync(jsonEncode({'text': 'Milch'}));
      Future<void> files() async {
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await settle(tester);
        }
      }

      sink.success('yuvomi://share/$id');
      await files();
      expect(find.text(_question), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await files();
      expect(find.text('Halb getippt'), findsOneWidget);
      expect(file.existsSync(), isFalse);
    });
  });
}
