import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/documents/paperless_folders.dart';

import '../support/fake_server.dart';

/// Reading the Paperless folders of the household: nothing is kept, every
/// refusal has its own word.
void main() {
  late FakeServer server;
  late PaperlessFolders folders;
  var ended = 0;

  setUp(() {
    ended = 0;
    server = FakeServer();
    folders = PaperlessFolders(
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
      sessionEnded: () async => ended++,
    );
  });

  Future<PaperlessFailureKind?> kindOf(Future<Object?> Function() call) async {
    try {
      await call();
      return null;
    } on PaperlessFailure catch (failure) {
      return failure.kind;
    }
  }

  test('the folders an account sees come by name, with their source', () async {
    server
      ..addPaperlessFolder('Steuer', view: 7)
      ..addPaperlessFolder(
        'Arzt',
        tagFilter: {
          'match': 'any',
          'tag_ids': [3, 5],
        },
      )
      ..addPaperlessFolder('Fremd', visibility: 'private', createdBy: 99);

    final rows = (await folders.folders())!;
    expect([for (final f in rows) f.name], ['Arzt', 'Steuer']);
    expect(rows.first.tagFilter!.all, isFalse);
    expect(rows.first.tagFilter!.tagIds, [3, 5]);
    expect(rows.first.viewId, isNull);
    expect(rows.last.viewId, 7);
    // A device is no admin, whoever holds it.
    expect(rows.every((f) => !f.canManage), isTrue);
  });

  test(
    'a server before v2.98.0 has no such folders: null, no failure',
    () async {
      server.version = '2.95.0';
      expect(await folders.folders(), isNull);
      // Nor tags: the page of a linked document says nothing of them.
      expect(
        await kindOf(() => folders.tags(PaperlessTagTarget.linked(1))),
        PaperlessFailureKind.gone,
      );
    },
  );

  test('the documents come fifty a page, with what the household shows of '
      'them', () async {
    server.paperlessDisplayFields = ['created', 'correspondent'];
    final id = server.addPaperlessFolder(
      'Steuer',
      documents: [
        for (var i = 1; i <= 60; i++)
          {
            'id': '$i',
            'title': 'Beleg $i',
            'created': '2026-11-03',
            'filename': 'beleg-$i.pdf',
            'url': 'https://paperless.test/documents/$i',
            'display': {'created': '2026-11-03', 'correspondent': 'Finanzamt'},
          },
      ],
    );

    final first = await folders.documents(id);
    expect(first.documents, hasLength(50));
    expect(first.count, 60);
    expect(first.hasMore, isTrue);
    expect(first.displayFields, ['created', 'correspondent']);
    expect(first.documents.first.title, 'Beleg 1');
    expect(first.documents.first.display['correspondent'], 'Finanzamt');
    expect(first.documents.first.url, 'https://paperless.test/documents/1');

    final second = await folders.documents(id, page: 2);
    expect(second.documents, hasLength(10));
    expect(second.hasMore, isFalse);
    expect(
      server.queries['GET /documents/dms/paperless/folders/$id/documents'],
      {'page': '2'},
    );
  });

  test('preview and download bring the file; a type only for download and '
      'a document outside the folder say so', () async {
    final id = server.addPaperlessFolder(
      'Steuer',
      documents: [
        {'id': '4', 'title': 'Beleg', 'filename': 'beleg.pdf'},
      ],
    );
    expect(await folders.preview(id, '4'), server.paperlessFile);
    expect(await folders.download(id, '4'), server.paperlessFile);

    server.paperlessFileType = 'application/zip';
    expect(
      await kindOf(() => folders.preview(id, '4')),
      PaperlessFailureKind.noPreview,
    );
    expect(await folders.download(id, '4'), server.paperlessFile);
    expect(
      await kindOf(() => folders.download(id, '5')),
      PaperlessFailureKind.gone,
    );
    expect(
      await kindOf(() => folders.documents(99)),
      PaperlessFailureKind.gone,
    );
  });

  test('a household with a token per person asks for it', () async {
    final id = server.addPaperlessFolder('Steuer');
    server.paperlessTokenMode = 'personal';
    expect(
      await kindOf(() => folders.documents(id)),
      PaperlessFailureKind.tokenNeeded,
    );
    server.paperlessPersonalToken = true;
    expect((await folders.documents(id)).documents, isEmpty);
  });

  test('the tags of a document come with their names; a device may not '
      'change them', () async {
    server.paperlessTags.addAll({3: 'Steuer', 5: 'Arzt'});
    final id = server.addPaperlessFolder(
      'Steuer',
      documents: [
        {
          'id': '4',
          'title': 'Beleg',
          'filename': 'beleg.pdf',
          'tags': [5, 3, 9],
        },
      ],
    );
    final target = PaperlessTagTarget.inFolder(id, '4');
    final tags = await folders.tags(target);
    expect([for (final t in tags.tags) t.name], ['Steuer', 'Arzt', '#9']);
    expect(tags.ids, [3, 5, 9]);
    expect(tags.canEdit, isFalse);
    expect(tags.accountId, isNull);

    // A document of the household that lies in Paperless.
    server.paperlessLinkedTags[12] = [5];
    final linked = await folders.tags(const PaperlessTagTarget.linked(12));
    expect([for (final t in linked.tags) t.name], ['Arzt']);
    expect(
      await kindOf(() => folders.tags(const PaperlessTagTarget.linked(13))),
      PaperlessFailureKind.gone,
    );
  });

  test('the answer for the administration says what may change', () {
    final tags = PaperlessDocumentTags.of({
      'tags': [
        {'id': 3, 'name': 'Steuer'},
      ],
      'tag_ids': [3],
      'unresolved_tag_ids': <int>[],
      'can_edit': true,
      'account_id': 2,
      'catalogue_folder_id': 7,
      'editable_tag_ids': [3, 5],
    });
    expect(tags.canEdit, isTrue);
    expect(tags.accountId, 2);
    expect(tags.catalogueFolderId, 7);
    expect(tags.editableTagIds, [3, 5]);
    expect(
      const PaperlessTagTarget.inFolder(7, '4').path,
      '/documents/dms/paperless/folders/7/documents/4/tags',
    );
    expect(
      const PaperlessTagTarget.linked(12).path,
      '/documents/dms/paperless/documents/12/tags',
    );
  });

  test('every refusal of the server has its kind', () {
    PaperlessFailureKind of(int status, String? reason, ApiErrorKind kind) =>
        paperlessFailureOf(
          ApiException(kind, statusCode: status, reason: reason),
        ).kind;
    expect(
      of(502, 'paperless_unavailable', ApiErrorKind.server),
      PaperlessFailureKind.unavailable,
    );
    expect(
      of(403, 'paperless_dms_forbidden', ApiErrorKind.forbidden),
      PaperlessFailureKind.dmsForbidden,
    );
    expect(
      of(409, 'paperless_folder_changed', ApiErrorKind.rejected),
      PaperlessFailureKind.changed,
    );
    expect(
      of(422, 'paperless_view_unsupported', ApiErrorKind.rejected),
      PaperlessFailureKind.unsupported,
    );
    expect(
      of(409, 'paperless_tags_changed', ApiErrorKind.rejected),
      PaperlessFailureKind.tagsChanged,
    );
    expect(
      of(403, null, ApiErrorKind.forbidden),
      PaperlessFailureKind.noAccess,
    );
    expect(of(0, null, ApiErrorKind.network), PaperlessFailureKind.offline);
  });

  test('the type of a file is read off its name', () {
    expect(paperlessMimeOf('Beleg.PDF'), 'application/pdf');
    expect(paperlessMimeOf('foto.jpeg'), 'image/jpeg');
    expect(paperlessMimeOf('ohne'), isNull);
    expect(paperlessMimeOf('archiv.zip'), isNull);
  });
}
