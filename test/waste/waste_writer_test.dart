import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/waste/waste_import.dart';
import 'package:yuvomi_mobile/core/waste/waste_mappings.dart';
import 'package:yuvomi_mobile/core/waste/waste_pickups.dart';
import 'package:yuvomi_mobile/core/waste/waste_schedules.dart';
import 'package:yuvomi_mobile/core/waste/waste_sources.dart';
import 'package:yuvomi_mobile/core/waste/waste_types.dart';
import 'package:yuvomi_mobile/core/waste/waste_writer.dart';

import '../support/calendars.dart';
import '../support/fake_server.dart';

/// Moving, skipping and entering collections, filing and changing kinds
/// of waste, and what every refusal sets in motion.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late AreaStore store;
  late WasteWriter writer;
  var refreshed = 0;
  var rights = 0;
  var ended = 0;
  var keys = 0;
  // A Wednesday.
  final now = DateTime.utc(2026, 12, 9, 12);
  DateTime day(int month, int dayOfMonth, [int year = 2026]) =>
      DateTime.utc(year, month, dayOfMonth);

  ApiClient api() => ApiClient(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    httpClient: server.client,
  );

  /// Brings the device in line with the server, as a sync does.
  Future<void> pull() async => store.replace(
    wasteArea,
    await readWasteRows(api(), now),
    idOf: wasteRowId,
  );

  Future<List<WastePickupDay>> coming() async =>
      comingPickups(await store.read(wasteArea), day(12, 9));
  Future<List<String>> days([int type = 1]) async => [
    for (final pickup in await coming())
      if (pickup.typeId == type)
        '${pickup.day.month}/${pickup.day.day}'
            '${pickup.movedFrom == null ? '' : ' moved'}',
  ];
  Future<WasteOrigin> origin(int month, int dayOfMonth) async =>
      (await coming())
          .firstWhere((p) => p.day == day(month, dayOfMonth) && p.typeId == 1)
          .origins
          .first;
  List<String> since(int start) => [
    for (final request in server.requests.skip(start))
      if (!request.startsWith('GET')) request,
  ];

  setUp(() async {
    refreshed = rights = ended = keys = 0;
    server = FakeServer()..clock = () => now;
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    writer = WasteWriter(
      api: api(),
      store: store,
      clock: () => now,
      refresh: () async => refreshed++,
      refreshRights: () async => rights++,
      sessionEnded: () async => ended++,
      newKey: () => 'fresh-${++keys}',
    );
    server
      ..wasteTypes[1] = 'Papier'
      ..wasteTypes[2] = 'Gelbe Tonne'
      ..addWasteOccurrence('2026-12-14', 1, 'Papier')
      ..addWasteOccurrence('2026-12-21', 1, 'Papier')
      ..addWasteOccurrence('2026-12-28', 1, 'Papier')
      ..addWasteOccurrence('2026-12-16', 2, 'Gelbe Tonne');
    await pull();
  });

  tearDown(() => db.close());

  group('a collection of a rhythm', () {
    test('is moved onto another day, and the list is read again', () async {
      final start = server.requests.length;

      expect(await writer.move(await origin(12, 21), day(12, 23)), isNull);

      expect(since(start), ['PUT /waste/schedules/1/overrides/2026-12-21']);
      expect(server.bodies['PUT /waste/schedules/1/overrides/2026-12-21'], {
        'replacement_date': '2026-12-23',
        'note': null,
      });
      expect(await days(), ['12/14', '12/23 moved', '12/28']);
      final moved = (await coming()).firstWhere((p) => p.day == day(12, 23));
      expect(moved.movedFrom, day(12, 21));
      // The reminder settings are still there.
      expect(wasteTypesOf(await store.read(wasteArea)), hasLength(2));
      expect(refreshed, 0);
    });

    test('moved once more goes by the day of its rhythm', () async {
      await writer.move(await origin(12, 21), day(12, 23));
      final start = server.requests.length;

      expect(await writer.move(await origin(12, 23), day(12, 22)), isNull);

      expect(since(start), ['PUT /waste/schedules/1/overrides/2026-12-21']);
      expect(await days(), ['12/14', '12/22 moved', '12/28']);
    });

    test('is skipped and gone from the list; put back it is there '
        'again', () async {
      final skipped = await origin(12, 28);

      expect(await writer.skip(skipped), isNull);
      expect(server.bodies['PUT /waste/schedules/1/overrides/2026-12-28'], {
        'replacement_date': null,
        'note': null,
      });
      expect(await days(), ['12/14', '12/21']);

      expect(
        await writer.reset(skipped.scheduleId!, skipped.originalDay!),
        isNull,
      );
      expect(await days(), ['12/14', '12/21', '12/28']);
    });

    test('that was moved is put back onto its day; one that is back '
        'already is no failure', () async {
      await writer.move(await origin(12, 21), day(12, 23));

      expect(await writer.reset(1, day(12, 21)), isNull);
      expect(await days(), ['12/14', '12/21', '12/28']);

      expect(await writer.reset(1, day(12, 21)), isNull);
      expect(await days(), ['12/14', '12/21', '12/28']);
    });

    test('whose day is no collection of the rhythm any more says so, and '
        'the list is read again', () async {
      final stale = await origin(12, 21);
      server.wasteOccurrences.removeWhere((r) => r['date_key'] == '2026-12-21');

      expect(await writer.move(stale, day(12, 23)), WasteFailure.gone);
      expect(await days(), ['12/14', '12/28']);
    });
  });

  group('a collection entered for one day', () {
    PickupDraft tree({String note = 'Weihnachtsbaum'}) =>
        PickupDraft(typeId: 2, day: day(1, 9, 2027), note: note);

    test('is entered and stands in the list', () async {
      expect(await writer.addPickup(tree(), key: 'key-tree'), isNull);

      expect(server.bodies['POST /waste/pickups'], {
        'type_id': 2,
        'date': '2027-01-09',
        'note': 'Weihnachtsbaum',
      });
      expect(await days(2), ['12/16', '1/9']);
      final entered = (await coming()).last;
      expect(entered.origins.single.kind, WasteOriginKind.oneOff);
      expect(entered.origins.single.pickupId, 1);
    });

    test('without a note sends none', () async {
      await writer.addPickup(tree(note: '  '), key: 'k');
      expect(server.bodies['POST /waste/pickups'], {
        'type_id': 2,
        'date': '2027-01-09',
      });
    });

    test('sent again under the same key after an answer that got lost is '
        'entered once', () async {
      server.unanswered.add((method: 'POST', path: RegExp(r'/waste/pickups$')));

      expect(
        await writer.addPickup(tree(), key: 'key-tree'),
        WasteFailure.unanswered,
      );
      // The list was read again and shows it already.
      expect(await days(2), ['12/16', '1/9']);
      expect(await writer.addPickup(tree(), key: 'key-tree'), isNull);

      expect(server.wasteOneOffs, hasLength(1));
    });

    test('for a kind and day that have one already, and for a kind that '
        'is gone', () async {
      await writer.addPickup(tree(), key: 'k1');

      expect(
        await writer.addPickup(tree(note: ''), key: 'k2'),
        WasteFailure.exists,
      );
      expect(
        await writer.addPickup(
          PickupDraft(typeId: 9, day: day(1, 9, 2027)),
          key: 'k3',
        ),
        WasteFailure.gone,
      );
      expect(server.wasteOneOffs, hasLength(1));
    });

    test('is read with its day and note, changed with what changed only, '
        'and deleted', () async {
      await writer.addPickup(tree(), key: 'k1');

      final loaded = await writer.loadPickup(1);
      expect(loaded.failure, isNull);
      final before = loaded.pickup!;
      expect(
        (before.typeId, before.day, before.note),
        (2, day(1, 9, 2027), 'Weihnachtsbaum'),
      );

      final start = server.requests.length;
      expect(await writer.updatePickup(1, before, before), isNull);
      expect(since(start), isEmpty);

      expect(
        await writer.updatePickup(
          1,
          before,
          PickupDraft(typeId: 2, day: day(1, 10, 2027), note: 'Weihnachtsbaum'),
        ),
        isNull,
      );
      expect(server.bodies['PUT /waste/pickups/1'], {'date': '2027-01-10'});
      expect(await days(2), ['12/16', '1/10']);

      final moved = (await writer.loadPickup(1)).pickup!;
      await writer.updatePickup(
        1,
        moved,
        PickupDraft(typeId: 2, day: moved.day),
      );
      expect(server.bodies['PUT /waste/pickups/1'], {'note': null});
      expect(server.wasteOneOffs.single['note'], isNull);

      expect(await writer.deletePickup(1), isNull);
      expect(await days(2), ['12/16']);
      // Gone already is what was asked for.
      expect(await writer.deletePickup(1), isNull);
      expect((await writer.loadPickup(1)).failure, WasteFailure.gone);
    });

    test('a note may be five hundred signs long', () {
      expect(tree(note: 'n' * 500).noteTooLong, isFalse);
      expect(tree(note: 'n' * 501).noteTooLong, isTrue);
    });
  });

  group('refused', () {
    test('without a connection nothing changes', () async {
      final first = await origin(12, 14);
      server.offline = true;

      expect(await writer.skip(first), WasteFailure.offline);
      expect(
        await writer.addPickup(
          PickupDraft(typeId: 1, day: day(12, 30)),
          key: 'k',
        ),
        WasteFailure.offline,
      );
      expect(await days(), ['12/14', '12/21', '12/28']);
      expect(refreshed, 0);
    });

    test('an account that may only read: the rights are read again', () async {
      server.refusals.add((
        method: 'PUT',
        path: RegExp(r'/waste/schedules/'),
        status: 403,
        reason: 'module_read_only',
      ));

      expect(await writer.skip(await origin(12, 14)), WasteFailure.readOnly);
      expect(rights, 1);
      expect(await days(), ['12/14', '12/21', '12/28']);
    });

    test('a sign-in that ended is passed on, an error of the server '
        'changes nothing', () async {
      server.failures.add((
        method: 'PUT',
        path: RegExp(r'/waste/schedules/'),
        status: 401,
      ));
      expect(await writer.skip(await origin(12, 14)), WasteFailure.signedOut);
      expect(ended, 1);

      server.failures.add((
        method: 'DELETE',
        path: RegExp(r'/waste/schedules/'),
        status: 500,
      ));
      expect(await writer.reset(1, day(12, 14)), WasteFailure.temporary);
    });

    test('where the list cannot be read again, all areas are read when '
        'they can be', () async {
      server.failures.add((
        method: 'GET',
        path: RegExp(r'/waste/occurrences'),
        status: 500,
      ));

      expect(await writer.skip(await origin(12, 14)), isNull);

      expect(refreshed, 1);
      // What the device holds stays until then.
      expect(await days(), ['12/14', '12/21', '12/28']);
    });
  });

  group('a kind of waste', () {
    Future<List<WasteType>> kinds() async =>
        wasteKindsOf(await store.read(wasteArea));
    Future<List<String>> names() async => [
      for (final kind in await kinds())
        if (!kind.archived) kind.name,
    ];
    Future<WasteType> kind(String name) async =>
        (await kinds()).firstWhere((k) => k.name == name);

    test('is filed with name and colour and stands at the end, also to '
        'enter a collection for', () async {
      final start = server.requests.length;

      expect(
        await writer.addType(
          const WasteTypeDraft(name: ' Grünschnitt ', color: '#16A34A'),
          key: 'key-green',
        ),
        isNull,
      );

      expect(since(start), ['POST /waste/types']);
      expect(server.bodies['POST /waste/types'], {
        'name': 'Grünschnitt',
        'color': '#16A34A',
      });
      expect(await names(), ['Papier', 'Gelbe Tonne', 'Grünschnitt']);
      expect([
        for (final type in wasteTypesOf(await store.read(wasteArea))) type.name,
      ], contains('Grünschnitt'));
    });

    test('from a preset carries the icon of the web app', () async {
      await writer.addType(
        WasteTypeDraft(
          name: 'Glas',
          color: WasteTypePreset.glass.color,
          icon: WasteTypePreset.glass.icon,
        ),
        key: 'key-glass',
      );

      expect(server.bodies['POST /waste/types'], {
        'name': 'Glas',
        'color': '#059669',
        'icon': 'wine',
      });
      expect((await kind('Glas')).icon, 'wine');
    });

    test('sent again under the same key after an answer that got lost is '
        'filed once', () async {
      const draft = WasteTypeDraft(name: 'Glas', color: '#059669');
      server.unanswered.add((method: 'POST', path: RegExp(r'/waste/types$')));

      expect(
        await writer.addType(draft, key: 'key-glass'),
        WasteFailure.unanswered,
      );
      // The area was read again and shows it already.
      expect(await names(), contains('Glas'));
      expect(await writer.addType(draft, key: 'key-glass'), isNull);

      expect(server.wasteKinds.values.where((k) => k['name'] == 'Glas'), [
        isNotNull,
      ]);
    });

    test('is changed with what changed only, and its collections carry '
        'the new name', () async {
      final paper = await kind('Papier');
      final before = WasteTypeDraft.of(paper);
      final start = server.requests.length;

      expect(
        await writer.updateType(
          paper.id,
          before,
          WasteTypeDraft(name: 'Altpapier', color: paper.color),
        ),
        isNull,
      );

      expect(since(start), ['PUT /waste/types/1']);
      expect(server.bodies['PUT /waste/types/1'], {'name': 'Altpapier'});
      expect((await coming()).first.name, 'Altpapier');

      await writer.updateType(
        paper.id,
        before,
        WasteTypeDraft(name: paper.name, color: '#D97706'),
      );
      expect(server.bodies['PUT /waste/types/1'], {'color': '#D97706'});
    });

    test('with nothing changed nothing is sent', () async {
      final paper = await kind('Papier');
      final start = server.requests.length;

      expect(
        await writer.updateType(
          paper.id,
          WasteTypeDraft.of(paper),
          WasteTypeDraft(name: 'Papier ', color: paper.color),
        ),
        isNull,
      );

      expect(server.requests.skip(start), isEmpty);
    });

    test('that was deleted elsewhere says so, and the area is read '
        'again', () async {
      final yellow = await kind('Gelbe Tonne');
      server
        ..wasteKinds.remove(2)
        ..wasteTypes.remove(2);

      expect(
        await writer.updateType(
          yellow.id,
          WasteTypeDraft.of(yellow),
          const WasteTypeDraft(name: 'Gelb', color: '#22C55E'),
        ),
        WasteFailure.gone,
      );

      expect(await names(), ['Papier']);
    });

    test('is archived and no longer to choose; taken back out it is '
        'again', () async {
      expect(await writer.archiveType(2, archived: true), isNull);

      expect(server.bodies['PUT /waste/types/2'], {'archived': true});
      expect(await names(), ['Papier']);
      expect((await kind('Gelbe Tonne')).archived, isTrue);
      expect(
        [for (final type in wasteTypesOf(await store.read(wasteArea))) type.id],
        [1],
      );
      // Its collections stay.
      expect(await days(2), ['12/16']);

      expect(await writer.archiveType(2, archived: false), isNull);
      expect(server.bodies['PUT /waste/types/2'], {'archived': false});
      expect(await names(), ['Papier', 'Gelbe Tonne']);
    });

    test('is deleted; one that is gone already is no failure; one with '
        'collections stays', () async {
      server.addWasteType(3, 'Glas');
      await pull();

      expect(await writer.deleteType(3), isNull);
      expect(await names(), ['Papier', 'Gelbe Tonne']);
      expect(await writer.deleteType(3), isNull);

      expect(await writer.deleteType(1), WasteFailure.inUse);
      expect(await names(), ['Papier', 'Gelbe Tonne']);
    });

    test('is put before its neighbour by sending that one to the '
        'end', () async {
      server.addWasteType(3, 'Glas', sortOrder: 7);
      await pull();
      final held = await kinds();
      final start = server.requests.length;

      expect(await writer.orderTypes([held[0], held[2], held[1]]), isNull);

      expect(since(start), ['PUT /waste/types/2']);
      expect(server.wasteKinds[3]!['sort_order'], 7);
      expect(server.wasteKinds[2]!['sort_order'], 8);
      expect(await names(), ['Papier', 'Glas', 'Gelbe Tonne']);
    });

    test('where two kinds hold the same place, each gets its '
        'own', () async {
      server
        ..addWasteType(1, 'Papier', sortOrder: 4)
        ..addWasteType(2, 'Gelbe Tonne', sortOrder: 4)
        ..addWasteType(3, 'Glas', sortOrder: 9);
      await pull();
      final held = await kinds();

      expect(await writer.orderTypes([held[1], held[0], held[2]]), isNull);

      expect(
        [
          for (final id in [2, 1, 3]) server.wasteKinds[id]!['sort_order'],
        ],
        [4, 10, 11],
      );
      expect(await names(), ['Gelbe Tonne', 'Papier', 'Glas']);
    });

    test('an order that broke off half way is reached by asking '
        'again', () async {
      final held = await kinds();
      server.failures.add((
        method: 'PUT',
        path: RegExp(r'/waste/types/1$'),
        status: 500,
      ));

      expect(
        await writer.orderTypes([held[1], held[0]]),
        WasteFailure.temporary,
      );
      // No two kinds stand on one place.
      expect(
        server.wasteKinds[2]!['sort_order'],
        isNot(server.wasteKinds[1]!['sort_order']),
      );
      final after = await kinds();

      expect(
        await writer.orderTypes([
          after.firstWhere((k) => k.id == 2),
          after.firstWhere((k) => k.id == 1),
        ]),
        isNull,
      );
      expect(await names(), ['Gelbe Tonne', 'Papier']);
    });

    test('an order that is the one held sends nothing', () async {
      final start = server.requests.length;

      expect(await writer.orderTypes(await kinds()), isNull);

      expect(server.requests.skip(start), isEmpty);
    });

    test('stays on the device when a collection changes', () async {
      await writer.skip(await origin(12, 14));

      expect(await names(), ['Papier', 'Gelbe Tonne']);
    });

    test('without a connection nothing changes; an account that may only '
        'read has its rights read again', () async {
      server.offline = true;
      expect(
        await writer.addType(
          const WasteTypeDraft(name: 'Glas', color: '#059669'),
          key: 'k',
        ),
        WasteFailure.offline,
      );
      expect(await writer.archiveType(1, archived: true), WasteFailure.offline);
      expect(await writer.deleteType(2), WasteFailure.offline);
      server.offline = false;
      expect(await names(), ['Papier', 'Gelbe Tonne']);

      server.refusals.add((
        method: 'PUT',
        path: RegExp(r'/waste/types/'),
        status: 403,
        reason: 'module_read_only',
      ));
      expect(
        await writer.archiveType(1, archived: true),
        WasteFailure.readOnly,
      );
      expect(rights, 1);
    });

    test('where the area cannot be read again, all areas are read when '
        'they can be', () async {
      server.failures.add((
        method: 'GET',
        path: RegExp(r'/waste/types'),
        status: 500,
      ));

      expect(await writer.archiveType(2, archived: true), isNull);

      expect(refreshed, 1);
      expect(await names(), ['Papier', 'Gelbe Tonne']);
    });
  });

  group('a rhythm', () {
    Future<List<WasteSchedule>> rhythms() async =>
        wasteSchedulesOf(await store.read(wasteArea));
    // Every second Wednesday from 2026-12-16 on, until the end of June.
    final held = WasteScheduleDraft(
      kind: WasteRecurrence.weekly,
      anchor: day(12, 16),
      interval: 2,
      weekdays: const {3},
      validUntil: day(6, 30, 2027),
    );

    setUp(() async {
      server.addWasteSchedule(
        1,
        1,
        anchor: '2026-12-16',
        interval: 2,
        weekdays: 'WE',
        until: '2027-06-30',
      );
      await pull();
    });

    test('is read with the area', () async {
      final rhythm = (await rhythms()).single;

      expect(rhythm.typeId, 1);
      expect(rhythm.weekdays, {3});
      expect(WasteScheduleDraft.of(rhythm).changesOver(held), isEmpty);
    });

    test('is filed for a kind of waste, weekly or monthly', () async {
      final start = server.requests.length;

      expect(
        await writer.addSchedule(
          2,
          WasteScheduleDraft(
            kind: WasteRecurrence.weekly,
            anchor: day(12, 18),
            interval: 4,
            weekdays: const {5, 1},
          ),
          key: 'key-weekly',
        ),
        isNull,
      );

      expect(since(start), ['POST /waste/schedules']);
      expect(server.bodies['POST /waste/schedules'], {
        'type_id': 2,
        'recurrence_kind': 'weekly',
        'anchor_date': '2026-12-18',
        'interval': 4,
        'weekdays': ['MO', 'FR'],
        'active': true,
      });
      expect([for (final r in await rhythms()) r.typeId], [1, 2]);

      await writer.addSchedule(
        2,
        WasteScheduleDraft(
          kind: WasteRecurrence.monthWeekday,
          anchor: day(1, 12, 2027),
        ),
        key: 'key-monthly',
      );
      expect(server.bodies['POST /waste/schedules'], {
        'type_id': 2,
        'recurrence_kind': 'monthly_ordinal_weekday',
        'anchor_date': '2027-01-12',
        'interval': 1,
        'weekdays': ['TU'],
        'month_day': 2,
        'active': true,
      });
      expect((await rhythms()).last.monthDay, 2);

      await writer.addSchedule(
        2,
        WasteScheduleDraft(
          kind: WasteRecurrence.monthDay,
          anchor: day(2, 28, 2027),
          last: true,
        ),
        key: 'key-last',
      );
      expect(server.bodies['POST /waste/schedules']!['month_day'], -1);
      expect(server.wasteSchedules, hasLength(4));
    });

    test('sent again under the same key after an answer that got lost is '
        'filed once', () async {
      final draft = WasteScheduleDraft(
        kind: WasteRecurrence.weekly,
        anchor: day(12, 18),
        weekdays: const {5},
      );
      server.unanswered.add((
        method: 'POST',
        path: RegExp(r'/waste/schedules$'),
      ));

      expect(
        await writer.addSchedule(2, draft, key: 'key-fr'),
        WasteFailure.unanswered,
      );
      // The area was read again and shows it already.
      expect(await rhythms(), hasLength(2));
      expect(await writer.addSchedule(2, draft, key: 'key-fr'), isNull);

      expect(server.wasteSchedules, hasLength(2));
    });

    test('is changed with what changed only', () async {
      final start = server.requests.length;

      expect(
        await writer.updateSchedule(1, held, held.copyWith(interval: 4)),
        isNull,
      );
      expect(since(start), ['PUT /waste/schedules/1']);
      expect(server.bodies['PUT /waste/schedules/1'], {'interval': 4});
      expect((await rhythms()).single.interval, 4);

      await writer.updateSchedule(
        1,
        held,
        held.copyWith(validUntil: () => null, active: false),
      );
      expect(server.bodies['PUT /waste/schedules/1'], {
        'valid_until': null,
        'active': false,
      });
      final paused = (await rhythms()).single;
      expect(paused.validUntil, isNull);
      expect(paused.active, isFalse);
      // The distance of the change before stays.
      expect(paused.interval, 4);
    });

    test('takes another way of repeating with all that belongs to '
        'it', () async {
      final monthly = held
          .withKind(WasteRecurrence.monthDay)
          .copyWith(anchor: day(1, 15, 2027), interval: 1);

      expect(await writer.updateSchedule(1, held, monthly), isNull);

      expect(server.bodies['PUT /waste/schedules/1'], {
        'recurrence_kind': 'monthly_fixed_day',
        'anchor_date': '2027-01-15',
        'interval': 1,
        'weekdays': null,
        'month_day': 15,
      });
      final rhythm = (await rhythms()).single;
      expect(rhythm.kind, WasteRecurrence.monthDay);
      expect(rhythm.monthDay, 15);
      expect(rhythm.weekdays, isEmpty);
    });

    test('with nothing changed nothing is sent', () async {
      final start = server.requests.length;

      expect(
        await writer.updateSchedule(1, held, held.copyWith(interval: 2)),
        isNull,
      );

      expect(server.requests.skip(start), isEmpty);
    });

    test('that was deleted elsewhere says so, and the area is read '
        'again', () async {
      server.wasteSchedules.clear();

      expect(
        await writer.updateSchedule(1, held, held.copyWith(interval: 3)),
        WasteFailure.gone,
      );

      expect(await rhythms(), isEmpty);
    });

    test('is deleted with its collections; one that is gone already is '
        'no failure', () async {
      expect(await days(), isNotEmpty);

      expect(await writer.deleteSchedule(1), isNull);

      expect(await rhythms(), isEmpty);
      expect(await days(), isEmpty);
      expect(await writer.deleteSchedule(1), isNull);
    });

    test('for a kind that was deleted says so', () async {
      expect(
        await writer.addSchedule(
          99,
          WasteScheduleDraft.starting(day(12, 9)),
          key: 'k',
        ),
        WasteFailure.gone,
      );
    });

    test('keeps its kind of waste from being deleted', () async {
      server.addWasteType(3, 'Glas');
      server.addWasteSchedule(2, 3, anchor: '2026-12-18', weekdays: 'FR');
      await pull();

      expect(await writer.deleteType(3), WasteFailure.inUse);
      expect(await writer.deleteSchedule(2), isNull);
      expect(await writer.deleteType(3), isNull);
    });

    test('the area is read again when asked for', () async {
      server.addWasteSchedule(2, 2, anchor: '2026-12-18', weekdays: 'FR');

      await writer.readAgain();

      expect(await rhythms(), hasLength(2));
    });

    test('without a connection nothing changes; an account that may only '
        'read has its rights read again', () async {
      server.offline = true;
      expect(
        await writer.addSchedule(
          2,
          WasteScheduleDraft.starting(day(12, 9)),
          key: 'k',
        ),
        WasteFailure.offline,
      );
      expect(
        await writer.updateSchedule(1, held, held.copyWith(interval: 4)),
        WasteFailure.offline,
      );
      expect(await writer.deleteSchedule(1), WasteFailure.offline);
      server.offline = false;
      expect(server.wasteSchedules.single['interval'], 2);

      server.refusals.add((
        method: 'PUT',
        path: RegExp(r'/waste/schedules/1$'),
        status: 403,
        reason: 'module_read_only',
      ));
      expect(
        await writer.updateSchedule(1, held, held.copyWith(interval: 4)),
        WasteFailure.readOnly,
      );
      expect(rights, 1);
    });
  });

  group('a calendar', () {
    // Two wordings the household has kinds for, one that names two bins,
    // and one nobody wants.
    final file = calendarOf([
      ('2026-12-15', 'Papier'),
      ('2027-01-12', 'Papier'),
      ('2026-12-18', 'Gelbe Tonne *'),
      ('2026-12-22', 'Bio + Papier'),
      ('2026-12-29', 'Weihnachtsbaum'),
    ]);
    // The next one: a collection of paper gone, one of the bin more.
    final next = calendarOf([
      ('2026-12-15', 'Papier'),
      ('2026-12-18', 'Gelbe Tonne *'),
      ('2027-01-15', 'Gelbe Tonne'),
      ('2026-12-22', 'Bio + Papier'),
      ('2026-12-29', 'Weihnachtsbaum'),
      ('2027-01-20', 'Schadstoffmobil'),
    ]);

    Future<List<WasteSource>> sources() async =>
        wasteSourcesOf(await store.read(wasteArea));
    Future<List<String>> kinds() async => [
      for (final kind in wasteKindsOf(await store.read(wasteArea))) kind.name,
    ];
    Future<List<String>> imported() async => [
      for (final pickup in await coming())
        for (final origin in pickup.origins)
          if (origin.kind == WasteOriginKind.import)
            '${pickup.day.month}/${pickup.day.day} ${pickup.name} '
                '(${origin.sourceName})',
    ];
    Future<WasteImportDraft> draft(String ics, {int? sourceId}) async {
      final made = await writer.previewImport(ics, sourceId: sourceId);
      expect(made.failure, isNull);
      final held = await store.read(wasteArea);
      return WasteImportDraft.starting(made.preview!, {
        for (final kind in wasteKindsOf(held)) kind.id,
      }, name: 'Abfuhr 2027');
    }

    /// Paper and bin as suggested, the two bins as paper and a new kind
    /// "Bio", the tree left out.
    Future<WasteImportDraft> decided(String ics, {int? sourceId}) async =>
        (await draft(ics, sourceId: sourceId))
            .withChoice(
              'bio + papier',
              const WasteLabelChoice(
                typeIds: {1},
                createNew: true,
                newName: 'Bio',
              ),
            )
            .withChoice('weihnachtsbaum', const WasteLabelChoice());
    Future<int> readIn() async {
      final done = await writer.commitImport(
        file,
        await decided(file),
        key: 'key-file',
      );
      expect(done.failure, isNull);
      return server.wasteSources.single['id'] as int;
    }

    test('file is looked at without filing anything', () async {
      final start = server.requests.length;

      final made = await writer.previewImport(file);

      expect(made.failure, isNull);
      final preview = made.preview!;
      expect(preview.events, 5);
      expect(preview.pickups, 5);
      expect(preview.coverageStart, day(12, 15));
      expect(preview.coverageEnd, day(1, 12, 2027));
      expect(
        [
          for (final label in preview.labels)
            '${label.label} ${label.count} ${label.suggested}',
        ],
        [
          'Bio + Papier 1 null',
          'Gelbe Tonne * 1 2',
          'Papier 2 1',
          'Weihnachtsbaum 1 null',
        ],
      );
      expect(preview.sourceId, isNull);
      expect(server.requests.skip(start), ['POST /waste/import/preview']);
      expect(server.wasteSources, isEmpty);
      expect(server.wasteKinds, hasLength(2));
    });

    test('file names what the server left out and what it cannot '
        'read', () async {
      final made = await writer.previewImport(
        calendarOf(
          [('2026-12-15', 'Papier')],
          more: [
            cancelledEntry('c1', '2026-12-17', 'Papier'),
            endlessEntry('u1', '2026-12-19', 'Glas'),
          ],
        ),
      );

      final preview = made.preview!;
      expect(preview.notes.single.code, 'cancelled_excluded');
      expect(preview.notes.single.count, 1);
      expect(preview.blocking.single.code, 'unbounded_recurrence');
      expect(preview.blocking.single.name, 'Glas');
    });

    test('file the server does not take says why', () async {
      expect(
        (await writer.previewImport('Hallo, kein Kalender.')).failure,
        WasteFailure.noEvents,
      );
      server.wasteImportEventCap = 2;
      expect((await writer.previewImport(file)).failure, WasteFailure.tooMany);
      server.wasteImportMaxLength = 50;
      expect((await writer.previewImport(file)).failure, WasteFailure.tooLarge);
    });

    test('preview that got no answer leaves nothing to read again', () async {
      server.unanswered.add((
        method: 'POST',
        path: RegExp(r'/waste/import/preview$'),
      ));
      final start = server.requests.length;

      expect(
        (await writer.previewImport(file)).failure,
        WasteFailure.unanswered,
      );

      expect(server.requests.skip(start), ['POST /waste/import/preview']);
    });

    test('is read in with its decisions: calendar, new kind and '
        'collections come together', () async {
      final ready = await decided(file);
      final start = server.requests.length;

      final done = await writer.commitImport(file, ready, key: 'key-file');

      expect(done.failure, isNull);
      expect(since(start), ['POST /waste/import/commit']);
      final body = {...server.bodies['POST /waste/import/commit']!}
        ..remove('ics');
      expect(body, {
        'name': 'Abfuhr 2027',
        'mappings': [
          {
            'normalized_label': 'bio + papier',
            'type_ids': [1],
            'new_type': {'name': 'Bio'},
          },
          {
            'normalized_label': 'gelbe tonne',
            'type_ids': [2],
          },
          {
            'normalized_label': 'papier',
            'type_ids': [1],
          },
          {'normalized_label': 'weihnachtsbaum', 'ignored': true},
        ],
        'skip_event_keys': <String>[],
        'preview_digest': ready.preview.digest,
      });
      final result = done.result!;
      expect(result.sourceName, 'Abfuhr 2027');
      // Paper twice, the bin, and the two bins of one day.
      expect(result.added, 5);
      expect(result.removed, 0);

      // The device holds all of it.
      final calendar = (await sources()).single;
      expect(calendar.name, 'Abfuhr 2027');
      expect(calendar.fromUrl, isFalse);
      expect(calendar.coverageEnd, day(1, 12, 2027));
      expect(await kinds(), ['Papier', 'Gelbe Tonne', 'Bio']);
      expect(await imported(), [
        '12/15 Papier (Abfuhr 2027)',
        '12/18 Gelbe Tonne (Abfuhr 2027)',
        '12/22 Papier (Abfuhr 2027)',
        '12/22 Bio (Abfuhr 2027)',
        '1/12 Papier (Abfuhr 2027)',
      ]);
    });

    test('with an entry the server cannot read goes once that is '
        'agreed to', () async {
      final ics = calendarOf(
        [('2026-12-15', 'Papier')],
        more: [endlessEntry('u1', '2026-12-19', 'Glas')],
      );
      final ready = await draft(ics);

      expect(
        (await writer.commitImport(ics, ready, key: 'k1')).failure,
        WasteFailure.invalid,
      );
      expect(server.wasteSources, isEmpty);

      final done = await writer.commitImport(
        ics,
        ready.copyWith(skipBlocked: true),
        key: 'k2',
      );
      expect(done.failure, isNull);
      expect(server.bodies['POST /waste/import/commit']!['skip_event_keys'], [
        'uid:u1',
      ]);
      expect(await imported(), ['12/15 Papier (Abfuhr 2027)']);
    });

    test('sent again under the same key after an answer that got lost '
        'is there once', () async {
      final ready = await decided(file);
      server.unanswered.add((
        method: 'POST',
        path: RegExp(r'/waste/import/commit$'),
      ));

      final lost = await writer.commitImport(file, ready, key: 'key-file');
      expect(lost.failure, WasteFailure.unanswered);
      // The area was read again and shows it already.
      expect(await sources(), hasLength(1));

      final done = await writer.commitImport(file, ready, key: 'key-file');
      expect(done.failure, isNull);
      expect(done.result!.added, 5);
      expect(server.wasteSources, hasLength(1));
      expect(server.wasteKinds, hasLength(3));
    });

    test('is not read in from a preview that no longer holds', () async {
      // The decisions were made for another file.
      final other = await decided(file);

      final done = await writer.commitImport(next, other, key: 'k');

      expect(done.failure, WasteFailure.stale);
      expect(server.wasteSources, isEmpty);
      expect(server.wasteKinds, hasLength(2));
    });

    test('is not read in for a kind of waste that was deleted, and the '
        'kinds are read again', () async {
      final ready = await decided(file);
      server
        ..wasteKinds.remove(2)
        ..wasteTypes.remove(2);

      final done = await writer.commitImport(file, ready, key: 'k');

      expect(done.failure, WasteFailure.kindGone);
      expect(server.wasteSources, isEmpty);
      // Nothing was filed half: no new kind either.
      expect(await kinds(), ['Papier']);
    });

    test('is read in again from a new file: the decisions of the last '
        'time are there, and its days are replaced', () async {
      final id = await readIn();

      final made = await writer.previewImport(next, sourceId: id);
      final preview = made.preview!;
      expect(preview.sourceId, id);
      expect(preview.expectedVersion, 1);
      final bio = server.wasteKinds.values.firstWhere(
        (kind) => kind['name'] == 'Bio',
      )['id'];
      expect(
        {
          for (final label in preview.labels)
            label.key: label.rememberedIgnored
                ? 'left out'
                : label.remembered.join(','),
        },
        {
          'bio + papier': '1,$bio',
          'gelbe tonne': '2',
          'papier': '1',
          'schadstoffmobil': '',
          'weihnachtsbaum': 'left out',
        },
      );

      final held = await store.read(wasteArea);
      final again = WasteImportDraft.starting(preview, {
        for (final kind in wasteKindsOf(held)) kind.id,
      }).withChoice('schadstoffmobil', const WasteLabelChoice());
      expect(again.choices['bio + papier']!.typeIds, {1, bio});
      expect(again.choices['weihnachtsbaum']!.ignored, isTrue);
      final start = server.requests.length;

      final done = await writer.commitImport(next, again, key: 'key-next');

      expect(done.failure, isNull);
      expect(since(start), ['POST /waste/sources/$id/reimport/commit']);
      final body = server.bodies['POST /waste/sources/$id/reimport/commit']!;
      expect(body['expected_version'], 1);
      expect(body.containsKey('name'), isFalse);
      expect(done.result!.sourceName, 'Abfuhr 2027');
      expect(done.result!.added, 1);
      expect(done.result!.removed, 1);
      expect((await sources()).single.version, 2);
      expect(await imported(), [
        '12/15 Papier (Abfuhr 2027)',
        '12/18 Gelbe Tonne (Abfuhr 2027)',
        '12/22 Papier (Abfuhr 2027)',
        '12/22 Bio (Abfuhr 2027)',
        '1/15 Gelbe Tonne (Abfuhr 2027)',
      ]);
    });

    test('that somebody else read in meanwhile wants a new '
        'preview', () async {
      final id = await readIn();
      final again = await draft(next, sourceId: id);
      server.wasteSources.single['version'] = 2;

      final done = await writer.commitImport(
        next,
        again.withChoice('schadstoffmobil', const WasteLabelChoice()),
        key: 'k',
      );

      expect(done.failure, WasteFailure.stale);
      // Read again, the device knows the version the next preview is for.
      expect((await sources()).single.version, 2);
    });

    test('that was deleted meanwhile cannot be read in again', () async {
      final id = await readIn();
      final again = await draft(next, sourceId: id);
      server.wasteSources.clear();

      expect(
        (await writer.commitImport(next, again, key: 'k')).failure,
        WasteFailure.gone,
      );
      expect(await sources(), isEmpty);
      expect(
        (await writer.previewImport(next, sourceId: id)).failure,
        WasteFailure.gone,
      );
    });

    test('takes another name, and its collections say so', () async {
      final id = await readIn();
      final start = server.requests.length;

      expect(await writer.renameSource(id, ' Abfuhrkalender Stadt '), isNull);

      expect(since(start), ['PUT /waste/sources/$id']);
      expect(server.bodies['PUT /waste/sources/$id'], {
        'name': 'Abfuhrkalender Stadt',
      });
      expect((await sources()).single.name, 'Abfuhrkalender Stadt');
      expect((await imported()).first, '12/15 Papier (Abfuhrkalender Stadt)');
    });

    test('is deleted with its collections; the kinds stay, and one that '
        'is gone already is no failure', () async {
      final id = await readIn();

      expect(await writer.deleteSource(id), isNull);

      expect(await sources(), isEmpty);
      expect(await imported(), isEmpty);
      expect(await kinds(), ['Papier', 'Gelbe Tonne', 'Bio']);
      // The collections of the rhythm are untouched.
      expect(await days(), ['12/14', '12/21', '12/28']);
      expect(await writer.deleteSource(id), isNull);
      expect(await writer.renameSource(id, 'x'), WasteFailure.gone);
    });

    test('without a connection nothing happens; an account that may '
        'only read has its rights read again', () async {
      final id = await readIn();
      final ready = await decided(next);
      server.offline = true;
      expect((await writer.previewImport(file)).failure, WasteFailure.offline);
      expect(
        (await writer.commitImport(next, ready, key: 'k')).failure,
        WasteFailure.offline,
      );
      expect(await writer.renameSource(id, 'x'), WasteFailure.offline);
      expect(await writer.deleteSource(id), WasteFailure.offline);
      server.offline = false;
      expect(server.wasteSources.single['name'], 'Abfuhr 2027');

      server.refusals.add((
        method: 'POST',
        path: RegExp(r'/waste/import/commit$'),
        status: 403,
        reason: 'module_read_only',
      ));
      expect(
        (await writer.commitImport(next, ready, key: 'k2')).failure,
        WasteFailure.readOnly,
      );
      expect(rights, 1);
      expect(server.wasteSources, hasLength(1));
    });
  });

  group('a subscription', () {
    const address = 'https://stadt.example/abfuhr.ics';
    final feed = calendarOf([
      ('2026-12-15', 'Papier'),
      ('2026-12-18', 'Gelbe Tonne'),
    ]);
    const draft = WasteUrlDraft(name: 'Stadtwerke', url: address);

    Future<List<WasteSource>> sources() async =>
        wasteSourcesOf(await store.read(wasteArea));
    Future<List<String>> imported() async => [
      for (final pickup in await coming())
        for (final origin in pickup.origins)
          if (origin.kind == WasteOriginKind.import)
            '${pickup.day.month}/${pickup.day.day} ${pickup.name}',
    ];

    /// What the page of the wordings holds for the calendar [id]: every
    /// wording as it starts.
    Future<WasteImportDraft> decisions(int id) async {
      final made = await writer.previewImport(null, sourceId: id);
      expect(made.failure, isNull);
      return WasteImportDraft.starting(made.preview!, {
        for (final kind in wasteKindsOf(await store.read(wasteArea))) kind.id,
      });
    }

    /// Subscribes to [address] and reads it in, every wording as the
    /// kind of its name.
    Future<WasteSource> subscribed() async {
      server.wasteFeeds[address] = feed;
      final made = await writer.addUrlSource(draft, key: 'k-sub');
      final id = made.done!.source.id;
      final read = await writer.commitImport(
        null,
        await decisions(id),
        key: 'k-map',
      );
      expect(read.failure, isNull);
      return (await sources()).single;
    }

    test('is filed and fetched at once; the first time its wordings wait '
        'for a decision', () async {
      server.wasteFeeds[address] = feed;
      final start = server.requests.length;

      final made = await writer.addUrlSource(draft, key: 'k1');

      expect(made.failure, isNull);
      expect(made.done!.outcome, WasteRefreshOutcome.needsMapping);
      expect(made.done!.source.name, 'Stadtwerke');
      expect(since(start), ['POST /waste/sources']);
      expect(server.bodies['POST /waste/sources'], {
        'name': 'Stadtwerke',
        'url': address,
        'refresh_interval_minutes': 1440,
      });
      final source = (await sources()).single;
      expect(source.fromUrl, isTrue);
      expect(source.url, address);
      expect(source.refreshMinutes, 1440);
      expect(source.needsMapping, isTrue);
      expect(source.everRead, isFalse);
      expect(source.nextAttempt, isNull);
      expect(await imported(), isEmpty);
    });

    test('is decided about without a file, and read in', () async {
      final source = await subscribed();

      final id = source.id;
      expect(
        server.bodies['POST /waste/sources/$id/reimport/preview'],
        isEmpty,
      );
      final sent = server.bodies['POST /waste/sources/$id/reimport/commit']!;
      expect(sent.containsKey('ics'), isFalse);
      expect(sent['expected_version'], 0);
      expect(source.needsMapping, isFalse);
      expect(source.everRead, isTrue);
      expect(source.nextAttempt, isNotNull);
      expect(source.coverageStart, day(12, 15));
      expect(await imported(), ['12/15 Papier', '12/18 Gelbe Tonne']);
    });

    test('whose address nobody answers at is there all the same and '
        'says why', () async {
      final made = await writer.addUrlSource(draft, key: 'k1');

      expect(made.failure, isNull);
      expect(made.done!.outcome, WasteRefreshOutcome.failed);
      expect(made.done!.problem, WasteFetchProblem.unreachable);
      final source = (await sources()).single;
      expect(source.fetchProblem, WasteFetchProblem.unreachable);
      expect(source.everRead, isFalse);
      expect(source.needsMapping, isFalse);
      expect(source.nextAttempt, isNotNull);
    });

    test('is refused where the server takes only https', () async {
      final made = await writer.addUrlSource(
        draft.copyWith(url: 'http://stadt.example/abfuhr.ics'),
        key: 'k1',
      );

      expect(made.failure, WasteFailure.urlNotHttps);
      expect(made.done, isNull);
      expect(await sources(), isEmpty);

      // A server that fetches inside its own network takes it.
      server
        ..wasteHttpsOnly = false
        ..wasteFeeds['http://stadt.example/abfuhr.ics'] = feed;
      final allowed = await writer.addUrlSource(
        draft.copyWith(url: 'http://stadt.example/abfuhr.ics'),
        key: 'k2',
      );
      expect(allowed.done!.outcome, WasteRefreshOutcome.needsMapping);
    });

    test('whose answer got lost is there once', () async {
      server.wasteFeeds[address] = feed;
      server.unanswered.add((method: 'POST', path: RegExp(r'/waste/sources$')));

      final first = await writer.addUrlSource(draft, key: 'k1');

      expect(first.failure, WasteFailure.unanswered);
      // The device read again: the calendar is there.
      expect(await sources(), hasLength(1));

      final second = await writer.addUrlSource(draft, key: 'k1');

      expect(second.done!.outcome, WasteRefreshOutcome.needsMapping);
      expect(server.wasteSources, hasLength(1));
      expect(second.done!.source.id, (await sources()).single.id);
    });

    test('to a calendar the server cannot evaluate is not filed', () async {
      server
        ..wasteFeeds[address] = feed
        ..wasteImportEventCap = 1;

      final made = await writer.addUrlSource(draft, key: 'k1');

      expect(made.failure, WasteFailure.tooMany);
      expect(server.wasteSources, isEmpty);
      expect(await sources(), isEmpty);
    });

    test('fetched by hand is read in without asking where every wording '
        'is decided', () async {
      final source = await subscribed();
      server.wasteFeeds[address] = calendarOf([
        ('2026-12-15', 'Papier'),
        ('2026-12-19', 'Gelbe Tonne'),
      ]);
      final start = server.requests.length;

      final made = await writer.refreshSource(source.id);

      expect(since(start), ['POST /waste/sources/${source.id}/refresh']);
      expect(made.failure, isNull);
      final done = made.done!;
      expect(done.outcome, WasteRefreshOutcome.committed);
      expect((done.added, done.changed, done.removed), (1, 0, 1));
      expect(await imported(), ['12/15 Papier', '12/19 Gelbe Tonne']);
      expect((await sources()).single.version, source.version + 1);
    });

    test('fetched by hand says when nothing changed', () async {
      final source = await subscribed();

      final made = await writer.refreshSource(source.id);

      expect(made.done!.outcome, WasteRefreshOutcome.unchanged);
      expect((await sources()).single.version, source.version);
    });

    test('that names a new wording waits for a decision again, and what '
        'held before is remembered', () async {
      final source = await subscribed();
      server.wasteFeeds[address] = calendarOf([
        ('2026-12-15', 'Papier'),
        ('2026-12-18', 'Gelbe Tonne'),
        ('2026-12-22', 'Biotonne'),
      ]);

      final made = await writer.refreshSource(source.id);

      expect(made.done!.outcome, WasteRefreshOutcome.needsMapping);
      final open = (await sources()).single;
      expect(open.needsMapping, isTrue);
      expect(open.nextAttempt, isNull);
      expect(open.version, source.version);
      expect(await imported(), ['12/15 Papier', '12/18 Gelbe Tonne']);

      final decided = await decisions(source.id);
      expect(decided.choices['papier']!.typeIds, {1});
      expect(decided.choices['gelbe tonne']!.typeIds, {2});
      expect(decided.choices['biotonne']!.createNew, isTrue);
      final read = await writer.commitImport(null, decided, key: 'k-bio');

      expect(read.failure, isNull);
      expect(read.result!.added, 1);
      expect(await imported(), [
        '12/15 Papier',
        '12/18 Gelbe Tonne',
        '12/22 Biotonne',
      ]);
      expect((await sources()).single.needsMapping, isFalse);
    });

    test('whose fetch fails keeps what was read in and says why until a '
        'fetch goes well', () async {
      final source = await subscribed();
      server.wasteFeeds[address] = 404;

      final made = await writer.refreshSource(source.id);

      expect(made.failure, isNull);
      expect(made.done!.outcome, WasteRefreshOutcome.failed);
      expect(made.done!.problem, WasteFetchProblem.status);
      final failed = (await sources()).single;
      expect(failed.fetchProblem, WasteFetchProblem.status);
      expect(failed.failedStatus, 404);
      expect(failed.nextAttempt, isNotNull);
      expect(await imported(), ['12/15 Papier', '12/18 Gelbe Tonne']);

      server.wasteFeeds[address] = 'Wartungsarbeiten';
      expect(
        (await writer.refreshSource(source.id)).done!.problem,
        WasteFetchProblem.noEvents,
      );
      server.wasteFeeds.remove(address);
      expect(
        (await writer.refreshSource(source.id)).done!.problem,
        WasteFetchProblem.unreachable,
      );

      server.wasteFeeds[address] = feed;
      expect(
        (await writer.refreshSource(source.id)).done!.outcome,
        WasteRefreshOutcome.unchanged,
      );
      expect((await sources()).single.fetchProblem, isNull);
    });

    test('that the server is fetching already says so', () async {
      final source = await subscribed();
      server.wasteFetching.add(source.id);

      final made = await writer.refreshSource(source.id);

      expect(made.failure, WasteFailure.busy);
      expect(made.done, isNull);
    });

    test('that was deleted meanwhile is gone from the device, too', () async {
      final source = await subscribed();
      server.wasteSources.clear();

      final made = await writer.refreshSource(source.id);

      expect(made.failure, WasteFailure.gone);
      expect(await sources(), isEmpty);
    });

    test('is not fetched without a connection', () async {
      final source = await subscribed();
      server.offline = true;

      expect(
        (await writer.refreshSource(source.id)).failure,
        WasteFailure.offline,
      );
      expect(
        (await writer.addUrlSource(draft, key: 'k9')).failure,
        WasteFailure.offline,
      );
    });

    test('has nothing to decide where its address gives what is read '
        'in', () async {
      final source = await subscribed();

      final made = await writer.previewImport(null, sourceId: source.id);

      expect(made.preview, isNull);
      expect(made.failure, WasteFailure.nothingNew);
    });

    test('cannot be decided about while its address fails', () async {
      final source = await subscribed();
      Future<WasteFailure?> look() async =>
          (await writer.previewImport(null, sourceId: source.id)).failure;

      server.wasteFeeds[address] = 503;
      expect(await look(), WasteFailure.fetchStatus);
      server.wasteFeeds.remove(address);
      expect(await look(), WasteFailure.fetchUnreachable);
      server.wasteFeeds[address] = 'Wartungsarbeiten';
      expect(await look(), WasteFailure.fetchNoEvents);
      // None of it is written onto the calendar.
      await writer.readAgain();
      expect((await sources()).single.fetchProblem, isNull);
    });

    test('whose address went back while the person decided is told so, '
        'and nothing is read in', () async {
      final source = await subscribed();
      server.wasteFeeds[address] = calendarOf([
        ('2026-12-15', 'Papier'),
        ('2026-12-22', 'Biotonne'),
      ]);
      await writer.refreshSource(source.id);
      final decided = await decisions(source.id);
      server.wasteFeeds[address] = feed;

      final read = await writer.commitImport(null, decided, key: 'k-back');

      expect(read.result, isNull);
      expect(read.failure, WasteFailure.nothingNew);
      expect(await imported(), ['12/15 Papier', '12/18 Gelbe Tonne']);
    });
  });

  group('the mappings of a calendar', () {
    setUp(() async {
      server
        ..wasteTypes[8] = 'Biotonne'
        ..addWasteSource(
          6,
          'Abfuhr 2027',
          version: 2,
          mappings: {
            'bio + papier': [1, 8],
            'biotonne': [8],
            'papier': [1],
            'weihnachtsbaum': [],
          },
        )
        ..wasteMappingLabels['6:bio + papier'] = 'Bio + Papier'
        ..addWasteImported('2026-12-15', 1, 'Papier', 6);
      await pull();
    });

    int idOf(String key) =>
        server
                .wasteMappingRows(6)
                .firstWhere((row) => row['normalized_label'] == key)['id']
            as int;
    Future<Map<String, Set<int>>> held() async => {
      for (final mapping in (await writer.readMappings(6)).mappings!)
        mapping.key: mapping.typeIds,
    };

    test('are read when asked for, with how the calendar writes each '
        'wording', () async {
      final start = server.requests.length;

      final read = await writer.readMappings(6);

      expect(read.failure, isNull);
      expect(server.requests.skip(start), ['GET /waste/sources/6']);
      expect(read.mappings!.map((m) => m.label), [
        'Bio + Papier',
        'biotonne',
        'papier',
        'weihnachtsbaum',
      ]);
      expect(read.mappings!.first.typeIds, {1, 8});
      expect(read.mappings!.last.typeIds, isEmpty);
    });

    test('of a calendar that is gone are none, and the device drops the '
        'calendar', () async {
      server.wasteSources.clear();

      final read = await writer.readMappings(6);

      expect(read.mappings, isNull);
      expect(read.failure, WasteFailure.gone);
      expect(wasteSourcesOf(await store.read(wasteArea)), isEmpty);
    });

    test('are not read without a connection', () async {
      server.offline = true;
      expect((await writer.readMappings(6)).failure, WasteFailure.offline);
    });

    test('change one at a time: other kinds, or left out. What is read '
        'in stays', () async {
      final before = await days();
      final start = server.requests.length;

      expect(await writer.saveMapping(6, idOf('weihnachtsbaum'), {8}), isNull);
      expect(await writer.saveMapping(6, idOf('papier'), {}), isNull);

      expect(since(start), [
        'PUT /waste/sources/6/mappings/${idOf('weihnachtsbaum')}',
        'PUT /waste/sources/6/mappings/${idOf('papier')}',
      ]);
      expect(
        server.bodies['PUT /waste/sources/6/mappings/'
            '${idOf('weihnachtsbaum')}'],
        {
          'type_ids': [8],
        },
      );
      expect(server.bodies['PUT /waste/sources/6/mappings/${idOf('papier')}'], {
        'ignored': true,
      });
      expect(await held(), {
        'bio + papier': {1, 8},
        'biotonne': {8},
        'papier': <int>{},
        'weihnachtsbaum': {8},
      });
      expect(await days(), before);
      expect(wasteSourcesOf(await store.read(wasteArea)).single.version, 2);
    });

    test('to a kind that is gone say so, and the device learns that the '
        'kind is gone', () async {
      server
        ..wasteKinds.remove(8)
        ..wasteTypes.remove(8);

      final failure = await writer.saveMapping(6, idOf('papier'), {1, 8});

      expect(failure, WasteFailure.kindGone);
      expect(
        wasteKindsOf(await store.read(wasteArea)).map((kind) => kind.id),
        isNot(contains(8)),
      );
      expect((await held())['papier'], {1});
    });

    test('that are gone themselves ask for another look', () async {
      expect(await writer.saveMapping(6, 9999, {1}), WasteFailure.stale);
    });

    test('of a calendar that was deleted meanwhile cannot be '
        'changed', () async {
      final id = idOf('papier');
      server.wasteSources.clear();

      expect(await writer.saveMapping(6, id, {1}), WasteFailure.gone);
      expect(wasteSourcesOf(await store.read(wasteArea)), isEmpty);
    });

    test('are not changed by an account that only reads, or without a '
        'connection', () async {
      server.refusals.add((
        method: 'PUT',
        path: RegExp(r'/waste/sources/6/mappings/'),
        status: 403,
        reason: 'module_read_only',
      ));
      expect(
        await writer.saveMapping(6, idOf('papier'), {8}),
        WasteFailure.readOnly,
      );
      expect(rights, 1);

      server
        ..refusals.clear()
        ..offline = true;
      expect(
        await writer.saveMapping(6, idOf('papier'), {8}),
        WasteFailure.offline,
      );
    });

    test('go out as a profile: every wording with the names of its '
        'kinds', () async {
      final made = await writer.exportProfile(6);

      expect(made.failure, isNull);
      expect(jsonDecode(made.text!), {
        'version': 1,
        'source_name': 'Abfuhr 2027',
        'mappings': [
          {'pattern': 'bio + papier', 'type_name': 'Biotonne'},
          {'pattern': 'bio + papier', 'type_name': 'Papier'},
          {'pattern': 'biotonne', 'type_name': 'Biotonne'},
          {'pattern': 'papier', 'type_name': 'Papier'},
        ],
      });
      // A file a person can read.
      expect(made.text, contains('\n  "mappings": ['));

      server.offline = true;
      expect((await writer.exportProfile(6)).failure, WasteFailure.offline);
    });

    final profile = <String, dynamic>{
      'version': 1,
      'source_name': 'Nachbar',
      'mappings': [
        {'pattern': 'Weihnachtsbaum', 'type_name': 'gelbe tonne'},
        {'pattern': 'biotonne', 'type_name': 'Biotonne'},
        {'pattern': 'Sperrmüll', 'type_name': 'Papier'},
        {'pattern': 'papier', 'type_name': 'Restmüll'},
      ],
    };

    test('are shown what a profile would change before it is taken '
        'over', () async {
      final start = server.requests.length;

      final made = await writer.previewProfile(6, profile);

      expect(made.failure, isNull);
      expect(since(start), [
        'POST /waste/sources/6/mapping-profile/import/preview',
      ]);
      expect(
        server.bodies['POST /waste/sources/6/mapping-profile/import/'
            'preview'],
        {'profile': profile},
      );
      final preview = made.preview!;
      expect(preview.applicable, 1);
      expect(preview.entries.map((e) => (e.label, e.status)), [
        ('weihnachtsbaum', WasteProfileStatus.applicable),
        ('biotonne', WasteProfileStatus.unchanged),
        ('sperrmüll', WasteProfileStatus.unmatchedPattern),
        ('papier', WasteProfileStatus.unmatchedType),
      ]);
      // Nothing changed yet.
      expect((await held())['weihnachtsbaum'], isEmpty);

      final done = await writer.commitProfile(6, profile, preview.digest);

      expect(done.failure, isNull);
      expect(done.applied, 1);
      expect(
        server.bodies['POST /waste/sources/6/mapping-profile/import/'
            'commit'],
        {'profile': profile, 'profile_digest': preview.digest},
      );
      expect(await held(), {
        'bio + papier': {1, 8},
        'biotonne': {8},
        'papier': {1},
        'weihnachtsbaum': {2},
      });

      // Once more changes nothing.
      expect(
        (await writer.commitProfile(6, profile, preview.digest)).applied,
        0,
      );
    });

    test('read a name two kinds share as the one the wording has '
        'already, and do not guess otherwise', () async {
      server.addWasteType(9, 'Papier');

      final made = await writer.previewProfile(6, {
        'mappings': [
          {'pattern': 'bio + papier', 'type_name': 'Papier'},
          {'pattern': 'biotonne', 'type_name': 'Papier'},
        ],
      });

      expect(made.preview!.entries.map((e) => (e.label, e.status)), [
        // It stands for the first "Papier" and the Biotonne: only the
        // first one is left.
        ('Bio + Papier', WasteProfileStatus.applicable),
        ('biotonne', WasteProfileStatus.ambiguousType),
      ]);
      expect(made.preview!.applicable, 1);
    });

    test('take no profile that is none', () async {
      final made = await writer.previewProfile(6, {
        'mappings': [
          {'pattern': '', 'type_name': 'Papier'},
        ],
      });

      expect(made.preview, isNull);
      expect(made.failure, WasteFailure.profileInvalid);
    });

    test('take no profile under the mark of another', () async {
      final done = await writer.commitProfile(6, profile, 'other');

      expect(done.applied, isNull);
      expect(done.failure, WasteFailure.stale);
      expect((await held())['weihnachtsbaum'], isEmpty);
    });

    test('take no profile for a calendar that is gone, or without a '
        'connection', () async {
      server.offline = true;
      expect(
        (await writer.previewProfile(6, profile)).failure,
        WasteFailure.offline,
      );
      server
        ..offline = false
        ..wasteSources.clear();
      expect(
        (await writer.previewProfile(6, profile)).failure,
        WasteFailure.gone,
      );
    });
  });
}
