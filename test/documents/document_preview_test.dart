import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/document_files.dart';
import 'package:yuvomi_mobile/core/documents/document_opener.dart';
import 'package:yuvomi_mobile/core/documents/document_preview.dart';
import 'package:yuvomi_mobile/core/documents/document_thumbs.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';
import 'package:yuvomi_mobile/core/documents/pdf_pages.dart';

import '../support/fake_server.dart';

/// Draws nothing: says which file it was asked for, and whether the file
/// lay there at that moment.
class _Pages implements PdfPages {
  final asked = <({String path, int page, int width, bool there})>[];
  var unreadable = false;

  @override
  Future<PdfPage?> render(String path, int page, int width) async {
    asked.add((
      path: path,
      page: page,
      width: width,
      there: File(path).existsSync(),
    ));
    if (unreadable) return null;
    return PdfPage(
      png: Uint8List.fromList([9, 9, page]),
      pages: 3,
      width: width,
      height: width * 2,
    );
  }
}

/// Looking at documents without handing them to another app: which files
/// the app shows, how it reads them, and their thumbnails.
void main() {
  group('which files', () {
    HouseholdDocument doc({
      String? mime = 'image/jpeg',
      int? size = 2000,
      String backend = 'local',
      DmsLink dms = DmsLink.none,
      String? provider,
      DateTime? updated,
    }) => HouseholdDocument(
      id: 7,
      name: 'Zeugnis',
      originalName: 'zeugnis.jpg',
      mimeType: mime,
      fileSize: size,
      backend: backend,
      dms: dms,
      dmsProvider: provider,
      updatedAt: updated,
    );

    test('the six types the server hands out for looking at', () {
      expect(previewKindOf('application/pdf'), PreviewKind.pdf);
      expect(previewKindOf('image/png'), PreviewKind.image);
      expect(previewKindOf('image/jpeg'), PreviewKind.image);
      expect(previewKindOf('image/webp'), PreviewKind.image);
      expect(previewKindOf('text/plain'), PreviewKind.text);
      expect(previewKindOf('text/csv'), PreviewKind.text);
      // Parameters and case do not count.
      expect(previewKindOf('Text/Plain; charset=utf-8'), PreviewKind.text);
      expect(previewKindOf('image/gif'), isNull);
      expect(previewKindOf('image/svg+xml'), isNull);
      expect(previewKindOf('text/html'), isNull);
      expect(
        previewKindOf(
          'application/vnd.openxmlformats-officedocument'
          '.wordprocessingml.document',
        ),
        isNull,
      );
      expect(previewKindOf(null), isNull);
    });

    test('the preview loads by itself up to ten megabytes, and for what '
        'lies on the device', () {
      expect(previewLoadsItself(doc(size: 1), held: false), isTrue);
      expect(
        previewLoadsItself(doc(size: previewMaxBytes), held: false),
        isTrue,
      );
      expect(
        previewLoadsItself(doc(size: previewMaxBytes + 1), held: false),
        isFalse,
      );
      // The server keeps no size for what is linked from a DMS.
      expect(previewLoadsItself(doc(size: 0), held: false), isFalse);
      expect(previewLoadsItself(doc(size: null), held: false), isFalse);
      expect(
        previewLoadsItself(doc(size: previewMaxBytes * 3), held: true),
        isTrue,
      );
    });

    test('a thumbnail is for pictures and PDFs the server keeps itself, '
        'with a known size up to ten megabytes', () {
      expect(thumbKindOf(doc()), PreviewKind.image);
      expect(thumbKindOf(doc(mime: 'application/pdf')), PreviewKind.pdf);
      expect(thumbKindOf(doc(mime: 'text/plain')), isNull);
      expect(thumbKindOf(doc(mime: 'application/zip')), isNull);
      expect(thumbKindOf(doc(size: previewMaxBytes)), PreviewKind.image);
      expect(thumbKindOf(doc(size: previewMaxBytes + 1)), isNull);
      expect(thumbKindOf(doc(size: 0)), isNull);
      expect(thumbKindOf(doc(size: null)), isNull);
      // A third party's storage is not asked for every card.
      expect(thumbKindOf(doc(backend: 'webdav')), isNull);
      expect(thumbKindOf(doc(backend: 'gdrive')), isNull);
      expect(thumbKindOf(doc(backend: 'dms')), isNull);
      expect(hasThumb(doc()), isTrue);
      expect(hasThumb(doc(mime: 'text/plain')), isFalse);
    });

    test('of the DMS only Paperless has thumbnails', () {
      HouseholdDocument linked(String? provider, [DmsLink? link]) => doc(
        backend: 'dms',
        size: 0,
        dms: link ?? DmsLink.linked,
        provider: provider,
      );
      expect(hasDmsThumb(linked('paperless')), isTrue);
      expect(hasThumb(linked('paperless')), isTrue);
      expect(hasDmsThumb(linked('papra')), isFalse);
      expect(hasThumb(linked('papra')), isFalse);
      expect(hasDmsThumb(linked(null)), isFalse);
      // The account is gone: the file is out of reach.
      expect(hasDmsThumb(linked('paperless', DmsLink.accountGone)), isFalse);
      expect(hasDmsThumb(doc()), isFalse);
    });

    test('a Google Drive has thumbnails of pictures and PDFs, of any '
        'size', () {
      HouseholdDocument kept(String mime) =>
          doc(backend: 'google_drive', mime: mime, size: previewMaxBytes * 2);
      for (final mime in ['image/png', 'image/webp', 'application/pdf']) {
        expect(hasServerThumb(kept(mime)), isTrue);
        expect(hasThumb(kept(mime)), isTrue);
        // The file itself is not fetched for it.
        expect(thumbKindOf(kept(mime)), isNull);
      }
      expect(hasThumb(kept('text/plain')), isFalse);
      expect(hasThumb(kept('application/zip')), isFalse);
      expect(hasServerThumb(doc()), isFalse);
      expect(hasServerThumb(doc(backend: 'webdav')), isFalse);
    });

    test('a replaced file is another one to the thumbnails', () {
      final before = doc(updated: DateTime.utc(2026, 12, 1));
      final after = doc(updated: DateTime.utc(2026, 12, 20));
      expect(thumbKeyOf(before), isNot(thumbKeyOf(after)));
      expect(thumbKeyOf(before), thumbKeyOf(doc(updated: before.updatedAt)));
      expect(thumbKeyOf(doc()), '7:');
    });

    test('a row says where its file is kept', () {
      Map<String, dynamic> row(Map<String, dynamic> more) => {
        'id': 1,
        'name': 'A',
        'original_name': 'a.pdf',
        ...more,
      };
      final local = HouseholdDocument.fromRow(
        row({'storage_backend': 'local', 'storage_provider': 'local'}),
      )!;
      expect(local.backend, 'local');
      expect(local.dmsProvider, isNull);
      final paperless = HouseholdDocument.fromRow(
        row({
          'storage_backend': 'dms',
          'dms_account_id': 3,
          'dms_provider': 'paperless',
        }),
      )!;
      expect(paperless.backend, 'dms');
      expect(paperless.dmsProvider, 'paperless');
      expect(hasDmsThumb(paperless), isTrue);
      expect(
        HouseholdDocument.fromRow(row({'storage_backend': 'webdav'}))!.backend,
        'webdav',
      );
      // Rows of an older server name only the provider.
      expect(
        HouseholdDocument.fromRow(row({'storage_provider': 'external'}))!
            .backend,
        'dms',
      );
      expect(HouseholdDocument.fromRow(row({}))!.backend, 'local');
    });
  });

  group('reading', () {
    late FakeServer server;
    late AppDatabase db;
    late AreaStore store;
    late Directory root;
    late DocumentFiles files;
    late DocumentOpener opener;
    late _Pages pages;
    late PreviewFiles parked;
    var refreshed = 0;
    var rights = 0;
    var ended = 0;

    late int photo;
    late int pdf;
    late int word;
    late int note;
    late int scan;

    ApiClient api() => ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );

    Future<void> pull() async {
      final answer = await api().get('/documents') as Map;
      await store.replace(documentsArea, [
        for (final row in answer['data'] as List)
          documentRow(row as Map<String, dynamic>),
      ], idOf: documentRowId);
    }

    Future<HouseholdDocument> document(int id) async =>
        documentsOf(await store.read(documentsArea))
            .firstWhere((d) => d.id == id);

    int calls(String route) =>
        server.requests.where((r) => r.endsWith('/$route')).length;

    List<File> parkedNow() {
      final folder = Directory('${root.path}/cache/preview');
      return folder.existsSync()
          ? folder.listSync().whereType<File>().toList()
          : const [];
    }

    setUp(() async {
      refreshed = rights = ended = 0;
      server = FakeServer();
      db = AppDatabase(NativeDatabase.memory());
      store = AreaStore(db);
      root = await Directory.systemTemp.createTemp('yuvomi-preview');
      files = DocumentFiles(() async => Directory('${root.path}/documents'));
      pages = _Pages();
      parked = PreviewFiles(cache: () async => Directory('${root.path}/cache'));
      opener = DocumentOpener(
        api: api(),
        files: files,
        store: store,
        refresh: () async => refreshed++,
        refreshRights: () async => rights++,
        sessionEnded: () async => ended++,
      );
      photo = server.addDocument(
        'Foto',
        file: 'foto.jpg',
        mime: 'image/jpeg',
        content: [255, 216, 255, 1, 2],
      );
      pdf = server.addDocument(
        'Police',
        file: 'police.pdf',
        content: [37, 80, 68, 70, 45],
      );
      word = server.addDocument(
        'Brief',
        file: 'brief.docx',
        mime:
            'application/vnd.openxmlformats-officedocument'
            '.wordprocessingml.document',
        content: [80, 75, 3, 4],
      );
      note = server.addDocument(
        'Notiz',
        file: 'notiz.txt',
        mime: 'text/plain',
        content: [72, 105],
      );
      scan = server.addDocument('Scan', file: 'scan.pdf');
      server.documents.firstWhere((d) => d['id'] == scan)
        ..['storage_backend'] = 'dms'
        ..['storage_provider'] = 'dms'
        ..['dms_account_id'] = 1
        ..['dms_provider'] = 'paperless'
        ..['file_size'] = 0;
      server.documentThumbnails[scan] = [82, 73, 70, 70];
      await pull();
    });

    tearDown(() async {
      await db.close();
      await root.delete(recursive: true);
    });

    group('for looking at', () {
      test('comes from the preview of the server and is kept '
          'nowhere', () async {
        final got = await opener.preview(await document(photo));

        expect(got.failure, isNull);
        expect(got.bytes, [255, 216, 255, 1, 2]);
        expect(got.file, isNull);
        expect(calls('preview'), 1);
        expect(calls('download'), 0);
        expect(await files.heldIds(), isEmpty);
      });

      test('comes from the device where the file lies there, also '
          'without a connection', () async {
        final held = await document(pdf);
        await opener.fetch(held);
        server.requests.clear();
        server.offline = true;

        final got = await opener.preview(held);

        expect(got.bytes, [37, 80, 68, 70, 45]);
        expect(got.file!.path, endsWith('/$pdf/police.pdf'));
        expect(server.requests, isEmpty);
      });

      test('a type the server does not hand out is refused', () async {
        final got = await opener.preview(await document(word));

        expect(got.bytes, isNull);
        expect(got.failure, DocumentFailure.refused);
      });

      test('says when the connection is missing', () async {
        server.offline = true;

        final got = await opener.preview(await document(photo));

        expect(got.bytes, isNull);
        expect(got.failure, DocumentFailure.offline);
      });

      test('a document that is gone leaves the device', () async {
        final gone = await document(photo);
        server.documents.removeWhere((d) => d['id'] == photo);

        final got = await opener.preview(gone);

        expect(got.failure, DocumentFailure.gone);
        expect(
          documentsOf(await store.read(documentsArea)).map((d) => d.id),
          isNot(contains(photo)),
        );
        await Future<void>.delayed(Duration.zero);
        expect(refreshed, 1);
      });
    });

    group('for handing on', () {
      test('comes from the download and is not kept', () async {
        final got = await opener.bytes(await document(word));

        expect(got.failure, isNull);
        expect(got.bytes, [80, 75, 3, 4]);
        expect(calls('download'), 1);
        expect(calls('preview'), 0);
        expect(await files.heldIds(), isEmpty);
      });

      test('takes the file of the device where it lies there', () async {
        final held = await document(note);
        await opener.fetch(held);
        server.requests.clear();

        final got = await opener.bytes(held);

        expect(got.bytes, [72, 105]);
        expect(server.requests, isEmpty);
      });

      test('says when the connection is missing', () async {
        server.offline = true;

        final got = await opener.bytes(await document(word));

        expect(got.failure, DocumentFailure.offline);
        expect(ended, 0);
        expect(rights, 0);
      });
    });

    group('the thumbnail of a DMS', () {
      test('is what the server passes on', () async {
        final got = await opener.thumbnail(await document(scan));

        expect(got.bytes, [82, 73, 70, 70]);
        expect(got.offline, isFalse);
      });

      test('is none where the server has none, for good', () async {
        final got = await opener.thumbnail(await document(pdf));

        expect(got.bytes, isNull);
        expect(got.offline, isFalse);
      });

      test('is none for now without a connection', () async {
        server.offline = true;

        final got = await opener.thumbnail(await document(scan));

        expect(got.bytes, isNull);
        expect(got.offline, isTrue);
      });
    });

    group('parked files', () {
      test('lie in a folder of their own and go when done with', () async {
        final first = await parked.park(Uint8List.fromList([1, 2]));
        final second = await parked.park(Uint8List.fromList([3]));

        expect(first.path, startsWith('${root.path}/cache/preview/'));
        expect(first.path, isNot(second.path));
        expect(first.readAsBytesSync(), [1, 2]);

        await parked.drop(first);
        expect(first.existsSync(), isFalse);
        expect(second.existsSync(), isTrue);
        // Gone already: nothing to say.
        await parked.drop(first);
      });

      test('what an earlier run left is cleared at the first use', () async {
        final left = File('${root.path}/cache/preview/old.pdf');
        await left.create(recursive: true);

        await parked.park(Uint8List.fromList([1]));

        expect(left.existsSync(), isFalse);
        expect(parkedNow(), hasLength(1));
      });
    });

    group('thumbnails', () {
      final shrunk = <({List<int> bytes, int width})>[];

      DocumentThumbs thumbs({
        ShrinkImage? shrink,
        int capacity = 120,
        int atOnce = 2,
      }) => DocumentThumbs(
        opener: opener,
        pdf: pages,
        files: parked,
        capacity: capacity,
        atOnce: atOnce,
        shrink:
            shrink ??
            (bytes, width) async {
              shrunk.add((bytes: bytes, width: width));
              return Uint8List.fromList([1, ...bytes]);
            },
      );

      setUp(shrunk.clear);

      test('a picture is loaded once, made small and kept', () async {
        final all = thumbs();
        final document_ = await document(photo);
        expect(all.knows(document_), isFalse);

        final thumb = await all.load(document_);

        expect(thumb, [1, 255, 216, 255, 1, 2]);
        expect(shrunk.single.width, thumbWidth);
        expect(all.knows(document_), isTrue);
        expect(all.peek(document_), thumb);
        expect(await all.load(document_), thumb);
        expect(calls('preview'), 1);
        expect(await files.heldIds(), isEmpty);
      });

      test('from a Google Drive it is the one the server passes on; where '
          'there is none, that stands', () async {
        for (final d in server.documents) {
          if (d['id'] == photo || d['id'] == pdf) {
            d['storage_backend'] = 'google_drive';
            d['storage_provider'] = 'external';
          }
        }
        server.documentThumbnails[photo] = [1, 2];
        await pull();
        final all = thumbs();

        expect(await all.load(await document(photo)), [1, 1, 2]);
        final none = await document(pdf);
        expect(await all.load(none), isNull);
        expect(all.knows(none), isTrue);
        expect(calls('thumbnail'), 2);
        expect(calls('preview'), 0);
      });

      test('an older server has none of a Google Drive', () async {
        server.version = '2.95.0';
        server.documents.firstWhere((d) => d['id'] == photo)
          ..['storage_backend'] = 'google_drive'
          ..['storage_provider'] = 'external';
        server.documentThumbnails[photo] = [1, 2];
        await pull();
        final all = thumbs();
        final document_ = await document(photo);
        expect(await all.load(document_), isNull);
        expect(all.knows(document_), isTrue);
      });

      test('who asks twice at once gets one answer', () async {
        final all = thumbs();
        final document_ = await document(photo);

        final both = await Future.wait([
          all.load(document_),
          all.load(document_),
        ]);

        expect(both[0], both[1]);
        expect(calls('preview'), 1);
      });

      test('of a PDF it is the first page; the file lies on the device '
          'only while it is drawn', () async {
        final all = thumbs();

        final thumb = await all.load(await document(pdf));

        expect(thumb, [9, 9, 0]);
        expect(pages.asked.single.page, 0);
        expect(pages.asked.single.width, thumbWidth);
        expect(pages.asked.single.there, isTrue);
        expect(
          pages.asked.single.path,
          startsWith('${root.path}/cache/preview/'),
        );
        expect(parkedNow(), isEmpty);
        expect(shrunk, isEmpty);
      });

      test('a PDF on the device is drawn from where it lies', () async {
        final held = await document(pdf);
        final file = (await opener.fetch(held)).file!;
        server.requests.clear();

        await thumbs().load(held);

        expect(pages.asked.single.path, file.path);
        expect(file.existsSync(), isTrue);
        expect(server.requests, isEmpty);
      });

      test('a PDF that cannot be read has none, and that stands', () async {
        pages.unreadable = true;
        final all = thumbs();
        final document_ = await document(pdf);

        expect(await all.load(document_), isNull);
        expect(all.knows(document_), isTrue);
        expect(parkedNow(), isEmpty);
        await all.load(document_);
        expect(calls('preview'), 1);
      });

      test('a document from Paperless gets the one of its DMS', () async {
        final thumb = await thumbs().load(await document(scan));

        expect(thumb, [1, 82, 73, 70, 70]);
        expect(calls('thumbnail'), 1);
        expect(calls('preview'), 0);
      });

      test('what has no thumbnail is not asked for', () async {
        final all = thumbs();

        expect(await all.load(await document(word)), isNull);
        expect(await all.load(await document(note)), isNull);
        expect(
          server.requests.where((r) => !r.endsWith('/documents')),
          isEmpty,
        );
        expect(all.knows(await document(word)), isTrue);
      });

      test('what failed for want of a connection is tried again', () async {
        final all = thumbs();
        final document_ = await document(photo);
        final scanned = await document(scan);
        server.offline = true;

        expect(await all.load(document_), isNull);
        expect(await all.load(scanned), isNull);
        expect(all.knows(document_), isFalse);
        expect(all.knows(scanned), isFalse);

        server.offline = false;
        expect(await all.load(document_), isNotNull);
        expect(await all.load(scanned), isNotNull);
      });

      test('a replaced file gets a new thumbnail', () async {
        final all = thumbs();
        await all.load(await document(photo));
        server.documents.firstWhere((d) => d['id'] == photo)['updated_at'] =
            '2026-12-20T10:00:00Z';
        server.documentContents[photo] = [255, 216, 7];
        await pull();

        final thumb = await all.load(await document(photo));

        expect(thumb, [1, 255, 216, 7]);
        expect(calls('preview'), 2);
      });

      test('two are made at a time, the rest wait their turn', () async {
        final gates = <Completer<void>>[];
        var running = 0;
        var most = 0;
        final all = thumbs(
          shrink: (bytes, width) async {
            running++;
            most = running > most ? running : most;
            final gate = Completer<void>();
            gates.add(gate);
            await gate.future;
            running--;
            return bytes;
          },
        );
        final ids = [
          photo,
          for (var i = 0; i < 4; i++)
            server.addDocument(
              'Foto $i',
              file: 'f$i.png',
              mime: 'image/png',
              content: [137, 80, i],
            ),
        ];
        await pull();

        final loads = [for (final id in ids) all.load(await document(id))];
        await pumpEventQueue();
        expect(gates, hasLength(2));
        expect(calls('preview'), 2);

        while (gates.any((g) => !g.isCompleted)) {
          gates.firstWhere((g) => !g.isCompleted).complete();
          await pumpEventQueue();
        }
        await Future.wait(loads);

        expect(most, 2);
        expect(calls('preview'), 5);
      });

      test('what nobody waits for any more is not made', () async {
        final gate = Completer<void>();
        final all = thumbs(
          atOnce: 1,
          shrink: (bytes, width) async {
            await gate.future;
            return bytes;
          },
        );
        final extra = server.addDocument(
          'Karte',
          file: 'karte.png',
          mime: 'image/png',
          content: [137, 80],
        );
        await pull();
        final first = await document(photo);
        final second = await document(extra);

        final running = all.load(first);
        final waiting = all.load(second);
        await pumpEventQueue();
        // The card of the second scrolled away before its turn.
        all.release(second);
        gate.complete();

        expect(await running, isNotNull);
        expect(await waiting, isNull);
        expect(calls('preview'), 1);
        // Not "has none": it is made when asked for again.
        expect(all.knows(second), isFalse);
        expect(await all.load(second), [137, 80]);
      });

      test('what is asked for again before its turn is made after '
          'all', () async {
        final gate = Completer<void>();
        final all = thumbs(
          atOnce: 1,
          shrink: (bytes, width) async {
            await gate.future;
            return bytes;
          },
        );
        final extra = server.addDocument(
          'Karte',
          file: 'karte.png',
          mime: 'image/png',
          content: [137, 80],
        );
        await pull();
        final second = await document(extra);

        final running = all.load(await document(photo));
        final waiting = all.load(second);
        await pumpEventQueue();
        all.release(second);
        final again = all.load(second);
        gate.complete();

        await running;
        expect(await waiting, [137, 80]);
        expect(await again, [137, 80]);
      });

      test('keeps only so many', () async {
        final all = thumbs(capacity: 2);
        final ids = [
          photo,
          for (var i = 0; i < 2; i++)
            server.addDocument(
              'Foto $i',
              file: 'f$i.png',
              mime: 'image/png',
              content: [137, 80, i],
            ),
        ];
        await pull();

        for (final id in ids) {
          await all.load(await document(id));
        }

        expect(all.knows(await document(ids[0])), isFalse);
        expect(all.knows(await document(ids[1])), isTrue);
        expect(all.knows(await document(ids[2])), isTrue);
      });
    });
  });

  group('the Android side draws the page', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('yuvomi/files');
    final calls = <MethodCall>[];
    Object? Function(MethodCall call)? answer;

    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return answer?.call(call);
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('and says how many there are', () async {
      answer = (call) => {
        'png': Uint8List.fromList([1, 2, 3]),
        'pages': 4,
        'width': 800,
        'height': 1131,
      };

      final page = await const DevicePdfPages().render('/x/a.pdf', 2, 800);

      expect(calls.single.method, 'pdfPage');
      expect(calls.single.arguments, {
        'path': '/x/a.pdf',
        'page': 2,
        'width': 800,
      });
      expect(page!.png, [1, 2, 3]);
      expect(page.pages, 4);
      expect(page.width, 800);
      expect(page.height, 1131);
    });

    test('a PDF it cannot read has no page', () async {
      answer = (call) =>
          throw PlatformException(code: 'unreadable', message: 'locked');

      expect(await const DevicePdfPages().render('/x/a.pdf', 0, 800), isNull);
    });

    test('an answer that is none has no page', () async {
      answer = (call) => {'png': Uint8List(0), 'pages': 1};

      expect(await const DevicePdfPages().render('/x/a.pdf', 0, 800), isNull);
      answer = (call) => null;
      expect(await const DevicePdfPages().render('/x/a.pdf', 0, 800), isNull);
    });

    test('nothing is asked for what names no page', () async {
      expect(await const DevicePdfPages().render('', 0, 800), isNull);
      expect(await const DevicePdfPages().render('/x/a.pdf', -1, 800), isNull);
      expect(await const DevicePdfPages().render('/x/a.pdf', 0, 0), isNull);
      expect(calls, isEmpty);
    });
  });
}
