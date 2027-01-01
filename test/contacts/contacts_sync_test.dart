import 'dart:convert';
import 'dart:ui';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/background_sync.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/contacts/contact_photos.dart';
import 'package:yuvomi_mobile/core/contacts/contacts.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// How the contacts reach the device and stay in line with the server.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late SyncEngine engine;
  late AreaStore store;
  late DateTime now;

  ApiClient api() => ApiClient(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    httpClient: server.client,
  );

  setUpAll(initializeDateFormatting);

  setUp(() {
    now = DateTime.utc(2026, 11, 28, 12);
    server = FakeServer()..clock = () => now;
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    engine = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: api(),
      clock: () => now,
    )..readableModules = const {'shopping', 'tasks', 'contacts'};
    server
      ..addContact(
        'Petra Özdemir',
        category: 'doctor',
        phones: [('Praxis', '+49 221 1234567'), ('Notfall', '+49 171 7654321')],
      )
      ..addContact('Grundschule', category: 'school', phone: '0221 998877')
      ..addContact('Dev Admin', member: 1);
  });

  tearDown(() => db.close());

  test('the order of the names the household wants is kept, and the names '
      'follow it', () async {
    server.addContact('Erika Muster', firstName: 'Erika', lastName: 'Muster');
    Future<Contact> erika() async => [
      for (final row in await store.read(contactsArea)) ?Contact.fromRow(row),
    ].singleWhere((c) => c.name == 'Erika Muster');
    await engine.run();
    expect(await db.readMeta(contactNameOrderKey), givenNameFirst);
    expect((await erika()).fullName, 'Erika Muster');

    server.contactNameOrder = familyNameFirst;
    await engine.run(fresh: true);
    expect(await db.readMeta(contactNameOrderKey), familyNameFirst);
    expect((await erika()).fullName, 'Muster Erika');
    expect((await erika()).name, 'Erika Muster');
  });

  int reads() => server.requests.where((r) => r == 'GET /contacts').length;
  int details() => server.requests
      .where((r) => RegExp(r'^GET /contacts/\d+$').hasMatch(r))
      .length;
  Future<List<String>> held() async => [
    for (final row in await store.read(contactsArea)) contactRowId(row)!,
  ];
  Future<Contact> contact(int id) async =>
      contactOf(await store.read(contactsArea), id)!;

  const all = [
    'category:doctor',
    'category:school',
    'category:craftsman',
    'category:misc',
    '1',
    '3',
    '2',
  ];

  test('the first run reads the list and every contact by itself, without '
      'the pictures', () async {
    await engine.run();

    expect(await held(), all);
    expect(details(), 3);
    expect((await contact(1)).phones, hasLength(2));
    expect((await contact(2)).phones.single.value, '0221 998877');
    final rows = await store.read(contactsArea);
    expect(rows.any((row) => row.containsKey('photo')), isFalse);
    expect(await store.watchLoaded(contactsArea).first, isTrue);
  });

  test('the photo of a contact is read once, goes when the contact has '
      'none any more, and a server without the route has none', () async {
    final ada = server.addContact('Ada Lovelace');
    server.contactPhotos[ada] = onePixelPng;
    Future<List<Map<String, dynamic>>> photos() =>
        store.read(contactPhotosArea);

    await engine.run();
    expect([for (final p in await photos()) p['id']], [ada]);
    expect(
      base64Decode((await photos()).single['data'] as String),
      onePixelPng,
    );

    server.requests.clear();
    now = now.add(const Duration(minutes: 11));
    await engine.run();
    expect(server.requests.where((r) => r.endsWith('/photo')), isEmpty);

    server.contactPhotos.remove(ada);
    now = now.add(const Duration(minutes: 11));
    await engine.run();
    expect(await photos(), isEmpty);

    server
      ..contactPhotoRoute = false
      ..contactPhotos[ada] = onePixelPng;
    now = now.add(const Duration(minutes: 11));
    await engine.run();
    expect(await photos(), isEmpty);
  });

  test('where nothing changed, the next run reads only the list', () async {
    await engine.run();

    await engine.run(fresh: true);

    expect(reads(), 2);
    expect(details(), 3);
    expect((await contact(1)).phones, hasLength(2));
  });

  test('two runs within ten minutes read once', () async {
    await engine.run();
    now = now.add(const Duration(minutes: 5));
    await engine.run();
    expect(reads(), 1);
  });

  test('a contact somebody changed is read again, one that is gone '
      'goes', () async {
    await engine.run();
    (server.contacts[0]['phones'] as List).add({
      'id': 99,
      'label': 'Fax',
      'value': '+49 221 1234568',
      'isPrimary': false,
    });
    server.contacts[0]['updated_at'] = '2026-11-28T12:30:00Z';
    server.contacts.removeAt(1);

    await engine.run(fresh: true);

    expect(details(), 4);
    expect((await contact(1)).phones, hasLength(3));
    expect(await held(), isNot(contains('2')));
  });

  test('where the contact itself cannot be read, it stays with what the '
      'list says and the next run asks again', () async {
    server.failures.add((method: 'GET', path: '/contacts/2', status: 500));

    await engine.run();

    expect(await held(), all);
    expect((await contact(2)).phones.single.value, '0221 998877');
    final rows = await store.read(contactsArea);
    expect(contactHasDetails(rows.firstWhere((r) => r['id'] == 2)), isFalse);

    await engine.run(fresh: true);

    expect(details(), 4);
    expect(
      contactHasDetails(
        (await store.read(contactsArea)).firstWhere((r) => r['id'] == 2),
      ),
      isTrue,
    );
  });

  test('a contact deleted while the run reads is left out', () async {
    server.failures.add((method: 'GET', path: '/contacts/3', status: 404));

    await engine.run();

    expect(await held(), isNot(contains('3')));
    expect(await held(), contains('1'));
  });

  test('a run reads at most sixty contacts by themselves; the rest follows '
      'with the next', () async {
    for (var i = 0; i < 70; i++) {
      server.addContact('Kontakt $i', phone: '$i');
    }

    await engine.run();
    expect(details(), 60);
    expect(await held(), hasLength(4 + 73));

    await engine.run(fresh: true);
    expect(details(), 73);
  });

  test('without a connection the last state stays', () async {
    await engine.run();
    server.offline = true;

    await expectLater(engine.run(fresh: true), throwsA(isA<ApiException>()));

    expect(await held(), all);
  });

  test('an error of the server keeps the last state and lets the run get '
      'through', () async {
    await engine.run();
    final readAt = await db.readMeta(AreaStore.readAtKey(contactsArea));
    server
      ..areaBroken.add('contacts')
      ..contacts.clear();
    now = now.add(const Duration(minutes: 11));

    final report = await engine.run();

    expect(report.busy, isFalse);
    expect(await held(), all);
    expect(await db.readMeta(AreaStore.readAtKey(contactsArea)), readAt);
  });

  test('a refusal takes the contacts off the device and is '
      'reported', () async {
    await engine.run();
    server.areaAccess['contacts'] = 'none';

    final report = await engine.run(fresh: true);

    expect(report.forbiddenModules, contains('contacts'));
    expect(await held(), isEmpty);
    expect(await store.watchLoaded(contactsArea).first, isFalse);
  });

  test('an account without the right reads nothing and keeps '
      'nothing', () async {
    await engine.run();
    engine.readableModules = const {'shopping', 'tasks'};

    await engine.run(fresh: true);

    expect(reads(), 1);
    expect(await held(), isEmpty);
  });

  test('a run in the background reads the contacts as well', () async {
    final store = MemorySessionStore(
      Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        account: const Account(
          user: SessionUser(
            id: 1,
            username: 'ada',
            displayName: 'Ada',
            avatarColor: '#FF2D55',
          ),
          modules: {'tasks': 'write', 'shopping': 'write', 'contacts': 'read'},
        ),
      ),
    );

    final outcome = await runBackgroundSync(
      store: store,
      db: db,
      notifier: FakeNotifier(),
      jobs: FakeJobs(),
      httpClient: server.client,
      clock: () => now,
      texts: () => lookupAppLocalizations(const Locale('de')),
    );

    expect(outcome, BackgroundOutcome.synced);
    expect(await held(), all);
  });
}
