import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/document_files.dart';
import 'package:yuvomi_mobile/core/documents/document_opener.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';

import '../support/fake_server.dart';

/// Keeping files of documents on the device, getting them from the server,
/// and what every refusal sets in motion.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late AreaStore store;
  late Directory root;
  late DocumentFiles files;
  late DocumentOpener opener;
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
    final answer = await api().get('/documents') as Map;
    await store.replace(documentsArea, [
      for (final row in answer['data'] as List)
        documentRow(row as Map<String, dynamic>),
    ], idOf: documentRowId);
  }

  Future<HouseholdDocument?> held(int id) async {
    for (final document in documentsOf(await store.read(documentsArea))) {
      if (document.id == id) return document;
    }
    return null;
  }

  int downloads() =>
      server.requests.where((r) => r.endsWith('/download')).length;

  late int police;
  late int pass;

  setUp(() async {
    refreshed = rights = ended = 0;
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    root = await Directory.systemTemp.createTemp('yuvomi-documents');
    files = DocumentFiles(() async => Directory('${root.path}/documents'));
    opener = DocumentOpener(
      api: api(),
      files: files,
      store: store,
      refresh: () async => refreshed++,
      refreshRights: () async => rights++,
      sessionEnded: () async => ended++,
    );
    police = server.addDocument(
      'Police',
      file: 'Haftpflicht Überblick 2026.pdf',
      content: [37, 80, 68, 70, 45, 0, 255],
    );
    pass = server.addDocument(
      'Impfpass',
      file: '../impf/pass.png',
      mime: 'image/png',
      content: [137, 80, 78, 71],
    );
    await pull();
  });

  tearDown(() async {
    await db.close();
    await root.delete(recursive: true);
  });

  group('files', () {
    test('a file is kept under the name it was uploaded with and found '
        'again', () async {
      final document = (await held(police))!;

      final saved = await files.save(document, Uint8List.fromList([1, 2, 3]));

      expect(saved.path, endsWith('/$police/Haftpflicht Überblick 2026.pdf'));
      expect((await files.held(document))!.readAsBytesSync(), [1, 2, 3]);
      expect(await files.heldIds(), {police});
      expect(await files.held((await held(pass))!), isNull);
    });

    test('a name cannot lead out of the directory of its '
        'document', () async {
      final saved = await files.save(
        (await held(pass))!,
        Uint8List.fromList([1]),
      );

      expect(saved.parent.path, endsWith('/documents/$pass'));
    });

    test('a half-written file does not count as held', () async {
      final document = (await held(police))!;
      final directory = Directory('${root.path}/documents/$police');
      await directory.create(recursive: true);
      await File('${directory.path}/x.pdf.part').writeAsBytes([1]);

      expect(await files.held(document), isNull);
      expect(await files.heldIds(), isEmpty);
    });

    test('one file is removed, all but some, or all', () async {
      await files.save((await held(police))!, Uint8List.fromList([1]));
      await files.save((await held(pass))!, Uint8List.fromList([2]));

      await files.keepOnly({police, 99});
      expect(await files.heldIds(), {police});

      await files.save((await held(pass))!, Uint8List.fromList([2]));
      await files.remove(police);
      expect(await files.heldIds(), {pass});

      await files.clear();
      expect(await files.heldIds(), isEmpty);
    });

    test('nothing is held where nothing was ever kept', () async {
      expect(await files.heldIds(), isEmpty);
      await files.clear();
      await files.remove(1);
    });
  });

  group('getting a file', () {
    test('loads it from the server and keeps it', () async {
      final fetched = await opener.fetch((await held(police))!);

      expect(fetched.failure, isNull);
      expect(fetched.file!.readAsBytesSync(), [37, 80, 68, 70, 45, 0, 255]);
      expect(await files.heldIds(), {police});
    });

    test('a second time takes it from the device, also without a '
        'connection', () async {
      final document = (await held(police))!;
      await opener.fetch(document);
      server.offline = true;

      final fetched = await opener.fetch(document);

      expect(fetched.file!.readAsBytesSync(), hasLength(7));
      expect(downloads(), 1);
    });

    test('without a connection there is none, and nothing is '
        'kept', () async {
      server.offline = true;

      final fetched = await opener.fetch((await held(police))!);

      expect(fetched.file, isNull);
      expect(fetched.failure, DocumentFailure.offline);
      expect(await files.heldIds(), isEmpty);
    });

    test('a document that is deleted leaves the device with its '
        'file', () async {
      final document = (await held(police))!;
      server.documents.removeWhere((d) => d['id'] == police);

      final fetched = await opener.fetch(document);

      expect(fetched.failure, DocumentFailure.gone);
      expect(await held(police), isNull);
      expect(await held(pass), isNotNull);
      expect(refreshed, 1);
    });

    test('a document whose DMS was disconnected stays, unlike one that is '
        'deleted', () async {
      server.documents.firstWhere((d) => d['id'] == police)
        ..['storage_backend'] = 'dms'
        ..['dms_account_id'] = 7;
      // Disconnected since the device read it last.
      await pull();
      final document = (await held(police))!;
      server.documents.firstWhere((d) => d['id'] == police)['dms_account_id'] =
          null;

      expect((await opener.preview(document)).failure, DocumentFailure.dmsGone);
      expect((await opener.bytes(document)).failure, DocumentFailure.dmsGone);
      expect((await opener.fetch(document)).failure, DocumentFailure.dmsGone);
      expect(await held(police), isNotNull);
      // Read anew each time: the page then says so by itself.
      expect(refreshed, 3);

      server.documents.removeWhere((d) => d['id'] == police);
      expect((await opener.fetch(document)).failure, DocumentFailure.gone);
      expect(await held(police), isNull);
    });

    test('a right that was taken away: the rights are read again', () async {
      server.areaAccess['documents'] = 'none';

      final fetched = await opener.fetch((await held(police))!);

      expect(fetched.failure, DocumentFailure.noAccess);
      expect(rights, 1);
      expect(await held(police), isNotNull);
    });

    test('a server that cannot get the file from its storage says '
        'so', () async {
      server.refusals.add((
        method: 'GET',
        path: '/documents/',
        status: 502,
        reason: 'documents_storage_failed',
      ));

      final fetched = await opener.fetch((await held(police))!);

      expect(fetched.failure, DocumentFailure.storageDown);
    });

    test('an error of the server changes nothing', () async {
      server.failures.add((method: 'GET', path: '/documents/', status: 503));

      final fetched = await opener.fetch((await held(police))!);

      expect(fetched.failure, DocumentFailure.temporary);
      expect(refreshed, 0);
    });

    test('a sign-in that ended is passed on', () async {
      server.credential = 'other';

      final fetched = await opener.fetch((await held(police))!);

      expect(fetched.failure, DocumentFailure.signedOut);
      expect(ended, 1);
    });

    test('a device that cannot keep the file says so', () async {
      final blocked = DocumentOpener(
        api: api(),
        // A file where the directory should be.
        files: DocumentFiles(() async {
          final file = File('${root.path}/blocked');
          await file.writeAsBytes([1]);
          return Directory('${file.path}/documents');
        }),
        store: store,
        refresh: () async {},
        refreshRights: () async {},
        sessionEnded: () async {},
      );

      final fetched = await blocked.fetch((await held(police))!);

      expect(fetched.failure, DocumentFailure.noSpace);
    });
  });
}
