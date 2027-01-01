import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/area_store.dart';
import 'document_files.dart';
import 'documents.dart';

/// Why the file of a document could not be had.
enum DocumentFailure {
  /// No connection, or the answer did not arrive.
  offline,

  /// The server cannot right now.
  temporary,

  /// The server no longer accepts the sign-in of the device.
  signedOut,

  /// The account may not read documents, or not any more.
  noAccess,

  /// The document is deleted, or no longer for this account to see.
  gone,

  /// The connection to the DMS the file lies in was removed. The document
  /// itself is still there.
  dmsGone,

  /// The server cannot get the file from where it keeps it.
  storageDown,

  /// The device could not keep the file.
  noSpace,

  /// Refused for a reason the app does not know.
  refused,
}

DocumentFailure documentFailureOf(ApiException error) {
  if (error.reason == 'documents_storage_failed') {
    return DocumentFailure.storageDown;
  }
  return switch (error.kind) {
    ApiErrorKind.network || ApiErrorKind.protocol => DocumentFailure.offline,
    ApiErrorKind.server ||
    ApiErrorKind.rateLimited => DocumentFailure.temporary,
    ApiErrorKind.unauthorized => DocumentFailure.signedOut,
    ApiErrorKind.forbidden => DocumentFailure.noAccess,
    ApiErrorKind.notFound => DocumentFailure.gone,
    ApiErrorKind.rejected => DocumentFailure.refused,
  };
}

/// The file of a document, or why there is none.
typedef FetchedDocument = ({File? file, DocumentFailure? failure});

/// The content of a document for looking at it or handing it on, or why
/// there is none. [file] is where the device holds it; otherwise the bytes
/// came from the server and lie nowhere.
typedef FetchedBytes = ({
  Uint8List? bytes,
  File? file,
  DocumentFailure? failure,
});

/// Gets the file of a document: from the device where it is held, else from
/// the server, and then keeps it.
class DocumentOpener {
  DocumentOpener({
    required this.api,
    required this.files,
    required this.store,
    required this.refresh,
    required this.refreshRights,
    required this.sessionEnded,
  });

  final ApiClient api;
  final DocumentFiles files;
  final AreaStore store;

  /// Reads the documents again.
  final Future<void> Function() refresh;

  /// Reads again what the account may do.
  final Future<void> Function() refreshRights;

  /// The server no longer accepts the sign-in.
  final Future<void> Function() sessionEnded;

  Future<FetchedDocument> fetch(HouseholdDocument document) async {
    final held = await files.held(document);
    if (held != null) return (file: held, failure: null);
    try {
      final bytes = await api.getBytes('/documents/${document.id}/download');
      return (file: await files.save(document, bytes), failure: null);
    } on ApiException catch (error) {
      return (file: null, failure: await _failed(error, document));
    } on FileSystemException {
      return (file: null, failure: DocumentFailure.noSpace);
    }
  }

  /// The content of [document] for looking at it: from the device where
  /// it is held, else from the server (`/preview`, which hands out only
  /// what can be shown), and then not kept.
  Future<FetchedBytes> preview(HouseholdDocument document) =>
      _bytes(document, 'preview');

  /// The content of [document] for handing it on: from the device where
  /// it is held, else from the server, and then not kept.
  Future<FetchedBytes> bytes(HouseholdDocument document) =>
      _bytes(document, 'download');

  Future<FetchedBytes> _bytes(HouseholdDocument document, String route) async {
    try {
      final held = await files.held(document);
      if (held != null) {
        return (bytes: await held.readAsBytes(), file: held, failure: null);
      }
      final bytes = await api.getBytes('/documents/${document.id}/$route');
      return (bytes: bytes, file: null, failure: null);
    } on ApiException catch (error) {
      return (bytes: null, file: null, failure: await _failed(error, document));
    } on FileSystemException {
      return (bytes: null, file: null, failure: DocumentFailure.refused);
    }
  }

  /// The thumbnail the storage of [document] has, as the server passes it on.
  /// `null` where there is none; [offline] says whether that is only for
  /// now.
  Future<({Uint8List? bytes, bool offline})> thumbnail(
    HouseholdDocument document,
  ) async {
    try {
      final bytes = await api.getBytes('/documents/${document.id}/thumbnail');
      return (bytes: bytes.isEmpty ? null : bytes, offline: false);
    } on ApiException catch (error) {
      final failure = documentFailureOf(error);
      return (
        bytes: null,
        offline:
            failure == DocumentFailure.offline ||
            failure == DocumentFailure.temporary,
      );
    }
  }

  /// What a failure sets in motion besides its message.
  Future<DocumentFailure> _failed(
    ApiException error,
    HouseholdDocument document,
  ) async {
    var failure = documentFailureOf(error);
    // For a document from a DMS the server answers "not found" also where
    // only the connection is gone, and tells the two apart in its words
    // alone. Unless they say it is the document, it stays on the device.
    if (failure == DocumentFailure.gone &&
        document.dms != DmsLink.none &&
        error.message != 'Document not found.') {
      failure = DocumentFailure.dmsGone;
    }
    switch (failure) {
      case DocumentFailure.signedOut:
        await sessionEnded();
      case DocumentFailure.noAccess:
        await refreshRights();
      case DocumentFailure.gone:
        await store.remove(documentsArea, '${document.id}');
        await files.remove(document.id);
        unawaited(refresh());
      case DocumentFailure.dmsGone:
        unawaited(refresh());
      case DocumentFailure.offline ||
          DocumentFailure.temporary ||
          DocumentFailure.storageDown ||
          DocumentFailure.noSpace ||
          DocumentFailure.refused:
        break;
    }
    return failure;
  }
}
