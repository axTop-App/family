import 'dart:io';
import 'dart:ui';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/inventory/inventory.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_photos.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/background_sync.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/fake_vault.dart';
import '../support/memory_session_store.dart';

/// How the inventory reaches the device and stays in line with the server.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late SyncEngine engine;
  late AreaStore store;
  late DateTime now;
  late Directory root;
  late InventoryPhotos photos;

  setUpAll(initializeDateFormatting);

  setUp(() {
    now = DateTime.utc(2026, 11, 28, 12);
    server = FakeServer()..clock = () => now;
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    root = Directory.systemTemp.createTempSync('inventory-sync');
    photos = InventoryPhotos(
      () async => Directory(p.join(root.path, 'photos')),
    );
    engine = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
      clock: () => now,
      inventoryPhotos: photos,
    )..readableModules = const {'shopping', 'tasks', 'inventory'};
    server
      ..addInventoryItem('Waschmaschine', category: 'household', price: 899)
      ..addInventoryItem(
        'Auto',
        category: 'vehicles',
        dates: [('TÜV', '2026-12-10', 24)],
      )
      ..addInventoryItem('Laptop', category: 'electronics', photo: fakePhoto());
  });

  tearDown(() async {
    await db.close();
    root.deleteSync(recursive: true);
  });

  /// The photos the device holds, by the name of their file.
  List<String> files() {
    final directory = Directory(p.join(root.path, 'photos'));
    if (!directory.existsSync()) return const [];
    return [for (final entry in directory.listSync()) p.basename(entry.path)]
      ..sort();
  }

  Map<String, dynamic> onServer(String name) =>
      server.inventoryItems.firstWhere((i) => i['name'] == name);
  String fileOf(String name, String photo) =>
      '${onServer(name)['id']}_${photoKeyOf(photo)}';

  int reads() =>
      server.requests.where((r) => r == 'GET /inventory/items').length;
  Future<List<InventoryItem>> held() async =>
      inventoryItemsOf(await store.read(inventoryArea));
  Future<List<String>> names() async => [
    for (final item in await held()) item.name,
  ];

  const all = ['Auto', 'Laptop', 'Waschmaschine'];

  test('a run reads categories and things; a photo lies in a file, and the '
      'thing names it', () async {
    await engine.run();

    final rows = await store.read(inventoryArea);
    expect(await names(), all);
    expect(
      [for (final c in inventoryCategoriesOf(rows)) c.key],
      ['electronics', 'vehicles', 'household', 'sports', 'other'],
    );
    expect(rows.any((row) => row.containsKey('photo_data')), isFalse);
    expect((await held()).first.dates.single.label, 'TÜV');
    expect(await store.watchLoaded(inventoryArea).first, isTrue);

    expect(files(), [fileOf('Laptop', fakePhoto())]);
    expect(
      [for (final item in await held()) item.photoKey],
      [null, photoKeyOf(fakePhoto()), null],
    );
    final laptop = (await held())[1];
    final file = await photos.file(laptop.id, laptop.photoKey!);
    expect(file!.readAsBytesSync().take(4), [0x89, 0x50, 0x4e, 0x47]);
  });

  test('a photo the device holds is not written again; a new one takes '
      'the place of the old one; one that is removed goes', () async {
    await engine.run();
    final first = File(
      p.join(root.path, 'photos', fileOf('Laptop', fakePhoto())),
    )..setLastModifiedSync(DateTime(2020));

    await engine.run(fresh: true);
    expect(first.lastModifiedSync().year, 2020);

    onServer('Laptop')['photo_data'] = fakeJpeg([7]);
    await engine.run(fresh: true);
    expect(files(), [
      fileOf('Laptop', fakeJpeg([7])),
    ]);
    expect((await held())[1].photoKey, photoKeyOf(fakeJpeg([7])));

    onServer('Laptop')['photo_data'] = null;
    await engine.run(fresh: true);
    expect(files(), isEmpty);
    expect((await held())[1].photoKey, isNull);
  });

  test('a photo that cannot be read is passed over', () async {
    onServer('Auto')['photo_data'] = 'data:image/png;base64,***';

    final report = await engine.run();

    expect(report.busy, isFalse);
    expect(await names(), all);
    expect(files(), [fileOf('Laptop', fakePhoto())]);
  });

  test('without a place for photos a run reads the things all the '
      'same', () async {
    final plain = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: engine.api,
      clock: () => now,
    )..readableModules = const {'shopping', 'tasks', 'inventory'};

    await plain.run();

    expect(await names(), all);
    expect(files(), isEmpty);
  });

  test('an account that may not see prices holds none', () async {
    server.inventoryViewPrices = false;

    await engine.run();

    expect((await held()).every((item) => item.purchasePrice == null), isTrue);
  });

  test('the inventory is read again after ten minutes, or when asked '
      'for', () async {
    await engine.run();
    now = now.add(const Duration(minutes: 9));
    await engine.run();
    expect(reads(), 1);

    now = now.add(const Duration(minutes: 2));
    await engine.run();
    expect(reads(), 2);

    await engine.run(fresh: true);
    expect(reads(), 3);
  });

  test('what the server no longer names leaves the device', () async {
    await engine.run();
    server.inventoryItems.removeWhere((i) => i['name'] == 'Laptop');

    await engine.run(fresh: true);

    expect(await names(), ['Auto', 'Waschmaschine']);
    expect(files(), isEmpty);
  });

  test('a run reads the places, each for itself, and a place that is '
      'deleted leaves the device', () async {
    final cellar = server.addInventoryLocation('Keller');
    server
      ..addInventoryLocation('Regal 2', parent: cellar)
      ..addInventoryLocation('Garage');

    await engine.run();

    Future<List<String>> places() async => [
      for (final place in inventoryPlacesOf(await store.read(inventoryArea)))
        place.path,
    ];
    expect(await places(), ['Keller', 'Keller · Regal 2', 'Garage']);
    // The things are there as before.
    expect(await names(), all);

    server.inventoryLocations.removeWhere((l) => l['name'] == 'Garage');
    await engine.run(fresh: true);

    expect(await places(), ['Keller', 'Keller · Regal 2']);
  });

  test('an error while reading keeps what the device holds and lets the '
      'run go on', () async {
    await engine.run();
    server.areaBroken.add('inventory');
    server.inventoryItems.clear();

    final report = await engine.run(fresh: true);

    expect(report.busy, isFalse);
    expect(await names(), all);
    expect(files(), hasLength(1));
  });

  test('a run keeps the receipts and bookings of a thing, and what was '
      'read of its history as long as the thing is there', () async {
    final car = server.inventoryItems.firstWhere((i) => i['name'] == 'Auto');
    final laptop = server.inventoryItems.firstWhere(
      (i) => i['name'] == 'Laptop',
    );
    server
      ..addInventoryReceipt(car['id'] as int, 7, 'KFZ Schein')
      ..addInventoryBooking(
        car['id'] as int,
        11,
        'Wartung',
        -120.5,
        '2026-12-03',
      );
    await engine.run();
    for (final thing in [car, laptop]) {
      await store.put(
        inventoryArea,
        inventoryHistoryId(thing['id'] as int),
        inventoryHistoryRow(thing['id'] as int, {
          'timeline': <Object>[],
          'total': 0,
        })!,
      );
    }
    server.inventoryItems.remove(laptop);

    await engine.run(fresh: true);

    final rows = await store.read(inventoryArea);
    final held = inventoryItemsOf(rows).firstWhere((i) => i.name == 'Auto');
    expect(held.receipts!.single.name, 'KFZ Schein');
    expect(held.bookings.single.amount, -120.5);
    expect(inventoryHistoryOf(rows, car['id'] as int), isNotNull);
    expect(inventoryHistoryOf(rows, laptop['id'] as int), isNull);
  });

  test('a refusal removes what was read of the histories as well', () async {
    await engine.run();
    await store.put(
      inventoryArea,
      inventoryHistoryId(1),
      inventoryHistoryRow(1, {'timeline': <Object>[], 'total': 0})!,
    );
    server.areaAccess['inventory'] = 'none';

    await engine.run(fresh: true);

    expect(await store.read(inventoryArea), isEmpty);
  });

  test('a refusal removes the inventory and its photos from the '
      'device', () async {
    await engine.run();
    server.areaAccess['inventory'] = 'none';

    final report = await engine.run(fresh: true);

    expect(report.forbiddenModules, contains('inventory'));
    expect(await store.read(inventoryArea), isEmpty);
    expect(await store.watchLoaded(inventoryArea).first, isFalse);
    expect(files(), isEmpty);
  });

  test('an account without the right reads nothing and keeps '
      'nothing', () async {
    await engine.run();
    engine.readableModules = const {'shopping', 'tasks'};

    await engine.run(fresh: true);

    expect(reads(), 1);
    expect(await store.read(inventoryArea), isEmpty);
    expect(files(), isEmpty);
  });

  test('a run in the background reads the inventory as well', () async {
    final sessions = MemorySessionStore(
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
          modules: {'tasks': 'write', 'shopping': 'write', 'inventory': 'read'},
        ),
      ),
    );

    final outcome = await runBackgroundSync(
      store: sessions,
      db: db,
      notifier: FakeNotifier(),
      jobs: FakeJobs(),
      httpClient: server.client,
      clock: () => now,
      texts: () => lookupAppLocalizations(const Locale('de')),
      inventoryPhotos: photos,
    );

    expect(outcome, BackgroundOutcome.synced);
    expect(await names(), all);
    expect(files(), hasLength(1));
  });

  test('signing out takes the photos off the device', () async {
    await engine.run();
    expect(files(), hasLength(1));
    final container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(
          MemorySessionStore(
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
                modules: {'inventory': 'write'},
              ),
            ),
          ),
        ),
        databaseProvider.overrideWithValue(db),
        reminderNotifierProvider.overrideWithValue(FakeNotifier()),
        backgroundJobsProvider.overrideWithValue(FakeJobs()),
        adminVaultProvider.overrideWithValue(FakeVault()),
        httpClientFactoryProvider.overrideWithValue(() => server.client),
        inventoryPhotosProvider.overrideWithValue(photos),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authProvider.future);

    await container.read(authProvider.notifier).signOut();

    expect(files(), isEmpty);
    expect(await store.read(inventoryArea), isEmpty);
  });
}
