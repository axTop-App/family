import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/document_draft.dart';
import 'package:yuvomi_mobile/core/documents/document_files.dart';
import 'package:yuvomi_mobile/core/documents/document_writer.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';

import '../support/fake_server.dart';

/// Changing, archiving and deleting documents on the server, and what
/// every refusal sets in motion.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late AreaStore store;
  late Directory root;
  late DocumentFiles files;
  late DocumentWriter writer;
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
    final rows = <Map<String, dynamic>>[...server.documentFolders];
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

  Future<HouseholdDocument?> held(int id) async =>
      documentOf(await store.read(documentsArea), id);
  Map<String, dynamic> onServer(int id) =>
      server.documents.firstWhere((d) => d['id'] == id);

  DocumentDraft change(
    DocumentDraft d, {
    String? name,
    int? Function()? folderId,
    String? visibility,
    List<int>? memberIds,
    DateTime? Function()? expiresAt,
    int? Function()? reminderDays,
  }) => DocumentDraft(
    name: name ?? d.name,
    description: d.description,
    category: d.category,
    folderId: folderId == null ? d.folderId : folderId(),
    subjectId: d.subjectId,
    visibility: visibility ?? d.visibility,
    memberIds: memberIds ?? d.memberIds,
    expiresAt: expiresAt == null ? d.expiresAt : expiresAt(),
    reminderDays: reminderDays == null ? d.reminderDays : reminderDays(),
  );

  late int insurance;
  late int car;
  late int police;
  late int theirs;

  setUp(() async {
    refreshed = rights = ended = 0;
    server = FakeServer()..clock = () => DateTime.utc(2026, 11, 28, 13);
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    root = await Directory.systemTemp.createTemp('yuvomi-document-writer');
    files = DocumentFiles(() async => root);
    writer = DocumentWriter(
      api: api(),
      store: store,
      files: files,
      refresh: () async => refreshed++,
      refreshRights: () async => rights++,
      sessionEnded: () async => ended++,
    );
    insurance = server.addDocumentFolder('Versicherungen');
    car = server.addDocumentFolder('Auto', parent: insurance);
    police = server.addDocument(
      'Scan 1',
      folder: insurance,
      expires: '2026-12-20',
      description: 'Nummer HV-99',
    );
    theirs = server.addDocument('Zeugnis', by: 2);
    await pull();
  });

  tearDown(() async {
    await db.close();
    await root.delete(recursive: true);
  });

  Future<DocumentWriteFailure?> update(
    int id,
    DocumentDraft Function(DocumentDraft draft) to,
  ) async {
    final document = (await held(id))!;
    return writer.update(document, to(DocumentDraft.of(document)));
  }

  group('changing', () {
    test('a new name is the name on the server and the device, and the '
        'rest stays', () async {
      expect(
        await update(police, (d) => change(d, name: 'Mietvertrag')),
        isNull,
      );

      expect(server.bodies['PUT /documents/$police'], {
        'name': 'Mietvertrag',
        'allowed_member_ids': <int>[],
      });
      expect(onServer(police)['folder_id'], insurance);
      expect(onServer(police)['expires_at'], '2026-12-20');
      final now = (await held(police))!;
      expect(now.name, 'Mietvertrag');
      expect(now.description, 'Nummer HV-99');
      expect(refreshed, 1);
    });

    test('another folder, a day to run out with days before, and chosen '
        'members', () async {
      expect(
        await update(
          police,
          (d) => change(
            d,
            folderId: () => car,
            visibility: 'restricted',
            memberIds: [2],
            expiresAt: () => DateTime.utc(2027, 3, 1),
            reminderDays: () => 14,
          ),
        ),
        isNull,
      );

      final now = (await held(police))!;
      expect(now.folderId, car);
      expect(now.visibility, 'restricted');
      expect(now.allowedMemberIds, [2]);
      expect(now.expiresAt, DateTime.utc(2027, 3, 1));
      expect(now.reminderDays, 14);
    });

    test('the day it runs out is taken away', () async {
      expect(
        await update(police, (d) => change(d, expiresAt: () => null)),
        isNull,
      );

      expect(onServer(police)['expires_at'], isNull);
      expect((await held(police))!.expiresAt, isNull);
    });

    test('nothing is sent where nothing changed', () async {
      expect(await update(police, (d) => d), isNull);

      expect(server.requests.where((r) => r.startsWith('PUT')), isEmpty);
      expect(refreshed, 0);
    });

    test('a folder that is gone is said and the documents are read '
        'again', () async {
      server.documentFolders.removeWhere((f) => f['id'] == car);

      expect(
        await update(police, (d) => change(d, folderId: () => car)),
        DocumentWriteFailure.folderMissing,
      );
      expect(refreshed, 1);
      expect(onServer(police)['folder_id'], insurance);
    });

    test('a document somebody else uploaded is refused and the documents '
        'are read again', () async {
      expect(
        await update(theirs, (d) => change(d, name: 'Meins')),
        DocumentWriteFailure.notOwner,
      );
      expect(onServer(theirs)['name'], 'Zeugnis');
      expect(refreshed, 1);
    });

    test('a document that is gone is taken off the device with its '
        'file', () async {
      final document = (await held(police))!;
      await files.save(document, Uint8List.fromList([1, 2, 3]));
      server.documents.removeWhere((d) => d['id'] == police);

      expect(
        await writer.update(
          document,
          change(DocumentDraft.of(document), name: 'x'),
        ),
        DocumentWriteFailure.gone,
      );
      expect(await held(police), isNull);
      expect(await files.heldIds(), isEmpty);
    });

    test('what the server does not take is said', () async {
      expect(
        await update(
          police,
          (d) => change(d, memberIds: [99], visibility: 'restricted'),
        ),
        DocumentWriteFailure.invalid,
      );
    });

    test('a right that was taken away is said and the rights are read '
        'again', () async {
      server.areaAccess['documents'] = 'read';
      expect(
        await update(police, (d) => change(d, name: 'x')),
        DocumentWriteFailure.readOnly,
      );
      server.areaAccess['documents'] = 'none';
      expect(
        await update(police, (d) => change(d, name: 'x')),
        DocumentWriteFailure.noAccess,
      );
      expect(rights, 2);
    });

    test('no connection, a server that cannot, an answer that got lost and '
        'a sign-in that ended', () async {
      server.offline = true;
      expect(
        await update(police, (d) => change(d, name: 'x')),
        DocumentWriteFailure.offline,
      );
      server.offline = false;
      server.failures.add((method: 'PUT', path: '/documents/', status: 502));
      expect(
        await update(police, (d) => change(d, name: 'x')),
        DocumentWriteFailure.temporary,
      );
      expect(refreshed, 0);

      server.unanswered.add((method: 'PUT', path: '/documents/'));
      expect(
        await update(police, (d) => change(d, name: 'x')),
        DocumentWriteFailure.unanswered,
      );
      expect(refreshed, 1);

      final document = (await held(police))!;
      server.credential = 'other';
      expect(
        await writer.update(
          document,
          change(DocumentDraft.of(document), name: 'y'),
        ),
        DocumentWriteFailure.signedOut,
      );
      expect(ended, 1);
    });
  });

  group('archiving', () {
    test('a document is put aside and brought back, and its file '
        'stays', () async {
      final document = (await held(police))!;
      await files.save(document, Uint8List.fromList([1, 2, 3]));

      expect(await writer.setArchived(document, true), isNull);

      expect(onServer(police)['status'], 'archived');
      var rows = await store.read(documentsArea);
      expect(documentsOf(rows).map((d) => d.id), isNot(contains(police)));
      expect(archivedDocumentsOf(rows).single.id, police);
      expect(await files.heldIds(), {police});

      expect(await writer.setArchived((await held(police))!, false), isNull);

      expect(onServer(police)['status'], 'active');
      rows = await store.read(documentsArea);
      expect(documentsOf(rows).map((d) => d.id), contains(police));
      expect(archivedDocumentsOf(rows), isEmpty);
      expect(refreshed, 2);
    });

    test('a "not found" that is not the server\'s own keeps the document '
        'and its file', () async {
      final document = (await held(police))!;
      await files.save(document, Uint8List.fromList([1, 2, 3]));
      server.failures.add((method: 'PATCH', path: '/documents/', status: 404));

      expect(
        await writer.setArchived(document, true),
        DocumentWriteFailure.refused,
      );
      expect(await held(police), isNotNull);
      expect(await files.heldIds(), {police});
    });

    test('somebody else\'s document stays where it is', () async {
      expect(
        await writer.setArchived((await held(theirs))!, true),
        DocumentWriteFailure.notOwner,
      );
      expect(onServer(theirs)['status'], 'active');
    });

    test('without a connection nothing changes', () async {
      server.offline = true;

      expect(
        await writer.setArchived((await held(police))!, true),
        DocumentWriteFailure.offline,
      );
      expect((await held(police))!.archived, isFalse);
    });
  });

  group('deleting', () {
    test('the document is gone from the server and the device, its file '
        'too', () async {
      final document = (await held(police))!;
      await files.save(document, Uint8List.fromList([1, 2, 3]));

      expect(await writer.delete(document), isNull);

      expect(server.documents.map((d) => d['id']), isNot(contains(police)));
      expect(await held(police), isNull);
      expect(await files.heldIds(), isEmpty);
      expect(refreshed, 1);
    });

    test('one that was deleted already says so and goes from the '
        'device', () async {
      final document = (await held(police))!;
      server.documents.removeWhere((d) => d['id'] == police);

      expect(await writer.delete(document), DocumentWriteFailure.gone);
      expect(await held(police), isNull);
    });

    test('somebody else\'s document stays', () async {
      expect(
        await writer.delete((await held(theirs))!),
        DocumentWriteFailure.notOwner,
      );
      expect(server.documents, hasLength(2));
      expect(await held(theirs), isNotNull);
    });
  });
  group('several at once', () {
    late int second;
    late int third;

    setUp(() async {
      second = server.addDocument('Scan 2');
      third = server.addDocument(
        'Scan 3',
        visibility: 'restricted',
        allowed: [2],
      );
      await pull();
    });

    Future<List<HouseholdDocument>> all(List<int> ids) async => [
      for (final id in ids) (await held(id))!,
    ];
    int puts() => server.requests.where((r) => r.startsWith('PUT')).length;

    test('all of them go into the folder, everything else stays, and the '
        'documents are read again once', () async {
      final outcome = await writer.moveAll(
        await all([police, second, third]),
        car,
      );

      expect(outcome, (done: 3, total: 3, failure: null));
      for (final id in [police, second, third]) {
        expect(onServer(id)['folder_id'], car);
        expect((await held(id))!.folderId, car);
      }
      expect(onServer(police)['description'], 'Nummer HV-99');
      expect(onServer(third)['visibility'], 'restricted');
      expect(onServer(third)['allowed_member_ids'], [2]);
      expect(refreshed, 1);
    });

    test('out of every folder, and one that lies there already is not '
        'sent', () async {
      final outcome = await writer.moveAll(await all([police, second]), null);

      expect(outcome, (done: 2, total: 2, failure: null));
      expect(onServer(police)['folder_id'], isNull);
      expect(puts(), 1);
    });

    test('one that is gone and one of somebody else are passed over', () async {
      final documents = await all([police, theirs, second]);
      server.documents.removeWhere((d) => d['id'] == police);

      final outcome = await writer.moveAll(documents, car);

      expect(outcome, (done: 1, total: 3, failure: DocumentWriteFailure.gone));
      expect(await held(police), isNull);
      expect(onServer(theirs)['folder_id'], isNull);
      expect(onServer(second)['folder_id'], car);
    });

    test('without a connection nothing is done and nothing read', () async {
      server.offline = true;

      final outcome = await writer.moveAll(await all([police, second]), car);

      expect(outcome, (
        done: 0,
        total: 2,
        failure: DocumentWriteFailure.offline,
      ));
      expect(refreshed, 0);
    });

    test('a connection that breaks on the way ends the run and tells how '
        'far it got', () async {
      final documents = await all([police, second, third]);
      server.onAnswered = (request) async {
        if (request.startsWith('PUT')) server.offline = true;
      };

      final outcome = await writer.moveAll(documents, car);

      expect(outcome, (
        done: 1,
        total: 3,
        failure: DocumentWriteFailure.offline,
      ));
      expect(onServer(second)['folder_id'], isNull);
      expect(refreshed, 1);
    });

    test('a folder that is gone ends the run at the first document', () async {
      final documents = await all([police, second, third]);
      server.documentFolders.removeWhere((f) => f['id'] == car);

      final outcome = await writer.moveAll(documents, car);

      expect(outcome, (
        done: 0,
        total: 3,
        failure: DocumentWriteFailure.folderMissing,
      ));
      expect(puts(), 1);
    });

    test('a right that was taken away ends the run and the rights are read '
        'again', () async {
      server.areaAccess['documents'] = 'read';

      final outcome = await writer.setArchivedAll(
        await all([police, second]),
        true,
      );

      expect(outcome, (
        done: 0,
        total: 2,
        failure: DocumentWriteFailure.readOnly,
      ));
      expect(rights, 1);
      expect(server.requests.where((r) => r.startsWith('PATCH')), hasLength(1));
    });

    test('they are put aside and brought back', () async {
      expect(await writer.setArchivedAll(await all([police, second]), true), (
        done: 2,
        total: 2,
        failure: null,
      ));
      expect(onServer(police)['status'], 'archived');
      expect((await held(second))!.archived, isTrue);

      expect(await writer.setArchivedAll(await all([police, second]), false), (
        done: 2,
        total: 2,
        failure: null,
      ));
      expect((await held(police))!.archived, isFalse);
      expect(refreshed, 2);
    });

    test('they are deleted with their files, and somebody else\'s '
        'stays', () async {
      final documents = await all([police, theirs, second]);
      await files.save(documents.first, Uint8List.fromList([1, 2, 3]));

      final outcome = await writer.deleteAll(documents);

      expect(outcome, (
        done: 2,
        total: 3,
        failure: DocumentWriteFailure.notOwner,
      ));
      expect(server.documents.map((d) => d['id']), [theirs, third]);
      expect(await held(police), isNull);
      expect(await held(theirs), isNotNull);
      expect(await files.heldIds(), isEmpty);
    });
  });
}
