import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/document_files.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';
import 'package:yuvomi_mobile/core/documents/folder_writer.dart';

import '../support/fake_server.dart';

/// Filing, changing and deleting the folders of the documents on the
/// server, and what every refusal sets in motion.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late AreaStore store;
  late Directory root;
  late DocumentFiles files;
  late FolderWriter writer;
  var refreshed = 0;
  var rights = 0;
  var ended = 0;

  ApiClient api() => ApiClient(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    httpClient: server.client,
  );

  /// Brings the device in line with the server, as a sync does.
  Future<void> pull() async {
    final rows = <Map<String, dynamic>>[
      for (final folder in server.documentFolders) {...folder},
    ];
    for (final status in const ['active', 'archived']) {
      final answer =
          await api().get('/documents', query: {'status': status}) as Map;
      rows.addAll([
        for (final row in answer['data'] as List)
          documentRow(row as Map<String, dynamic>),
      ]);
    }
    await store.replace(documentsArea, rows, idOf: documentRowId);
  }

  Future<List<DocumentFolder>> heldFolders() async =>
      documentFoldersOf(await store.read(documentsArea));
  Future<DocumentFolder> held(int id) async =>
      (await heldFolders()).firstWhere((folder) => folder.id == id);
  Future<List<String>> heldNames() async =>
      [for (final folder in await heldFolders()) folder.name]..sort();
  Future<HouseholdDocument?> heldDocument(int id) async =>
      documentOf(await store.read(documentsArea), id);
  Map<String, dynamic> onServer(int id) =>
      server.documentFolders.firstWhere((f) => f['id'] == id);
  List<String> serverNames() =>
      [for (final folder in server.documentFolders) folder['name'] as String]
        ..sort();
  int sent(String request) => server.requests.where((r) => r == request).length;

  late int insurance;
  late int car;
  late int house;
  late int police;
  late int theirs;

  setUp(() async {
    refreshed = rights = ended = 0;
    server = FakeServer()..clock = () => DateTime.utc(2026, 12, 2, 13);
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    root = await Directory.systemTemp.createTemp('yuvomi-folder-writer');
    files = DocumentFiles(() async => root);
    writer = FolderWriter(
      api: api(),
      store: store,
      files: files,
      refresh: () async => refreshed++,
      refreshRights: () async => rights++,
      sessionEnded: () async => ended++,
    );
    insurance = server.addDocumentFolder('Versicherungen');
    car = server.addDocumentFolder('Auto', parent: insurance);
    house = server.addDocumentFolder('Haus');
    police = server.addDocument('Police', folder: insurance);
    theirs = server.addDocument('Zeugnis', by: 2);
    await pull();
  });

  tearDown(() async {
    await db.close();
    await root.delete(recursive: true);
  });

  group('filing', () {
    test('a folder at the top is on the server and on the device', () async {
      expect(
        await writer.create(' Schule ', parentId: null, key: 'k1'),
        isNull,
      );

      expect(server.bodies['POST /documents/folders'], {'name': 'Schule'});
      expect(serverNames(), contains('Schule'));
      expect(await heldNames(), contains('Schule'));
      expect(refreshed, 1);
    });

    test('a folder in another one names where it lies', () async {
      expect(await writer.create('TÜV', parentId: car, key: 'k1'), isNull);

      expect(server.bodies['POST /documents/folders'], {
        'name': 'TÜV',
        'parent_id': car,
      });
      final filed = (await heldFolders()).firstWhere((f) => f.name == 'TÜV');
      expect(filed.parentId, car);
    });

    test('sent again after the answer got lost, it is filed once', () async {
      server.unanswered.add((method: 'POST', path: '/documents/folders'));
      expect(
        await writer.create('Schule', parentId: null, key: 'k1'),
        const FolderFailure(FolderFailureKind.unanswered),
      );
      expect(refreshed, 1);

      expect(await writer.create('Schule', parentId: null, key: 'k1'), isNull);
      expect(serverNames().where((name) => name == 'Schule'), hasLength(1));
    });

    test('a name its siblings have is refused, the same name elsewhere is '
        'not', () async {
      expect(
        await writer.create('Haus', parentId: null, key: 'k1'),
        const FolderFailure(FolderFailureKind.nameTaken),
      );
      expect(
        await writer.create('Haus', parentId: insurance, key: 'k2'),
        isNull,
      );
      expect(refreshed, 1);
    });

    test('a folder that is gone cannot hold a new one', () async {
      server.documentFolders.removeWhere((f) => f['id'] == car);
      expect(
        await writer.create('TÜV', parentId: car, key: 'k1'),
        const FolderFailure(FolderFailureKind.parentMissing),
      );
      expect(refreshed, 1);
    });

    test('below the fifth level the server refuses', () async {
      var parent = car;
      for (final name in const ['E3', 'E4', 'E5']) {
        parent = server.addDocumentFolder(name, parent: parent);
      }
      expect(
        await writer.create('E6', parentId: parent, key: 'k1'),
        const FolderFailure(FolderFailureKind.tooDeep),
      );
      expect(refreshed, 0);
    });

    test('a name the server does not take is said so', () async {
      expect(
        await writer.create('x' * 201, parentId: null, key: 'k1'),
        const FolderFailure(FolderFailureKind.invalid),
      );
    });
  });

  group('changing', () {
    test('a new name goes alone and reaches the device', () async {
      expect(
        await writer.change(
          await held(car),
          name: 'Fahrzeuge',
          parentId: insurance,
        ),
        isNull,
      );

      expect(server.bodies['PUT /documents/folders/$car'], {
        'name': 'Fahrzeuge',
      });
      expect(onServer(car)['parent_id'], insurance);
      expect((await held(car)).name, 'Fahrzeuge');
      expect(refreshed, 1);
    });

    test('a new place goes alone', () async {
      expect(
        await writer.change(await held(car), name: 'Auto', parentId: house),
        isNull,
      );

      expect(server.bodies['PUT /documents/folders/$car'], {
        'parent_id': house,
      });
      expect((await held(car)).parentId, house);
    });

    test('to the top goes as null', () async {
      expect(
        await writer.change(await held(car), name: 'Auto', parentId: null),
        isNull,
      );

      expect(server.bodies['PUT /documents/folders/$car'], {'parent_id': null});
      expect(onServer(car)['parent_id'], isNull);
      expect((await held(car)).parentId, isNull);
    });

    test('nothing is sent where nothing changed', () async {
      expect(
        await writer.change(
          await held(car),
          name: ' Auto ',
          parentId: insurance,
        ),
        isNull,
      );
      expect(sent('PUT /documents/folders/$car'), 0);
      expect(refreshed, 0);
    });

    test('a name taken where the folder goes is refused', () async {
      server.addDocumentFolder('Auto');
      expect(
        await writer.change(await held(car), name: 'Auto', parentId: null),
        const FolderFailure(FolderFailureKind.nameTaken),
      );
      expect(onServer(car)['parent_id'], insurance);
    });

    test('a branch that would get too deep is refused', () async {
      var parent = house;
      for (final name in const ['E2', 'E3', 'E4']) {
        parent = server.addDocumentFolder(name, parent: parent);
      }
      expect(
        await writer.change(
          await held(insurance),
          name: 'Versicherungen',
          parentId: parent,
        ),
        const FolderFailure(FolderFailureKind.tooDeep),
      );
    });

    test('a folder that was deleted meanwhile is read again', () async {
      final folder = await held(car);
      server.documentFolders.removeWhere((f) => f['id'] == car);
      expect(
        await writer.change(folder, name: 'Fahrzeuge', parentId: insurance),
        const FolderFailure(FolderFailureKind.gone),
      );
      expect(refreshed, 1);
    });

    test('a place that was deleted meanwhile is read again', () async {
      final folder = await held(car);
      server.documentFolders.removeWhere((f) => f['id'] == house);
      expect(
        await writer.change(folder, name: 'Auto', parentId: house),
        const FolderFailure(FolderFailureKind.parentMissing),
      );
      expect(refreshed, 1);
    });
  });

  group('the preview', () {
    test('counts the folders under it and the documents the account '
        'sees', () async {
      server.addDocument('Alt', folder: car, archived: true);
      server.addDocument('Geheim', folder: car, by: 2, visibility: 'private');

      final asked = await writer.impact(await held(insurance));

      expect(asked.failure, isNull);
      final impact = asked.impact!;
      expect(impact.folders, 2);
      expect(impact.subfolders, 1);
      expect(impact.documents, 2);
      expect(impact.canDeleteDocuments, isTrue);
      expect(impact.linked, isEmpty);
      expect(impact.snapshot, isNotNull);
    });

    test('says when a document in it is somebody else\'s', () async {
      server.addDocument('Von Ben', folder: car, by: 2);
      final asked = await writer.impact(await held(insurance));
      expect(asked.impact!.canDeleteDocuments, isFalse);
    });

    test('names the modules whose records hang on the documents', () async {
      server.documentLinks[police] = {'tasks': 2, 'budget': 1};
      final asked = await writer.impact(await held(insurance));
      expect(asked.impact!.linked, {'tasks': 2, 'budget': 1});
    });

    test('of a folder that is gone says so and reads again', () async {
      final folder = await held(car);
      server.documentFolders.removeWhere((f) => f['id'] == car);
      final asked = await writer.impact(folder);
      expect(asked.impact, isNull);
      expect(asked.failure, const FolderFailure(FolderFailureKind.gone));
      expect(refreshed, 1);
    });

    test('is not had without a connection', () async {
      server.offline = true;
      final asked = await writer.impact(await held(car));
      expect(asked.failure, const FolderFailure(FolderFailureKind.offline));
    });
  });

  group('deleting', () {
    Future<FolderFailure?> delete(int id, {required bool withDocuments}) async {
      final folder = await held(id);
      final asked = await writer.impact(folder);
      return writer.delete(folder, asked.impact!, withDocuments: withDocuments);
    }

    test('keeping the documents takes the branch away and leaves them '
        'without a folder', () async {
      final inCar = server.addDocument('Schein', folder: car);
      await pull();
      await files.save(
        (await heldDocument(police))!,
        Uint8List.fromList([1, 2, 3]),
      );

      expect(await delete(insurance, withDocuments: false), isNull);

      expect(server.queries['DELETE /documents/folders/$insurance'], {
        'documents': 'unfile',
        'expected_documents': '2',
        'expected_folders': '2',
      });
      expect(serverNames(), ['Haus']);
      expect(await heldNames(), ['Haus']);
      expect((await heldDocument(police))!.folderId, isNull);
      expect((await heldDocument(inCar))!.folderId, isNull);
      expect(await files.heldIds(), {police});
      expect(refreshed, 1);
    });

    test('with the documents they go from the server and the device, files '
        'and all', () async {
      final inCar = server.addDocument('Schein', folder: car);
      await pull();
      await files.save(
        (await heldDocument(police))!,
        Uint8List.fromList([1, 2, 3]),
      );

      expect(await delete(insurance, withDocuments: true), isNull);

      final query = server.queries['DELETE /documents/folders/$insurance']!;
      expect(query['documents'], 'delete');
      expect(query['expected_snapshot'], isNotEmpty);
      expect(server.documents.map((d) => d['id']), [theirs]);
      expect(await heldDocument(police), isNull);
      expect(await heldDocument(inCar), isNull);
      expect(await heldDocument(theirs), isNotNull);
      expect(await files.heldIds(), isEmpty);
      expect(await heldNames(), ['Haus']);
    });

    test('a document the device does not know of stays for the sync '
        'to settle', () async {
      // Filed on the server after the device read: the preview counts it.
      server.addDocument('Neu', folder: car);
      await files.save(
        (await heldDocument(police))!,
        Uint8List.fromList([1, 2, 3]),
      );

      expect(await delete(insurance, withDocuments: true), isNull);

      expect(await heldDocument(police), isNotNull);
      expect(await files.heldIds(), {police});
      expect(await heldNames(), ['Haus']);
      expect(refreshed, 1);
    });

    test('what changed since the preview is refused and read again', () async {
      final folder = await held(insurance);
      final asked = await writer.impact(folder);
      server.addDocument('Neu', folder: car);

      expect(
        await writer.delete(folder, asked.impact!, withDocuments: false),
        const FolderFailure(FolderFailureKind.contentChanged),
      );
      expect(serverNames(), contains('Versicherungen'));
      expect(await heldNames(), contains('Versicherungen'));
      expect(refreshed, 1);
    });

    test('somebody else\'s document in it keeps everything', () async {
      server.addDocument('Von Ben', folder: car, by: 2);
      await pull();

      expect(
        await delete(insurance, withDocuments: true),
        const FolderFailure(FolderFailureKind.notManageable),
      );
      expect(server.documents, hasLength(3));
      expect(await heldNames(), contains('Versicherungen'));
      expect(refreshed, 1);
    });

    test('documents the storage does not let go leave the folder and are '
        'counted', () async {
      final stuck = server.addDocument('Klemmt', folder: car);
      server.documentsStuck.add(stuck);
      await pull();

      expect(
        await delete(insurance, withDocuments: true),
        const FolderFailure(FolderFailureKind.partial, deleted: 1, failed: 1),
      );
      expect(serverNames(), contains('Versicherungen'));
      expect(await heldNames(), contains('Versicherungen'));
      expect(refreshed, 1);
    });

    test('a folder that is being deleted says so', () async {
      final folder = await held(house);
      final asked = await writer.impact(folder);
      server.refusals.add((
        method: 'DELETE',
        path: '/documents/folders/$house',
        status: 409,
        reason: 'FOLDER_DELETE_IN_PROGRESS',
      ));
      expect(
        await writer.delete(folder, asked.impact!, withDocuments: false),
        const FolderFailure(FolderFailureKind.busy),
      );
    });

    test('a folder that is gone already is read again', () async {
      final folder = await held(house);
      final asked = await writer.impact(folder);
      server.documentFolders.removeWhere((f) => f['id'] == house);
      expect(
        await writer.delete(folder, asked.impact!, withDocuments: false),
        const FolderFailure(FolderFailureKind.gone),
      );
      expect(refreshed, 1);
    });
  });

  group('what stands in the way', () {
    Future<FolderFailure?> rename() async =>
        writer.change(await held(house), name: 'Wohnung', parentId: null);

    test('no connection: nothing is sent, nothing changes', () async {
      server.offline = true;
      expect(await rename(), const FolderFailure(FolderFailureKind.offline));
      expect(
        await writer.create('Schule', parentId: null, key: 'k1'),
        const FolderFailure(FolderFailureKind.offline),
      );
      expect((await held(house)).name, 'Haus');
      expect(refreshed, 0);
    });

    test('no answer: the device reads again', () async {
      server.unanswered.add((method: 'PUT', path: '/documents/folders/$house'));
      expect(await rename(), const FolderFailure(FolderFailureKind.unanswered));
      expect(refreshed, 1);
    });

    test('a server that cannot right now changes nothing', () async {
      for (final status in const [500, 429]) {
        server.failures.add((
          method: 'PUT',
          path: '/documents/folders/$house',
          status: status,
        ));
        expect(
          await rename(),
          const FolderFailure(FolderFailureKind.temporary),
        );
      }
      expect(onServer(house)['name'], 'Haus');
      expect(refreshed, 0);
    });

    test('a sign-in the server ended ends the session', () async {
      server.credential = 'another';
      expect(await rename(), const FolderFailure(FolderFailureKind.signedOut));
      expect(ended, 1);
    });

    test('a right that was taken away is read again', () async {
      server.areaAccess['documents'] = 'read';
      expect(await rename(), const FolderFailure(FolderFailureKind.readOnly));
      server.areaAccess['documents'] = 'none';
      expect(await rename(), const FolderFailure(FolderFailureKind.noAccess));
      expect(rights, 2);
      expect(refreshed, 0);
    });

    test('a refusal the app does not know is said as one', () async {
      server.refusals.add((
        method: 'PUT',
        path: '/documents/folders/$house',
        status: 409,
        reason: 'something_new',
      ));
      expect(await rename(), const FolderFailure(FolderFailureKind.refused));
    });
  });
}
