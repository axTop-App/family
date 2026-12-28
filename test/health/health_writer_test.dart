import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/health/health.dart';
import 'package:yuvomi_mobile/core/health/health_failure.dart';
import 'package:yuvomi_mobile/core/health/health_writer.dart';
import 'package:yuvomi_mobile/core/health/medication_draft.dart';

import '../support/fake_server.dart';

/// Filing doses and measurements, and what every refusal sets in motion.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late AreaStore store;
  late HealthWriter writer;
  var refreshed = 0;
  var rights = 0;
  var ended = 0;
  var keys = 0;
  final now = DateTime.utc(2026, 11, 28, 13, 54);

  ApiClient api() => ApiClient(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    httpClient: server.client,
  );

  /// Brings the device in line with the server, as a sync does.
  Future<void> pull() async {
    final client = api();
    final medications = await client.get(
      '/health/medications',
      query: {'include': 'schedules,logs'},
    ) as Map;
    final vitals = await client.get('/health/vitals') as Map;
    final care = await client.get('/health/caregivers/me') as Map;
    await store.replace(healthArea, [
      careRow(care['data']),
      ...(medications['data'] as List).cast<Map<String, dynamic>>(),
      ...(vitals['data'] as List).cast<Map<String, dynamic>>(),
    ], idOf: healthRowId);
  }

  Future<Medication> held(int id) async =>
      medicationsOf(await store.read(healthArea)).firstWhere((m) => m.id == id);
  Future<List<Vital>> vitals() async => vitalsOf(await store.read(healthArea));
  Future<Dose> dose(int medication, int hour) async => dosesOn([
    await held(medication),
  ], now).firstWhere((d) => d.at.hour == hour);
  Map<String, dynamic> onServer(int id) =>
      server.healthMedications.firstWhere((m) => m['id'] == id);

  late int ibu;
  late int spray;
  late int theirs;
  late int weight;

  setUp(() async {
    refreshed = rights = ended = keys = 0;
    server = FakeServer()
      ..clock = (() => now)
      // The household's clock on the wall shows the time of [now].
      ..timezone = 'UTC';
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    writer = HealthWriter(
      api: api(),
      store: store,
      refresh: () async => refreshed++,
      refreshRights: () async => rights++,
      sessionEnded: () async => ended++,
      newKey: () => 'fresh-${++keys}',
    );
    ibu = server.addMedication(
      'Ibuprofen',
      stock: 20,
      times: [('08:00', null, 1), ('20:00', null, 2)],
    );
    // The scheduler filed the dose whose time has passed.
    server.addDoseLog(ibu, time: '08:00', day: '2026-11-28');
    spray = server.addMedication('Nasenspray', prn: true, minInterval: 6);
    theirs = server.addMedication(
      'Vitamin D',
      by: 4,
      family: true,
      times: [('07:30', null, null)],
    );
    weight = server.addVital('weight', '2026-11-27T07:10', 81.4, unit: 'kg');
    server.addVital('height', '2026-11-01T10:00', 142, by: 4, family: true);
    await pull();
  });

  tearDown(() => db.close());

  group('a dose of the plan', () {
    test('that the server holds as open is filed as taken over it, and '
        'the stock goes down by the dose of the plan', () async {
      final morning = await dose(ibu, 8);
      expect(morning.state, DoseState.overdue);
      expect(morning.log, isNotNull);

      expect(await writer.record(morning, taken: true), isNull);

      expect(server.bodies['POST /health/medications/$ibu/logs'], {
        'status': 'taken',
        'schedule_id': morning.schedule.id,
        'scheduled_at': '2026-11-28T08:00',
        'dose_qty': 1,
        'stock_deduct': 1,
      });
      final after = await dose(ibu, 8);
      expect(after.state, DoseState.taken);
      expect(after.log!.id, morning.log!.id);
      expect(after.log!.takenAt, now);
      expect((await held(ibu)).stockQty, 19);
      expect((onServer(ibu)['logs'] as List), hasLength(1));
      expect(refreshed, 1);
    });

    test('that the server does not know yet is filed new', () async {
      final evening = await dose(ibu, 20);
      expect(evening.log, isNull);

      expect(await writer.record(evening, taken: true), isNull);

      expect((await dose(ibu, 20)).state, DoseState.taken);
      expect((await held(ibu)).stockQty, 18);
      expect((onServer(ibu)['logs'] as List), hasLength(2));
    });

    test('filed twice takes the stock down once', () async {
      final evening = await dose(ibu, 20);

      await writer.record(evening, taken: true);
      await writer.record(evening, taken: true);

      expect(onServer(ibu)['stock_qty'], 18);
      expect((await held(ibu)).stockQty, 18);
    });

    test('skipped leaves the stock', () async {
      expect(await writer.record(await dose(ibu, 20), taken: false), isNull);

      expect((await dose(ibu, 20)).state, DoseState.skipped);
      expect((await held(ibu)).stockQty, 20);
      expect(
        server.bodies['POST /health/medications/$ibu/logs']!.containsKey(
          'stock_deduct',
        ),
        isFalse,
      );
    });

    test('taken back is open again, and the stock has back what this '
        'device took off', () async {
      await writer.record(await dose(ibu, 20), taken: true);
      final taken = await dose(ibu, 20);

      expect(await writer.undo(taken.medication, taken.log!), isNull);

      expect(server.bodies['POST /health/logs/${taken.log!.id}/undo'], {
        'stock_credit': 2,
      });
      final after = await dose(ibu, 20);
      expect(after.state, DoseState.open);
      expect((await held(ibu)).stockQty, 20);
      expect(onServer(ibu)['stock_qty'], 20);
    });

    test('taken elsewhere and taken back here: the stock is left '
        'alone', () async {
      server.addDoseLog(ibu, time: '20:00', day: '2026-11-28', status: 'taken');
      await pull();
      final taken = await dose(ibu, 20);

      expect(await writer.undo(taken.medication, taken.log!), isNull);

      expect(server.bodies['POST /health/logs/${taken.log!.id}/undo'], isEmpty);
      expect((await dose(ibu, 20)).state, DoseState.open);
      expect((await held(ibu)).stockQty, 20);
    });

    test('that is open already when taken back is no failure; the health '
        'area is read again', () async {
      final morning = await dose(ibu, 8);

      expect(await writer.undo(morning.medication, morning.log!), isNull);
      expect(refreshed, 1);
    });
  });

  group('a server that keeps what a dose took off the stock', () {
    /// The app after a restart: it remembers nothing it took off.
    HealthWriter fresh() => HealthWriter(
      api: api(),
      store: store,
      refresh: () async => refreshed++,
      refreshRights: () async => rights++,
      sessionEnded: () async => ended++,
    );

    setUp(() => server.doseStockOnEntry = true);

    test('taken and taken back in one go: the stock has back what the '
        'server says, the own number still goes along', () async {
      await writer.record(await dose(ibu, 20), taken: true);
      final taken = await dose(ibu, 20);
      expect((await held(ibu)).stockQty, 18);

      expect(await writer.undo(taken.medication, taken.log!), isNull);

      expect(server.bodies['POST /health/logs/${taken.log!.id}/undo'], {
        'stock_credit': 2,
      });
      expect((await dose(ibu, 20)).state, DoseState.open);
      expect((await held(ibu)).stockQty, 20);
      expect(onServer(ibu)['stock_qty'], 20);
    });

    test('taken, the app started again, taken back: the stock on the '
        'device is right without reading again', () async {
      await writer.record(await dose(ibu, 20), taken: true);
      final taken = await dose(ibu, 20);

      expect(await fresh().undo(taken.medication, taken.log!), isNull);

      expect(server.bodies['POST /health/logs/${taken.log!.id}/undo'], isEmpty);
      // `refresh` only counts here: what the device holds comes from the
      // answer.
      expect((await held(ibu)).stockQty, 20);
      expect(onServer(ibu)['stock_qty'], 20);
    });

    test('taken on another device and taken back here', () async {
      onServer(ibu)['stock_qty'] = 18;
      server.addDoseLog(
        ibu,
        time: '20:00',
        day: '2026-11-28',
        status: 'taken',
        deducted: 2,
      );
      await pull();
      final taken = await dose(ibu, 20);
      expect((await held(ibu)).stockQty, 18);

      expect(await writer.undo(taken.medication, taken.log!), isNull);

      expect((await held(ibu)).stockQty, 20);
      expect(onServer(ibu)['stock_qty'], 20);
    });

    test('with less in stock than the dose, only what came off goes '
        'back', () async {
      onServer(ibu)['stock_qty'] = 1;
      await pull();
      await writer.record(await dose(ibu, 20), taken: true);
      final taken = await dose(ibu, 20);
      expect((await held(ibu)).stockQty, 0);

      expect(await fresh().undo(taken.medication, taken.log!), isNull);

      expect((await held(ibu)).stockQty, 1);
      expect(onServer(ibu)['stock_qty'], 1);
    });

    test('a skipped dose taken back leaves the stock', () async {
      await writer.record(await dose(ibu, 20), taken: false);
      final skipped = await dose(ibu, 20);

      expect(await writer.undo(skipped.medication, skipped.log!), isNull);

      expect((await dose(ibu, 20)).state, DoseState.open);
      expect((await held(ibu)).stockQty, 20);
      expect(onServer(ibu)['stock_qty'], 20);
    });

    test('a dose taken when needed and deleted after a restart', () async {
      final nose = server.addMedication(
        'Tropfen',
        prn: true,
        stock: 10,
        prnDose: 3,
      );
      await pull();
      await writer.takeNow(await held(nose));
      expect((await held(nose)).stockQty, 7);
      final entry = prnState(await held(nose), now).today.single;

      expect(await fresh().undo(await held(nose), entry), isNull);

      expect(prnState(await held(nose), now).today, isEmpty);
      expect((await held(nose)).stockQty, 10);
      expect(onServer(nose)['stock_qty'], 10);
    });

    test('set right from taken to skipped after a restart: the stock is '
        'back, and the skipping gives nothing a second time', () async {
      await writer.record(await dose(ibu, 20), taken: true);
      final taken = await dose(ibu, 20);

      expect(
        await fresh().correctDose(
          taken.medication,
          taken.log!,
          status: 'skipped',
        ),
        isNull,
      );

      expect((await dose(ibu, 20)).state, DoseState.skipped);
      expect((await held(ibu)).stockQty, 20);
      expect(onServer(ibu)['stock_qty'], 20);
    });

    test('set right from taken to open after a restart', () async {
      await writer.record(await dose(ibu, 20), taken: true);
      final taken = await dose(ibu, 20);

      await fresh().correctDose(
        taken.medication,
        taken.log!,
        status: 'pending',
      );

      expect((await dose(ibu, 20)).state, DoseState.open);
      expect((await held(ibu)).stockQty, 20);
    });
  });

  test('a server that does not say what it gave back: after a restart the '
      'stock stays where it was', () async {
    server.doseStockOnEntry = false;
    await writer.record(await dose(ibu, 20), taken: true);
    final taken = await dose(ibu, 20);
    final later = HealthWriter(
      api: api(),
      store: store,
      refresh: () async => refreshed++,
      refreshRights: () async => rights++,
      sessionEnded: () async => ended++,
    );

    expect(await later.undo(taken.medication, taken.log!), isNull);

    expect(server.bodies['POST /health/logs/${taken.log!.id}/undo'], isEmpty);
    expect((await dose(ibu, 20)).state, DoseState.open);
    expect((await held(ibu)).stockQty, 18);
    expect(onServer(ibu)['stock_qty'], 18);
  });

  group('a medication taken when needed', () {
    test('is filed as taken now, and taken back it is gone', () async {
      expect(await writer.takeNow(await held(spray)), isNull);

      final state = prnState(await held(spray), now);
      expect(state.today.single.takenAt, now);
      expect(state.nextFrom, now.add(const Duration(hours: 6)));

      expect(await writer.undo(await held(spray), state.today.single), isNull);
      expect(prnState(await held(spray), now).today, isEmpty);
      expect(onServer(spray)['logs'], isEmpty);
    });
  });

  group('a measurement', () {
    final draft = VitalDraft(
      type: 'weight',
      unit: 'kg',
      measuredAt: now,
      value: '80,5',
    );

    test('is filed and stands first of its kind', () async {
      expect(await writer.addVital(draft, key: 'key-vital'), isNull);

      final weights = (await vitals()).where((v) => v.type == 'weight');
      expect([for (final v in weights) v.value], [80.5, 81.4]);
      expect(weights.first.userId, 1);
      expect(refreshed, 1);
    });

    test('for a person the account cares for; for anybody else the '
        'server refuses', () async {
      server.healthCared.add(4);
      VitalDraft height(int person) => VitalDraft(
        type: 'height',
        unit: 'cm',
        measuredAt: now,
        value: '143',
        userId: person,
      );

      expect(await writer.addVital(height(4), key: 'k1'), isNull);
      expect(server.bodies['POST /health/vitals'], {
        'type': 'height',
        'measured_at': '2026-11-28T13:54',
        'value_num': 143,
        'unit': 'cm',
        'user_id': 4,
      });
      expect((await vitals()).first.userId, 4);

      expect(
        await writer.addVital(height(9), key: 'k2'),
        HealthFailure.notYours,
      );
    });

    test('sleep and mood are filed as the server keeps them', () async {
      await writer.addVital(
        VitalDraft(
          type: 'sleep',
          unit: 'h',
          measuredAt: now,
          value: '7',
          value2: '30',
        ),
        key: 'k-sleep',
      );
      await writer.addVital(
        VitalDraft(type: 'mood', unit: '', measuredAt: now, value: '4'),
        key: 'k-mood',
      );

      final filed = {for (final v in await vitals()) v.type: v};
      expect((filed['sleep']!.value, filed['sleep']!.unit), (7.5, 'h'));
      expect((filed['mood']!.value, filed['mood']!.unit), (4, null));
    });

    test('sent again under the same key after an answer that got lost is '
        'filed once', () async {
      server.unanswered.add((method: 'POST', path: RegExp(r'/health/vitals$')));

      expect(
        await writer.addVital(draft, key: 'key-vital'),
        HealthFailure.unanswered,
      );
      expect(await writer.addVital(draft, key: 'key-vital'), isNull);

      expect(
        server.healthVitals.where((v) => v['value_num'] == 80.5),
        hasLength(1),
      );
    });

    group('changed', () {
      late int pressure;
      Future<Vital> heldVital(int id) async =>
          (await vitals()).firstWhere((v) => v.id == id);
      VitalDraft like(
        VitalDraft of, {
        String? value,
        String? value3,
        String? note,
      }) => VitalDraft(
        type: of.type,
        unit: of.unit,
        measuredAt: of.measuredAt,
        value: value ?? of.value,
        value2: of.value2,
        value3: value3 ?? of.value3,
        note: note ?? of.note,
      );

      setUp(() async {
        pressure = server.addVital(
          'bp',
          '2026-11-28T08:15',
          182,
          value2: 82,
          value3: 64,
          unit: 'mmHg',
          note: 'morgens',
        );
        await pull();
      });

      test('only what changed is sent, and the device holds what the '
          'server answers', () async {
        final before = VitalDraft.of(await heldVital(pressure));

        expect(
          await writer.updateVital(
            pressure,
            before,
            like(before, value: '128', value3: '', note: ''),
          ),
          isNull,
        );

        expect(server.bodies['PATCH /health/vitals/$pressure'], {
          'value_num': 128,
          'value_num3': null,
          'note': '',
        });
        final after = await heldVital(pressure);
        expect((after.value, after.value2, after.value3), (128, 82, null));
        expect(after.note, isNull);
        expect(after.measuredAt, DateTime.utc(2026, 11, 28, 8, 15));
        expect(refreshed, 1);
      });

      test('nothing changed sends nothing', () async {
        final before = VitalDraft.of(await heldVital(pressure));
        final start = server.requests.length;

        expect(
          await writer.updateVital(pressure, before, like(before)),
          isNull,
        );

        expect(server.requests.skip(start), isEmpty);
        expect(refreshed, 0);
      });

      test('the server refuses what cannot be, as the measurement would '
          'stand afterwards', () async {
        final before = VitalDraft.of(await heldVital(pressure));

        expect(
          await writer.updateVital(pressure, before, like(before, value: '80')),
          HealthFailure.invalidOrder,
        );
        expect(
          await writer.updateVital(
            pressure,
            before,
            like(before, value: '400'),
          ),
          HealthFailure.outOfRange,
        );
        expect((await heldVital(pressure)).value, 182);
      });

      test('deleted meanwhile: it says so and leaves the device', () async {
        final before = VitalDraft.of(await heldVital(pressure));
        server.healthVitals.removeWhere((v) => v['id'] == pressure);

        expect(
          await writer.updateVital(
            pressure,
            before,
            like(before, value: '128'),
          ),
          HealthFailure.gone,
        );
        expect((await vitals()).map((v) => v.id), isNot(contains(pressure)));
      });

      test('an account that may only read: the rights are read '
          'again', () async {
        final before = VitalDraft.of(await heldVital(pressure));
        server.refusals.add((
          method: 'PATCH',
          path: RegExp(r'/health/vitals/'),
          status: 403,
          reason: 'module_read_only',
        ));

        expect(
          await writer.updateVital(
            pressure,
            before,
            like(before, value: '128'),
          ),
          HealthFailure.readOnly,
        );
        expect(rights, 1);
      });
    });

    test('is deleted', () async {
      final own = (await vitals()).firstWhere((v) => v.id == weight);

      expect(await writer.deleteVital(own), isNull);

      expect((await vitals()).map((v) => v.id), isNot(contains(weight)));
      expect(server.healthVitals.map((v) => v['id']), isNot(contains(weight)));
    });

    test('that is gone already leaves the device without a '
        'failure', () async {
      final own = (await vitals()).firstWhere((v) => v.id == weight);
      server.healthVitals.removeWhere((v) => v['id'] == weight);

      expect(await writer.deleteVital(own), isNull);
      expect((await vitals()).map((v) => v.id), isNot(contains(weight)));
    });

    test('the server refuses for its value, its order or its unit', () async {
      expect(
        await writer.addVital(
          VitalDraft(type: 'weight', unit: 'kg', measuredAt: now, value: '900'),
          key: 'key-1',
        ),
        HealthFailure.outOfRange,
      );
      expect(
        await writer.addVital(
          VitalDraft(
            type: 'bp',
            unit: 'mmHg',
            measuredAt: now,
            value: '80',
            value2: '120',
          ),
          key: 'key-2',
        ),
        HealthFailure.invalidOrder,
      );
      expect(
        await writer.addVital(
          VitalDraft(
            type: 'weight',
            unit: 'Pfund',
            measuredAt: now,
            value: '80',
          ),
          key: 'key-3',
        ),
        HealthFailure.invalidUnit,
      );
      expect((await vitals()).where((v) => v.type == 'weight'), hasLength(1));
      expect(refreshed, 0);
    });
  });

  group('refused', () {
    test('without a connection nothing is sent and nothing '
        'changes', () async {
      server.offline = true;

      expect(
        await writer.record(await dose(ibu, 20), taken: true),
        HealthFailure.offline,
      );
      expect(await writer.takeNow(await held(spray)), HealthFailure.offline);
      expect(
        await writer.addVital(
          VitalDraft(type: 'weight', unit: 'kg', measuredAt: now, value: '80'),
          key: 'key-4',
        ),
        HealthFailure.offline,
      );
      expect(refreshed, 0);
      expect((await dose(ibu, 20)).state, DoseState.open);
    });

    test('where no answer came back, the health area is read '
        'again', () async {
      server.unanswered.add((method: 'POST', path: '/health/medications/'));

      expect(
        await writer.record(await dose(ibu, 20), taken: true),
        HealthFailure.unanswered,
      );
      expect(refreshed, 1);
    });

    test('a dose taken when needed whose answer got lost is filed once '
        'when tapped again, and anew after that', () async {
      final spray = server.addMedication('Spray', prn: true, stock: 10);
      await pull();
      server.unanswered.add((method: 'POST', path: '/health/medications/'));

      expect(await writer.takeNow(await held(spray)), HealthFailure.unanswered);
      expect(await writer.takeNow(await held(spray)), isNull);
      await pull();
      expect(prnState(await held(spray), now).today, hasLength(1));

      expect(await writer.takeNow(await held(spray)), isNull);
      expect(prnState(await held(spray), now).today, hasLength(2));
    });

    test('a medication of somebody else, shared with the household: the '
        'health area is read again', () async {
      final shared = await dose(theirs, 7);

      expect(await writer.record(shared, taken: true), HealthFailure.gone);
      expect(refreshed, 1);
    });

    test('a medication of a person the account cares for goes '
        'through', () async {
      server.healthCared.add(4);

      expect(await writer.record(await dose(theirs, 7), taken: true), isNull);
      expect((await dose(theirs, 7)).state, DoseState.taken);
    });

    test('a medication that is deleted: the health area is read '
        'again', () async {
      final evening = await dose(ibu, 20);
      server.healthMedications.removeWhere((m) => m['id'] == ibu);

      expect(await writer.record(evening, taken: true), HealthFailure.gone);
      expect(refreshed, 1);
    });

    test('an entry for a person the account no longer cares for: the '
        'health area is read again', () async {
      // The server names no reason for this.
      server.failures.add((
        method: 'POST',
        path: '/health/vitals',
        status: 403,
      ));

      expect(
        await writer.addVital(
          VitalDraft(type: 'weight', unit: 'kg', measuredAt: now, value: '80'),
          key: 'key-5',
        ),
        HealthFailure.notYours,
      );
      expect(refreshed, 1);
    });

    test('an account that may only read, or not at all: the rights are '
        'read again', () async {
      final evening = await dose(ibu, 20);
      server.areaAccess['health'] = 'read';
      expect(await writer.record(evening, taken: true), HealthFailure.readOnly);
      server.areaAccess['health'] = 'none';
      expect(await writer.record(evening, taken: true), HealthFailure.noAccess);
      expect(rights, 2);
    });

    test('a sign-in that ended is passed on', () async {
      final evening = await dose(ibu, 20);
      server.credential = 'other';

      expect(
        await writer.record(evening, taken: true),
        HealthFailure.signedOut,
      );
      expect(ended, 1);
    });

    test('an error of the server changes nothing', () async {
      server.failures.add((
        method: 'POST',
        path: '/health/medications/',
        status: 503,
      ));

      expect(
        await writer.record(await dose(ibu, 20), taken: true),
        HealthFailure.temporary,
      );
      expect(refreshed, 0);
    });
  });

  group('a medication', () {
    final medicationPost = RegExp(r'/health/medications$');
    final schedulePost = RegExp(r'/schedules$');
    const zinc = MedicationDraft(
      name: 'Zink',
      dosageText: '25 mg',
      stockQty: '30',
      schedules: [
        ScheduleDraft(hour: 9, minute: 0, doseQty: '1'),
        ScheduleDraft(hour: 21, minute: 30, daysMask: 31),
      ],
    );
    Map<String, dynamic>? named(String name) =>
        server.healthMedications.where((m) => m['name'] == name).firstOrNull;
    Future<Medication?> heldNamed(String name) async =>
        medicationsOf(await store.read(healthArea))
            .where((m) => m.name == name)
            .firstOrNull;
    List<String> since(int start) => [
      for (final request in server.requests.skip(start))
        if (!request.startsWith('GET')) request,
    ];
    ScheduleDraft at(Medication medication, int hour) => ScheduleDraft.of(
      medication.schedules.firstWhere((schedule) => schedule.hour == hour),
    );
    MedicationDraft like(
      Medication medication, {
      String? name,
      String? stock,
      List<ScheduleDraft>? schedules,
    }) {
      final draft = MedicationDraft.of(medication);
      return MedicationDraft(
        name: name ?? draft.name,
        dosageText: draft.dosageText,
        form: draft.form,
        active: draft.active,
        prn: draft.prn,
        minIntervalHours: draft.minIntervalHours,
        prnDoseQty: draft.prnDoseQty,
        visibility: draft.visibility,
        stockQty: stock ?? draft.stockQty,
        stockUnit: draft.stockUnit,
        refillThreshold: draft.refillThreshold,
        note: draft.note,
        schedules: schedules ?? draft.schedules,
      );
    }

    test('is filed with its plan in one go, and the device holds it', () async {
      expect(await writer.createMedication(zinc, key: 'key-zinc'), isNull);

      expect(server.bodies['POST /health/medications'], {
        'name': 'Zink',
        'dosage_text': '25 mg',
        'active': true,
        'prn': false,
        'stock_qty': 30,
        'schedules': [
          {'time_of_day': '09:00', 'dose_qty': 1},
          {'time_of_day': '21:30', 'days_mask': 31},
        ],
      });
      expect(named('Zink')!['user_id'], 1);
      final device = (await heldNamed('Zink'))!;
      expect(device.schedules.map((s) => (s.hour, s.minute, s.daysMask)), [
        (9, 0, null),
        (21, 30, 31),
      ]);
      expect(device.stockQty, 30);
      expect(device.logs, isEmpty);
      expect(refreshed, 1);
      // A Saturday: only the morning dose is due.
      expect(
        [
          for (final d in dosesOn([device], now)) d.at.hour,
        ],
        [9],
      );
    });

    test('sent again with the same key after an answer that got lost is '
        'filed once', () async {
      server.unanswered.add((method: 'POST', path: medicationPost));

      expect(
        await writer.createMedication(zinc, key: 'key-zinc'),
        HealthFailure.unanswered,
      );
      expect(await writer.createMedication(zinc, key: 'key-zinc'), isNull);

      expect(server.healthMedications.where((m) => m['name'] == 'Zink'), [
        isNotNull,
      ]);
      expect(await heldNamed('Zink'), isNotNull);
    });

    test('a key the server knows with another content is given up for a '
        'new one', () async {
      await writer.createMedication(zinc, key: 'key-zinc');

      expect(
        await writer.createMedication(
          const MedicationDraft(name: 'Magnesium'),
          key: 'key-zinc',
        ),
        isNull,
      );
      expect(named('Magnesium'), isNotNull);
      expect(keys, 1);
    });

    test('for a person the account cares for; for anybody else the '
        'server refuses', () async {
      server.healthCared.add(4);
      await pull();

      expect(
        await writer.createMedication(
          const MedicationDraft(name: 'Hustensaft', userId: 4),
          key: 'k1',
        ),
        isNull,
      );
      expect(named('Hustensaft')!['user_id'], 4);
      expect((await heldNamed('Hustensaft'))!.userId, 4);

      expect(
        await writer.createMedication(
          const MedicationDraft(name: 'Fremd', userId: 9),
          key: 'k2',
        ),
        HealthFailure.notYours,
      );
      expect(named('Fremd'), isNull);
    });

    test('changed: only what changed is sent, and the device keeps plan '
        'and doses', () async {
      final before = await held(ibu);
      final start = server.requests.length;

      expect(
        await writer.updateMedication(
          ibu,
          MedicationDraft.of(before),
          like(before, name: 'Ibuprofen akut', stock: ''),
        ),
        isNull,
      );

      expect(since(start), ['PATCH /health/medications/$ibu']);
      expect(server.bodies['PATCH /health/medications/$ibu'], {
        'name': 'Ibuprofen akut',
        'stock_qty': null,
      });
      final after = await held(ibu);
      expect(after.name, 'Ibuprofen akut');
      expect(after.stockQty, isNull);
      expect(after.schedules, hasLength(2));
      expect(after.logs, hasLength(1));
      expect(refreshed, 1);
    });

    test('nothing changed sends nothing', () async {
      final before = await held(ibu);
      final start = server.requests.length;

      expect(
        await writer.updateMedication(
          ibu,
          MedicationDraft.of(before),
          like(before),
        ),
        isNull,
      );

      expect(since(start), isEmpty);
      expect(refreshed, 0);
    });

    test('what the person left alone is not sent, whatever the server and '
        'the device hold by now', () async {
      // The form opens with a stock of 20 and two times.
      final opened = MedicationDraft.of(await held(ibu));
      // Meanwhile a dose is taken elsewhere, and somebody adds a time.
      onServer(ibu)['stock_qty'] = 19;
      (onServer(ibu)['schedules'] as List).add({
        'id': 900,
        'medication_id': ibu,
        'time_of_day': '13:00',
        'days_mask': null,
        'dose_qty': null,
        'start_date': null,
        'end_date': null,
        'active': 1,
      });
      await pull();
      final start = server.requests.length;

      expect(
        await writer.updateMedication(
          ibu,
          opened,
          MedicationDraft(
            name: 'Ibuprofen akut',
            stockQty: opened.stockQty,
            schedules: opened.schedules,
          ),
        ),
        isNull,
      );

      expect(since(start), ['PATCH /health/medications/$ibu']);
      expect(server.bodies['PATCH /health/medications/$ibu'], {
        'name': 'Ibuprofen akut',
      });
      expect(onServer(ibu)['stock_qty'], 19);
      expect(onServer(ibu)['schedules'], hasLength(3));
      expect((await held(ibu)).stockQty, 19);
    });

    test('the times of the plan: what is gone, what changed, what is new, '
        'in that order', () async {
      final before = await held(ibu);
      final morning = before.schedules.firstWhere((s) => s.hour == 8).id;
      final evening = before.schedules.firstWhere((s) => s.hour == 20).id;
      final spare = server.addMedication(
        'Zink',
        times: [('06:00', null, null), ('12:00', null, null)],
      );
      await pull();
      final zinc = await held(spare);
      final start = server.requests.length;

      expect(
        await writer.updateMedication(
          spare,
          MedicationDraft.of(zinc),
          like(
            zinc,
            schedules: [
              ScheduleDraft(
                id: at(zinc, 12).id,
                hour: 12,
                minute: 30,
                doseQty: '2',
              ),
              const ScheduleDraft(
                key: 'key-18',
                hour: 18,
                minute: 0,
                daysMask: 96,
              ),
            ],
          ),
        ),
        isNull,
      );

      final early = zinc.schedules.firstWhere((s) => s.hour == 6).id;
      final noon = zinc.schedules.firstWhere((s) => s.hour == 12).id;
      expect(since(start), [
        'DELETE /health/schedules/$early',
        'PATCH /health/schedules/$noon',
        'POST /health/medications/$spare/schedules',
      ]);
      expect(server.bodies['PATCH /health/schedules/$noon'], {
        'time_of_day': '12:30',
        'dose_qty': 2,
      });
      expect(server.bodies['POST /health/medications/$spare/schedules'], {
        'time_of_day': '18:00',
        'days_mask': 96,
      });
      final after = await held(spare);
      expect(after.schedules.map((s) => (s.hour, s.minute, s.daysMask)), [
        (12, 30, null),
        (18, 0, 96),
      ]);
      expect(after.schedules.first.doseQty, 2);
      // The other medication is left alone.
      expect((await held(ibu)).schedules.map((s) => s.id), [morning, evening]);
    });

    test('a call that fails after another went through: the next try with '
        'the same form ends where the first was to end', () async {
      final before = await held(ibu);
      final opened = MedicationDraft.of(before);
      final wanted = like(
        before,
        name: 'Ibuprofen akut',
        schedules: [
          ...opened.schedules,
          const ScheduleDraft(key: 'key-13', hour: 13, minute: 0),
        ],
      );
      server.failures.add((method: 'POST', path: schedulePost, status: 500));

      expect(
        await writer.updateMedication(ibu, opened, wanted),
        HealthFailure.temporary,
      );
      expect(onServer(ibu)['name'], 'Ibuprofen akut');
      expect(onServer(ibu)['schedules'], hasLength(2));
      // The device holds what went through.
      expect((await held(ibu)).name, 'Ibuprofen akut');

      final start = server.requests.length;
      expect(await writer.updateMedication(ibu, opened, wanted), isNull);

      // What went through already is sent again and changes nothing.
      expect(since(start), [
        'PATCH /health/medications/$ibu',
        'POST /health/medications/$ibu/schedules',
      ]);
      expect(onServer(ibu)['schedules'], hasLength(3));
      expect((await held(ibu)).schedules, hasLength(3));
    });

    test('a new time whose answer got lost is not filed twice, though '
        'nothing was read in between', () async {
      final before = await held(ibu);
      final opened = MedicationDraft.of(before);
      final wanted = like(
        before,
        schedules: [
          ...opened.schedules,
          const ScheduleDraft(key: 'key-13', hour: 13, minute: 0),
        ],
      );
      server.unanswered.add((method: 'POST', path: schedulePost));

      expect(
        await writer.updateMedication(ibu, opened, wanted),
        HealthFailure.unanswered,
      );
      // The server has filed it; the device does not know.
      expect(onServer(ibu)['schedules'], hasLength(3));
      expect((await held(ibu)).schedules, hasLength(2));

      expect(await writer.updateMedication(ibu, opened, wanted), isNull);

      expect(onServer(ibu)['schedules'], hasLength(3));
      expect((await held(ibu)).schedules.map((s) => s.hour), [8, 13, 20]);

      // And once more, with the device knowing the time: still one.
      expect(await writer.updateMedication(ibu, opened, wanted), isNull);
      expect(onServer(ibu)['schedules'], hasLength(3));
      expect((await held(ibu)).schedules, hasLength(3));
    });

    test('a time somebody deleted meanwhile: removing it is done, a '
        'changed one is filed anew as the form shows it', () async {
      final before = await held(ibu);
      final opened = MedicationDraft.of(before);
      final evening = before.schedules.firstWhere((s) => s.hour == 20).id;
      (onServer(ibu)['schedules'] as List).removeWhere(
        (entry) => (entry as Map)['id'] == evening,
      );

      expect(
        await writer.updateMedication(
          ibu,
          opened,
          like(before, schedules: [at(before, 8)]),
        ),
        isNull,
      );
      expect((await held(ibu)).schedules.single.hour, 8);

      await pull();
      final now8 = await held(ibu);
      final stale = at(now8, 8).id!;
      (onServer(ibu)['schedules'] as List).clear();
      expect(
        await writer.updateMedication(
          ibu,
          MedicationDraft.of(now8),
          like(
            now8,
            schedules: [
              ScheduleDraft(
                id: stale,
                key: 'key-730',
                hour: 7,
                minute: 30,
                doseQty: '1',
              ),
            ],
          ),
        ),
        isNull,
      );

      final filed = (onServer(ibu)['schedules'] as List).single as Map;
      expect(filed['time_of_day'], '07:30');
      expect(filed['dose_qty'], 1);
      expect(filed['id'], isNot(stale));
      final device = (await held(ibu)).schedules.single;
      expect((device.id, device.hour, device.minute), (filed['id'], 7, 30));
    });

    test('deleted meanwhile: the device lets go of it', () async {
      final before = await held(ibu);
      server.healthMedications.removeWhere((m) => m['id'] == ibu);

      expect(
        await writer.updateMedication(
          ibu,
          MedicationDraft.of(before),
          like(before, name: 'Neu'),
        ),
        HealthFailure.gone,
      );
      expect(await heldNamed('Ibuprofen'), isNull);
    });

    test('is deleted with its plan; gone already is no failure', () async {
      final before = await held(ibu);

      expect(await writer.deleteMedication(before), isNull);
      expect(named('Ibuprofen'), isNull);
      expect(await heldNamed('Ibuprofen'), isNull);

      expect(await writer.deleteMedication(before), isNull);
      expect(refreshed, 2);
    });

    test('somebody else\'s, and an account that may only read', () async {
      final other = await held(theirs);
      expect(
        await writer.updateMedication(
          theirs,
          MedicationDraft.of(other),
          like(other, name: 'Meins'),
        ),
        HealthFailure.gone,
      );
      // The server would not take it; whose it is has not changed.
      expect(onServer(theirs)['name'], 'Vitamin D');

      server.refusals.add((
        method: 'POST',
        path: medicationPost,
        status: 403,
        reason: 'module_read_only',
      ));
      expect(
        await writer.createMedication(zinc, key: 'k'),
        HealthFailure.readOnly,
      );
      expect(rights, 1);
    });
  });

  group('what was filed of a dose', () {
    Future<DoseLog> morning() async =>
        (await held(ibu)).logs.firstWhere((log) => log.scheduleId != null);
    List<String> since(int start) => [
      for (final request in server.requests.skip(start))
        if (!request.startsWith('GET')) request,
    ];

    test('open, set to taken at a time: the dose of the plan leaves the '
        'stock', () async {
      final log = await morning();
      expect(log.status, 'pending');

      expect(
        await writer.correctDose(
          await held(ibu),
          log,
          status: 'taken',
          takenAt: DateTime.utc(2026, 11, 28, 8, 20),
        ),
        isNull,
      );

      expect(server.bodies['POST /health/logs/${log.id}/take'], {
        'taken_at': '2026-11-28T08:20',
        'stock_deduct': 1,
      });
      final after = await morning();
      expect(after.taken, isTrue);
      expect(after.takenAt, DateTime.utc(2026, 11, 28, 8, 20));
      expect((await held(ibu)).stockQty, 19);
      expect(onServer(ibu)['stock_qty'], 19);
    });

    test('taken, set to another time: only the time changes', () async {
      await writer.correctDose(
        await held(ibu),
        await morning(),
        status: 'taken',
        takenAt: DateTime.utc(2026, 11, 28, 10, 2),
      );
      final start = server.requests.length;
      final log = await morning();

      expect(
        await writer.correctDose(
          await held(ibu),
          log,
          status: 'taken',
          takenAt: DateTime.utc(2026, 11, 28, 8),
        ),
        isNull,
      );

      expect(since(start), ['PATCH /health/logs/${log.id}']);
      expect(server.bodies['PATCH /health/logs/${log.id}'], {
        'status': 'taken',
        'taken_at': '2026-11-28T08:00',
      });
      expect((await morning()).takenAt, DateTime.utc(2026, 11, 28, 8));
      expect((await held(ibu)).stockQty, 19);

      // The same time again sends nothing.
      final again = server.requests.length;
      await writer.correctDose(
        await held(ibu),
        await morning(),
        status: 'taken',
        takenAt: DateTime.utc(2026, 11, 28, 8),
      );
      expect(since(again), isEmpty);
    });

    test('taken, set to skipped: the stock has back what this writer took '
        'off', () async {
      await writer.correctDose(
        await held(ibu),
        await morning(),
        status: 'taken',
        takenAt: DateTime.utc(2026, 11, 28, 8, 20),
      );
      final start = server.requests.length;
      final log = await morning();

      expect(
        await writer.correctDose(await held(ibu), log, status: 'skipped'),
        isNull,
      );

      expect(since(start), [
        'POST /health/logs/${log.id}/undo',
        'POST /health/logs/${log.id}/skip',
      ]);
      expect((await morning()).skipped, isTrue);
      expect((await morning()).takenAt, isNull);
      expect((await held(ibu)).stockQty, 20);
      expect(onServer(ibu)['stock_qty'], 20);
    });

    test('taken or skipped, set to open again', () async {
      await writer.correctDose(
        await held(ibu),
        await morning(),
        status: 'taken',
        takenAt: DateTime.utc(2026, 11, 28, 8, 20),
      );
      expect(
        await writer.correctDose(
          await held(ibu),
          await morning(),
          status: 'pending',
        ),
        isNull,
      );
      expect((await morning()).status, 'pending');
      expect((await held(ibu)).stockQty, 20);

      await writer.correctDose(
        await held(ibu),
        await morning(),
        status: 'skipped',
      );
      expect((await morning()).skipped, isTrue);
      await writer.correctDose(
        await held(ibu),
        await morning(),
        status: 'pending',
      );
      expect((await morning()).status, 'pending');
    });

    test('as it stands already sends nothing', () async {
      final start = server.requests.length;
      await writer.correctDose(
        await held(ibu),
        await morning(),
        status: 'pending',
      );
      expect(since(start), isEmpty);
    });

    test('an entry outside the plan is removed instead of opened', () async {
      await writer.takeNow(await held(spray));
      final log = (await held(spray)).logs.single;

      expect(
        await writer.correctDose(await held(spray), log, status: 'pending'),
        isNull,
      );

      expect((await held(spray)).logs, isEmpty);
      expect(onServer(spray)['logs'], isEmpty);
    });

    test('a dose taken earlier is filed with its time, and what it was '
        'leaves the stock', () async {
      expect(
        await writer.addDose(
          await held(ibu),
          takenAt: DateTime.utc(2026, 11, 27, 22, 10),
          qty: 2,
          key: 'key-dose',
        ),
        isNull,
      );

      expect(server.bodies['POST /health/medications/$ibu/logs'], {
        'status': 'taken',
        'taken_at': '2026-11-27T22:10',
        'dose_qty': 2,
        'stock_deduct': 2,
      });
      final filed = (await held(ibu)).logs
          .firstWhere((log) => log.scheduleId == null);
      expect(filed.takenAt, DateTime.utc(2026, 11, 27, 22, 10));
      expect((await held(ibu)).stockQty, 18);

      // Without an amount the stock stays.
      await writer.addDose(
        await held(spray),
        takenAt: DateTime.utc(2026, 11, 28, 6, 15),
        key: 'key-spray',
      );
      expect(server.bodies['POST /health/medications/$spray/logs'], {
        'status': 'taken',
        'taken_at': '2026-11-28T06:15',
      });
      expect(
        prnState(await held(spray), now).today.single.takenAt,
        DateTime.utc(2026, 11, 28, 6, 15),
      );
    });

    test('a dose taken earlier whose answer got lost is filed once when '
        'sent again', () async {
      server.unanswered.add((
        method: 'POST',
        path: RegExp(r'/medications/\d+/logs$'),
      ));
      Future<HealthFailure?> file() async => writer.addDose(
        await held(ibu),
        takenAt: DateTime.utc(2026, 11, 27, 22, 10),
        qty: 2,
        key: 'key-dose',
      );

      expect(await file(), HealthFailure.unanswered);
      expect(await file(), isNull);

      final unplanned = (onServer(ibu)['logs'] as List).where(
        (log) => (log as Map)['schedule_id'] == null,
      );
      expect(unplanned, hasLength(1));
      expect(onServer(ibu)['stock_qty'], 18);
    });

    test('an entry that is gone meanwhile says so, and the health area is '
        'read again', () async {
      final log = await morning();
      (onServer(ibu)['logs'] as List).clear();

      expect(
        await writer.correctDose(
          await held(ibu),
          log,
          status: 'taken',
          takenAt: DateTime.utc(2026, 11, 28, 8),
        ),
        HealthFailure.gone,
      );
      expect(refreshed, 1);
    });
  });
}
