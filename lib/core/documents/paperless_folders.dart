import 'dart:typed_data';

import '../api/api_client.dart';
import '../api/api_exception.dart';

// The Paperless folders of the household (server since v2.98.0): a saved
// view or a tag filter of Paperless that stands among the documents as a
// folder. The files stay in Paperless. Nothing of it is kept on the device:
// every list and every file is asked for when somebody looks at it, with
// the rights of that moment.

const _root = '/documents/dms/paperless';

/// The tags a folder filters by, and whether a document needs all of them.
class PaperlessTagFilter {
  const PaperlessTagFilter({required this.all, required this.tagIds});

  final bool all;
  final List<int> tagIds;

  static PaperlessTagFilter? of(Object? json) {
    if (json is! Map) return null;
    final ids = json['tag_ids'];
    if (ids is! List) return null;
    return PaperlessTagFilter(
      all: json['match'] != 'any',
      tagIds: ids.whereType<int>().toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'match': all ? 'all' : 'any',
    'tag_ids': tagIds,
  };
}

class PaperlessFolder {
  const PaperlessFolder({
    required this.id,
    required this.name,
    required this.accountId,
    this.viewId,
    this.tagFilter,
    this.visibility = 'private',
    this.createdBy,
    this.allowedMemberIds = const [],
    this.canManage = false,
  });

  final int id;
  final String name;

  /// The Paperless connection of the household it reads from.
  final int accountId;

  /// The saved view, or `null` for a folder with a [tagFilter].
  final int? viewId;
  final PaperlessTagFilter? tagFilter;

  /// `private`, `family` or `restricted` (then [allowedMemberIds]).
  final String visibility;
  final int? createdBy;
  final List<int> allowedMemberIds;

  /// Only the admin who made it changes or removes it.
  final bool canManage;

  static PaperlessFolder? of(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    final account = json['account_id'];
    if (id is! int || name is! String || account is! int) return null;
    final allowed = json['allowed_member_ids'];
    return PaperlessFolder(
      id: id,
      name: name,
      accountId: account,
      viewId: json['view_id'] is int ? json['view_id'] as int : null,
      tagFilter: PaperlessTagFilter.of(json['tag_filter']),
      visibility: json['visibility'] is String
          ? json['visibility'] as String
          : 'private',
      createdBy: json['created_by'] is int ? json['created_by'] as int : null,
      allowedMemberIds: allowed is List
          ? allowed.whereType<int>().toList()
          : const [],
      canManage: json['can_manage'] == true,
    );
  }
}

/// A document of a folder, as Paperless names it right now.
class PaperlessDocument {
  const PaperlessDocument({
    required this.id,
    required this.title,
    required this.filename,
    this.created,
    this.url,
    this.display = const {},
  });

  /// The id in Paperless.
  final String id;
  final String title;
  final String filename;

  /// The day or instant Paperless dates the document to.
  final String? created;

  /// Where the document stands in Paperless itself.
  final String? url;

  /// What the household chose to show beside the name, by field.
  final Map<String, String> display;

  static PaperlessDocument? of(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    if (id is! String && id is! int) return null;
    final shown = json['display'];
    return PaperlessDocument(
      id: '$id',
      title: json['title'] is String ? json['title'] as String : '#$id',
      filename: json['filename'] is String
          ? json['filename'] as String
          : '$id.pdf',
      created: json['created'] is String ? json['created'] as String : null,
      url: json['url'] is String ? json['url'] as String : null,
      display: {
        if (shown is Map)
          for (final entry in shown.entries)
            if (entry.key is String &&
                entry.value != null &&
                '${entry.value}'.isNotEmpty)
              entry.key as String: '${entry.value}',
      },
    );
  }
}

/// One page of a folder.
class PaperlessPage {
  const PaperlessPage({
    this.documents = const [],
    this.page = 1,
    this.count = 0,
    this.hasMore = false,
    this.displayFields = const [],
  });

  final List<PaperlessDocument> documents;
  final int page;

  /// How many documents the folder has in all.
  final int count;
  final bool hasMore;

  /// The fields of [PaperlessDocument.display], in the household's order.
  final List<String> displayFields;
}

enum PaperlessFailureKind {
  /// No connection, or the answer did not arrive.
  offline,

  /// The server cannot right now.
  temporary,

  /// The server no longer accepts the sign-in of the device.
  signedOut,

  /// The account may not do this.
  noAccess,

  /// The household reads Paperless with a token per person, and this
  /// person has none.
  tokenNeeded,

  /// Paperless refuses the token this view or document is read with.
  dmsForbidden,

  /// The folder or the document is gone, or no longer for this account.
  gone,

  /// Folder, sharing or connection changed while the answer was on its
  /// way; asking again settles it.
  changed,

  /// Paperless does not answer, or the view cannot be read.
  unavailable,

  /// The view filters by something the server cannot pass on.
  unsupported,

  /// A file of a type the server hands out only for download.
  noPreview,

  /// The sharing was not confirmed.
  shareUnconfirmed,

  /// Name, connection or view do not fit.
  invalid,

  /// The tags changed in Paperless meanwhile.
  tagsChanged,

  /// A tag outside those the household allows was to change.
  tagsRestricted,

  /// The names of the tags cannot be read with the token used.
  tagNamesUnavailable,

  /// Refused for a reason the app does not know.
  refused,
}

class PaperlessFailure implements Exception {
  const PaperlessFailure(this.kind);

  final PaperlessFailureKind kind;

  @override
  String toString() => 'PaperlessFailure(${kind.name})';
}

PaperlessFailure paperlessFailureOf(ApiException error) {
  final byReason = switch (error.reason) {
    'paperless_personal_token_required' => PaperlessFailureKind.tokenNeeded,
    'paperless_dms_forbidden' => PaperlessFailureKind.dmsForbidden,
    'paperless_folder_not_found' ||
    'paperless_document_not_found' ||
    'paperless_account_not_found' ||
    // A server before v2.98.0 has none of this. It says so with a 404 or,
    // to a signed-in device, by refusing the whole part of the DMS.
    'device_credential' => PaperlessFailureKind.gone,
    'paperless_folder_changed' => PaperlessFailureKind.changed,
    'paperless_unavailable' => PaperlessFailureKind.unavailable,
    'paperless_view_unsupported' => PaperlessFailureKind.unsupported,
    'paperless_preview_unsupported' => PaperlessFailureKind.noPreview,
    'paperless_share_confirmation' => PaperlessFailureKind.shareUnconfirmed,
    'paperless_folder_invalid' ||
    'paperless_live_settings_invalid' ||
    'paperless_personal_token_invalid' ||
    'paperless_tags_invalid' => PaperlessFailureKind.invalid,
    'paperless_tags_changed' => PaperlessFailureKind.tagsChanged,
    'paperless_tags_restricted' => PaperlessFailureKind.tagsRestricted,
    'paperless_tag_names_unavailable' =>
      PaperlessFailureKind.tagNamesUnavailable,
    _ => null,
  };
  if (byReason != null) return PaperlessFailure(byReason);
  return PaperlessFailure(switch (error.kind) {
    ApiErrorKind.network ||
    ApiErrorKind.protocol => PaperlessFailureKind.offline,
    ApiErrorKind.server ||
    ApiErrorKind.rateLimited => PaperlessFailureKind.temporary,
    ApiErrorKind.unauthorized => PaperlessFailureKind.signedOut,
    ApiErrorKind.forbidden => PaperlessFailureKind.noAccess,
    ApiErrorKind.notFound => PaperlessFailureKind.gone,
    ApiErrorKind.rejected => PaperlessFailureKind.refused,
  });
}

/// Reads the Paperless folders. Every call throws a [PaperlessFailure]
/// where it does not get through.
class PaperlessFolders {
  PaperlessFolders({required this.api, required this.sessionEnded});

  final ApiClient api;
  final Future<void> Function() sessionEnded;

  Future<T> _ask<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on ApiException catch (error) {
      final failure = paperlessFailureOf(error);
      if (failure.kind == PaperlessFailureKind.signedOut) await sessionEnded();
      throw failure;
    }
  }

  static Object? _data(Object? answer) =>
      answer is Map<String, dynamic> ? answer['data'] : null;

  /// The folders this account sees, by name; `null` where the server has
  /// no such thing (before v2.98.0): that is no failure.
  Future<List<PaperlessFolder>?> folders() async {
    try {
      final data = _data(await api.get('$_root/folders'));
      return [
        if (data is List)
          for (final row in data) ?PaperlessFolder.of(row),
      ];
    } on ApiException catch (error) {
      final failure = paperlessFailureOf(error);
      if (failure.kind == PaperlessFailureKind.gone) return null;
      if (failure.kind == PaperlessFailureKind.signedOut) await sessionEnded();
      throw failure;
    }
  }

  /// The documents of [folderId], fifty a page, counted from 1.
  Future<PaperlessPage> documents(int folderId, {int page = 1}) =>
      _ask(() async {
        final answer = await api.get(
          '$_root/folders/$folderId/documents',
          query: {'page': '$page'},
        );
        final data = _data(answer);
        final meta = answer is Map<String, dynamic> ? answer['meta'] : null;
        final fields = meta is Map ? meta['display_fields'] : null;
        final count = meta is Map ? meta['count'] : null;
        final documents = [
          if (data is List)
            for (final row in data) ?PaperlessDocument.of(row),
        ];
        return PaperlessPage(
          documents: documents,
          page: page,
          count: count is int ? count : documents.length,
          hasMore: meta is Map && meta['has_more'] == true,
          displayFields: fields is List
              ? fields.whereType<String>().toList()
              : const [],
        );
      });

  /// The file for looking at it; the server refuses types it only hands
  /// out for download ([PaperlessFailureKind.noPreview]).
  Future<Uint8List> preview(int folderId, String documentId) => _ask(
    () =>
        api.getBytes('$_root/folders/$folderId/documents/$documentId/preview'),
  );

  /// The file as it is.
  Future<Uint8List> download(int folderId, String documentId) => _ask(
    () =>
        api.getBytes('$_root/folders/$folderId/documents/$documentId/download'),
  );

  /// The tags of a document, with the names its reader may see.
  Future<PaperlessDocumentTags> tags(PaperlessTagTarget target) =>
      _ask(() => readPaperlessTags(api, target));

  /// The Paperless connections and whether this account has a token of
  /// its own for each.
  Future<List<PaperlessSettings>> settings() =>
      _ask(() => readPaperlessSettings(api));

  /// Saves the token this account reads [accountId] with. It can only be
  /// replaced or removed, never read.
  Future<void> saveToken(int accountId, String token) => _ask(
    () => api.put(
      '$_root/live-settings/$accountId/token',
      body: {'api_token': token.trim()},
    ),
  );

  Future<void> removeToken(int accountId) =>
      _ask(() => api.delete('$_root/live-settings/$accountId/token'));

  /// The small picture Paperless keeps of the document.
  Future<Uint8List> thumbnail(int folderId, String documentId) => _ask(
    () => api.getBytes(
      '$_root/folders/$folderId/documents/$documentId/thumbnail',
      within: const Duration(seconds: 30),
    ),
  );
}

/// How a Paperless connection of the household is read by the folders.
class PaperlessSettings {
  const PaperlessSettings({
    required this.accountId,
    required this.name,
    this.personal = false,
    this.displayFields = const [],
    this.hasPersonalToken = false,
    this.allowedTagIds,
    this.revision,
  });

  final int accountId;
  final String name;

  /// Whether every person reads with a token of their own instead of the
  /// one the household keeps.
  final bool personal;

  /// What stands beside the name of a document, in this order.
  final List<String> displayFields;

  /// Whether this account has a token of its own saved. Its value never
  /// comes back.
  final bool hasPersonalToken;

  /// Only for who manages: the tags that may be changed in folders
  /// (`null` for all), and the count the server guards a change with.
  final List<int>? allowedTagIds;
  final int? revision;

  static PaperlessSettings? of(Object? json) {
    if (json is! Map || json['id'] is! int || json['name'] is! String) {
      return null;
    }
    final fields = json['display_fields'];
    final allowed = json['allowed_tag_ids'];
    return PaperlessSettings(
      accountId: json['id'] as int,
      name: json['name'] as String,
      personal: json['token_mode'] == 'personal',
      displayFields: fields is List
          ? fields.whereType<String>().toList()
          : const [],
      hasPersonalToken: json['has_personal_token'] == true,
      allowedTagIds: allowed is List ? allowed.whereType<int>().toList() : null,
      revision: json['revision'] is int ? json['revision'] as int : null,
    );
  }
}

/// The fields a household can show beside a document's name, in the
/// order the server names them.
const paperlessDisplayFieldChoices = [
  'created',
  'added',
  'modified',
  'correspondent',
  'document_type',
  'tags',
  'archive_serial_number',
  'filename',
];

/// The Paperless connections with their settings, as [api] may see them.
Future<List<PaperlessSettings>> readPaperlessSettings(ApiClient api) async {
  final answer = await api.get('$_root/live-settings');
  final rows = answer is Map<String, dynamic> ? answer['data'] : null;
  return [
    if (rows is List)
      for (final row in rows) ?PaperlessSettings.of(row),
  ];
}

/// Whether [token] is one the server takes: not blank, at most 500
/// characters, no line break.
bool paperlessTokenValid(String token) =>
    token.trim().isNotEmpty &&
    token.length <= 500 &&
    !token.contains(RegExp(r'[\u0000\r\n]'));

/// A Paperless folder to make: from a saved view, or from tags.
class PaperlessFolderDraft {
  const PaperlessFolderDraft({
    required this.name,
    this.accountId,
    this.viewId,
    this.tagFilter,
    this.visibility = 'private',
    this.memberIds = const [],
    this.shareConfirmed = false,
  });

  final String name;
  final int? accountId;
  final int? viewId;
  final PaperlessTagFilter? tagFilter;
  final String visibility;
  final List<int> memberIds;

  /// The person allows the chosen people to read everything the view
  /// holds now and later.
  final bool shareConfirmed;

  /// Whether a new folder can be sent like this.
  bool get complete =>
      valid &&
      accountId != null &&
      (viewId != null || (tagFilter?.tagIds.isNotEmpty ?? false));

  /// Whether name and sharing fit, which is all a change sends.
  bool get valid =>
      name.trim().isNotEmpty &&
      name.trim().length <= 200 &&
      (visibility != 'restricted' || memberIds.isNotEmpty);

  Map<String, dynamic> get sharing => {
    'name': name.trim(),
    'visibility': visibility,
    'allowed_member_ids': visibility == 'restricted'
        ? ([...memberIds]..sort())
        : const <int>[],
    if (shareConfirmed) 'confirm_share': true,
  };

  Map<String, dynamic> get body => {
    ...sharing,
    'account_id': accountId,
    if (tagFilter case final filter?)
      'tag_filter': filter.toJson()
    else
      'view_id': viewId,
  };
}

/// Whether sharing as [visibility] with [memberIds] opens a folder to
/// more people than [before] did (`null`: a new one). The server wants
/// the consent then, and only then.
bool paperlessShareWidens(
  PaperlessFolder? before,
  String visibility,
  List<int> memberIds,
) {
  if (before?.visibility == 'family') return false;
  if (visibility == 'family') return true;
  if (visibility != 'restricted') return false;
  final had = before?.allowedMemberIds ?? const <int>[];
  return memberIds.any((id) => id != before?.createdBy && !had.contains(id));
}

class PaperlessTag {
  const PaperlessTag(this.id, this.name);

  final int id;
  final String name;

  static PaperlessTag? of(Object? json) {
    if (json is! Map || json['id'] is! int) return null;
    final id = json['id'] as int;
    return PaperlessTag(
      id,
      json['name'] is String ? json['name'] as String : '#$id',
    );
  }
}

/// The tags of one document in Paperless, read just now.
class PaperlessDocumentTags {
  const PaperlessDocumentTags({
    this.tags = const [],
    this.canEdit = false,
    this.accountId,
    this.catalogueFolderId,
    this.editableTagIds,
  });

  /// By id; a tag whose name the token may not read is named `#id`.
  final List<PaperlessTag> tags;

  /// Whether who asked may change them: an admin with the right to write
  /// documents, and for a folder only the one who made it. A signed-in
  /// device never is; the administration asks again with its sign-in.
  final bool canEdit;

  /// With [canEdit]: where the tags to choose from are read.
  final int? accountId;
  final int? catalogueFolderId;

  /// With [canEdit] in a folder: the tags the household lets change there;
  /// `null` for all.
  final List<int>? editableTagIds;

  List<int> get ids => [for (final tag in tags) tag.id];

  /// These with [ids] in place of the tags; [known] names them.
  PaperlessDocumentTags withIds(List<int> ids, List<PaperlessTag> known) {
    final names = {
      for (final tag in [...known, ...tags]) tag.id: tag,
    };
    return PaperlessDocumentTags(
      tags: [for (final id in ids) names[id] ?? PaperlessTag(id, '#$id')],
      canEdit: canEdit,
      accountId: accountId,
      catalogueFolderId: catalogueFolderId,
      editableTagIds: editableTagIds,
    );
  }

  static PaperlessDocumentTags of(Object? data) {
    if (data is! Map) return const PaperlessDocumentTags();
    final rows = data['tags'];
    final editable = data['editable_tag_ids'];
    return PaperlessDocumentTags(
      tags: [
        if (rows is List)
          for (final row in rows) ?PaperlessTag.of(row),
      ],
      canEdit: data['can_edit'] == true,
      accountId: data['account_id'] is int ? data['account_id'] as int : null,
      catalogueFolderId: data['catalogue_folder_id'] is int
          ? data['catalogue_folder_id'] as int
          : null,
      editableTagIds: editable is List
          ? editable.whereType<int>().toList()
          : null,
    );
  }
}

/// Which document's tags are meant: one of a Paperless folder, or a
/// document of the household that lies in Paperless.
class PaperlessTagTarget {
  const PaperlessTagTarget.inFolder(int this.folderId, String this.documentId)
    : linkedDocumentId = null;
  const PaperlessTagTarget.linked(int this.linkedDocumentId)
    : folderId = null,
      documentId = null;

  final int? folderId;
  final String? documentId;
  final int? linkedDocumentId;

  String get path => linkedDocumentId != null
      ? '$_root/documents/$linkedDocumentId/tags'
      : '$_root/folders/$folderId/documents/$documentId/tags';
}

/// Reads the tags of [target] over [api]; an [ApiException] of the
/// Paperless routes becomes a [PaperlessFailure].
Future<PaperlessDocumentTags> readPaperlessTags(
  ApiClient api,
  PaperlessTagTarget target,
) async {
  final answer = await api.get(target.path);
  return PaperlessDocumentTags.of(
    answer is Map<String, dynamic> ? answer['data'] : null,
  );
}

/// How many pages of tags the app reads for choosing: a hundred a page.
const paperlessTagPages = 20;

/// The tags to choose from for a document whose tags [of] are: those the
/// household lets change, by name.
Future<List<PaperlessTag>> readPaperlessCatalogue(
  ApiClient api,
  PaperlessDocumentTags of,
) async {
  final account = of.accountId;
  if (account == null) return const [];
  final found = <int, PaperlessTag>{};
  for (var page = 1; page <= paperlessTagPages; page++) {
    final answer = await api.get(
      '$_root/tags',
      query: {
        'account_id': '$account',
        'folder_id': ?of.catalogueFolderId?.toString(),
        'page': '$page',
      },
    );
    final rows = answer is Map<String, dynamic> ? answer['data'] : null;
    if (rows is List) {
      for (final row in rows) {
        if (PaperlessTag.of(row) case final tag?) found[tag.id] = tag;
      }
    }
    final meta = answer is Map<String, dynamic> ? answer['meta'] : null;
    if (meta is! Map || meta['has_more'] != true) break;
  }
  return found.values.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

/// Sets the tags of [target] to [tags]. [expected] are those the person
/// saw: where Paperless has others by now, the server refuses
/// ([PaperlessFailureKind.tagsChanged]). Answers the tags afterwards.
Future<List<int>> writePaperlessTags(
  ApiClient api,
  PaperlessTagTarget target, {
  required List<int> tags,
  required List<int> expected,
}) async {
  final answer = await api.put(
    target.path,
    body: {
      'tags': [...tags]..sort(),
      'expected_tags': [...expected]..sort(),
    },
  );
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  final ids = data is Map ? data['tag_ids'] : null;
  return ids is List ? ids.whereType<int>().toList() : tags;
}

/// The type of a file by the ending of its name, for the files Paperless
/// keeps; `null` where the name does not say.
String? paperlessMimeOf(String filename) {
  final dot = filename.lastIndexOf('.');
  if (dot < 0) return null;
  return switch (filename.substring(dot + 1).toLowerCase()) {
    'pdf' => 'application/pdf',
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    'webp' => 'image/webp',
    'gif' => 'image/gif',
    'txt' => 'text/plain',
    _ => null,
  };
}
