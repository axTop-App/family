import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/document_uploader.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';
import 'package:yuvomi_mobile/core/inventory/inventory.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_failure.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_receipts.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_writer.dart';
import 'package:yuvomi_mobile/core/share/shared_content.dart';

import '../support/fake_server.dart';

/// Attaching documents to a thing and detaching them, filing a file as a
/// receipt, what the device holds afterwards, and what every refusal sets
/// in motion.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late AreaStore store;
  late InventoryWriter writer;
  late DocumentUploader uploader;
  late Directory root;
  var refreshed = 0;
  var rights = 0;
  var ended = 0;
  late int bike;
  late int headphones;
  late int papers;
  late int manual;
  late int secret;

  ApiClient api() => ApiClient(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    httpClient: server.client,
  );

  Future<void> pull() async {
    final answer = await api().get('/inventory/items') as Map;
    await store.replace(inventoryArea, [
      for (final row in answer['data'] as List)
        inventoryItemRow(row as Map<String, dynamic>),
    ], idOf: inventoryRowId);
  }

  /// The documents the device shows as receipts of the thing [id].
  Future<List<int>?> held(int id) async {
    for (final row in await store.read(inventoryArea)) {
      final item = InventoryItem.fromRow(row);
      if (item?.id == id) {
        return [for (final receipt in item!.receipts ?? []) receipt.documentId];
      }
    }
    return null;
  }

  Map<String, dynamic> thing(int id) =>
      server.inventoryItems.firstWhere((item) => item['id'] == id);

  /// Every document the server holds as a receipt of the thing [id], also
  /// those the account does not see.
  List<Object?> linked(int id) => [
    for (final receipt in thing(id)['attachments'] as List)
      (receipt as Map)['document_id'],
  ];

  int puts(int id) =>
      server.requests.where((r) => r == 'PUT /inventory/items/$id').length;

  int posts() => server.requests.where((r) => r == 'POST /documents').length;

  /// Lets what nobody waits for come to its end.
  Future<void> settle() => pumpEventQueue(times: 50);

  Future<SharedFile> file(String name, List<int> bytes) async {
    final path = '${root.path}/$name';
    await File(path).writeAsBytes(bytes);
    return SharedFile(
      path: path,
      name: name,
      size: bytes.length,
      mime: 'application/pdf',
    );
  }

  Future<ReceiptUpload> receipt({
    List<int> bytes = const [37, 80, 68, 70],
  }) async => ReceiptUpload(
    uploader: uploader,
    writer: writer,
    item: bike,
    file: await file('rechnung.pdf', bytes),
  );

  Future<ReceiptUploadOutcome> run(ReceiptUpload upload, {String key = 'k1'}) =>
      upload.run(
        name: 'Fahrrad - Beleg',
        category: 'warranty',
        folderName: 'Inventar',
        key: key,
      );

  setUp(() async {
    refreshed = rights = ended = 0;
    server = FakeServer()..clock = () => DateTime.utc(2026, 12, 10, 13);
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    root = await Directory.systemTemp.createTemp('yuvomi-receipt');
    writer = InventoryWriter(
      api: api(),
      store: store,
      refresh: () async => refreshed++,
      refreshRights: () async => rights++,
      sessionEnded: () async => ended++,
    );
    uploader = DocumentUploader(
      api: api(),
      store: store,
      refresh: () async {},
      refreshRights: () async => rights++,
      sessionEnded: () async => ended++,
    );
    papers = server.addDocument('KFZ Schein', category: 'vehicle');
    manual = server.addDocument('Anleitung');
    // Of somebody else, and for nobody else.
    secret = server.addDocument('Steuernummer', visibility: 'private', by: 4);
    bike = server.addInventoryItem(
      'Fahrrad',
      category: 'sports',
      brand: 'Cube',
      price: 899,
      notes: 'Rahmennummer am Tretlager',
      photo: 'data:image/png;base64,iVBORw0KGgo=',
      dates: [('Inspektion', '2027-03-01', 12)],
    );
    headphones = server.addInventoryItem('Kopfhörer', by: 4);
    server.addInventoryReceipt(bike, papers, 'KFZ Schein');
    await pull();
  });

  tearDown(() async {
    await settle();
    await db.close();
    await root.delete(recursive: true);
  });

  group('attaching a document', () {
    test('reads the thing, gives everything back as it came and names the '
        'receipts as they are to be; the device shows the new one at '
        'once', () async {
      final before = {...thing(bike)};

      expect(await writer.changeReceipts(bike, attach: manual), isNull);
      await settle();

      expect(server.requests, [
        'GET /inventory/items',
        'GET /inventory/items/$bike',
        'PUT /inventory/items/$bike',
        // What nobody waits for: the history names the receipts.
        'GET /inventory/items/$bike/history',
      ]);
      final sent = server.bodies['PUT /inventory/items/$bike']!;
      expect(sent['attachment_document_ids'], [papers, manual]);
      expect(sent['name'], 'Fahrrad');
      expect(sent['photo_data'], before['photo_data']);
      // Left out, the dates stay; sent, the server files them anew.
      expect(sent.containsKey('tracked_dates'), isFalse);
      expect(sent.containsKey('attachments'), isFalse);
      for (final field in const [
        'name',
        'category',
        'brand',
        'purchase_price',
        'notes',
        'photo_data',
        'tracked_dates',
      ]) {
        expect(thing(bike)[field], before[field], reason: field);
      }
      expect(await held(bike), [papers, manual]);
      expect(refreshed, 1);
    });

    test('that is attached already sends nothing', () async {
      expect(await writer.changeReceipts(bike, attach: papers), isNull);

      expect(puts(bike), 0);
      expect(await held(bike), [papers]);
    });

    test('takes what the server holds now, not what the device held: a '
        'receipt somebody attached meanwhile stays', () async {
      server.addInventoryReceipt(bike, manual, 'Anleitung');
      final third = server.addDocument('Rechnung');

      expect(await writer.changeReceipts(bike, attach: third), isNull);

      expect(linked(bike), [papers, manual, third]);
      expect(await held(bike), [papers, manual, third]);
    });

    test('leaves a receipt the account does not see where it is', () async {
      server.addInventoryReceipt(bike, secret, 'Steuernummer');

      expect(await writer.changeReceipts(bike, attach: manual), isNull);

      expect(
        server.bodies['PUT /inventory/items/$bike']!['attachment_document_ids'],
        [papers, manual],
      );
      expect(linked(bike), [papers, secret, manual]);
      expect(await held(bike), [papers, manual]);
    });

    test('that is deleted, or that the account no longer sees, is said: the '
        'server leaves it out without a word', () async {
      expect(
        await writer.changeReceipts(bike, attach: 99),
        InventoryFailure.documentGone,
      );
      expect(
        await writer.changeReceipts(bike, attach: secret),
        InventoryFailure.documentGone,
      );

      expect(linked(bike), [papers]);
      expect(await held(bike), [papers]);
      await settle();
      // The documents of the device are read again.
      expect(refreshed, 2);
    });

    test('to a thing that holds a hundred sends nothing', () async {
      for (var i = 0; i < 99; i++) {
        server.addInventoryReceipt(bike, server.addDocument('Beleg $i'), 'B');
      }

      expect(
        await writer.changeReceipts(bike, attach: manual),
        InventoryFailure.receiptsFull,
      );
      expect(puts(bike), 0);
    });
  });

  group('detaching a receipt', () {
    test('takes it off the thing and leaves the document', () async {
      server.addInventoryReceipt(bike, manual, 'Anleitung');

      expect(await writer.changeReceipts(bike, detach: papers), isNull);

      expect(
        server.bodies['PUT /inventory/items/$bike']!['attachment_document_ids'],
        [manual],
      );
      expect(linked(bike), [manual]);
      expect(await held(bike), [manual]);
      expect(server.documents.map((d) => d['id']), contains(papers));
    });

    test('the last one leaves the thing without receipts', () async {
      expect(await writer.changeReceipts(bike, detach: papers), isNull);

      expect(linked(bike), isEmpty);
      expect(await held(bike), isEmpty);
    });

    test('that somebody detached already sends nothing and counts as '
        'done', () async {
      (thing(bike)['attachments'] as List).clear();

      expect(await writer.changeReceipts(bike, detach: papers), isNull);

      expect(puts(bike), 0);
      expect(await held(bike), isEmpty);
    });

    test('leaves a receipt the account does not see', () async {
      server.addInventoryReceipt(bike, secret, 'Steuernummer');

      expect(await writer.changeReceipts(bike, detach: papers), isNull);

      expect(linked(bike), [secret]);
      expect(await held(bike), isEmpty);
    });
  });

  group('refused', () {
    test('without a connection nothing is sent and nothing changes', () async {
      server.offline = true;

      expect(
        await writer.changeReceipts(bike, attach: manual),
        InventoryFailure.offline,
      );
      expect(
        await writer.changeReceipts(bike, detach: papers),
        InventoryFailure.offline,
      );

      server.offline = false;
      expect(linked(bike), [papers]);
      expect(await held(bike), [papers]);
    });

    test('for an account that may not read documents: it is told, nothing '
        'is sent, and its rights are read again', () async {
      server.inventoryReadsDocuments = false;

      expect(
        await writer.changeReceipts(bike, attach: manual),
        InventoryFailure.noDocuments,
      );

      expect(puts(bike), 0);
      expect(rights, 1);
      expect(linked(bike), [papers]);
    });

    test('where the right to read documents went between reading and '
        'sending', () async {
      server.refusals.add((
        method: 'PUT',
        path: '/inventory/items/$bike',
        status: 403,
        reason: 'cross_module_access',
      ));

      expect(
        await writer.changeReceipts(bike, attach: manual),
        InventoryFailure.noDocuments,
      );

      expect(rights, 1);
      expect(linked(bike), [papers]);
      expect(await held(bike), [papers]);
    });

    test('for a thing of somebody else', () async {
      server.inventoryEditOthers = false;

      expect(
        await writer.changeReceipts(headphones, attach: manual),
        InventoryFailure.notOwner,
      );

      expect(rights, 1);
      expect(linked(headphones), isEmpty);
    });

    test('for an account that may only read the inventory', () async {
      server.areaAccess['inventory'] = 'read';

      expect(
        await writer.changeReceipts(bike, attach: manual),
        InventoryFailure.readOnly,
      );

      expect(rights, 1);
      expect(linked(bike), [papers]);
    });

    test('for a thing that is deleted: it leaves the device', () async {
      server.inventoryItems.removeWhere((item) => item['id'] == bike);

      expect(
        await writer.changeReceipts(bike, attach: manual),
        InventoryFailure.itemGone,
      );

      expect(await held(bike), isNull);
    });

    test('a sign-in that ended is passed on', () async {
      server.credential = 'other';

      expect(
        await writer.changeReceipts(bike, attach: manual),
        InventoryFailure.signedOut,
      );
      expect(ended, 1);
    });

    test('an answer that never came is told, and the inventory is read '
        'again: the receipt may be attached', () async {
      server.unanswered.add((method: 'PUT', path: '/inventory/items/$bike'));

      expect(
        await writer.changeReceipts(bike, attach: manual),
        InventoryFailure.unanswered,
      );

      expect(linked(bike), [papers, manual]);
      await settle();
      expect(refreshed, 1);
    });
  });

  group('a file as a receipt', () {
    test('becomes a document of the family in the folder of the inventory '
        'and a receipt of the thing', () async {
      final upload = await receipt();

      final outcome = await run(upload);

      expect(outcome.upload, isNull);
      expect(outcome.attach, isNull);
      final filed = server.documents.last;
      expect(filed['name'], 'Fahrrad - Beleg');
      expect(filed['category'], 'warranty');
      expect(filed['visibility'], 'family');
      expect(filed['folder_name'], 'Inventar');
      expect(server.documentFolders.single['module_key'], 'inventory');
      expect(linked(bike), [papers, filed['id']]);
      expect(await held(bike), [papers, filed['id']]);
      // The device holds the document as well: the receipt opens.
      final documents = documentsOf(await store.read(documentsArea));
      expect(documents.map((d) => d.id), contains(filed['id']));
    });

    test('goes to the folder of the inventory that is there, whatever it '
        'is called by now', () async {
      await run(await receipt());
      server.documentFolders.single['name'] = 'Belege Inventar';

      final second = ReceiptUpload(
        uploader: uploader,
        writer: writer,
        item: bike,
        file: await file('garantie.pdf', [37, 80, 68, 70, 45]),
      );
      await run(second, key: 'k2');

      expect(server.documentFolders, hasLength(1));
      expect(
        server.documents.last['folder_id'],
        server.documentFolders.single['id'],
      );
    });

    test('that the server does not take is not filed and not '
        'attached', () async {
      server.documentMaxSize = 3;
      final upload = await receipt();

      final outcome = await run(upload);

      expect(outcome.upload, DocumentUploadFailure.tooLarge);
      expect(outcome.maxSize, 3);
      expect(outcome.attach, isNull);
      expect(upload.filed, isFalse);
      expect(posts(), 0);
      expect(puts(bike), 0);
    });

    test('of an account that may only read documents is refused', () async {
      server.areaAccess['documents'] = 'read';
      final upload = await receipt();

      final outcome = await run(upload);

      expect(outcome.upload, DocumentUploadFailure.readOnly);
      expect(upload.filed, isFalse);
      expect(linked(bike), [papers]);
    });

    test('that is filed and could not be attached is told apart, and a '
        'second try attaches it without filing it again', () async {
      server.failures.add((
        method: 'PUT',
        path: '/inventory/items/$bike',
        status: 503,
      ));
      final upload = await receipt();

      final first = await run(upload);

      expect(first.upload, isNull);
      expect(first.attach, InventoryFailure.temporary);
      expect(upload.filed, isTrue);
      expect(posts(), 1);
      expect(linked(bike), [papers]);

      final second = await run(upload);

      expect(second.upload, isNull);
      expect(second.attach, isNull);
      expect(posts(), 1);
      expect(linked(bike), [papers, server.documents.last['id']]);
    });

    test('whose answer never came is filed once when it is sent again '
        'under the same key', () async {
      server.unanswered.add((method: 'POST', path: '/documents'));
      final upload = await receipt();

      final first = await run(upload);

      expect(first.upload, DocumentUploadFailure.unanswered);
      expect(upload.filed, isFalse);

      final second = await run(upload);

      expect(second.upload, isNull);
      expect(second.attach, isNull);
      expect(
        server.documents.where((d) => d['name'] == 'Fahrrad - Beleg'),
        hasLength(1),
      );
      expect(linked(bike), [papers, server.documents.last['id']]);
    });
  });
}
