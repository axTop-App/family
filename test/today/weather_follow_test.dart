import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/account/device_place.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_controller.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/today/weather.dart';
import 'package:yuvomi_mobile/core/today/weather_follow.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_place.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// The place of the weather follows the device while the app is in front,
/// as the web app's overview follows the browser.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeServer server;
  late AppDatabase db;
  late FakePlace place;

  final noon = DateTime.utc(2026, 12, 20, 12);

  ApiClient api() => ApiClient(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    httpClient: server.client,
  );

  setUpAll(initializeDateFormatting);

  setUp(() {
    server = FakeServer()
      ..weatherProvider = 'open-meteo'
      ..weather = {
        'provider': 'open-meteo',
        'city': '',
        'units': 'metric',
        'current': {'temp': 3, 'icon': 'cloud', 'desc': 'wmo.3'},
      };
    db = AppDatabase(NativeDatabase.memory());
    place = FakePlace();
  });

  tearDown(() => db.close());

  test('the account\'s own choice counts before the household\'s', () {
    expect(followsDevice(const {}), isFalse);
    expect(followsDevice(const {'weather_auto_locate': true}), isTrue);
    expect(
      followsDevice(const {
        'weather_auto_locate': true,
        'weather_user': {'auto_locate': null},
      }),
      isTrue,
    );
    expect(
      followsDevice(const {
        'weather_auto_locate': true,
        'weather_user': {'auto_locate': false},
      }),
      isFalse,
    );
    expect(
      followsDevice(const {
        'weather_auto_locate': false,
        'weather_user': {'auto_locate': true},
      }),
      isTrue,
    );
  });

  group('when it is time', () {
    test('never while the weather does not follow the device', () async {
      expect(await placeFollowDue(db, noon), isFalse);
      await db.writeMeta(weatherFollowKey, '');
      expect(await placeFollowDue(db, noon), isFalse);
      expect(await db.readMeta(weatherFollowedAtKey), isNull);
    });

    test('at once, and then every half hour', () async {
      await db.writeMeta(weatherFollowKey, '1');

      expect(await placeFollowDue(db, noon), isTrue);
      expect(
        await placeFollowDue(db, noon.add(const Duration(minutes: 10))),
        isFalse,
      );
      expect(
        await placeFollowDue(db, noon.add(const Duration(minutes: 29))),
        isFalse,
      );
      expect(
        await placeFollowDue(db, noon.add(const Duration(minutes: 31))),
        isTrue,
      );
      // The try of 12:31 counts from now on.
      expect(
        await placeFollowDue(db, noon.add(const Duration(minutes: 45))),
        isFalse,
      );
    });

    test('a clock set back does not hold it up', () async {
      await db.writeMeta(weatherFollowKey, '1');
      await notePlaceAsked(db, noon);

      expect(
        await placeFollowDue(db, noon.subtract(const Duration(hours: 3))),
        isTrue,
      );
    });
  });

  group('following', () {
    test('sends where the device is without a name and reads the weather '
        'again, never asking for the permission', () async {
      server.weatherUser
        ..['lat'] = '51.48'
        ..['lon'] = '11.97'
        ..['city'] = 'Halle (Saale)'
        ..['units'] = 'imperial';

      expect(
        await followPlace(api: api(), db: db, place: place, now: noon),
        isTrue,
      );

      expect(place.asked, [false]);
      expect(server.weatherUserBodies, [
        {'lat': 50.9375, 'lon': 6.9603, 'city': null},
      ]);
      expect(server.weatherUser['city'], isNull);
      // The units of the account stay.
      expect(server.weatherUser['units'], 'imperial');
      expect(Weather.decode(await db.readMeta(weatherKey)), isNotNull);
    });

    test('without the permission nothing is sent', () async {
      place.granted = false;

      expect(
        await followPlace(api: api(), db: db, place: place, now: noon),
        isFalse,
      );

      expect(place.asked, [false]);
      expect(server.weatherUserBodies, isEmpty);
      expect(await db.readMeta(weatherKey), isNull);
    });

    test('a device that finds no place sends nothing', () async {
      place.failure = PlaceFailure.failed;

      expect(
        await followPlace(api: api(), db: db, place: place, now: noon),
        isFalse,
      );
      expect(server.weatherUserBodies, isEmpty);
    });

    test('without a connection it gives up quietly', () async {
      server.offline = true;

      expect(
        await followPlace(api: api(), db: db, place: place, now: noon),
        isFalse,
      );
      expect(server.weatherUserBodies, isEmpty);
    });
  });

  test('the sync keeps whether the weather follows the device', () async {
    final engine = SyncEngine(db: db, queue: OutboxQueue(db), api: api())
      ..readableModules = const {'tasks'};

    await engine.run();
    expect(await db.readMeta(weatherFollowKey), '');

    server.weatherUser['auto_locate'] = true;
    await engine.run(fresh: true);
    expect(await db.readMeta(weatherFollowKey), '1');

    // The household's choice counts where the account made none.
    server
      ..weatherUser['auto_locate'] = null
      ..weatherAutoLocate = true;
    await engine.run(fresh: true);
    expect(await db.readMeta(weatherFollowKey), '1');

    server.weatherUser['auto_locate'] = false;
    await engine.run(fresh: true);
    expect(await db.readMeta(weatherFollowKey), '');
  });

  group('the open app', () {
    late ProviderContainer app;
    late SyncController sync;

    Future<void> open({bool display = false}) async {
      final session = Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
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
      app = ProviderContainer(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
          databaseProvider.overrideWithValue(db),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
          devicePlaceProvider.overrideWithValue(place),
          if (display) isDisplayProvider.overrideWithValue(true),
        ],
      );
      addTearDown(app.dispose);
      await app.read(authProvider.future);
      app.listen(syncProvider, (_, _) {});
      sync = app.read(syncProvider.notifier);
      // The app asks for a sync of its own as it starts. That one is on its
      // way before anybody pulls, so that a pull takes its place; otherwise
      // it would run as well, some time later.
      await Future<void>.delayed(Duration.zero);
    }

    /// The sync does not wait for the device; this does.
    Future<void> settled() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    test('follows the device with a sync, and not again a moment '
        'later', () async {
      server.weatherUser['auto_locate'] = true;
      await open();

      // The first sync learns that the weather follows the device.
      await sync.syncNow();
      await settled();
      expect(await db.readMeta(weatherFollowKey), '1');
      expect(server.weatherUserBodies, isEmpty);

      await sync.syncNow();
      await settled();
      expect(place.asked, [false]);
      expect(server.weatherUserBodies, [
        {'lat': 50.9375, 'lon': 6.9603, 'city': null},
      ]);

      await sync.syncNow();
      await settled();
      expect(place.asked, [false]);
      expect(server.weatherUserBodies, hasLength(1));
    });

    test('does not ask the device while the weather does not follow '
        'it', () async {
      await open();

      await sync.syncNow();
      await sync.syncNow();
      await settled();

      expect(place.asked, isEmpty);
      expect(server.weatherUserBodies, isEmpty);
    });

    test('without the permission no question comes up and nothing is '
        'sent', () async {
      place.granted = false;
      await db.writeMeta(weatherFollowKey, '1');
      await open();

      await sync.syncNow();
      await settled();

      expect(place.asked, [false]);
      expect(server.weatherUserBodies, isEmpty);
    });

    test('a wall display does not follow', () async {
      await db.writeMeta(weatherFollowKey, '1');
      await open(display: true);

      await sync.syncNow();
      await settled();

      expect(place.asked, isEmpty);
      expect(server.weatherUserBodies, isEmpty);
    });
  });
}
