import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/reminders/area_reminder_settings.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_statistics.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/waste/waste_pickups.dart';

import '../support/fake_server.dart';

/// The reminder settings of waste and schedule: read with their areas,
/// saved with a connection, and what every refusal sets in motion.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late AreaStore store;
  late SyncEngine engine;
  late ReminderSettingsWriter writer;
  var refreshed = 0;
  var rights = 0;
  var ended = 0;
  var replanned = 0;

  const me = 1;
  final wasteSetting = RegExp(r'^/waste/reminder-settings/');
  final preferences = RegExp(r'^/schedule/preferences');

  setUp(() async {
    refreshed = rights = ended = replanned = 0;
    server = FakeServer()..clock = () => DateTime.utc(2026, 11, 28, 14);
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    final api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    engine = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: api,
      clock: () => DateTime.utc(2026, 11, 28, 14),
    )..readableModules = const {'shopping', 'tasks', 'waste', 'schedule'};
    writer = ReminderSettingsWriter(
      api: api,
      store: store,
      refresh: () async => refreshed++,
      refreshRights: () async => rights++,
      sessionEnded: () async => ended++,
      replan: () async => replanned++,
    );
    server
      ..wasteTypes[1] = 'Gelbe Tonne'
      ..wasteTypes[2] = 'Papier'
      ..setWasteReminder(me, 1, enabled: true, offsetDays: 0, time: '07:00')
      ..addWasteOccurrence('2026-11-29', 1, 'Gelbe Tonne')
      ..addScheduleMember(1, 'Dev Admin');
    await engine.run(fresh: true);
  });

  tearDown(() => db.close());

  Future<List<WasteReminderSetting>> waste() async =>
      wasteReminderSettings(await store.read(wasteArea));
  Future<ShiftLead?> lead() async =>
      shiftLeadOf(await store.read(scheduleArea));
  Future<WasteReminderSetting> paper() async =>
      (await waste()).firstWhere((s) => s.typeId == 2);

  group('reading', () {
    test('the settings of every kind of waste are on the device, beside the '
        'collections', () async {
      expect(
        [
          for (final s in await waste())
            (s.typeId, s.name, s.enabled, s.offsetDays, s.time),
        ],
        [
          (1, 'Gelbe Tonne', true, 0, '07:00'),
          (2, 'Papier', false, 1, '08:00'),
        ],
      );
      expect(
        comingPickups(await store.read(wasteArea), DateTime.utc(2026, 11, 28)),
        hasLength(1),
      );
    });

    test(
      'the lead time before a shift is on the device: none at first',
      () async {
        final held = await lead();
        expect(held, isNotNull);
        expect(held!.minutes, isNull);
      },
    );

    test('what is set elsewhere shows after the next read', () async {
      server
        ..setWasteReminder(me, 1, enabled: true, offsetDays: 1, time: '19:15')
        ..setShiftLead(me, 45);
      await engine.run(fresh: true);
      final yellow = (await waste()).first;
      expect((yellow.offsetDays, yellow.time), (1, '19:15'));
      expect((await lead())!.minutes, 45);
    });

    test(
      'a kind of waste that is deleted is gone after the next read',
      () async {
        server.wasteTypes.remove(2);
        await engine.run(fresh: true);
        expect([for (final s in await waste()) s.typeId], [1]);
      },
    );

    test('settings of somebody else are not the caller\'s', () async {
      server
        ..setWasteReminder(4, 2, enabled: true)
        ..setShiftLead(4, 30);
      await engine.run(fresh: true);
      expect((await paper()).enabled, isFalse);
      expect((await lead())!.minutes, isNull);
    });

    test('without the right to an area its settings are not asked for and '
        'not held', () async {
      final before = server.requests.length;
      engine.readableModules = const {'shopping', 'tasks'};
      await engine.run(fresh: true);
      expect(
        server.requests
            .skip(before)
            .where(
              (r) =>
                  r.contains('reminder-settings') || r.contains('preferences/'),
            ),
        isEmpty,
      );
      expect(await waste(), isEmpty);
      expect(await lead(), isNull);
    });
  });

  group('saving the reminder of a kind of waste', () {
    test('switching it on sends all three values, and the device holds the '
        'answer and plans anew', () async {
      final failure = await writer.setWaste(
        (await paper()).copyWith(enabled: true, offsetDays: 2, time: '18:30'),
      );
      expect(failure, isNull);
      expect(server.bodies['PUT /waste/reminder-settings/2'], {
        'enabled': true,
        'offset_days': 2,
        'delivery_time': '18:30',
      });
      final held = await paper();
      expect(
        (held.name, held.enabled, held.offsetDays, held.time),
        ('Papier', true, 2, '18:30'),
      );
      expect(replanned, 1);
    });

    test('switching it off keeps days and time', () async {
      final yellow = (await waste()).first;
      expect(await writer.setWaste(yellow.copyWith(enabled: false)), isNull);
      expect(server.bodies['PUT /waste/reminder-settings/1'], {
        'enabled': false,
        'offset_days': 0,
        'delivery_time': '07:00',
      });
      expect((await waste()).first.enabled, isFalse);
    });

    test('without a connection nothing is sent, nothing changes and nothing '
        'waits', () async {
      server.offline = true;
      final failure = await writer.setWaste(
        (await paper()).copyWith(enabled: true),
      );
      expect(failure, SettingFailure.offline);
      expect((await paper()).enabled, isFalse);
      expect(await OutboxQueue(db).next(), isNull);
      expect((refreshed, replanned), (0, 0));
    });

    test('a kind that is deleted: gone, and the area is read again', () async {
      final setting = (await paper()).copyWith(enabled: true);
      server.wasteTypes.remove(2);
      expect(await writer.setWaste(setting), SettingFailure.gone);
      expect(refreshed, 1);
    });

    test('a value the server does not take is invalid', () async {
      server.wrongOnPurpose = true;
      expect(
        await writer.setWaste((await paper()).copyWith(offsetDays: 15)),
        SettingFailure.invalid,
      );
      expect(
        await writer.setWaste((await paper()).copyWith(time: '25:00')),
        SettingFailure.invalid,
      );
      expect(replanned, 0);
    });

    test('read-only and no access read the rights again', () async {
      final setting = (await paper()).copyWith(enabled: true);
      server.areaAccess['waste'] = 'read';
      expect(await writer.setWaste(setting), SettingFailure.readOnly);
      server.areaAccess['waste'] = 'none';
      expect(await writer.setWaste(setting), SettingFailure.noAccess);
      expect(rights, 2);
    });

    test('an answer that got lost: unanswered, and the next read shows what '
        'the server keeps', () async {
      server.unanswered.add((method: 'PUT', path: wasteSetting));
      final failure = await writer.setWaste(
        (await paper()).copyWith(enabled: true),
      );
      expect(failure, SettingFailure.unanswered);
      expect(refreshed, 1);
      await engine.run(fresh: true);
      expect((await paper()).enabled, isTrue);
    });

    test('a server that cannot is temporary, a sign-in that ended is passed '
        'on', () async {
      final setting = (await paper()).copyWith(enabled: true);
      server.failures.add((method: 'PUT', path: wasteSetting, status: 503));
      expect(await writer.setWaste(setting), SettingFailure.temporary);
      server.failures.add((method: 'PUT', path: wasteSetting, status: 429));
      expect(await writer.setWaste(setting), SettingFailure.temporary);
      server.failures.add((method: 'PUT', path: wasteSetting, status: 401));
      expect(await writer.setWaste(setting), SettingFailure.signedOut);
      expect(ended, 1);
      expect((await paper()).enabled, isFalse);
    });
  });

  group('saving the lead time before a shift', () {
    test('a choice sends that one field, and the device holds the answer and '
        'plans anew', () async {
      server.schedulePreferences[me] = {
        'reminderOffsetMinutes': null,
        'weeklyHours': 38,
        'overtimeEnabled': false,
      };
      expect(await writer.setShiftLead(30), isNull);
      expect(server.bodies['PUT /schedule/preferences'], {
        'reminderOffsetMinutes': 30,
      });
      expect((await lead())!.minutes, 30);
      // What the app does not send stays as it was.
      expect(server.schedulePreferences[me]!['weeklyHours'], 38);
      expect(replanned, 1);
    });

    test('switching it off sends an empty lead time', () async {
      await writer.setShiftLead(60);
      expect(await writer.setShiftLead(null), isNull);
      expect(server.bodies['PUT /schedule/preferences'], {
        'reminderOffsetMinutes': null,
      });
      expect((await lead())!.minutes, isNull);
    });

    test('without a connection the old state stays', () async {
      server.offline = true;
      expect(await writer.setShiftLead(30), SettingFailure.offline);
      expect((await lead())!.minutes, isNull);
    });

    test('a value the server does not take is invalid', () async {
      server.wrongOnPurpose = true;
      expect(await writer.setShiftLead(1441), SettingFailure.invalid);
    });

    test('read access is enough, no access reads the rights again, a '
        'server that cannot is temporary', () async {
      server.areaAccess['schedule'] = 'read';
      expect(await writer.setShiftLead(30), isNull);
      expect(shiftLeadOf(await store.read(scheduleArea))!.minutes, 30);
      expect(rights, 0);
      server.areaAccess['schedule'] = 'none';
      expect(await writer.setShiftLead(60), SettingFailure.noAccess);
      expect(rights, 1);
      server.areaAccess['schedule'] = 'write';
      server.failures.add((method: 'PUT', path: preferences, status: 500));
      expect(await writer.setShiftLead(30), SettingFailure.temporary);
    });
  });

  group('weekly hours and overtime', () {
    Future<OvertimeSetting> held() async =>
        overtimeSettingOf(await store.read(scheduleArea));

    test('sends only the weekly hours, and the device holds them', () async {
      expect(await writer.setOvertime(weeklyHours: 35), isNull);
      expect(server.bodies['PUT /schedule/preferences'], {'weeklyHours': 35});
      final setting = await held();
      expect(setting.weeklyHours, 35);
      expect(setting.enabled, isTrue);
      expect(replanned, 0);
    });

    test('sends only the switch, and the rest stays', () async {
      server.setShiftLead(me, 60);
      await writer.setOvertime(weeklyHours: 30);
      expect(await writer.setOvertime(enabled: false), isNull);
      expect(server.bodies['PUT /schedule/preferences'], {
        'overtimeEnabled': false,
      });
      final setting = await held();
      expect(setting.enabled, isFalse);
      expect(setting.weeklyHours, 30);
      expect(shiftLeadOf(await store.read(scheduleArea))!.minutes, 60);
    });

    test('both go in one request', () async {
      expect(await writer.setOvertime(weeklyHours: 20, enabled: true), isNull);
      expect(server.bodies['PUT /schedule/preferences'], {
        'weeklyHours': 20,
        'overtimeEnabled': true,
      });
    });

    test('with nothing named nothing is sent', () async {
      final before = server.requests.length;
      expect(await writer.setOvertime(), isNull);
      expect(server.requests, hasLength(before));
    });

    test('read access is enough', () async {
      server.areaAccess['schedule'] = 'read';
      expect(await writer.setOvertime(weeklyHours: 38), isNull);
      expect((await held()).weeklyHours, 38);
    });

    test('hours the server does not take are invalid', () async {
      server.wrongOnPurpose = true;
      expect(
        await writer.setOvertime(weeklyHours: 169),
        SettingFailure.invalid,
      );
      expect(await writer.setOvertime(weeklyHours: 0), SettingFailure.invalid);
      expect((await held()).weeklyHours, isNull);
    });

    test('without a connection nothing changes, no access reads the '
        'rights again, an ended sign-in is reported', () async {
      server.offline = true;
      expect(await writer.setOvertime(weeklyHours: 35), SettingFailure.offline);
      server
        ..offline = false
        ..areaAccess['schedule'] = 'none';
      expect(await writer.setOvertime(enabled: false), SettingFailure.noAccess);
      expect(rights, 1);
      server
        ..areaAccess['schedule'] = 'write'
        ..credential = 'eine-andere';
      expect(
        await writer.setOvertime(enabled: false),
        SettingFailure.signedOut,
      );
      expect(ended, 1);
    });
  });
}
