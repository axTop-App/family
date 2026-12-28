import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/availability/availability.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';

import '../support/fake_server.dart';

/// The availability status of the members (`/availability`, since v2.98.0),
/// as measured on 21.12.2026.
void main() {
  // Monday noon in UTC.
  final now = DateTime.utc(2026, 12, 21, 12);

  group('a row of the server', () {
    test('is read with state, note and the time it runs out', () {
      final status = Availability.of({
        'user_id': 2,
        'state': 'do_not_disturb',
        'note': ' Lerne ',
        'expires_at': '2026-12-21T16:00:00Z',
        'updated_at': '2026-12-21T12:00:00Z',
      })!;
      expect(status.userId, 2);
      expect(status.state, AvailabilityState.doNotDisturb);
      expect(status.note, 'Lerne');
      expect(status.expiresAt, DateTime.utc(2026, 12, 21, 16));
      expect(status.activeAt(now), isTrue);
      expect(status.activeAt(DateTime.utc(2026, 12, 21, 16)), isFalse);
    });

    test('without a note, and not one the app cannot read', () {
      Map<String, dynamic> row(Object? state, Object? expires) => {
        'user_id': 2,
        'state': state,
        'note': null,
        'expires_at': expires,
      };
      expect(Availability.of(row('away', '2026-12-21T16:00:00Z'))!.note, null);
      expect(Availability.of(row('asleep', '2026-12-21T16:00:00Z')), isNull);
      expect(Availability.of(row('away', null)), isNull);
      expect(Availability.of(row('away', 'bald')), isNull);
      expect(Availability.of('away'), isNull);
    });

    test('what has run out is nobody\'s status', () {
      final active = activeAvailability([
        {'user_id': 1, 'state': 'busy', 'expires_at': '2026-12-21T12:30:00Z'},
        {'user_id': 2, 'state': 'away', 'expires_at': '2026-12-21T12:00:00Z'},
        {'user_id': 6, 'state': 'away', 'expires_at': '2026-12-21T09:00:00Z'},
      ], now);
      expect(active.keys, [1]);
      expect(active[1]!.state, AvailabilityState.busy);
    });
  });

  group('how long it holds', () {
    test('a span counts from now', () {
      expect(
        availabilityExpiry(AvailabilityDuration.hour, now),
        DateTime.utc(2026, 12, 21, 13),
      );
      expect(
        availabilityExpiry(AvailabilityDuration.fourHours, now),
        DateTime.utc(2026, 12, 21, 16),
      );
      expect(
        availabilityExpiry(AvailabilityDuration.week, now),
        DateTime.utc(2026, 12, 28, 12),
      );
    });

    test('midnight and tomorrow at eight are the household\'s clock', () {
      // 23:30 in Berlin.
      final late = DateTime.utc(2026, 12, 21, 22, 30);
      expect(
        availabilityExpiry(
          AvailabilityDuration.endOfDay,
          late,
          zone: 'Europe/Berlin',
        ),
        DateTime.utc(2026, 12, 21, 22, 59, 59),
      );
      expect(
        availabilityExpiry(
          AvailabilityDuration.tomorrow,
          late,
          zone: 'Europe/Berlin',
        ),
        DateTime.utc(2026, 12, 22, 7),
      );
      // The same moment is already Tuesday morning in Auckland.
      expect(
        availabilityExpiry(
          AvailabilityDuration.tomorrow,
          late,
          zone: 'Pacific/Auckland',
        ),
        DateTime.utc(2026, 12, 22, 19),
      );
    });

    test('tomorrow after the last day of the year', () {
      expect(
        availabilityExpiry(
          AvailabilityDuration.tomorrow,
          DateTime.utc(2026, 12, 31, 12),
          zone: 'Europe/Berlin',
        ),
        DateTime.utc(2027, 1, 1, 7),
      );
    });

    test('the stamp has no fractions of a second', () {
      expect(
        availabilityStamp(DateTime.utc(2026, 12, 21, 13, 0, 0, 250)),
        '2026-12-21T13:00:00Z',
      );
    });
  });

  group('with a server', () {
    late FakeServer server;
    late AppDatabase db;
    late ApiClient api;
    late SyncEngine engine;
    late AvailabilityWriter writer;
    var ended = 0;

    setUp(() {
      server = FakeServer()
        ..clock = (() => now)
        ..availabilityRoute = true;
      db = AppDatabase(NativeDatabase.memory());
      api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      );
      engine = SyncEngine(
        db: db,
        queue: OutboxQueue(db),
        api: api,
        clock: () => now,
      )..readableModules = const {};
      ended = 0;
      writer = AvailabilityWriter(
        api: api,
        db: db,
        me: 1,
        sessionEnded: () async => ended++,
      );
    });

    tearDown(() => db.close());

    Future<Map<int, Availability>> held() async =>
        activeAvailability(await AreaStore(db).read(availabilityArea), now);

    Future<bool> known() async =>
        await db.readMeta(AreaStore.readAtKey(availabilityArea)) != null;

    int asked() =>
        server.requests.where((r) => r == 'GET /availability').length;

    test('the sync reads the statuses of the household', () async {
      server
        ..setAvailability(
          2,
          'busy',
          note: 'Im Meeting',
          until: now.add(const Duration(hours: 1)),
        )
        // Run out: the server leaves it out.
        ..setAvailability(
          6,
          'away',
          until: now.subtract(const Duration(hours: 1)),
        );
      await engine.run();

      final statuses = await held();
      expect(statuses.keys, [2]);
      expect(statuses[2]!.note, 'Im Meeting');
      expect(await known(), isTrue);
    });

    test('a server before v2.98.0 has no such route: nothing is held, and '
        'it is not asked with every run', () async {
      server.availabilityRoute = false;
      await engine.run();

      expect(await held(), isEmpty);
      expect(await known(), isFalse);
      expect(asked(), 1);

      await engine.run();
      expect(asked(), 1);
      // Pulling down asks again.
      await engine.run(fresh: true);
      expect(asked(), 2);
    });

    test('a server that learns the route is read from then on', () async {
      server.availabilityRoute = false;
      await engine.run();
      server
        ..availabilityRoute = true
        ..setAvailability(2, 'away', until: now.add(const Duration(hours: 1)));
      await engine.run(fresh: true);

      expect((await held()).keys, [2]);
      expect(await known(), isTrue);
    });

    test('setting sends state, note and time, and the device follows at '
        'once', () async {
      await engine.run();
      await writer.set(
        AvailabilityState.doNotDisturb,
        note: ' Lerne ',
        expiresAt: DateTime.utc(2026, 12, 21, 16, 0, 0, 400),
      );

      expect(server.bodies['PUT /availability'], {
        'state': 'do_not_disturb',
        'note': 'Lerne',
        'expires_at': '2026-12-21T16:00:00Z',
      });
      final mine = (await held())[1]!;
      expect(mine.state, AvailabilityState.doNotDisturb);
      expect(mine.note, 'Lerne');
    });

    test('an empty note goes as none', () async {
      await writer.set(
        AvailabilityState.away,
        note: '  ',
        expiresAt: now.add(const Duration(hours: 1)),
      );
      expect(server.bodies['PUT /availability']!['note'], isNull);
      expect(server.availability[1]!['note'], isNull);
    });

    test('clearing takes it off the server and the device', () async {
      await writer.set(
        AvailabilityState.busy,
        expiresAt: now.add(const Duration(hours: 1)),
      );
      await writer.clear();

      expect(server.availability, isEmpty);
      expect(await held(), isEmpty);
      // As often as it is asked.
      await writer.clear();
    });

    test('a time that has passed, no connection, a server that lost the '
        'route: each has its own failure', () async {
      Future<AvailabilityFailure> failure(Future<void> Function() call) async {
        try {
          await call();
        } on AvailabilityException catch (e) {
          return e.failure;
        }
        fail('went through');
      }

      await engine.run();
      expect(
        await failure(
          () => writer.set(
            AvailabilityState.busy,
            expiresAt: now.subtract(const Duration(seconds: 1)),
          ),
        ),
        AvailabilityFailure.past,
      );
      server.wrongOnPurpose = true;
      expect(
        await failure(
          () => writer.set(
            AvailabilityState.busy,
            note: 'x' * 201,
            expiresAt: now.add(const Duration(hours: 1)),
          ),
        ),
        AvailabilityFailure.invalid,
      );

      server.offline = true;
      expect(await failure(writer.clear), AvailabilityFailure.offline);
      server.offline = false;

      expect(await known(), isTrue);
      server.availabilityRoute = false;
      expect(await failure(writer.clear), AvailabilityFailure.unsupported);
      // The device no longer offers it.
      expect(await known(), isFalse);
      expect(ended, 0);
    });
  });
}
