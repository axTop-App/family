import 'dart:convert';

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
import 'package:yuvomi_mobile/core/health/fasting.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/share/file_out.dart';
import 'package:yuvomi_mobile/core/share/page_out.dart' show OutOutcome;
import 'package:yuvomi_mobile/features/health/fasting_form_screen.dart';
import 'package:yuvomi_mobile/features/health/fasting_pane.dart';
import 'package:yuvomi_mobile/features/health/fasting_parts.dart';
import 'package:yuvomi_mobile/features/health/health_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/l10n/app_localizations_de.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/held_client.dart';
import '../support/memory_session_store.dart';

Session _session(
  FakeServer server,
  String access, {
  Map<String, String> capabilities = const {},
}) => Session(
  server: Uri.parse('https://yuvomi.test'),
  credential: server.credential,
  account: Account(
    user: const SessionUser(
      id: 2,
      username: 'ben',
      displayName: 'Ben',
      avatarColor: '#34C759',
    ),
    modules: {'health': access},
    capabilities: capabilities,
  ),
);

Map<String, dynamic> _fast(
  int id,
  String start,
  String? end, {
  int user = 2,
  int? goal = 960,
  int? rating,
  String? note,
  String visibility = 'private',
  int revision = 1,
}) => {
  'id': id,
  'user_id': user,
  'start_at': start,
  'end_at': end,
  'start_tzid': 'Europe/Berlin',
  'goal_minutes': goal,
  'rating': rating,
  'note': note,
  'visibility': visibility,
  'revision': revision,
};

class _Out implements FileOut {
  final shared = <(String, String, String)>[];

  @override
  Future<OutOutcome> shareFile(
    String fileName,
    List<int> bytes,
    String mime,
  ) async {
    shared.add((fileName, utf8.decode(bytes), mime));
    return OutOutcome.done;
  }
}

/// The statistics as the server gave them on 13.12.2026.
Map<String, dynamic> _stats() => {
  'display_tzid': 'Europe/Berlin',
  'today': '2026-12-13',
  'allTime': {'count': 4, 'totalMinutes': 3276, 'averageMinutes': 819},
  'year': {'count': 4, 'totalMinutes': 3276, 'averageMinutes': 819},
  'last30Days': {'count': 3, 'totalMinutes': 2436, 'averageMinutes': 812},
  'currentStreak': 1,
  'longestStreak': 2,
  'weekly': [
    for (final (day, total, goal) in [
      ('07', 0, null),
      ('08', 0, null),
      ('09', 0, null),
      ('10', 720, 960),
      ('11', 0, null),
      ('12', 990, 960),
      ('13', 0, null),
    ])
      {
        'date': '2026-12-$day',
        'count': total > 0 ? 1 : 0,
        'totalMinutes': total,
        'goalMinutes': goal,
        'goalCount': goal == null ? 0 : 1,
        'hasRecord': total > 0,
      },
  ],
};

/// 13 December 2026, 19:30 UTC: 20:30 in Cologne.
final _now = DateTime.utc(2026, 12, 13, 19, 30);

/// Fasting in the health area, as the web app's tab "Fasten" has it.
void main() {
  setUpAll(() => initializeDateFormatting('de'));
  final l = AppLocalizationsDe();

  group('fasting', () {
    test('times are written as the web app writes them', () {
      expect(
        fastingClock(const Duration(hours: 40, minutes: 12, seconds: 5)),
        '40:12:05',
      );
      expect(fastingClock(const Duration(seconds: -5)), '00:00:00');
      expect(fastingDuration(l, 990), '16 Std. 30 Min.');
      expect(fastingDuration(l, 1560), '1 Tg. 2 Std.');
      expect(fastingDuration(l, 1440), '1 Tg.');
      expect(fastingDuration(l, 0), '0 Min.');
      final start = DateTime.utc(2026, 12, 11, 19);
      expect(
        fastingStamp(l, start, 'Europe/Berlin', DateTime(2026, 12, 13)),
        '11.12. · 20:00',
      );
      expect(
        fastingStamp(l, start, 'America/New_York', DateTime(2027, 1, 2)),
        '11.12.2026 · 14:00',
      );
    });

    test('the state and the statistics are read as the server sends them', () {
      final state = FastingState.of({
        'server_now': '2026-12-13T19:06:12.260Z',
        'active': _fast(5, '2026-12-13T07:00:00.000Z', null),
        'history': [
          _fast(2, '2026-12-11T19:00:00.000Z', '2026-12-12T11:30:00.000Z'),
        ],
        'history_has_more': true,
        'history_next_cursor': {
          'before_at': '2026-12-11T19:00:00.000Z',
          'before_id': 2,
        },
        'settings': {'default_goal_minutes': 960, 'clock_mode': 'elapsed'},
        'canWrite': true,
        'acknowledged': false,
        'display_tzid': 'Europe/Berlin',
      })!;
      expect(state.active!.running, isTrue);
      expect(
        state.active!.length(_now),
        const Duration(hours: 12, minutes: 30),
      );
      expect(state.history.single.reached(_now), isTrue);
      expect(state.more, (beforeAt: '2026-12-11T19:00:00.000Z', beforeId: 2));
      expect(state.clockMode, 'elapsed');
      expect(state.acknowledged, isFalse);
      expect(state.withGoal(null).defaultGoalMinutes, isNull);
      final stats = FastingStats.of(_stats())!;
      expect(stats.allTime.totalMinutes, 3276);
      expect(stats.weekly, hasLength(7));
      expect(stats.weekly[5].goalMinutes, 960);
      expect(stats.weekly[6].hasRecord, isFalse);
    });

    test('a right taken away makes the device read the rights again', () async {
      final server = FakeServer()
        ..userId = 2
        ..fastingAllowed = false;
      var refreshed = 0;
      final client = FastingClient(
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
        sessionEnded: () async {},
        refreshRights: () async => refreshed++,
      );
      await expectLater(
        client.state(2),
        throwsA(
          isA<FastingException>().having(
            (e) => e.reason,
            'reason',
            'FASTING_CAPABILITY_REQUIRED',
          ),
        ),
      );
      expect(refreshed, 1);
    });

    test('only an account that may fast gets the part', () {
      final server = FakeServer();
      expect(_session(server, 'write').mayFast, isTrue);
      expect(
        _session(
          server,
          'write',
          capabilities: const {'health_use_fasting': 'none'},
        ).mayFast,
        isFalse,
      );
    });
  });

  group('fasting edit', () {
    test('a draft sends what the server takes, a change only what changed', () {
      final draft = FastDraft(
        startAt: DateTime.utc(2026, 12, 11, 19),
        endAt: DateTime.utc(2026, 12, 12, 11, 30),
        goalMinutes: 960,
        rating: 4,
        note: ' gut ',
        visibility: 'family',
      );
      expect(draft.created(zone: 'Europe/Berlin', acknowledge: true), {
        'start_tzid': 'Europe/Berlin',
        'start_at': '2026-12-11T19:00:00.000Z',
        'end_at': '2026-12-12T11:30:00.000Z',
        'goal_minutes': 960,
        'rating': 4,
        'note': 'gut',
        'visibility': 'family',
        'acknowledge_safety': true,
      });
      final before = Fast.of(
        _fast(
          2,
          '2026-12-11T19:00:00.000Z',
          '2026-12-12T11:30:00.000Z',
          rating: 4,
          note: 'gut',
        ),
      )!;
      FastDraft same({
        DateTime? start,
        int? goal = 960,
        int? rating = 4,
        String note = 'gut',
        String? visibility,
      }) => FastDraft(
        startAt: start ?? before.startAt,
        endAt: before.endAt,
        goalMinutes: goal,
        rating: rating,
        note: note,
        visibility: visibility,
      );
      expect(same().changes(before), isEmpty);
      expect(same(goal: null, rating: null, note: '').changes(before), {
        'goal_minutes': null,
        'rating': null,
        'note': null,
      });
      expect(
        same(
          start: DateTime.utc(2026, 12, 11, 18),
          visibility: 'family',
        ).changes(before),
        {'start_at': '2026-12-11T18:00:00.000Z', 'visibility': 'family'},
      );
    });

    test('a wall time: kept where unchanged, none where the clocks skip '
        'it', () {
      final stored = DateTime.utc(2026, 12, 13, 7, 0, 42);
      expect(
        fastWallInstant(
          DateTime.utc(2026, 12, 13, 8),
          stored: stored,
          zone: 'Europe/Berlin',
        ),
        stored,
      );
      expect(
        fastWallInstant(DateTime.utc(2026, 12, 13, 9), zone: 'Europe/Berlin'),
        DateTime.utc(2026, 12, 13, 8),
      );
      expect(
        fastWallInstant(
          DateTime.utc(2027, 3, 28, 2, 30),
          zone: 'Europe/Berlin',
        ),
        isNull,
      );
      expect(
        fastWallInstant(
          DateTime.utc(2026, 10, 25, 2, 30),
          zone: 'Europe/Berlin',
        ),
        isNotNull,
      );
    });

    test('the phases on a ring of the goal, cut at its full circle', () {
      expect(fastingPhases(24), [(0.0, 0.5), (8 / 24, 20 / 24), (0.5, 1.0)]);
      expect(fastingPhases(16), [(0.0, 0.75), (0.5, 1.0), (0.75, 1.0)]);
      expect(fastingPhases(10), [(0.0, 1.0), (0.8, 1.0)]);
    });

    test('the notification switches and the timer default are read', () {
      final state = FastingState.of({
        'server_now': '2026-12-13T19:30:00.000Z',
        'settings': {
          'remind_goal': 1,
          'remind_next_start': false,
          'clock_mode': 'remaining',
        },
      })!;
      expect(state.remindGoal, isTrue);
      expect(state.remindNextStart, isFalse);
      expect(state.clockMode, 'remaining');
      expect(
        FastingState.of({
          'server_now': '2026-12-13T19:30:00.000Z',
          'settings': {'clock_mode': 'weird'},
        })!.clockMode,
        'auto',
      );
    });
  });

  group('fasting pane', () {
    late FakeServer server;
    late AppDatabase db;

    late HeldClient held;

    setUp(() {
      server = FakeServer()
        ..userId = 2
        ..clock = (() => _now);
      server.fasts.addAll([
        _fast(
          2,
          '2026-12-11T19:00:00.000Z',
          '2026-12-12T11:30:00.000Z',
          rating: 4,
        ),
        _fast(
          3,
          '2026-12-09T20:00:00.000Z',
          '2026-12-10T08:00:00.000Z',
          note: 'abgebrochen',
        ),
        _fast(
          4,
          '2026-12-01T20:00:00.000Z',
          '2026-12-02T10:00:00.000Z',
          goal: null,
          visibility: 'family',
        ),
        _fast(
          7,
          '2026-12-05T18:00:00.000Z',
          '2026-12-06T08:00:00.000Z',
          user: 1,
          visibility: 'family',
        ),
        _fast(
          8,
          '2026-12-07T18:00:00.000Z',
          '2026-12-08T08:00:00.000Z',
          user: 1,
        ),
      ]);
      server.fastingStats = _stats();
      held = HeldClient(server.client);
      db = AppDatabase(NativeDatabase.memory());
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pumpAndSettle();
    }

    Future<void> show(
      WidgetTester tester, {
      String access = 'write',
      Widget? body,
      FileOut? out,
    }) async {
      tester.view
        ..physicalSize = const Size(800, 4000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              body:
                  body ??
                  ListView(
                    children: [
                      FastingPane(
                        userId: 2,
                        access: access,
                        names: const {1: 'Ada', 2: 'Ben'},
                        now: () => _now,
                        tick: null,
                      ),
                    ],
                  ),
            ),
          ),
          GoRoute(
            path: '/more/health/fasting/form',
            builder: (context, state) =>
                FastingFormScreen(args: state.extra! as FastFormArgs),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(_session(server, access)),
            ),
            databaseProvider.overrideWithValue(db),
            httpClientFactoryProvider.overrideWithValue(() => held),
            reminderNotifierProvider.overrideWithValue(FakeNotifier()),
            backgroundJobsProvider.overrideWithValue(FakeJobs()),
            if (out != null) fileOutProvider.overrideWithValue(out),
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
        await db.close();
      });
      await settle(tester);
    }

    Finder inside(String key, Finder matching) =>
        find.descendant(of: find.byKey(ValueKey(key)), matching: matching);

    testWidgets('without a running fast: time since the last, the history '
        'and the statistics', (tester) async {
      await show(tester);
      expect(
        inside('fasting hero', find.text('Seit dem letzten Fasten')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('fasting time')), findsOneWidget);
      expect(find.text('32:00:00'), findsOneWidget);
      expect(find.byKey(const ValueKey('fasting clock')), findsNothing);
      expect(inside('fasting 2', find.text('11.12. · 20:00')), findsOneWidget);
      expect(inside('fasting 2', find.text('12.12. · 12:30')), findsOneWidget);
      expect(inside('fasting 2', find.text('16 Std. 30 Min.')), findsOneWidget);
      expect(inside('fasting 2', find.text('★★★★☆')), findsOneWidget);
      expect(
        inside('fasting 3', find.text('10.12. · 09:00\nabgebrochen')),
        findsOneWidget,
      );
      expect(inside('fasting 4', find.text('14 Std.')), findsOneWidget);
      expect(find.byKey(const ValueKey('fasting 7')), findsNothing);
      expect(find.byKey(const ValueKey('fasting more')), findsNothing);

      expect(find.text('Statistik'), findsOneWidget);
      expect(inside('fasting span all', find.text('4')), findsOneWidget);
      expect(
        inside('fasting span all', find.text('2 Tg. 6 Std. 36 Min.')),
        findsOneWidget,
      );
      expect(
        inside('fasting span 30', find.text('13 Std. 32 Min.')),
        findsOneWidget,
      );
      expect(inside('fasting streak top', find.text('2')), findsOneWidget);
      expect(
        inside('fasting day 5', find.text('16 Std. 30 Min.')),
        findsOneWidget,
      );
      expect(inside('fasting day 5', find.text('12.12.')), findsOneWidget);
      expect(
        inside('fasting day 6', find.text('Kein Eintrag')),
        findsOneWidget,
      );

      final sixteen = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey('fasting goal 16')),
      );
      expect(sixteen.selected, isTrue);
      expect(find.byKey(const ValueKey('fasting start')), findsOneWidget);
    });

    testWidgets('the first start asks to confirm the safety notice', (
      tester,
    ) async {
      server.fastingAcknowledged = false;
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('fasting goal 18')));
      await settle(tester);
      expect(
        server.fastingBodies.single,
        'PUT fasting/settings {"default_goal_minutes":1080,"active_id":null}',
      );
      expect(find.text('Ziel gespeichert.'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('fasting start')));
      await settle(tester);
      expect(find.text('Bevor du beginnst'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await settle(tester);
      expect(server.fastingBodies, hasLength(1));

      await tester.tap(find.byKey(const ValueKey('fasting start')));
      await settle(tester);
      await tester.tap(find.text('Bestätigen'));
      await settle(tester);
      expect(jsonDecode(server.fastingBodies.last.substring(13)), {
        'start_tzid': 'Europe/Berlin',
        'goal_minutes': 1080,
        'acknowledge_safety': true,
      });
      expect(inside('fasting hero', find.text('Verbleibend')), findsWidgets);
      expect(find.text('18:00:00'), findsOneWidget);
      expect(find.text('Tag 1'), findsOneWidget);
      expect(find.text('Fastenzeit: 00:00:00'), findsOneWidget);
      expect(find.text('Gestartet am 13.12. · 20:30'), findsOneWidget);
      expect(find.text('Zielzeit: 14.12. · 14:30'), findsOneWidget);
      expect(find.byKey(const ValueKey('fasting finish')), findsOneWidget);
      expect(find.byKey(const ValueKey('fasting goal 16')), findsNothing);

      // Confirmed once, the next start does not ask again.
      expect(server.fastingAcknowledged, isTrue);
    });

    testWidgets('a running fast: the clock either way, finish and undo', (
      tester,
    ) async {
      server.fasts.add(_fast(5, '2026-12-13T07:00:00.000Z', null));
      await show(tester);
      expect(find.text('03:30:00'), findsOneWidget);
      expect(find.text('Fastenzeit: 12:30:00'), findsOneWidget);
      await tester.tap(find.text('Verstrichen'));
      await settle(tester);
      expect(find.text('12:30:00'), findsOneWidget);
      expect(find.text('Verbleibend: 03:30:00'), findsOneWidget);
      expect(find.text('Gestartet am 13.12. · 08:00'), findsOneWidget);
      expect(find.text('Zielzeit: 14.12. · 00:00'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('fasting finish')));
      await settle(tester);
      expect(
        server.fastingBodies.single,
        'POST fasting/5/finish {"expected_revision":1}',
      );
      // The look back opens, as in the web app.
      expect(find.text('Fasten beendet'), findsOneWidget);
      expect(find.textContaining('Das Ende ist gespeichert.'), findsOneWidget);
      expect(find.byKey(const ValueKey('fast end day')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('fast undo end')));
      await settle(tester);
      expect(
        server.fastingBodies.last,
        'PATCH fasting/5 {"end_at":null,"expected_revision":2}',
      );
      expect(find.byKey(const ValueKey('fasting finish')), findsOneWidget);
      expect(find.byKey(const ValueKey('fasting 5')), findsNothing);
    });

    testWidgets('the look back keeps a rating and a note; a change takes '
        'them away again', (tester) async {
      server.fasts.add(_fast(5, '2026-12-13T07:00:00.000Z', null));
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('fasting finish')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('fast star 4')));
      await tester.enterText(find.byKey(const ValueKey('fast note')), 'gut');
      await tester.tap(find.byKey(const ValueKey('fast save')));
      await settle(tester);
      expect(
        server.fastingBodies.last,
        'PATCH fasting/5 {"rating":4,"note":"gut","expected_revision":2}',
      );
      expect(inside('fasting 5', find.text('★★★★☆')), findsOneWidget);
      expect(inside('fasting 5', find.textContaining('gut')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('fasting 5')));
      await settle(tester);
      expect(find.text('Fasten bearbeiten'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('fast rating clear')));
      await tester.enterText(find.byKey(const ValueKey('fast note')), '');
      await tester.tap(find.byKey(const ValueKey('fast save')));
      await settle(tester);
      expect(
        server.fastingBodies.last,
        'PATCH fasting/5 {"rating":null,"note":null,"expected_revision":3}',
      );
      expect(inside('fasting 5', find.text('★★★★☆')), findsNothing);
    });

    testWidgets('begun earlier: the safety notice first, then a fast that '
        'runs; its start and goal can be changed', (tester) async {
      server.fastingAcknowledged = false;
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('fasting earlier')));
      await settle(tester);
      expect(find.text('Bevor du beginnst'), findsOneWidget);
      await tester.tap(find.text('Bestätigen'));
      await settle(tester);
      expect(find.text('Ich habe früher begonnen'), findsOneWidget);
      expect(find.text('Zeitzone: Europe/Berlin'), findsOneWidget);
      expect(find.byKey(const ValueKey('fast end day')), findsNothing);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('fast goal')))
            .controller!
            .text,
        '16',
      );
      await tester.tap(find.byKey(const ValueKey('fast save')));
      await settle(tester);
      expect(jsonDecode(server.fastingBodies.last.substring(13)), {
        'start_tzid': 'Europe/Berlin',
        'start_at': '2026-12-13T18:30:00.000Z',
        'goal_minutes': 960,
        'acknowledge_safety': true,
      });
      expect(find.text('Fastenzeit: 01:00:00'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('fasting edit start')));
      await settle(tester);
      expect(find.text('Fasten bearbeiten'), findsOneWidget);
      expect(find.byKey(const ValueKey('fast end day')), findsNothing);
      expect(find.byKey(const ValueKey('fast delete')), findsNothing);
      await tester.enterText(find.byKey(const ValueKey('fast goal')), '18');
      await tester.tap(find.byKey(const ValueKey('fast save')));
      await settle(tester);
      final id = server.fasts.last['id'];
      expect(
        server.fastingBodies.last,
        'PATCH fasting/$id {"goal_minutes":1080,"expected_revision":1}',
      );
      expect(find.text('Zielzeit: 14.12. · 13:30'), findsOneWidget);
    });

    testWidgets('recorded afterwards: a wrong goal and an overlap stay in '
        'the form', (tester) async {
      server.fasts.add(
        _fast(9, '2026-12-13T18:00:00.000Z', '2026-12-13T19:00:00.000Z'),
      );
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('fasting menu')));
      await settle(tester);
      await tester.tap(find.text('Abgeschlossenes Fasten eintragen'));
      await settle(tester);
      expect(find.byKey(const ValueKey('fast end day')), findsOneWidget);
      expect(find.text('20:30'), findsOneWidget);
      expect(find.text('19:30'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('fast goal')), '400');
      await tester.tap(find.byKey(const ValueKey('fast save')));
      await settle(tester);
      expect(find.text('Ganze Stunden von 1 bis 336.'), findsOneWidget);
      final sent = server.fastingBodies.length;

      await tester.enterText(find.byKey(const ValueKey('fast goal')), '');
      await tester.tap(find.byKey(const ValueKey('fast visibility')));
      await settle(tester);
      await tester.tap(find.text('Familie').last);
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('fast save')));
      await settle(tester);
      expect(
        find.text('Dieses Fasten überschneidet sich mit einem anderen.'),
        findsOneWidget,
      );
      expect(server.fastingBodies, hasLength(sent + 1));

      server.fasts.removeWhere((row) => row['id'] == 9);
      await tester.tap(find.byKey(const ValueKey('fast save')));
      await settle(tester);
      expect(jsonDecode(server.fastingBodies.last.substring(13)), {
        'start_tzid': 'Europe/Berlin',
        'start_at': '2026-12-13T18:30:00.000Z',
        'end_at': '2026-12-13T19:30:00.000Z',
        'goal_minutes': null,
        'visibility': 'family',
      });
      expect(find.byKey(const ValueKey('fast save')), findsNothing);
      expect(server.fasts.last['visibility'], 'family');
    });

    testWidgets('deleted with undo nothing goes out; without, the fast is '
        'deleted when the message goes', (tester) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('fasting 3')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('fast delete')));
      await settle(tester);
      expect(find.byKey(const ValueKey('fasting 3')), findsNothing);
      expect(find.text('Fasten gelöscht'), findsOneWidget);
      await tester.tap(find.text('Rückgängig'));
      await settle(tester);
      expect(find.byKey(const ValueKey('fasting 3')), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(server.fastingBodies, isEmpty);

      await tester.tap(find.byKey(const ValueKey('fasting 3')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('fast delete')));
      await settle(tester);
      expect(server.fastingBodies, isEmpty);
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(
        server.fastingBodies.single,
        'DELETE fasting/3 {"expected_revision":"1"}',
      );
      expect(server.fasts.where((row) => row['id'] == 3), isEmpty);
      expect(find.byKey(const ValueKey('fasting 3')), findsNothing);
    });

    testWidgets('a fast changed elsewhere closes the form and loads again', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('fasting 2')));
      await settle(tester);
      server.fasts.firstWhere((row) => row['id'] == 2)['revision'] = 2;
      await tester.tap(find.byKey(const ValueKey('fast star 5')));
      await tester.tap(find.byKey(const ValueKey('fast save')));
      await settle(tester);
      expect(find.byKey(const ValueKey('fast save')), findsNothing);
      expect(
        find.text(
          'Der Eintrag wurde inzwischen geändert. Der Stand ist neu geladen.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('settings save at once; a goal reaches the running fast; '
        'the phases show on the dial', (tester) async {
      server.fasts.add(_fast(5, '2026-12-13T07:00:00.000Z', null));
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('fasting menu')));
      await settle(tester);
      await tester.tap(find.text('Einstellungen'));
      await settle(tester);
      expect(find.text('Fasten - Einstellungen'), findsOneWidget);
      expect(find.byKey(const ValueKey('fasting phases')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('fasting goal 18')));
      await settle(tester);
      expect(
        server.fastingBodies.last,
        'PUT fasting/settings '
        '{"default_goal_minutes":1080,"active_id":5,"expected_revision":1}',
      );
      expect(server.fasts.last['goal_minutes'], 1080);
      expect(find.text('Gespeichert'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('fasting remind goal')));
      await settle(tester);
      expect(
        server.fastingBodies.last,
        'PUT fasting/settings {"remind_goal":true}',
      );
      await tester.tap(find.byKey(const ValueKey('fasting clock default')));
      await settle(tester);
      await tester.tap(find.text('Verstrichen').last);
      await settle(tester);
      expect(
        server.fastingBodies.last,
        'PUT fasting/settings {"clock_mode":"elapsed"}',
      );
      await tester.tap(find.byKey(const ValueKey('fasting zone mode')));
      await settle(tester);
      await tester.tap(find.text('Allgemeine Phasen').last);
      await settle(tester);
      expect(
        server.fastingBodies.last,
        'PUT fasting/settings {"zone_mode":"educational"}',
      );

      await tester.tapAt(const Offset(400, 10));
      await settle(tester);
      expect(find.text('Fasten - Einstellungen'), findsNothing);
      expect(find.text('Zielzeit: 14.12. · 02:00'), findsOneWidget);
      expect(inside('fasting hero', find.text('Fastenzeit')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('fasting phases')));
      await settle(tester);
      expect(find.text('Verarbeitung der letzten Mahlzeit'), findsOneWidget);
    });

    testWidgets('without a goal no notification can be switched on', (
      tester,
    ) async {
      server.fastingGoal = null;
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('fasting menu')));
      await settle(tester);
      await tester.tap(find.text('Einstellungen'));
      await settle(tester);
      for (final key in ['fasting remind goal', 'fasting remind next']) {
        expect(
          tester.widget<SwitchListTile>(find.byKey(ValueKey(key))).onChanged,
          isNull,
        );
      }
    });

    testWidgets('the history is cut by days and shared as it is shown', (
      tester,
    ) async {
      final out = _Out();
      await show(tester, out: out);
      await tester.tap(find.byKey(const ValueKey('fasting from')));
      await settle(tester);
      await tester.tap(find.text('10').last);
      await tester.tap(find.text('OK'));
      await settle(tester);
      expect(server.fastingHistoryQueries.last['from'], '2026-12-10');
      expect(find.text('Abgeschlossen ab: 10.12.2026'), findsOneWidget);
      expect(find.byKey(const ValueKey('fasting 2')), findsOneWidget);
      expect(find.byKey(const ValueKey('fasting 3')), findsOneWidget);
      expect(find.byKey(const ValueKey('fasting 4')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('fasting export')));
      await settle(tester);
      expect(server.fastingExports.single, {
        'user_id': '2',
        'from': '2026-12-10',
      });
      expect(out.shared.single.$1, 'yuvomi-fasting.csv');
      expect(out.shared.single.$3, 'text/csv');
      expect(out.shared.single.$2, contains('"start_at","end_at"'));

      await tester.tap(find.byKey(const ValueKey('fasting to')));
      await settle(tester);
      await tester.tap(find.text('5').last);
      await tester.tap(find.text('OK'));
      await settle(tester);
      expect(
        find.byKey(const ValueKey('fasting filter wrong')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('fasting 2')), findsNothing);

      await tester.tap(find.byTooltip('Filter entfernen').last);
      await settle(tester);
      expect(find.byKey(const ValueKey('fasting filter wrong')), findsNothing);
      expect(find.byKey(const ValueKey('fasting 2')), findsOneWidget);
    });

    testWidgets('a fast changed elsewhere is loaded again', (tester) async {
      server.fasts.add(_fast(5, '2026-12-13T07:00:00.000Z', null));
      await show(tester);
      server.fasts.last['revision'] = 2;
      final reads = server.requests
          .where((r) => r == 'GET /health/fasting/state')
          .length;
      await tester.tap(find.byKey(const ValueKey('fasting finish')));
      await settle(tester);
      expect(
        find.text(
          'Der Eintrag wurde inzwischen geändert. Der Stand ist neu geladen.',
        ),
        findsOneWidget,
      );
      expect(
        server.requests.where((r) => r == 'GET /health/fasting/state').length,
        reads + 1,
      );
    });

    testWidgets('ten at first, ten more on request', (tester) async {
      for (var i = 0; i < 10; i++) {
        final day = '${10 + i}'.padLeft(2, '0');
        server.fasts.add(
          _fast(
            20 + i,
            '2026-11-${day}T18:00:00.000Z',
            '2026-11-${day}T23:00:00.000Z',
          ),
        );
      }
      await show(tester);
      expect(find.byKey(const ValueKey('fasting 2')), findsOneWidget);
      expect(find.byKey(const ValueKey('fasting 20')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('fasting more')));
      await settle(tester);
      expect(server.fastingHistoryQueries.single, {
        'user_id': '2',
        'limit': '10',
        'before_at': '2026-11-13T18:00:00.000Z',
        'before_id': '23',
      });
      expect(find.byKey(const ValueKey('fasting 20')), findsOneWidget);
      expect(find.byKey(const ValueKey('fasting 22')), findsOneWidget);
      expect(find.byKey(const ValueKey('fasting more')), findsNothing);
    });

    testWidgets('a page that comes after another person was chosen is not '
        'theirs', (tester) async {
      for (var i = 0; i < 10; i++) {
        final day = '${10 + i}'.padLeft(2, '0');
        server.fasts.add(
          _fast(
            20 + i,
            '2026-11-${day}T18:00:00.000Z',
            '2026-11-${day}T23:00:00.000Z',
          ),
        );
      }
      await show(tester);
      final gate = held.hold('GET', RegExp('fasting/.*history|fasting/fasts'));
      await tester.tap(find.byKey(const ValueKey('fasting more')));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('Ben · Ich'));
      await settle(tester);
      await tester.tap(find.text('Ada').last);
      await settle(tester);
      expect(find.byKey(const ValueKey('fasting 7')), findsOneWidget);
      expect(server.fastingHistoryQueries, isEmpty);
      gate.complete();
      await settle(tester);
      expect(server.fastingHistoryQueries, hasLength(1));
      expect(find.byKey(const ValueKey('fasting 7')), findsOneWidget);
      expect(find.byKey(const ValueKey('fasting 20')), findsNothing);
    });

    testWidgets('another person: only shared fasts, only to read', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.text('Ben · Ich'));
      await settle(tester);
      await tester.tap(find.text('Ada').last);
      await settle(tester);
      expect(
        find.text('Du siehst die Daten von Ada und darfst sie nur lesen.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('fasting 7')), findsOneWidget);
      expect(find.byKey(const ValueKey('fasting 8')), findsNothing);
      expect(find.byKey(const ValueKey('fasting start')), findsNothing);
      expect(find.byKey(const ValueKey('fasting goal 16')), findsNothing);
    });

    testWidgets('with the right to read only nothing is offered to write', (
      tester,
    ) async {
      server.areaAccess['health'] = 'read';
      await show(tester, access: 'read');
      expect(find.text('Fastentagebuch nur zum Lesen'), findsOneWidget);
      expect(find.byKey(const ValueKey('fasting start')), findsNothing);
      expect(find.byKey(const ValueKey('fasting goal 16')), findsNothing);
      expect(find.byKey(const ValueKey('fasting earlier')), findsNothing);
      expect(find.byKey(const ValueKey('fasting menu')), findsNothing);
      // Reading may still share the history, as in the web app.
      expect(find.byKey(const ValueKey('fasting export')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('fasting 2')));
      await settle(tester);
      expect(find.byKey(const ValueKey('fast save')), findsNothing);
    });

    testWidgets('never fasted: ready and one empty state', (tester) async {
      server.fasts.clear();
      server.fastingStats = {
        ..._stats(),
        'allTime': {'count': 0, 'totalMinutes': 0, 'averageMinutes': 0},
      };
      await show(tester);
      expect(
        find.text('Bereit für deinen nächsten Fastenstart'),
        findsOneWidget,
      );
      expect(find.text('Noch keine abgeschlossenen Fasten'), findsOneWidget);
      expect(find.text('Statistik'), findsNothing);
      expect(find.byKey(const ValueKey('fasting time')), findsNothing);
    });

    testWidgets('a screen reader reads each text of the part by itself', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      server.fasts.clear();
      await show(tester);
      // Not one node with every text of the part at once.
      expect(
        find.bySemanticsLabel('Bereit für deinen nächsten Fastenstart'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Dein Ziel'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('without a connection the part says so and tries again', (
      tester,
    ) async {
      server.offline = true;
      await show(tester);
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await settle(tester);
      expect(find.text('32:00:00'), findsOneWidget);
    });

    testWidgets('the chip shows only where the part is given; a part '
        'taken away gives way to the first', (tester) async {
      final given = ValueNotifier(true);
      addTearDown(given.dispose);
      await show(
        tester,
        body: ValueListenableBuilder(
          valueListenable: given,
          builder: (context, fasting, _) => HealthView(
            medications: const [],
            vitals: const [],
            now: _now,
            userId: 2,
            access: 'write',
            fasting: fasting ? const Text('Timer') : null,
          ),
        ),
      );
      await tester.tap(find.text('Fasten'));
      await settle(tester);
      expect(find.text('Timer'), findsOneWidget);
      given.value = false;
      await settle(tester);
      expect(find.text('Fasten'), findsNothing);
      expect(find.text('Timer'), findsNothing);
      expect(find.text('Keine Medikamente'), findsOneWidget);
    });
  });
}
