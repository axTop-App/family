import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/documents/paperless_folders.dart';

import '../support/fake_server.dart';

/// Making and sharing Paperless folders, the settings of a connection and
/// the token of one's own.
void main() {
  group('a folder to make', () {
    test('from a saved view, for oneself', () {
      const draft = PaperlessFolderDraft(
        name: ' Steuer ',
        accountId: 2,
        viewId: 7,
      );
      expect(draft.complete, isTrue);
      expect(draft.body, {
        'name': 'Steuer',
        'visibility': 'private',
        'allowed_member_ids': <int>[],
        'account_id': 2,
        'view_id': 7,
      });
    });

    test('from tags, for chosen members, with the consent', () {
      const draft = PaperlessFolderDraft(
        name: 'Arzt',
        accountId: 2,
        tagFilter: PaperlessTagFilter(all: false, tagIds: [3, 5]),
        visibility: 'restricted',
        memberIds: [4, 2],
        shareConfirmed: true,
      );
      expect(draft.complete, isTrue);
      expect(draft.body, {
        'name': 'Arzt',
        'visibility': 'restricted',
        'allowed_member_ids': [2, 4],
        'confirm_share': true,
        'account_id': 2,
        'tag_filter': {
          'match': 'any',
          'tag_ids': [3, 5],
        },
      });
      // A change sends name and sharing alone.
      expect(draft.sharing.containsKey('account_id'), isFalse);
    });

    test('is not sent without a name, a source or anybody chosen', () {
      expect(
        const PaperlessFolderDraft(name: ' ', accountId: 1, viewId: 1).complete,
        isFalse,
      );
      expect(
        const PaperlessFolderDraft(name: 'A', accountId: 1).complete,
        isFalse,
      );
      expect(
        const PaperlessFolderDraft(
          name: 'A',
          accountId: 1,
          viewId: 1,
          visibility: 'restricted',
        ).complete,
        isFalse,
      );
    });
  });

  test('the consent is asked for only where more people get to read', () {
    const mine = PaperlessFolder(
      id: 1,
      name: 'A',
      accountId: 1,
      createdBy: 2,
      visibility: 'restricted',
      allowedMemberIds: [4],
    );
    expect(paperlessShareWidens(null, 'private', const []), isFalse);
    expect(paperlessShareWidens(null, 'family', const []), isTrue);
    expect(paperlessShareWidens(null, 'restricted', const [4]), isTrue);
    expect(paperlessShareWidens(mine, 'restricted', const [4]), isFalse);
    expect(paperlessShareWidens(mine, 'restricted', const [4, 5]), isTrue);
    expect(paperlessShareWidens(mine, 'family', const []), isTrue);
    expect(paperlessShareWidens(mine, 'private', const []), isFalse);
    const open = PaperlessFolder(
      id: 2,
      name: 'B',
      accountId: 1,
      visibility: 'family',
    );
    expect(paperlessShareWidens(open, 'restricted', const [4]), isFalse);
  });

  test('a token is not blank, not longer than 500 and has no line break', () {
    expect(paperlessTokenValid('abc123'), isTrue);
    expect(paperlessTokenValid('   '), isFalse);
    expect(paperlessTokenValid('a\nb'), isFalse);
    expect(paperlessTokenValid('a' * 501), isFalse);
  });

  group('against the server', () {
    late FakeServer server;
    late PaperlessFolders folders;

    setUp(() {
      server = FakeServer()
        ..connectDms(name: 'Archiv')
        ..paperlessDisplayFields = ['created'];
      folders = PaperlessFolders(
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
        sessionEnded: () async {},
      );
    });

    test('a device reads the connections without what only who manages '
        'sees', () async {
      server
        ..paperlessTokenMode = 'personal'
        ..paperlessAllowedTags = [3];
      final rows = await folders.settings();
      expect(rows, hasLength(1));
      expect(rows.single.name, 'Archiv');
      expect(rows.single.personal, isTrue);
      expect(rows.single.displayFields, ['created']);
      expect(rows.single.hasPersonalToken, isFalse);
      expect(rows.single.allowedTagIds, isNull);
      expect(rows.single.revision, isNull);
    });

    test('the own token is saved and removed, never read', () async {
      final account = (await folders.settings()).single.accountId;
      await folders.saveToken(account, '  geheim-1 ');
      expect(server.paperlessTokenSaved, 'geheim-1');
      expect((await folders.settings()).single.hasPersonalToken, isTrue);

      await folders.removeToken(account);
      expect(server.paperlessTokenSaved, isNull);
      expect((await folders.settings()).single.hasPersonalToken, isFalse);
    });

    test('making a folder is not for a device', () async {
      final api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      );
      await expectLater(
        api.post(
          '/documents/dms/paperless/folders',
          body: const PaperlessFolderDraft(
            name: 'A',
            accountId: 1,
            viewId: 1,
          ).body,
        ),
        throwsA(anything),
      );
      expect(server.paperlessFolders, isEmpty);
    });
  });
}
