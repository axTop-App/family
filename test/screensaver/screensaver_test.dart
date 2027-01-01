import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/clock.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/screensaver/screensaver.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/core/today/wall_mode.dart';
import 'package:yuvomi_mobile/core/today/wall_timer.dart';
import 'package:yuvomi_mobile/features/screensaver/screensaver_host.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

var _clock = DateTime(2026, 12, 20, 15, 30);

class _Clock extends ClockNotifier {
  @override
  DateTime build() => _clock;
}

/// Holds back the list of the photos while [gate] is set.
class _SlowList extends http.BaseClient {
  _SlowList(this.inner);

  final http.Client inner;
  Completer<void>? gate;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final answer = await inner.send(request);
    if (request.url.path.endsWith('/screensaver/photos')) await gate?.future;
    return answer;
  }
}

Session _session({bool display = false}) => Session(
  server: Uri.parse('https://yuvomi.test'),
  credential: 'device-credential',
  display: display,
  account: const Account(
    user: SessionUser(
      id: 2,
      username: 'ben',
      displayName: 'Ben',
      avatarColor: '#0A84FF',
    ),
    modules: {'calendar': 'read', 'tasks': 'write'},
  ),
);

/// The photo screensaver, as `photo-screensaver.js` of the web app.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;
  late MemorySessionStore store;
  late _SlowList client;

  setUp(() {
    _clock = DateTime(2026, 12, 20, 15, 30);
    server = FakeServer()
      ..userId = 2
      ..screensaverOn = true;
    client = _SlowList(server.client);
    db = AppDatabase(NativeDatabase.memory());
    store = MemorySessionStore(_session())..idle = 60;
  });

  List<Override> overrides() => [
    sessionStoreProvider.overrideWithValue(store),
    databaseProvider.overrideWithValue(db),
    httpClientFactoryProvider.overrideWithValue(() => client),
    reminderNotifierProvider.overrideWithValue(FakeNotifier()),
    backgroundJobsProvider.overrideWithValue(FakeJobs()),
    clockProvider.overrideWith(_Clock.new),
    pickStartProvider.overrideWithValue((_) => 0),
    timerNowProvider.overrideWithValue(() => _clock),
    // No picture is decoded in a test: each counts as decoded.
    screensaverDecoderProvider.overrideWithValue((_, _) async => true),
  ];

  group('what the server says', () {
    test('a photo with its date and place; the caption leaves out what is '
        'missing', () {
      final photos = [
        for (final row in FakeServer().screensaverPhotos)
          ScreensaverPhoto.of(row)!,
      ];
      const formats = HouseholdFormats();
      expect(
        screensaverCaption(photos[0], formats),
        '${numericDate(photos[0].takenAt!, formats)} · Köln, Deutschland',
      );
      expect(
        screensaverCaption(photos[1], formats),
        numericDate(photos[1].takenAt!, formats),
      );
      expect(screensaverCaption(photos[2], formats), 'Bonn');
      // The day at the place of the photo comes before the moment, and the
      // moment is read in the household's zone.
      const late = '2026-07-14T23:30:00.000Z';
      String caption(Map<String, dynamic> row, String zone) =>
          screensaverCaption(
            ScreensaverPhoto.of({'id': 'x', ...row})!,
            formats,
            zone: zone,
          );
      expect(
        caption({'takenAt': late, 'takenOn': '2026-07-13'}, 'Europe/Berlin'),
        numericDate(DateTime(2026, 7, 13), formats),
      );
      expect(
        caption({'takenAt': late, 'takenOn': null}, 'Europe/Berlin'),
        numericDate(DateTime(2026, 7, 15), formats),
      );
      expect(
        caption({'takenAt': late}, 'America/New_York'),
        numericDate(DateTime(2026, 7, 14), formats),
      );
      expect(ScreensaverPhoto.of({'id': ''}), isNull);
      expect(ScreensaverPhoto.of('x'), isNull);
    });

    test('photos without Immich none; for a display only where an admin '
        'switched them on', () async {
      ApiClient api({bool display = false}) => ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: display
            ? (server.displayCredential = 'yuvomi_display_1')
            : server.credential,
        display: display,
        httpClient: server.client,
      );
      expect(await readScreensaverPhotos(api()), hasLength(3));
      server.screensaverOn = false;
      expect(await readScreensaverPhotos(api()), isEmpty);
      server
        ..screensaverOn = true
        ..displayScreensaver = false;
      final display = api(display: true);
      expect(await readScreensaverPhotos(display), isNull);
      server.displayScreensaver = true;
      expect(await readScreensaverPhotos(display), hasLength(3));
    });

    test('the sync keeps whether there are photos', () async {
      final engine = SyncEngine(
        db: db,
        queue: OutboxQueue(db),
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
      )..readableModules = const {'tasks'};
      await engine.run();
      expect(await db.readMeta(screensaverEnabledKey), '1');
      server.screensaverOn = false;
      await engine.run(fresh: true);
      expect(await db.readMeta(screensaverEnabledKey), isNull);
      await db.close();
    });

    test('a display asks every 30 seconds while in front and takes its '
        'settings', () async {
      final credential = (server.displayCredential = 'yuvomi_display_1');
      server
        ..displayScreensaver = true
        ..displayDeviceSettings = {
          'night_from': 21,
          'night_until': 7,
          'idle_seconds': 120,
          'show_clock': false,
          'cover_photo': true,
        };
      store = MemorySessionStore(
        Session(
          server: Uri.parse('https://yuvomi.test'),
          credential: credential,
          display: true,
          account: _session().account,
        ),
      )..idle = 900;
      final c = ProviderContainer(
        overrides: [
          ...overrides(),
          displayPreferencesEveryProvider.overrideWithValue(
            const Duration(milliseconds: 30),
          ),
        ],
      );
      addTearDown(() async {
        c.dispose();
        await db.close();
      });
      await c.read(authProvider.future);
      c.listen(displayPreferencesPollProvider, (_, _) {});
      c.listen(screensaverLookProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(await db.readMeta(screensaverEnabledKey), '1');
      await c.read(displaySettingsProvider.future);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      // Its own settings, not this device's.
      expect(c.read(screensaverLookProvider), (
        idleSeconds: 120,
        clock: false,
        cover: true,
        nightOnly: false,
      ));
      expect(c.read(nightHoursProvider), (from: 21, until: 7));

      server.displayScreensaver = false;
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(await db.readMeta(screensaverEnabledKey), isNull);
    });

    test('this device: five minutes, the time, fitting in; stored as the '
        'web app does', () async {
      final c = ProviderContainer(overrides: overrides());
      addTearDown(() async {
        c.dispose();
        await db.close();
      });
      store.idle = null;
      await c.read(authProvider.future);
      expect(await c.read(ownScreensaverProvider.future), (
        idleSeconds: 300,
        clock: true,
        cover: false,
        nightOnly: false,
      ));
      final own = c.read(ownScreensaverProvider.notifier);
      await own.setIdle(60);
      await own.setClock(false);
      await own.setCover(true);
      await own.setNightOnly(true);
      expect(store.idle, 60);
      expect(store.clock, isFalse);
      expect(store.cover, isTrue);
      expect(store.nightOnly, isTrue);
      await own.setIdle(300);
      expect(store.idle, isNull);
      expect(c.read(screensaverLookProvider), (
        idleSeconds: 300,
        clock: false,
        cover: true,
        nightOnly: true,
      ));
      await own.setIdle(0);
      expect(store.idle, 0);
      c.invalidate(ownScreensaverProvider);
      expect((await c.read(ownScreensaverProvider.future)), (
        idleSeconds: 0,
        clock: false,
        cover: true,
        nightOnly: true,
      ));
    });

    test('a display takes "only at night" from its settings', () async {
      store = MemorySessionStore(_session(display: true));
      final c = ProviderContainer(overrides: overrides());
      addTearDown(() async {
        c.dispose();
        await db.close();
      });
      await c.read(authProvider.future);
      c.listen(screensaverLookProvider, (_, _) {});
      await keepScreensaverPreferences(db, {
        displaySettingsKey: {
          'night_from': 21,
          'night_until': 7,
          'idle_seconds': 0,
          'show_clock': true,
          'cover_photo': false,
          'night_only': true,
        },
      });
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(c.read(screensaverLookProvider), (
        idleSeconds: 0,
        clock: true,
        cover: false,
        nightOnly: true,
      ));
    });
  });

  group('over the app', () {
    late int tapped;

    Future<ProviderContainer> show(
      WidgetTester tester, {
      bool enabled = true,
    }) async {
      tapped = 0;
      await tester.runAsync(() async {
        if (enabled) await db.writeMeta(screensaverEnabledKey, '1');
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(),
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => withHouseholdFormats(
              context,
              const HouseholdFormats(),
              ScreensaverHost(child: child!),
            ),
            home: Scaffold(
              body: Center(
                child: ElevatedButton(
                  key: const Key('under'),
                  onPressed: () => tapped++,
                  child: const Text('Darunter'),
                ),
              ),
            ),
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
        await db.close();
      });
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      return ProviderScope.containerOf(tester.element(find.byType(Scaffold)));
    }

    final saver = find.byKey(const Key('screensaver'));
    final caption = find.byKey(const Key('screensaver caption'));

    Future<void> wait(WidgetTester tester, Duration time) async {
      await tester.pump(time);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    Alignment corner(WidgetTester tester, String key) =>
        tester.widget<Align>(find.byKey(Key(key))).alignment as Alignment;

    testWidgets('after the wait the photos, with the caption and the time '
        'in opposite corners, moving on every 20 seconds', (tester) async {
      await show(tester);
      await wait(tester, const Duration(seconds: 59));
      expect(saver, findsNothing);
      await wait(tester, const Duration(seconds: 2));
      expect(saver, findsOneWidget);
      expect(server.requests, contains('GET /screensaver/photos'));
      expect(
        server.requests,
        contains(
          'GET /screensaver/photos/11111111-1111-4111-8111-111111111111',
        ),
      );
      expect(tester.widget<Text>(caption).data, endsWith('Köln, Deutschland'));
      // Above the pages: its own Material gives the text its style.
      expect(
        find.ancestor(of: caption, matching: find.byType(Material)),
        findsWidgets,
      );
      expect(
        DefaultTextStyle.of(tester.element(caption)).style.decoration,
        isNot(TextDecoration.underline),
      );
      expect(find.text('15:30'), findsOneWidget);
      expect(
        corner(tester, 'screensaver caption plate'),
        Alignment.bottomRight,
      );
      expect(corner(tester, 'screensaver clock plate'), Alignment.topLeft);
      expect(tester.widget<Image>(find.byType(Image)).fit, BoxFit.contain);

      await wait(tester, const Duration(seconds: 20));
      expect(tester.widget<Text>(caption).data, isNot(contains('Köln')));
      expect(corner(tester, 'screensaver caption plate'), Alignment.topRight);
      expect(corner(tester, 'screensaver clock plate'), Alignment.bottomLeft);
    });

    testWidgets('a touch ends them and reaches nothing underneath', (
      tester,
    ) async {
      await show(tester);
      await wait(tester, const Duration(seconds: 61));
      expect(saver, findsOneWidget);
      await tester.tap(find.byKey(const Key('under')), warnIfMissed: false);
      await wait(tester, const Duration(milliseconds: 100));
      expect(saver, findsNothing);
      expect(tapped, 0);
      // The touch put the wait back.
      await wait(tester, const Duration(seconds: 30));
      expect(saver, findsNothing);
      await tester.tap(find.byKey(const Key('under')));
      expect(tapped, 1);
    });

    testWidgets('every touch puts the wait back', (tester) async {
      await show(tester);
      await wait(tester, const Duration(seconds: 50));
      await tester.tap(find.byKey(const Key('under')));
      await wait(tester, const Duration(seconds: 50));
      expect(saver, findsNothing);
      await wait(tester, const Duration(seconds: 11));
      expect(saver, findsOneWidget);
    });

    testWidgets('without photos from the server nothing starts', (
      tester,
    ) async {
      await show(tester, enabled: false);
      await wait(tester, const Duration(minutes: 10));
      expect(saver, findsNothing);
      expect(server.requests, isNot(contains('GET /screensaver/photos')));
    });

    testWidgets('a running kitchen timer puts them off; a finished one '
        'does not', (tester) async {
      store.timer = _clock
          .add(const Duration(minutes: 3))
          .toUtc()
          .millisecondsSinceEpoch;
      await show(tester);
      await wait(tester, const Duration(seconds: 61));
      expect(saver, findsNothing);
      _clock = _clock.add(const Duration(minutes: 4));
      await wait(tester, const Duration(seconds: 61));
      expect(saver, findsOneWidget);
    });

    testWidgets('dimmed in the night hours; filling the screen when chosen', (
      tester,
    ) async {
      _clock = DateTime(2026, 12, 20, 23, 15);
      store.cover = true;
      await show(tester);
      await wait(tester, const Duration(seconds: 61));
      await wait(tester, const Duration(seconds: 3));
      expect(
        tester
            .widget<AnimatedOpacity>(find.byKey(const Key('screensaver night')))
            .opacity,
        0.5,
      );
      expect(tester.widget<Image>(find.byType(Image)).fit, BoxFit.cover);
    });

    testWidgets('set to never, only a hand starts them, and they stay until '
        'a touch', (tester) async {
      store.idle = 0;
      final c = await show(tester);
      await wait(tester, const Duration(minutes: 20));
      expect(saver, findsNothing);

      unawaited(c.read(screensaverControlProvider).preview());
      await wait(tester, const Duration(seconds: 41));
      expect(saver, findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await wait(tester, const Duration(minutes: 20));
      expect(saver, findsNothing);
    });

    testWidgets('set to never while they show, they end with the next '
        'photo', (tester) async {
      final c = await show(tester);
      await wait(tester, const Duration(seconds: 61));
      await c.read(ownScreensaverProvider.notifier).setIdle(0);
      await tester.pump();
      expect(saver, findsOneWidget);
      await wait(tester, const Duration(seconds: 20));
      expect(saver, findsNothing);
      await wait(tester, const Duration(minutes: 20));
      expect(saver, findsNothing);
    });

    testWidgets('only in the night hours: by day nothing, the night begins '
        'without a touch and ends with a photo', (tester) async {
      store.nightOnly = true;
      _clock = DateTime(2026, 12, 20, 21, 58);
      final c = await show(tester);
      await wait(tester, const Duration(seconds: 61));
      expect(saver, findsNothing);
      expect(server.requests, isNot(contains('GET /screensaver/photos')));

      void at(DateTime time) {
        _clock = time;
        c.invalidate(clockProvider);
      }

      at(DateTime(2026, 12, 20, 22, 1));
      await wait(tester, const Duration(seconds: 61));
      expect(saver, findsOneWidget);

      at(DateTime(2026, 12, 21, 5, 59));
      await wait(tester, const Duration(seconds: 20));
      expect(saver, findsOneWidget);
      at(DateTime(2026, 12, 21, 6));
      await wait(tester, const Duration(seconds: 20));
      expect(saver, findsNothing);
      await wait(tester, const Duration(seconds: 61));
      expect(saver, findsNothing);
    });

    testWidgets('started by hand by day they stay; they end with a night '
        'they have seen', (tester) async {
      store.nightOnly = true;
      final c = await show(tester);
      unawaited(c.read(screensaverControlProvider).preview());
      await wait(tester, const Duration(seconds: 41));
      expect(saver, findsOneWidget);

      _clock = DateTime(2026, 12, 20, 23);
      c.invalidate(clockProvider);
      await wait(tester, const Duration(seconds: 20));
      expect(saver, findsOneWidget);
      _clock = DateTime(2026, 12, 21, 7);
      c.invalidate(clockProvider);
      await wait(tester, const Duration(seconds: 20));
      expect(saver, findsNothing);
    });

    testWidgets('started by hand without "only at night" the end of the '
        'night leaves them', (tester) async {
      _clock = DateTime(2026, 12, 20, 23);
      final c = await show(tester);
      unawaited(c.read(screensaverControlProvider).preview());
      await wait(tester, const Duration(seconds: 21));
      _clock = DateTime(2026, 12, 21, 7);
      c.invalidate(clockProvider);
      await wait(tester, const Duration(seconds: 21));
      expect(saver, findsOneWidget);
    });

    int asked() =>
        server.requests.where((r) => r == 'GET /screensaver/photos').length;

    testWidgets('after thirty photos, in full rounds, others are asked for; '
        'without an answer these go on', (tester) async {
      await show(tester);
      await wait(tester, const Duration(seconds: 61));
      expect(asked(), 1);
      // The first showed at once: 28 more make 29.
      for (var i = 0; i < 28; i++) {
        await wait(tester, const Duration(seconds: 20));
      }
      expect(asked(), 1);
      server.screensaverPhotos = [
        {
          'id': '44444444-4444-4444-8444-444444444444',
          'takenAt': null,
          'city': 'Aachen',
          'country': null,
        },
      ];
      server.brokenScreensaverPhotos.clear();
      await tester.pump(const Duration(seconds: 20));
      // Gone for the server by now, so the last photo of the old ones
      // takes them down; the next start shows the new.
      await wait(tester, const Duration(seconds: 1));
      expect(asked(), 2);
    });

    testWidgets('four photos go round eight times, and an empty answer '
        'leaves them going on', (tester) async {
      server.screensaverPhotos = [
        ...server.screensaverPhotos,
        {
          'id': '44444444-4444-4444-8444-444444444444',
          'takenAt': null,
          'city': 'Aachen',
          'country': null,
        },
      ];
      await show(tester);
      await wait(tester, const Duration(seconds: 61));
      server.screensaverListed = [];
      // The first showed at once: 30 more make 31.
      for (var i = 0; i < 30; i++) {
        await wait(tester, const Duration(seconds: 20));
      }
      expect(asked(), 1);
      await wait(tester, const Duration(seconds: 20));
      expect(asked(), 2);
      for (var i = 0; i < 3; i++) {
        await wait(tester, const Duration(seconds: 20));
      }
      expect(saver, findsOneWidget);
      expect(asked(), 2);
    });

    testWidgets('others are asked for once, however slow the answer', (
      tester,
    ) async {
      await show(tester);
      await wait(tester, const Duration(seconds: 61));
      final gate = client.gate = Completer<void>();
      for (var i = 0; i < 29; i++) {
        await wait(tester, const Duration(seconds: 20));
      }
      expect(asked(), 2);
      await wait(tester, const Duration(seconds: 20));
      expect(asked(), 2);
      expect(saver, findsOneWidget);
      client.gate = null;
      gate.complete();
    });

    testWidgets('without an answer they knock again after the next wait', (
      tester,
    ) async {
      server.brokenScreensaverList = true;
      await show(tester);
      await wait(tester, const Duration(seconds: 61));
      expect(asked(), 1);
      server.brokenScreensaverList = false;
      await wait(tester, const Duration(seconds: 61));
      expect(saver, findsOneWidget);
    });

    testWidgets('an album without a photo is asked again after ten minutes, '
        'not after every wait', (tester) async {
      server.screensaverPhotos = [];
      await show(tester);
      await wait(tester, const Duration(seconds: 61));
      expect(asked(), 1);
      await wait(tester, const Duration(seconds: 500));
      expect(asked(), 1);
      await wait(tester, const Duration(seconds: 101));
      expect(asked(), 2);
    });

    testWidgets('a photo that cannot be had takes them down', (tester) async {
      server.brokenScreensaverPhotos.add(
        '11111111-1111-4111-8111-111111111111',
      );
      await show(tester);
      await wait(tester, const Duration(seconds: 61));
      expect(saver, findsNothing);
      // And they knock again after another wait.
      server.brokenScreensaverPhotos.clear();
      await wait(tester, const Duration(seconds: 61));
      expect(saver, findsOneWidget);
    });

    testWidgets('the wall starts them at once', (tester) async {
      final c = await show(tester);
      expect(
        await tester.runAsync(
          () => c.read(screensaverControlProvider).preview(),
        ),
        isTrue,
      );
      await wait(tester, const Duration(milliseconds: 100));
      expect(saver, findsOneWidget);
    });
  });
}
