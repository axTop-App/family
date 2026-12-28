import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import 'paperless_folders.dart';

/// What of the Paperless folders only an admin does, with the sign-in of
/// the administration: a signed-in device is no admin for the server (403
/// `device_credential`). A refusal of Paperless' own routes is a
/// [PaperlessFailure], one of the administration an [AccountException].
class PaperlessAdmin {
  PaperlessAdmin(this._ref);

  final Ref _ref;

  Future<T> run<T>(Future<T> Function(ApiClient api) action) =>
      _ref.read(ownAccountProvider).administered((api) async {
        try {
          return await action(api);
        } on ApiException catch (e) {
          final reason = e.reason;
          if (reason != null && reason.startsWith('paperless_')) {
            throw paperlessFailureOf(e);
          }
          // The folder is somebody else's, or the account may not write
          // documents.
          if (reason == 'Permission denied.') {
            throw const PaperlessFailure(PaperlessFailureKind.noAccess);
          }
          rethrow;
        }
      });

  /// The tags of [target] as the administration reads them: with whether
  /// it may change them, and where the tags to choose from are.
  Future<PaperlessDocumentTags> tags(PaperlessTagTarget target) =>
      run((api) => readPaperlessTags(api, target));

  Future<List<PaperlessTag>> catalogue(PaperlessDocumentTags of) =>
      run((api) => readPaperlessCatalogue(api, of));

  Future<List<int>> setTags(
    PaperlessTagTarget target, {
    required List<int> tags,
    required List<int> expected,
  }) => run(
    (api) => writePaperlessTags(api, target, tags: tags, expected: expected),
  );

  static Object? _data(Object? answer) =>
      answer is Map<String, dynamic> ? answer['data'] : null;

  /// Every page of a list of `{id, name}` rows, at most [paperlessTagPages].
  static Future<List<PaperlessTag>> _named(
    ApiClient api,
    String path,
    Map<String, dynamic> query,
  ) async {
    final found = <int, PaperlessTag>{};
    for (var page = 1; page <= paperlessTagPages; page++) {
      final answer = await api.get(path, query: {...query, 'page': '$page'});
      final rows = _data(answer);
      if (rows is List) {
        for (final row in rows) {
          if (PaperlessTag.of(row) case final entry?) found[entry.id] = entry;
        }
      }
      final meta = answer is Map<String, dynamic> ? answer['meta'] : null;
      if (meta is! Map || meta['has_more'] != true) break;
    }
    return found.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  /// The folders as the administration sees them: with which of them it
  /// may change.
  Future<List<PaperlessFolder>> folders() => run((api) async {
    final rows = _data(await api.get('/documents/dms/paperless/folders'));
    return [
      if (rows is List)
        for (final row in rows) ?PaperlessFolder.of(row),
    ];
  });

  /// The saved views of the Paperless user behind [accountId].
  Future<List<PaperlessTag>> savedViews(int accountId) => run(
    (api) => _named(api, '/documents/dms/paperless/saved-views', {
      'account_id': '$accountId',
    }),
  );

  /// The tags a folder of [accountId] can filter by.
  Future<List<PaperlessTag>> filterTags(int accountId) => run(
    (api) => _named(api, '/documents/dms/paperless/filter-tags', {
      'account_id': '$accountId',
    }),
  );

  Future<PaperlessFolder?> create(PaperlessFolderDraft draft) => run(
    (api) async => PaperlessFolder.of(
      _data(
        await api.post('/documents/dms/paperless/folders', body: draft.body),
      ),
    ),
  );

  /// Name and sharing of [folder]; its source stays what it is.
  Future<PaperlessFolder?> update(
    PaperlessFolder folder,
    PaperlessFolderDraft draft,
  ) => run(
    (api) async => PaperlessFolder.of(
      _data(
        await api.put(
          '/documents/dms/paperless/folders/${folder.id}',
          body: draft.sharing,
        ),
      ),
    ),
  );

  /// Takes the folder away; the documents stay in Paperless.
  Future<void> remove(PaperlessFolder folder) =>
      run((api) => api.delete('/documents/dms/paperless/folders/${folder.id}'));

  /// The connections with what only who manages sees: the allowed tags
  /// and the revision.
  Future<List<PaperlessSettings>> settings() => run(readPaperlessSettings);

  /// All tags of [accountId], read with the household's token, for
  /// choosing which may be changed in folders.
  Future<List<PaperlessTag>> settingsTags(int accountId) => run(
    (api) => _named(
      api,
      '/documents/dms/paperless/live-settings/$accountId/tags',
      const {},
    ),
  );

  /// Sets how [before] is read. The server refuses where somebody changed
  /// the settings since [before] was read
  /// ([PaperlessFailureKind.changed]).
  Future<void> saveSettings(
    PaperlessSettings before, {
    required bool personal,
    required List<int>? allowedTagIds,
    required List<String> displayFields,
  }) => run(
    (api) => api.put(
      '/documents/dms/paperless/live-settings/${before.accountId}',
      body: {
        'token_mode': personal ? 'personal' : 'shared',
        'allowed_tag_ids': allowedTagIds == null
            ? null
            : ([...allowedTagIds]..sort()),
        'display_fields': displayFields,
        'expected_revision': before.revision ?? 0,
      },
    ),
  );
}

final paperlessAdminProvider = Provider<PaperlessAdmin>(PaperlessAdmin.new);
