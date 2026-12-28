import 'dart:async';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/area_store.dart';
import 'document_draft.dart';
import 'document_files.dart';
import 'documents.dart';

/// Why a change to a document did not go through.
enum DocumentWriteFailure {
  /// No connection came about. Nothing was sent.
  offline,

  /// The request was sent and no answer came back.
  unanswered,

  /// The server or its storage cannot right now.
  temporary,

  /// The server no longer accepts the sign-in of the device.
  signedOut,

  /// The account may read documents, not change them.
  readOnly,

  /// The account may not see documents at all, or not any more.
  noAccess,

  /// Somebody else uploaded the document; only they change it.
  notOwner,

  /// The document is deleted, or no longer the account's to see.
  gone,

  /// The folder chosen for the document is deleted.
  folderMissing,

  /// The server does not take what was entered.
  invalid,

  /// Refused for a reason the app does not know.
  refused,
}

DocumentWriteFailure documentWriteFailureOf(ApiException error) {
  switch (error.kind) {
    case ApiErrorKind.network:
      return error.maybeDelivered
          ? DocumentWriteFailure.unanswered
          : DocumentWriteFailure.offline;
    case ApiErrorKind.protocol:
      return DocumentWriteFailure.unanswered;
    case ApiErrorKind.server || ApiErrorKind.rateLimited:
      return DocumentWriteFailure.temporary;
    case ApiErrorKind.unauthorized:
      return DocumentWriteFailure.signedOut;
    case ApiErrorKind.forbidden:
      return switch (error.reason) {
        'module_read_only' => DocumentWriteFailure.readOnly,
        'module_access_denied' => DocumentWriteFailure.noAccess,
        // The server names no reason where the document is somebody
        // else's.
        _ => DocumentWriteFailure.notOwner,
      };
    case ApiErrorKind.notFound:
      // Something in between, or a server without the route, is no reason
      // to drop the document and its file.
      return error.reason == 'documents_document_not_found'
          ? DocumentWriteFailure.gone
          : DocumentWriteFailure.refused;
    case ApiErrorKind.rejected:
      if (error.reason == 'documents_selected_folder_not_found') {
        return DocumentWriteFailure.folderMissing;
      }
      return error.statusCode == 400
          ? DocumentWriteFailure.invalid
          : DocumentWriteFailure.refused;
  }
}

/// What became of changing several documents one after another: how many
/// of [total] went through, and the first reason why one did not.
typedef BulkOutcome = ({int done, int total, DocumentWriteFailure? failure});

/// Whether a failure is about the one document only, so that the next one
/// is worth a try. Everything else would meet the next one just the same.
bool _aboutOne(DocumentWriteFailure failure) => switch (failure) {
  DocumentWriteFailure.gone ||
  DocumentWriteFailure.notOwner ||
  DocumentWriteFailure.invalid ||
  DocumentWriteFailure.refused => true,
  DocumentWriteFailure.offline ||
  DocumentWriteFailure.unanswered ||
  DocumentWriteFailure.temporary ||
  DocumentWriteFailure.signedOut ||
  DocumentWriteFailure.readOnly ||
  DocumentWriteFailure.noAccess ||
  DocumentWriteFailure.folderMissing => false,
};

/// Changes documents on the server, with a connection only, and puts what
/// the server answers in the place of what the device holds. Every call
/// answers `null` when it went through.
class DocumentWriter {
  DocumentWriter({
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

  /// Reads the documents again.
  final Future<void> Function() refresh;

  /// Reads again what the account may do.
  final Future<void> Function() refreshRights;

  /// The server no longer accepts the sign-in.
  final Future<void> Function() sessionEnded;

  /// Writes what [draft] changes over [document]. Nothing is sent where
  /// nothing changed.
  Future<DocumentWriteFailure?> update(
    HouseholdDocument document,
    DocumentDraft draft,
  ) async {
    if (documentChanges(draft, document).isEmpty) return null;
    final failure = await _update(document, draft);
    if (failure == null) unawaited(refresh());
    return failure;
  }

  Future<DocumentWriteFailure?> _update(
    HouseholdDocument document,
    DocumentDraft draft,
  ) async {
    final body = documentChanges(draft, document);
    if (body.isEmpty) return null;
    final Object? answer;
    try {
      answer = await api.put('/documents/${document.id}', body: body);
    } on ApiException catch (error) {
      return _failed(error, document.id);
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final id = data is Map<String, dynamic> ? documentRowId(data) : null;
    if (data is Map<String, dynamic> && id != null) {
      await store.put(documentsArea, id, documentRow(data));
    }
    return null;
  }

  /// Puts [document] aside, or brings it back. Its file stays on the
  /// device either way.
  Future<DocumentWriteFailure?> setArchived(
    HouseholdDocument document,
    bool archived,
  ) async {
    final failure = await _setArchived(document, archived);
    if (failure == null) unawaited(refresh());
    return failure;
  }

  Future<DocumentWriteFailure?> _setArchived(
    HouseholdDocument document,
    bool archived,
  ) async {
    final Object? answer;
    try {
      answer = await api.patch(
        '/documents/${document.id}/archive',
        body: {'archived': archived},
      );
    } on ApiException catch (error) {
      return _failed(error, document.id);
    }
    // The answer names id and status only.
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final status = data is Map<String, dynamic> ? data['status'] : null;
    final id = '${document.id}';
    for (final row in await store.read(documentsArea)) {
      if (documentRowId(row) != id) continue;
      await store.put(documentsArea, id, {
        ...row,
        'status': status is String
            ? status
            : (archived ? 'archived' : 'active'),
      });
    }
    return null;
  }

  /// Deletes [document] on the server and takes it and its file off the
  /// device.
  Future<DocumentWriteFailure?> delete(HouseholdDocument document) async {
    final failure = await _delete(document);
    if (failure == null) unawaited(refresh());
    return failure;
  }

  Future<DocumentWriteFailure?> _delete(HouseholdDocument document) async {
    try {
      await api.delete('/documents/${document.id}');
    } on ApiException catch (error) {
      return _failed(error, document.id);
    }
    await _forget(document.id);
    return null;
  }

  /// Puts [documents] into the folder [folderId], or into none, and leaves
  /// everything else about them. One that lies there already is done
  /// without asking the server.
  Future<BulkOutcome> moveAll(
    List<HouseholdDocument> documents,
    int? folderId,
  ) => _each(
    documents,
    (document) =>
        _update(document, DocumentDraft.of(document).inFolder(folderId)),
  );

  /// Puts [documents] aside, or brings them back.
  Future<BulkOutcome> setArchivedAll(
    List<HouseholdDocument> documents,
    bool archived,
  ) => _each(documents, (document) => _setArchived(document, archived));

  /// Deletes [documents] on the server and takes them and their files off
  /// the device.
  Future<BulkOutcome> deleteAll(List<HouseholdDocument> documents) =>
      _each(documents, _delete);

  /// Does [one] to each of [documents] in turn. What fails for the one
  /// document only is passed over; what would fail for all ends the run.
  /// The documents are read again once at the end.
  Future<BulkOutcome> _each(
    List<HouseholdDocument> documents,
    Future<DocumentWriteFailure?> Function(HouseholdDocument document) one,
  ) async {
    var done = 0;
    DocumentWriteFailure? first;
    for (final document in documents) {
      final failure = await one(document);
      if (failure == null) {
        done++;
        continue;
      }
      first ??= failure;
      if (!_aboutOne(failure)) break;
    }
    if (done > 0) unawaited(refresh());
    return (done: done, total: documents.length, failure: first);
  }

  Future<void> _forget(int id) async {
    await store.remove(documentsArea, '$id');
    try {
      await files.remove(id);
    } on Exception {
      // The next sync removes what is left over.
    }
  }

  /// What a failure sets in motion besides its message.
  Future<DocumentWriteFailure> _failed(ApiException error, int id) async {
    final failure = documentWriteFailureOf(error);
    switch (failure) {
      case DocumentWriteFailure.signedOut:
        await sessionEnded();
      case DocumentWriteFailure.readOnly || DocumentWriteFailure.noAccess:
        await refreshRights();
      case DocumentWriteFailure.gone:
        await _forget(id);
      case DocumentWriteFailure.unanswered ||
          DocumentWriteFailure.notOwner ||
          DocumentWriteFailure.folderMissing:
        unawaited(refresh());
      case DocumentWriteFailure.offline ||
          DocumentWriteFailure.temporary ||
          DocumentWriteFailure.invalid ||
          DocumentWriteFailure.refused:
        break;
    }
    return failure;
  }
}
