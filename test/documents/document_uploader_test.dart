import 'dart:io';
import 'dart:ui' show Locale;

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/document_uploader.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';
import 'package:yuvomi_mobile/core/documents/folder_upload.dart';
import 'package:yuvomi_mobile/core/documents/folder_writer.dart';
import 'package:yuvomi_mobile/core/share/shared_content.dart';
import 'package:yuvomi_mobile/features/documents/documents_providers.dart'
    show uploadFailureText;
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';

/// A shared file becomes a document: what is sent, what the device keeps,
/// and what every refusal sets in motion.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late AreaStore store;
  late Directory root;
  late DocumentUploader uploader;
  var refreshed = 0;
  var rights = 0;
  var ended = 0;

  Future<File> file(String name, List<int> bytes) =>
      File('${root.path}/$name').writeAsBytes(bytes);

  Future<List<HouseholdDocument>> held() async =>
      documentsOf(await store.read(documentsArea));

  int posts() => server.requests.where((r) => r == 'POST /documents').length;

  setUp(() async {
    refreshed = rights = ended = 0;
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    root = await Directory.systemTemp.createTemp('yuvomi-upload');
    uploader = DocumentUploader(
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
      store: store,
      refresh: () async => refreshed++,
      refreshRights: () async => rights++,
      sessionEnded: () async => ended++,
    );
  });

  tearDown(() async {
    await db.close();
    await root.delete(recursive: true);
  });

  Future<UploadOutcome> upload(
    File source, {
    String name = 'Rechnung',
    String fileName = 'Rechnung-11.pdf',
    String? mime = 'application/pdf',
    String key = 'k1',
  }) => uploader.upload(
    source,
    name: name,
    fileName: fileName,
    mime: mime,
    key: key,
  );

  test('the file becomes a document the device holds at once', () async {
    final outcome = await upload(await file('a.bin', [37, 80, 68, 70]));

    expect(outcome.failure, isNull);
    final document = server.documents.single;
    // Who files it for something else learns its number.
    expect(outcome.id, document['id']);
    expect(document['name'], 'Rechnung');
    expect(document['original_name'], 'Rechnung-11.pdf');
    expect(document['mime_type'], 'application/pdf');
    expect(server.documentContents[document['id']], [37, 80, 68, 70]);
    expect((await held()).single.name, 'Rechnung');
    expect(refreshed, 1);
  });

  test('the kind of file follows the ending of its name', () {
    expect(
      uploadTypeOf('a.PDF', 'application/octet-stream'),
      'application/pdf',
    );
    expect(uploadTypeOf('foto.jpeg', null), 'image/jpeg');
    for (final (ending, kind) in [
      ('odt', 'text'),
      ('ODS', 'spreadsheet'),
      ('odp', 'presentation'),
    ]) {
      expect(
        uploadTypeOf('plan.$ending', 'application/zip'),
        'application/vnd.oasis.opendocument.$kind',
      );
    }
    expect(uploadTypeOf('liste.txt', 'text/x-whatever'), 'text/plain');
    expect(uploadTypeOf('archiv.zip', 'application/zip'), 'application/zip');
    expect(uploadTypeOf('ohne', ''), 'application/octet-stream');
  });

  test('a file over the limit of the server is not sent', () async {
    server.documentMaxSize = 3;

    final outcome = await upload(await file('a.bin', [1, 2, 3, 4]));

    expect(outcome.failure, DocumentUploadFailure.tooLarge);
    expect(outcome.maxSize, 3);
    expect(posts(), 0);
  });

  test('a kind of file the server does not take is not sent', () async {
    final outcome = await upload(
      await file('a.bin', [1]),
      fileName: 'archiv.zip',
      mime: 'application/zip',
    );

    expect(outcome.failure, DocumentUploadFailure.typeNotAllowed);
    expect(posts(), 0);
  });

  test('an empty file is not sent', () async {
    final outcome = await upload(await file('a.bin', const []));

    expect(outcome.failure, DocumentUploadFailure.empty);
    expect(posts(), 0);
  });

  test('a file that is gone from the device says so', () async {
    final outcome = await upload(File('${root.path}/none.bin'));

    expect(outcome.failure, DocumentUploadFailure.unreadable);
  });

  test('what the server refuses is told apart', () async {
    Future<DocumentUploadFailure?> refused(int status, String reason) async {
      server.refusals.add((
        method: 'POST',
        path: RegExp(r'^/documents$'),
        status: status,
        reason: reason,
      ));
      return (await upload(await file('a.bin', [1]))).failure;
    }

    // The size was checked against the server's limit before sending.
    expect(await refused(413, ''), DocumentUploadFailure.tooLargeInBetween);
    expect(
      await refused(400, 'documents_file_type_not_allowed'),
      DocumentUploadFailure.typeNotAllowed,
    );
    expect(
      await refused(400, 'documents_file_empty'),
      DocumentUploadFailure.empty,
    );
    expect(await refused(400, 'validation'), DocumentUploadFailure.invalid);
    expect(await refused(409, 'other'), DocumentUploadFailure.refused);
    expect(server.documents, isEmpty);
  });

  test('"too large" although the file fits: a reverse proxy in front of the '
      'server, and no limit of the server is named for it', () async {
    server.answers.add((
      method: 'POST',
      path: RegExp(r'^/documents$'),
      status: 413,
      body: null,
    ));

    final outcome = await upload(await file('a.bin', [1, 2, 3]));

    expect(outcome.failure, DocumentUploadFailure.tooLargeInBetween);
    expect(posts(), 1);
    expect(server.documents, isEmpty);
    final l = lookupAppLocalizations(const Locale('de'));
    expect(
      uploadFailureText(l, outcome.failure!, maxSize: outcome.maxSize),
      'Die Datei ist zu groß für den Server. Läuft Yuvomi hinter einem '
      'Reverse Proxy, muss dessen Upload-Grenze mindestens so hoch sein wie '
      'die von Yuvomi.',
    );
    // In the server's own words it is the server's limit; without words
    // it is not the server that speaks.
    expect(
      documentUploadFailureOf(
        const ApiException(
          ApiErrorKind.rejected,
          statusCode: 413,
          message: 'Request body too large (max. 5 MB per file).',
        ),
      ),
      DocumentUploadFailure.tooLarge,
    );
    expect(
      documentUploadFailureOf(
        const ApiException(ApiErrorKind.rejected, statusCode: 413),
      ),
      DocumentUploadFailure.tooLargeInBetween,
    );
  });

  test('the storage of the documents changed during the upload: nothing is '
      'filed, and it says that uploading again helps', () async {
    server.answers.add((
      method: 'POST',
      path: RegExp(r'^/documents$'),
      status: 409,
      body: {
        'error':
            'The document storage settings changed during the upload. '
            'Upload the file again.',
        'code': 409,
        'storage_code': 'DOCUMENT_STORAGE_CONFIG_CHANGED',
      },
    ));

    final outcome = await upload(await file('a.bin', [1, 2, 3]));

    expect(outcome.failure, DocumentUploadFailure.storageChanged);
    expect(server.documents, isEmpty);
    expect(
      uploadFailureText(
        lookupAppLocalizations(const Locale('de')),
        outcome.failure!,
      ),
      'Der Speicherort der Dokumente wurde gerade geändert. Bitte noch '
      'einmal hochladen.',
    );
    // The same file goes through at the second try.
    expect((await upload(await file('a.bin', [1, 2, 3]))).failure, isNull);
    expect(server.documents, hasLength(1));
  });

  test('read-only: says so and reads the rights again', () async {
    server.areaAccess['documents'] = 'read';

    final outcome = await upload(await file('a.bin', [1]));

    expect(outcome.failure, DocumentUploadFailure.readOnly);
    expect(rights, 1);
  });

  test('no access: says so and reads the rights again', () async {
    server.areaAccess['documents'] = 'none';

    final outcome = await upload(await file('a.bin', [1]));

    expect(outcome.failure, DocumentUploadFailure.noAccess);
    expect(rights, 1);
  });

  test('a sign-in the server no longer takes ends the session', () async {
    server.credential = 'another';

    final outcome = await upload(await file('a.bin', [1]));

    expect(outcome.failure, DocumentUploadFailure.signedOut);
    expect(ended, 1);
  });

  test('without a connection nothing is sent', () async {
    server.offline = true;

    final outcome = await upload(await file('a.bin', [1]));

    expect(outcome.failure, DocumentUploadFailure.offline);
    expect(await held(), isEmpty);
  });

  test('a server that cannot right now', () async {
    server.failures.add((
      method: 'POST',
      path: RegExp(r'^/documents$'),
      status: 503,
    ));

    final outcome = await upload(await file('a.bin', [1]));

    expect(outcome.failure, DocumentUploadFailure.temporary);
  });

  test('no answer, then again: the document exists once', () async {
    final source = await file('a.bin', [1, 2]);
    server.dropped.add((method: 'POST', path: RegExp(r'^/documents$')));

    expect((await upload(source)).failure, DocumentUploadFailure.unanswered);
    expect((await upload(source)).failure, isNull);
    expect((await upload(source)).failure, isNull);

    expect(server.documents, hasLength(1));
    expect(await held(), hasLength(1));
  });

  test('what the form says about the document goes along and comes back '
      'with it', () async {
    final folder = server.addDocumentFolder('Versicherungen');
    final source = await file('police.pdf', [37, 80, 68, 70]);

    final outcome = await uploader.upload(
      source,
      name: 'Police',
      fileName: 'police.pdf',
      fields: {
        'category': 'insurance',
        'visibility': 'private',
        'folder_id': folder,
        'expires_at': '2027-03-01',
        'expiry_reminder_days': 14,
      },
      key: 'k-fields',
    );

    expect(outcome.failure, isNull);
    final filed = (await held()).single;
    expect(filed.category, 'insurance');
    expect(filed.visibility, 'private');
    expect(filed.folderId, folder);
    expect(filed.expiresAt, DateTime.utc(2027, 3, 1));
    expect(filed.reminderDays, 14);
  });

  test('a folder that is gone is said and the documents are read '
      'again', () async {
    final source = await file('police.pdf', [37, 80, 68, 70]);

    final outcome = await uploader.upload(
      source,
      name: 'Police',
      fileName: 'police.pdf',
      fields: {'folder_id': 99},
      key: 'k-folder',
    );

    expect(outcome.failure, DocumentUploadFailure.folderMissing);
    expect(await held(), isEmpty);
    expect(refreshed, 1);
  });
  group('several files', () {
    Future<UploadItem> item(String name, List<int> bytes) async {
      final written = await file(name, bytes);
      return UploadItem(
        file: SharedFile(
          path: written.path,
          name: name,
          size: bytes.length,
          mime: 'application/pdf',
        ),
        name: name.split('.').first,
      );
    }

    int limits() =>
        server.requests.where((r) => r == 'GET /documents/meta/options').length;

    test('each becomes a document under its own name with what they '
        'share; the limits and the documents are read once', () async {
      final items = [
        await item('a.pdf', [1]),
        await item('b.pdf', [2]),
        await item('c.pdf', [3]),
      ];
      final sending = <String>[];

      final stopped = await uploader.uploadAll(
        items,
        fields: {'category': 'school'},
        onProgress: (item) => sending.add(item.name),
      );

      expect(stopped, isNull);
      expect(items.every((item) => item.done), isTrue);
      expect(sending, ['a', 'b', 'c']);
      expect(server.documents.map((d) => d['name']), ['a', 'b', 'c']);
      expect(server.documents.map((d) => d['category']).toSet(), {'school'});
      expect((await held()).map((d) => d.name), ['a', 'b', 'c']);
      expect(limits(), 1);
      expect(refreshed, 1);
    });

    test('one that is too large stays behind with its reason, the others '
        'go through', () async {
      server.documentMaxSize = 2;
      final items = [
        await item('a.pdf', [1]),
        await item('b.pdf', [1, 2, 3]),
        await item('c.pdf', [3]),
      ];

      expect(await uploader.uploadAll(items), isNull);

      expect(items.map((item) => item.done), [true, false, true]);
      expect(items[1].failure, DocumentUploadFailure.tooLarge);
      expect(items[1].maxSize, 2);
      expect(posts(), 2);
    });

    test('without a connection nothing is sent and every file '
        'waits', () async {
      server.offline = true;
      final items = [
        await item('a.pdf', [1]),
        await item('b.pdf', [2]),
      ];

      expect(await uploader.uploadAll(items), DocumentUploadFailure.offline);

      expect(items.any((item) => item.done || item.failure != null), isFalse);
      expect(refreshed, 0);
    });

    test('a connection that breaks on the way ends the run; the next one '
        'sends only what is left, and nothing twice', () async {
      final items = [
        await item('a.pdf', [1]),
        await item('b.pdf', [2]),
        await item('c.pdf', [3]),
      ];
      server.unanswered.add((method: 'POST', path: '/documents'));
      server.onAnswered = (request) async {
        if (request == 'POST /documents' && posts() == 2) server.offline = true;
      };

      // The first is filed, the answer to the second gets lost.
      expect(await uploader.uploadAll(items), DocumentUploadFailure.unanswered);
      expect(items.map((item) => item.done), [false, false, false]);
      server
        ..offline = false
        ..onAnswered = null;

      expect(await uploader.uploadAll(items), isNull);

      expect(items.every((item) => item.done), isTrue);
      expect(server.documents.map((d) => d['name']), ['a', 'b', 'c']);
    });

    test('what is filed is not sent again', () async {
      final items = [
        await item('a.pdf', [1]),
        await item('b.pdf', const []),
      ];

      await uploader.uploadAll(items);
      expect(items[1].failure, DocumentUploadFailure.empty);
      await uploader.uploadAll(items);

      expect(posts(), 1);
      expect(server.documents, hasLength(1));
    });

    test('with other fields a file that got no answer is sent under a new '
        'key', () async {
      final items = [
        await item('a.pdf', [1]),
      ];
      server.unanswered.add((method: 'POST', path: '/documents'));
      await uploader.uploadAll(items, fields: {'category': 'school'});
      final first = items.single.key;

      expect(
        await uploader.uploadAll(items, fields: {'category': 'taxes'}),
        isNull,
      );

      expect(items.single.key, isNot(first));
      expect(server.documents.map((d) => d['category']), ['school', 'taxes']);
    });

    test('a right that was taken away ends the run and the rights are read '
        'again', () async {
      server.areaAccess['documents'] = 'read';
      final items = [
        await item('a.pdf', [1]),
        await item('b.pdf', [2]),
      ];

      expect(await uploader.uploadAll(items), DocumentUploadFailure.readOnly);
      expect(rights, 1);
    });
  });

  group('a whole folder', () {
    // What lies in the chosen folder on the device, by its path.
    late Map<String, List<int>> device;
    late List<String> fetched;
    late List<String> copies;

    setUp(() {
      device = {};
      fetched = [];
      copies = [];
    });

    Future<({SharedFile? file, DocumentUploadFailure? failure})> fetch(
      TreeFile source,
    ) async {
      fetched.add(source.path);
      final bytes = device[source.path];
      if (bytes == null) {
        return (file: null, failure: DocumentUploadFailure.unreadable);
      }
      final written = await file('copy-${fetched.length}.bin', bytes);
      copies.add(written.path);
      return (
        file: SharedFile(
          path: written.path,
          name: source.path.split('/').last,
          size: bytes.length,
        ),
        failure: null,
      );
    }

    Future<FolderUploadPlan> plan({
      int? target,
      Set<String> done = const {},
      List<String>? paths,
    }) async {
      final rows = await store.read(documentsArea);
      return planFolderUpload(
        [
          for (final path in paths ?? device.keys)
            TreeFile(
              path: path,
              uri: 'content://tree/$path',
              size: device[path]?.length ?? 1,
            ),
        ],
        folders: [
          for (final folder in server.documentFolders)
            DocumentFolder(
              id: folder['id'] as int,
              name: folder['name'] as String,
              parentId: folder['parent_id'] as int?,
            ),
        ],
        documents: allDocumentsOf(rows),
        targetFolderId: target,
        stamp: '2026-12-02 21-30',
        done: done,
      );
    }

    Map<String, dynamic> folderNamed(String name) =>
        server.documentFolders.singleWhere((folder) => folder['name'] == name);

    Map<String, dynamic> documentNamed(String name) =>
        server.documents.singleWhere((document) => document['name'] == name);

    final folderPost = RegExp(r'^/documents/folders$');
    final documentPost = RegExp(r'^/documents$');

    test('its folders are filed first, parents before what lies in them, '
        'then its files into them, and the documents are read once', () async {
      device = {
        'Steuer/2026/beleg.pdf': [1],
        'Steuer/bescheid.pdf': [2, 2],
      };
      final steps = <String>[];

      final result = await uploader.uploadTree(
        await plan(),
        fields: {'category': 'taxes', 'folder_id': 99},
        fetch: fetch,
        onProgress: (step, total, path) => steps.add('$step/$total $path'),
      );

      expect(result.stopped, isNull);
      expect(result.cancelled, isFalse);
      expect(result.failed, isEmpty);
      expect(result.uploaded, ['Steuer/2026/beleg.pdf', 'Steuer/bescheid.pdf']);
      final top = folderNamed('Steuer');
      final year = folderNamed('2026');
      expect(top['parent_id'], isNull);
      expect(year['parent_id'], top['id']);
      expect(result.created, {'Steuer': top['id'], 'Steuer/2026': year['id']});
      expect(documentNamed('beleg')['folder_id'], year['id']);
      expect(documentNamed('beleg')['original_name'], 'beleg.pdf');
      expect(documentNamed('bescheid')['folder_id'], top['id']);
      expect(server.documents.map((document) => document['category']).toSet(), {
        'taxes',
      });
      expect(server.requests.where((request) => request.startsWith('POST')), [
        'POST /documents/folders',
        'POST /documents/folders',
        'POST /documents',
        'POST /documents',
      ]);
      expect(steps, [
        '1/4 Steuer',
        '2/4 Steuer/2026',
        '3/4 Steuer/2026/beleg.pdf',
        '4/4 Steuer/bescheid.pdf',
      ]);
      // The device holds folders and documents at once.
      final rows = await store.read(documentsArea);
      expect(documentFoldersOf(rows).map((folder) => folder.name).toSet(), {
        'Steuer',
        '2026',
      });
      expect((await held()).map((d) => d.name), ['beleg', 'bescheid']);
      expect(refreshed, 1);
      // The copies in the cache are gone.
      expect(copies, hasLength(2));
      expect(copies.any((path) => File(path).existsSync()), isFalse);
    });

    test('it goes under the folder the person chose and into folders that '
        'are there, without a folder where it goes to the top', () async {
      final insurance = server.addDocumentFolder('Versicherungen');
      final taxes = server.addDocumentFolder('Steuer', parent: insurance);
      device = {
        'Steuer/bescheid.pdf': [1],
        'Steuer/Neu/neu.pdf': [2],
      };

      final result = await uploader.uploadTree(
        await plan(target: insurance),
        fetch: fetch,
      );

      expect(result.failed, isEmpty);
      expect(result.created.keys, ['Steuer/Neu']);
      expect(folderNamed('Neu')['parent_id'], taxes);
      expect(documentNamed('bescheid')['folder_id'], taxes);
      expect(documentNamed('neu')['folder_id'], folderNamed('Neu')['id']);
    });

    test('a folder that cannot be filed is left with all that belongs '
        'into it, and the rest goes', () async {
      device = {
        'Steuer/a.pdf': [1],
        'Steuer/2026/b.pdf': [2],
        'Steuer/2026/Belege/d.pdf': [4],
        'Steuer/2027/c.pdf': [3],
      };
      final made = await plan();
      var folders = 0;
      server.onRequest = (request) async {
        // The second folder is there by now.
        if (request == 'POST /documents/folders' && ++folders == 2) {
          server.refusals.add((
            method: 'POST',
            path: folderPost,
            status: 409,
            reason: 'documents_folder_exists',
          ));
        }
      };

      final result = await uploader.uploadTree(made, fetch: fetch);

      expect(result.stopped, isNull);
      expect(result.uploaded, ['Steuer/2027/c.pdf', 'Steuer/a.pdf']);
      expect(result.failed.keys, [
        'Steuer/2026',
        'Steuer/2026/Belege',
        'Steuer/2026/b.pdf',
        'Steuer/2026/Belege/d.pdf',
      ]);
      expect(result.failed['Steuer/2026']!.folder, FolderFailureKind.nameTaken);
      expect(result.failed['Steuer/2026/Belege']!.parentFailed, isTrue);
      expect(result.failed['Steuer/2026/b.pdf']!.parentFailed, isTrue);
      expect(fetched, ['Steuer/2027/c.pdf', 'Steuer/a.pdf']);
      expect(result.created.keys, ['Steuer', 'Steuer/2027']);
    });

    test('a file that does not go stays with its reason, and the next one '
        'is tried', () async {
      device = {
        'Steuer/gross.pdf': List.filled(40, 1),
        'Steuer/gut.pdf': [1],
      };
      final made = await plan(
        paths: ['Steuer/gross.pdf', 'Steuer/fort.pdf', 'Steuer/gut.pdf'],
      );
      server.refusals.add((
        method: 'POST',
        path: documentPost,
        status: 400,
        reason: 'documents_file_type_not_allowed',
      ));

      final result = await uploader.uploadTree(
        made,
        fetch: fetch,
        limits: const DocumentLimits(maxSize: 30, types: {'application/pdf'}),
      );

      expect(result.stopped, isNull);
      // Too large is seen on the device; the first that is sent is refused.
      expect(
        result.failed['Steuer/gross.pdf']!.file,
        DocumentUploadFailure.tooLarge,
      );
      expect(result.failed['Steuer/gross.pdf']!.maxSize, 30);
      expect(
        result.failed['Steuer/fort.pdf']!.file,
        DocumentUploadFailure.unreadable,
      );
      expect(
        result.failed['Steuer/gut.pdf']!.file,
        DocumentUploadFailure.typeNotAllowed,
      );
      expect(result.uploaded, isEmpty);
      expect(posts(), 1);
      expect(copies.any((path) => File(path).existsSync()), isFalse);
    });

    test('without a connection nothing is sent and nothing read', () async {
      device = {
        'Steuer/a.pdf': [1],
      };
      final made = await plan();
      server.offline = true;

      final result = await uploader.uploadTree(made, fetch: fetch);

      expect(result.stopped, DocumentUploadFailure.offline);
      expect(result.uploaded, isEmpty);
      expect(result.created, isEmpty);
      expect(fetched, isEmpty);
      expect(refreshed, 0);
    });

    test('the connection breaks half way: what is filed stays, and the '
        'plan that follows sends the rest once', () async {
      device = {
        'Steuer/a.pdf': [1],
        'Steuer/b.pdf': [2],
        'Steuer/c.pdf': [3],
      };
      server.onRequest = (request) async {
        // The first one still arrives; after it the connection is gone.
        if (request == 'POST /documents') server.offline = true;
      };

      final first = await uploader.uploadTree(await plan(), fetch: fetch);

      expect(first.stopped, DocumentUploadFailure.offline);
      expect(first.uploaded, ['Steuer/a.pdf']);
      expect(first.created.keys, ['Steuer']);
      expect(refreshed, 1);
      expect(copies.any((path) => File(path).existsSync()), isFalse);

      server
        ..offline = false
        ..onRequest = null;
      final next = await plan(done: first.uploaded.toSet());
      expect(next.creates, isEmpty);
      expect(next.uploads.map((file) => file.path), [
        'Steuer/b.pdf',
        'Steuer/c.pdf',
      ]);
      final second = await uploader.uploadTree(next, fetch: fetch);

      expect(second.stopped, isNull);
      expect(server.documents.map((d) => d['name']), ['a', 'b', 'c']);
      expect(server.documentFolders, hasLength(1));
    });

    test('the folder it was to go into is gone: the run ends and asks for '
        'a new plan', () async {
      device = {
        'Steuer/a.pdf': [1],
      };
      final gone = server.addDocumentFolder('Fort');
      final made = await plan(target: gone);
      server.documentFolders.clear();

      final result = await uploader.uploadTree(made, fetch: fetch);

      expect(result.stopped, DocumentUploadFailure.folderMissing);
      expect(result.replan, isTrue);
      expect(result.uploaded, isEmpty);
      expect(refreshed, 1);
    });

    test(
      'a folder of the plan is gone when its file arrives: the same',
      () async {
        final taxes = server.addDocumentFolder('Steuer');
        device = {
          'Steuer/a.pdf': [1],
          'Steuer/b.pdf': [2],
        };
        final made = await plan();
        expect(made.folders.single.id, taxes);
        server.documentFolders.clear();

        final result = await uploader.uploadTree(made, fetch: fetch);

        expect(result.stopped, DocumentUploadFailure.folderMissing);
        expect(result.replan, isTrue);
        expect(posts(), 1);
        expect(copies.any((path) => File(path).existsSync()), isFalse);
      },
    );

    test('a throttled step waits as long as the server says and is sent '
        'again', () async {
      device = {
        'Steuer/a.pdf': [1],
      };
      final made = await plan();
      server
        ..retryAfter = 26
        ..failures.add((method: 'POST', path: folderPost, status: 429))
        ..failures.add((method: 'POST', path: documentPost, status: 429));
      final waits = <Duration>[];

      final result = await uploader.uploadTree(
        made,
        fetch: fetch,
        wait: (delay, cancelled) async {
          waits.add(delay);
          return true;
        },
      );

      expect(result.stopped, isNull);
      expect(result.uploaded, ['Steuer/a.pdf']);
      expect(waits, [const Duration(seconds: 26), const Duration(seconds: 26)]);
      expect(server.documentFolders, hasLength(1));
      expect(server.documents, hasLength(1));
    });

    test(
      'throttled again and again the run ends after the third wait',
      () async {
        device = {
          'Steuer/a.pdf': [1],
        };
        final made = await plan();
        for (var i = 0; i < 4; i++) {
          server.failures.add((method: 'POST', path: folderPost, status: 429));
        }
        final waits = <Duration>[];

        final result = await uploader.uploadTree(
          made,
          fetch: fetch,
          wait: (delay, cancelled) async {
            waits.add(delay);
            return true;
          },
        );

        expect(result.stopped, DocumentUploadFailure.temporary);
        expect(waits, const [
          Duration(seconds: 1),
          Duration(seconds: 2),
          Duration(seconds: 4),
        ]);
        expect(server.documentFolders, isEmpty);
        expect(fetched, isEmpty);
      },
    );

    test('the wait is a minute at most and grows where the server says '
        'nothing', () {
      expect(
        treeRetryDelay(const Duration(seconds: 90), 0),
        const Duration(minutes: 1),
      );
      expect(
        treeRetryDelay(const Duration(seconds: 3), 2),
        const Duration(seconds: 3),
      );
      expect(treeRetryDelay(null, 6), const Duration(seconds: 10));
    });

    test('ended by the person it stops before the next step, and keeps '
        'what is filed', () async {
      device = {
        'Steuer/a.pdf': [1],
        'Steuer/b.pdf': [2],
      };
      var stop = false;

      final result = await uploader.uploadTree(
        await plan(),
        fetch: fetch,
        onProgress: (step, total, path) => stop = step == 2,
        cancelled: () => stop,
      );

      expect(result.cancelled, isTrue);
      expect(result.stopped, isNull);
      expect(result.uploaded, ['Steuer/a.pdf']);
      expect(server.documents, hasLength(1));
      expect(refreshed, 1);
    });

    test('ended while it waits for the server nothing more is sent', () async {
      device = {
        'Steuer/a.pdf': [1],
      };
      final made = await plan();
      server.failures.add((method: 'POST', path: documentPost, status: 429));

      final result = await uploader.uploadTree(
        made,
        fetch: fetch,
        wait: (delay, cancelled) async => false,
      );

      expect(result.cancelled, isTrue);
      expect(result.uploaded, isEmpty);
      expect(result.created.keys, ['Steuer']);
      expect(posts(), 1);
      expect(copies.any((path) => File(path).existsSync()), isFalse);
    });

    test('rights that are gone end the run and are read again', () async {
      device = {
        'Steuer/a.pdf': [1],
      };
      final made = await plan();
      server.refusals.add((
        method: 'POST',
        path: folderPost,
        status: 403,
        reason: 'module_read_only',
      ));

      final result = await uploader.uploadTree(made, fetch: fetch);

      expect(result.stopped, DocumentUploadFailure.readOnly);
      expect(rights, 1);
      expect(fetched, isEmpty);
    });
  });
}
