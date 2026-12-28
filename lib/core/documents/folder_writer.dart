import 'dart:async';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/area_store.dart';
import 'document_files.dart';
import 'document_folders.dart';
import 'documents.dart';

/// Why a change to a folder did not go through.
enum FolderFailureKind {
  /// No connection came about. Nothing was sent.
  offline,

  /// The request was sent and no answer came back.
  unanswered,

  /// The server cannot right now.
  temporary,

  /// The server no longer accepts the sign-in of the device.
  signedOut,

  /// The account may read documents, not change them.
  readOnly,

  /// The account may not see documents at all, or not any more.
  noAccess,

  /// The folder is deleted.
  gone,

  /// The folder it was to lie in is deleted.
  parentMissing,

  /// The tree would get deeper than the server allows.
  tooDeep,

  /// Another folder at that place has that name.
  nameTaken,

  /// What lies in the folder changed since the person was asked.
  contentChanged,

  /// A document in the folder is not the account's to delete.
  notManageable,

  /// The folder is being deleted right now.
  busy,

  /// Some documents went, others did not, and the folder stays.
  partial,

  /// The server does not take what was entered.
  invalid,

  /// Refused for a reason the app does not know.
  refused,
}

class FolderFailure {
  const FolderFailure(this.kind, {this.deleted = 0, this.failed = 0});

  final FolderFailureKind kind;

  /// With [FolderFailureKind.partial]: how many documents were deleted and
  /// how many were not.
  final int deleted;
  final int failed;

  @override
  bool operator ==(Object other) =>
      other is FolderFailure &&
      other.kind == kind &&
      other.deleted == deleted &&
      other.failed == failed;

  @override
  int get hashCode => Object.hash(kind, deleted, failed);

  @override
  String toString() => 'FolderFailure(${kind.name}, $deleted, $failed)';
}

FolderFailure folderFailureOf(ApiException error) {
  final FolderFailureKind kind;
  switch (error.kind) {
    case ApiErrorKind.network:
      kind = error.maybeDelivered
          ? FolderFailureKind.unanswered
          : FolderFailureKind.offline;
    case ApiErrorKind.protocol:
      kind = FolderFailureKind.unanswered;
    case ApiErrorKind.server || ApiErrorKind.rateLimited:
      kind = FolderFailureKind.temporary;
    case ApiErrorKind.unauthorized:
      kind = FolderFailureKind.signedOut;
    case ApiErrorKind.forbidden:
      kind = switch (error.reason) {
        'module_read_only' => FolderFailureKind.readOnly,
        'module_access_denied' => FolderFailureKind.noAccess,
        'FOLDER_DOCUMENTS_NOT_MANAGEABLE' => FolderFailureKind.notManageable,
        _ => FolderFailureKind.refused,
      };
    case ApiErrorKind.notFound:
      // Something in between, or a server without the route, does not say
      // that the folder is gone.
      kind = error.reason == 'documents_folder_not_found'
          ? FolderFailureKind.gone
          : FolderFailureKind.refused;
    case ApiErrorKind.rejected:
      kind = switch (error.reason) {
        'documents_selected_folder_not_found' =>
          FolderFailureKind.parentMissing,
        'documents_folder_too_deep' => FolderFailureKind.tooDeep,
        'documents_folder_exists' => FolderFailureKind.nameTaken,
        'FOLDER_CONTENT_CHANGED' => FolderFailureKind.contentChanged,
        'FOLDER_DELETE_IN_PROGRESS' => FolderFailureKind.busy,
        _ =>
          error.statusCode == 400
              ? FolderFailureKind.invalid
              : FolderFailureKind.refused,
      };
  }
  return FolderFailure(kind);
}

/// The modules whose records can hang on a document, by their key in the
/// preview of the server.
const folderLinkedModules = [
  'calendar',
  'tasks',
  'budget',
  'split_expenses',
  'inventory',
  'housekeeping',
];

/// What goes along when a folder is deleted, as the server counts it for
/// the account that asks.
class FolderDeleteImpact {
  const FolderDeleteImpact({
    required this.folders,
    required this.documents,
    required this.canDeleteDocuments,
    this.linked = const {},
    this.snapshot,
  });

  /// The folders that go: the folder itself and everything under it.
  final int folders;

  /// The documents in them the account sees, archived ones too.
  final int documents;

  /// Whether every one of these documents is the account's to delete.
  final bool canDeleteDocuments;

  /// How many records of other modules hang on these documents, by the
  /// module's key; only what is more than none.
  final Map<String, int> linked;

  /// Names this state; deleting the documents along has to send it back.
  final String? snapshot;

  /// The folders under the one that is deleted.
  int get subfolders => folders > 0 ? folders - 1 : 0;

  /// What `GET …/delete-impact` answered, or `null` where the app cannot
  /// read it.
  static FolderDeleteImpact? of(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is! Map<String, dynamic>) return null;
    final folders = data['removed_folders'];
    final documents = data['documents'];
    if (folders is! int || documents is! int) return null;
    final linked = data['linked_records'];
    final snapshot = data['snapshot'];
    return FolderDeleteImpact(
      folders: folders,
      documents: documents,
      canDeleteDocuments: data['can_delete_documents'] == true,
      linked: {
        if (linked is Map<String, dynamic>)
          for (final key in folderLinkedModules)
            if (linked[key] case final int count when count > 0) key: count,
      },
      snapshot: snapshot is String ? snapshot : null,
    );
  }
}

/// Files, changes and deletes the folders of the documents on the server,
/// with a connection only, and puts what the server answers in the place of
/// what the device holds. Every change answers `null` when it went through.
class FolderWriter {
  FolderWriter({
    required this.api,
    required this.store,
    required this.files,
    required this.refresh,
    required this.refreshRights,
    required this.sessionEnded,
  });

  final ApiClient api;
  final AreaStore store;

  /// The files of documents on the device.
  final DocumentFiles files;

  /// Reads folders and documents again.
  final Future<void> Function() refresh;

  /// Reads again what the account may do.
  final Future<void> Function() refreshRights;

  /// The server no longer accepts the sign-in.
  final Future<void> Function() sessionEnded;

  /// Files a folder in [parentId], or at the top. [key] names the try: sent
  /// again with the same name and place, the server files the folder once.
  Future<FolderFailure?> create(
    String name, {
    required int? parentId,
    required String key,
  }) async {
    final Object? answer;
    try {
      answer = await api.post(
        '/documents/folders',
        body: {'name': name.trim(), 'parent_id': ?parentId},
        idempotencyKey: key,
      );
    } on ApiException catch (error) {
      return _failed(error);
    }
    await _keep(answer);
    unawaited(refresh());
    return null;
  }

  /// Gives [folder] the name [name] and puts it into [parentId], or at the
  /// top. Only what differs goes to the server, and nothing where nothing
  /// does.
  Future<FolderFailure?> change(
    DocumentFolder folder, {
    required String name,
    required int? parentId,
  }) async {
    final body = <String, dynamic>{
      if (name.trim() != folder.name) 'name': name.trim(),
      if (parentId != folder.parentId) 'parent_id': parentId,
    };
    if (body.isEmpty) return null;
    final Object? answer;
    try {
      answer = await api.put('/documents/folders/${folder.id}', body: body);
    } on ApiException catch (error) {
      return _failed(error);
    }
    await _keep(answer);
    unawaited(refresh());
    return null;
  }

  /// Asks the server what goes along when [folder] is deleted.
  Future<({FolderDeleteImpact? impact, FolderFailure? failure})> impact(
    DocumentFolder folder,
  ) async {
    final Object? answer;
    try {
      answer = await api.get('/documents/folders/${folder.id}/delete-impact');
    } on ApiException catch (error) {
      return (impact: null, failure: await _failed(error));
    }
    final impact = FolderDeleteImpact.of(answer);
    return (
      impact: impact,
      failure: impact == null
          ? const FolderFailure(FolderFailureKind.refused)
          : null,
    );
  }

  /// Deletes [folder] and what is under it, as [impact] showed it to the
  /// person: the server refuses where that changed. The documents in it
  /// stay, without a folder, or go along [withDocuments].
  Future<FolderFailure?> delete(
    DocumentFolder folder,
    FolderDeleteImpact impact, {
    required bool withDocuments,
  }) async {
    final Object? answer;
    try {
      answer = await api.delete(
        '/documents/folders/${folder.id}',
        query: {
          'documents': withDocuments ? 'delete' : 'unfile',
          'expected_documents': impact.documents,
          'expected_folders': impact.folders,
          if (withDocuments) 'expected_snapshot': impact.snapshot,
        },
      );
    } on ApiException catch (error) {
      return _failed(error);
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final result = data is Map<String, dynamic>
        ? data
        : const <String, dynamic>{};
    final deleted = result['deleted_documents'];
    if (result['folder_deleted'] == false) {
      // Some documents are gone, the folder is not.
      final failed = result['failed_documents'];
      unawaited(refresh());
      return FolderFailure(
        FolderFailureKind.partial,
        deleted: deleted is int ? deleted : 0,
        failed: failed is List ? failed.length : 0,
      );
    }
    await _forget(
      folder,
      withDocuments: withDocuments,
      deleted: deleted is int ? deleted : null,
    );
    unawaited(refresh());
    return null;
  }

  /// Puts the folder the server answered with in its place.
  Future<void> _keep(Object? answer) async {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final id = data is Map<String, dynamic> ? documentRowId(data) : null;
    if (data is Map<String, dynamic> && id != null) {
      await store.put(documentsArea, id, data);
    }
  }

  /// Takes [folder] and what is under it off the device. Their documents
  /// lose their folder, or go with their files: the latter only where the
  /// server deleted as many as the device holds there, so that nothing goes
  /// that the server kept. The sync that follows settles the rest.
  Future<void> _forget(
    DocumentFolder folder, {
    required bool withDocuments,
    required int? deleted,
  }) async {
    final rows = await store.read(documentsArea);
    final branch = folderSubtree(documentFoldersOf(rows), folder.id);
    final inside = [
      for (final row in rows)
        if (row.containsKey('original_name') &&
            branch.contains(row['folder_id']))
          row,
    ];
    for (final id in branch) {
      await store.remove(documentsArea, 'folder:$id');
    }
    if (withDocuments && deleted != inside.length) return;
    for (final row in inside) {
      final id = row['id'];
      final key = documentRowId(row);
      if (id is! int || key == null) continue;
      if (!withDocuments) {
        await store.put(documentsArea, key, {
          ...row,
          'folder_id': null,
          'folder_name': null,
        });
        continue;
      }
      await store.remove(documentsArea, key);
      try {
        await files.remove(id);
      } on Exception {
        // The next sync removes what is left over.
      }
    }
  }

  /// What a failure sets in motion besides its message.
  Future<FolderFailure> _failed(ApiException error) async {
    final failure = folderFailureOf(error);
    switch (failure.kind) {
      case FolderFailureKind.signedOut:
        await sessionEnded();
      case FolderFailureKind.readOnly || FolderFailureKind.noAccess:
        await refreshRights();
      case FolderFailureKind.unanswered ||
          FolderFailureKind.gone ||
          FolderFailureKind.parentMissing ||
          FolderFailureKind.contentChanged ||
          FolderFailureKind.notManageable:
        unawaited(refresh());
      case FolderFailureKind.offline ||
          FolderFailureKind.temporary ||
          FolderFailureKind.tooDeep ||
          FolderFailureKind.nameTaken ||
          FolderFailureKind.busy ||
          FolderFailureKind.partial ||
          FolderFailureKind.invalid ||
          FolderFailureKind.refused:
        break;
    }
    return failure;
  }
}
