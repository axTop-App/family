import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/throttle.dart';
import '../areas/area_store.dart';
import '../share/shared_content.dart';
import 'document_types.dart';
import 'documents.dart';
import 'folder_upload.dart';
import 'folder_writer.dart';

export 'document_types.dart';

/// Why a file did not become a document.
enum DocumentUploadFailure {
  /// No connection came about. Nothing was sent.
  offline,

  /// The request was sent and no answer came back.
  unanswered,

  /// The server cannot right now.
  temporary,

  /// The server no longer accepts the sign-in of the device.
  signedOut,

  /// The account may read documents, not add any.
  readOnly,

  /// The account may not see documents at all, or not any more.
  noAccess,

  /// The file is larger than the server takes.
  tooLarge,

  /// Something in front of the server, a reverse proxy, takes less than
  /// the server itself: the file was checked against the server's limit,
  /// or the refusal is not in the server's words.
  tooLargeInBetween,

  /// The storage of the documents was changed during the upload. Nothing
  /// is filed; uploading again helps.
  storageChanged,

  /// The server does not take files of this kind.
  typeNotAllowed,

  /// The file holds nothing.
  empty,

  /// The file can no longer be read on the device.
  unreadable,

  /// The folder chosen for the document is deleted.
  folderMissing,

  /// The server does not take the name or what else was entered.
  invalid,

  /// Refused for a reason the app does not know.
  refused,
}

DocumentUploadFailure documentUploadFailureOf(ApiException error) {
  switch (error.kind) {
    case ApiErrorKind.network:
      return error.maybeDelivered
          ? DocumentUploadFailure.unanswered
          : DocumentUploadFailure.offline;
    case ApiErrorKind.protocol:
      return DocumentUploadFailure.unanswered;
    case ApiErrorKind.server || ApiErrorKind.rateLimited:
      return DocumentUploadFailure.temporary;
    case ApiErrorKind.unauthorized:
      return DocumentUploadFailure.signedOut;
    case ApiErrorKind.forbidden:
      return switch (error.reason) {
        'module_read_only' => DocumentUploadFailure.readOnly,
        'module_access_denied' => DocumentUploadFailure.noAccess,
        _ => DocumentUploadFailure.refused,
      };
    case ApiErrorKind.notFound:
      return DocumentUploadFailure.refused;
    case ApiErrorKind.rejected:
      if (error.statusCode == 413) {
        // The server always says why; an answer without words is not its.
        return error.message == null
            ? DocumentUploadFailure.tooLargeInBetween
            : DocumentUploadFailure.tooLarge;
      }
      if (error.storageCode == storageConfigChanged) {
        return DocumentUploadFailure.storageChanged;
      }
      return switch (error.reason) {
        'documents_file_type_not_allowed' =>
          DocumentUploadFailure.typeNotAllowed,
        'documents_file_empty' => DocumentUploadFailure.empty,
        'documents_selected_folder_not_found' =>
          DocumentUploadFailure.folderMissing,
        _ =>
          error.statusCode == 400
              ? DocumentUploadFailure.invalid
              : DocumentUploadFailure.refused,
      };
  }
}

/// What the server takes as a document.
class DocumentLimits {
  const DocumentLimits({required this.maxSize, required this.types});

  /// The largest file, in bytes.
  final int maxSize;

  /// The MIME types of the files it takes.
  final Set<String> types;

  static DocumentLimits? of(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is! Map<String, dynamic>) return null;
    final max = data['max_file_size'];
    final types = data['allowed_mime_types'];
    if (max is! int || types is! List) return null;
    return DocumentLimits(
      maxSize: max,
      types: types.whereType<String>().toSet(),
    );
  }
}

/// What became of an upload: nothing wrong, or why not, with the limit
/// where the file is too large. [id] is the number of the new document,
/// where the answer named it.
typedef UploadOutcome = ({
  DocumentUploadFailure? failure,
  int? maxSize,
  int? id,
});

/// Whether a failure is about the one file only, so that the next one is
/// worth a try. Everything else would meet the next one just the same.
bool _aboutOneFile(DocumentUploadFailure failure) => switch (failure) {
  DocumentUploadFailure.tooLarge ||
  DocumentUploadFailure.tooLargeInBetween ||
  DocumentUploadFailure.storageChanged ||
  DocumentUploadFailure.typeNotAllowed ||
  DocumentUploadFailure.empty ||
  DocumentUploadFailure.unreadable ||
  DocumentUploadFailure.invalid ||
  DocumentUploadFailure.refused => true,
  DocumentUploadFailure.offline ||
  DocumentUploadFailure.unanswered ||
  DocumentUploadFailure.temporary ||
  DocumentUploadFailure.signedOut ||
  DocumentUploadFailure.readOnly ||
  DocumentUploadFailure.noAccess ||
  DocumentUploadFailure.folderMissing => false,
};

/// One file among several that become documents in one go.
class UploadItem {
  UploadItem({required this.file, required this.name});

  final SharedFile file;

  /// What the document is called.
  final String name;

  /// Names one try to file it: sent again with the same fields, the server
  /// files it once.
  String key = const Uuid().v4();

  // What went along when it was last sent.
  String? _sent;

  /// Filed: it is not sent again.
  bool done = false;

  /// Why it was not filed, where that is about this file alone.
  DocumentUploadFailure? failure;

  /// The largest file the server takes, where it said so.
  int? maxSize;
}

/// Why a folder or a file of a folder upload was not filed, where that is
/// about it alone.
class TreeFailure {
  const TreeFailure({this.file, this.folder, this.maxSize});

  /// Why the file was not filed.
  final DocumentUploadFailure? file;

  /// Why the folder was not filed.
  final FolderFailureKind? folder;

  /// The largest file the server takes, where it is known.
  final int? maxSize;

  /// Neither: the folder it belongs into was not filed.
  bool get parentFailed => file == null && folder == null;

  @override
  String toString() => 'TreeFailure(${file?.name ?? folder?.name ?? 'parent'})';
}

/// What came of uploading a folder.
class TreeUploadResult {
  /// The paths of the files that are filed now.
  final uploaded = <String>[];

  /// The folders that were filed, by their path in the chosen folder.
  final created = <String, int>{};

  /// What was not filed for a reason of its own, by its path.
  final failed = <String, TreeFailure>{};

  /// The person ended the run.
  bool cancelled = false;

  /// What ended the run for everything that was left.
  DocumentUploadFailure? stopped;

  /// A folder the plan counted on is gone: the plan is to be made anew.
  bool replan = false;
}

/// Hears how far a folder upload is: the step that begins, of how many,
/// and what it is about.
typedef TreeProgress = void Function(int step, int total, String path);

/// Waits [delay] unless [cancelled] says so first; `false` when it did.
typedef TreeWait = ThrottleWait;

class _Cancelled implements Exception {
  const _Cancelled();
}

/// How long to wait before the try after [retries] throttled ones.
Duration treeRetryDelay(Duration? said, int retries) =>
    throttleDelay(said, retries);

/// How often one step is tried again after the server throttled it.
const treeRetryMax = throttleRetryMax;

/// Sends a file to the server as a new document, with a connection only,
/// and keeps what the server answers.
class DocumentUploader {
  DocumentUploader({
    required this.api,
    required this.store,
    required this.refresh,
    required this.refreshRights,
    required this.sessionEnded,
  });

  final ApiClient api;
  final AreaStore store;

  /// Reads the documents again.
  final Future<void> Function() refresh;

  /// Reads again what the account may do.
  final Future<void> Function() refreshRights;

  /// The server no longer accepts the sign-in.
  final Future<void> Function() sessionEnded;

  /// What the server takes; throws what the request throws.
  Future<DocumentLimits?> limits() async =>
      DocumentLimits.of(await api.get('/documents/meta/options'));

  /// Files [file] as a document called [name], with what [fields] says
  /// about it besides. [key] names the try: sent again with the same file,
  /// name and fields, the server files it once.
  Future<UploadOutcome> upload(
    File file, {
    required String name,
    required String fileName,
    String? mime,
    Map<String, dynamic> fields = const {},
    required String key,
  }) async {
    int? maxSize;
    int? id;
    DocumentUploadFailure? failure;
    try {
      final limits = await this.limits();
      maxSize = limits?.maxSize;
      failure = await _send(
        file,
        name: name,
        fileName: fileName,
        mime: mime,
        fields: fields,
        key: key,
        limits: limits,
        filed: (document) => id = document,
      );
    } on ApiException catch (error) {
      failure = await _refused(error);
    }
    if (_readAfter(failure)) unawaited(refresh());
    return (failure: failure, maxSize: maxSize, id: id);
  }

  /// Files [items] one after another, each under its own name and with
  /// what [fields] says, and skips those that are filed already.
  /// [onProgress] hears which one is being sent. What is wrong with one
  /// file is kept at it and the next one tried; what would be wrong for
  /// every file ends the run and is the answer.
  Future<DocumentUploadFailure?> uploadAll(
    List<UploadItem> items, {
    Map<String, dynamic> fields = const {},
    void Function(UploadItem item)? onProgress,
  }) async {
    final print = jsonEncode(fields);
    final DocumentLimits? limits;
    try {
      limits = await this.limits();
    } on ApiException catch (error) {
      return _refused(error);
    }
    var filed = false;
    DocumentUploadFailure? stopped;
    for (final item in items) {
      if (item.done) continue;
      // The server refuses a key it knows with other content.
      if (item._sent != null && item._sent != print) {
        item.key = const Uuid().v4();
      }
      item
        .._sent = print
        ..failure = null
        ..maxSize = limits?.maxSize;
      onProgress?.call(item);
      DocumentUploadFailure? failure;
      try {
        failure = await _send(
          File(item.file.path),
          name: item.name,
          fileName: item.file.name,
          mime: item.file.mime,
          fields: fields,
          key: item.key,
          limits: limits,
        );
      } on ApiException catch (error) {
        failure = await _refused(error);
      }
      if (failure == null) {
        item.done = true;
        filed = true;
      } else if (_aboutOneFile(failure)) {
        item.failure = failure;
      } else {
        stopped = failure;
        break;
      }
    }
    if (filed || (stopped != null && _readAfter(stopped))) {
      unawaited(refresh());
    }
    return stopped;
  }

  /// Files what [plan] says: first its folders, parents before what lies
  /// in them, then its files, one after another. [fetch] gets a file of
  /// the chosen folder into the cache of the app; the copy is removed once
  /// it is sent. Every document gets what [fields] says, and the folder it
  /// lay in. What is wrong with one folder or one file is kept at it, and
  /// what belongs into a folder that was not filed is not sent. What would
  /// be wrong for everything ends the run. A throttled step waits as the
  /// server says and is tried again. [cancelled] is asked before every
  /// step.
  Future<TreeUploadResult> uploadTree(
    FolderUploadPlan plan, {
    Map<String, dynamic> fields = const {},
    required Future<({SharedFile? file, DocumentUploadFailure? failure})>
    Function(TreeFile file)
    fetch,
    DocumentLimits? limits,
    TreeProgress? onProgress,
    bool Function() cancelled = neverCancelled,
    TreeWait wait = waitUnlessCancelled,
  }) async {
    final result = TreeUploadResult();
    final creates = plan.creates;
    final uploads = plan.uploads;
    final total = creates.length + uploads.length;
    var step = 0;
    // Where a folder of the plan is on the server.
    final ids = <String, int?>{'root': null};
    final failedRefs = <String>{};
    int? idOf(String ref) => ids.containsKey(ref)
        ? ids[ref]
        : int.tryParse(ref.startsWith('id:') ? ref.substring(3) : '');
    var wrote = false;

    Future<T> patiently<T>(Future<T> Function() send) async {
      var retries = 0;
      while (true) {
        try {
          return await send();
        } on ApiException catch (error) {
          if (error.kind != ApiErrorKind.rateLimited ||
              retries >= treeRetryMax) {
            rethrow;
          }
          final go = await wait(
            treeRetryDelay(error.retryAfter, retries),
            cancelled,
          );
          if (!go || cancelled()) throw const _Cancelled();
          retries++;
        }
      }
    }

    Future<void> stop(DocumentUploadFailure failure) async {
      result
        ..stopped = failure
        ..replan = failure == DocumentUploadFailure.folderMissing;
    }

    folders:
    for (final folder in plan.folders) {
      if (!folder.create) {
        ids[folder.ref] = folder.id;
        continue;
      }
      if (cancelled()) {
        result.cancelled = true;
        break;
      }
      step++;
      if (failedRefs.contains(folder.parentRef)) {
        failedRefs.add(folder.ref);
        result.failed[folder.key] = const TreeFailure();
        continue;
      }
      onProgress?.call(step, total, folder.key);
      final key = const Uuid().v4();
      final parent = idOf(folder.parentRef);
      try {
        final answer = await patiently(
          () => api.post(
            '/documents/folders',
            body: {'name': folder.name, 'parent_id': ?parent},
            idempotencyKey: key,
          ),
        );
        final data = answer is Map<String, dynamic> ? answer['data'] : null;
        final id = data is Map<String, dynamic> ? data['id'] : null;
        if (data is! Map<String, dynamic> || id is! int) {
          failedRefs.add(folder.ref);
          result.failed[folder.key] = const TreeFailure(
            folder: FolderFailureKind.refused,
          );
          continue;
        }
        await store.put(documentsArea, 'folder:$id', data);
        ids[folder.ref] = id;
        result.created[folder.key] = id;
        wrote = true;
      } on _Cancelled {
        result.cancelled = true;
        break;
      } on ApiException catch (error) {
        final kind = folderFailureOf(error).kind;
        switch (kind) {
          case FolderFailureKind.offline:
            await stop(DocumentUploadFailure.offline);
            break folders;
          case FolderFailureKind.unanswered:
            await stop(DocumentUploadFailure.unanswered);
            break folders;
          case FolderFailureKind.temporary:
            await stop(DocumentUploadFailure.temporary);
            break folders;
          case FolderFailureKind.signedOut:
            await sessionEnded();
            await stop(DocumentUploadFailure.signedOut);
            break folders;
          case FolderFailureKind.readOnly:
            await refreshRights();
            await stop(DocumentUploadFailure.readOnly);
            break folders;
          case FolderFailureKind.noAccess:
            await refreshRights();
            await stop(DocumentUploadFailure.noAccess);
            break folders;
          case FolderFailureKind.parentMissing:
            await stop(DocumentUploadFailure.folderMissing);
            break folders;
          case FolderFailureKind.gone ||
              FolderFailureKind.tooDeep ||
              FolderFailureKind.nameTaken ||
              FolderFailureKind.contentChanged ||
              FolderFailureKind.notManageable ||
              FolderFailureKind.busy ||
              FolderFailureKind.partial ||
              FolderFailureKind.invalid ||
              FolderFailureKind.refused:
            failedRefs.add(folder.ref);
            result.failed[folder.key] = TreeFailure(folder: kind);
        }
      }
    }

    if (result.stopped == null && !result.cancelled) {
      for (final item in uploads) {
        if (cancelled()) {
          result.cancelled = true;
          break;
        }
        step++;
        if (failedRefs.contains(item.folderRef)) {
          result.failed[item.path] = const TreeFailure();
          continue;
        }
        onProgress?.call(step, total, item.path);
        final got = await fetch(item.file);
        final copy = got.file;
        if (copy == null) {
          result.failed[item.path] = TreeFailure(
            file: got.failure ?? DocumentUploadFailure.unreadable,
            maxSize: limits?.maxSize,
          );
          continue;
        }
        final folderId = idOf(item.folderRef);
        final key = const Uuid().v4();
        DocumentUploadFailure? failure;
        try {
          failure = await patiently(
            () => _send(
              File(copy.path),
              name: item.name,
              fileName: item.fileName,
              mime: item.file.mime ?? copy.mime,
              fields: {
                for (final MapEntry(:key, :value) in fields.entries)
                  if (key != 'folder_id') key: value,
                'folder_id': ?folderId,
              },
              key: key,
              limits: limits,
            ),
          );
        } on _Cancelled {
          result.cancelled = true;
          break;
        } on ApiException catch (error) {
          failure = await _refused(error);
        } finally {
          try {
            await File(copy.path).delete();
          } on FileSystemException {
            // The cache is the system's to clear anyway.
          }
        }
        if (failure == null) {
          result.uploaded.add(item.path);
          wrote = true;
        } else if (_aboutOneFile(failure)) {
          result.failed[item.path] = TreeFailure(
            file: failure,
            maxSize: limits?.maxSize,
          );
        } else {
          await stop(failure);
          break;
        }
      }
    }

    // The plan that follows is made against what is there now.
    if (wrote ||
        result.replan ||
        result.stopped == DocumentUploadFailure.unanswered) {
      try {
        await refresh();
      } on Exception {
        // The next sync brings it.
      }
    }
    return result;
  }

  /// Whether the documents are read again after an upload that ended with
  /// [failure]: when it went through, also where the answer could not be
  /// read, and when the device may be behind.
  bool _readAfter(DocumentUploadFailure? failure) =>
      failure == null ||
      failure == DocumentUploadFailure.unanswered ||
      failure == DocumentUploadFailure.folderMissing;

  /// Reads [file], checks it against [limits] and sends it; keeps what
  /// the server answers and tells [filed] the number of the document.
  /// Throws what the request throws.
  Future<DocumentUploadFailure?> _send(
    File file, {
    required String name,
    required String fileName,
    required String? mime,
    required Map<String, dynamic> fields,
    required String key,
    required DocumentLimits? limits,
    void Function(int document)? filed,
  }) async {
    final type = uploadTypeOf(fileName, mime);
    final List<int> bytes;
    try {
      bytes = await file.readAsBytes();
    } on FileSystemException {
      return DocumentUploadFailure.unreadable;
    }
    if (bytes.isEmpty) return DocumentUploadFailure.empty;
    if (limits != null) {
      if (bytes.length > limits.maxSize) return DocumentUploadFailure.tooLarge;
      if (!limits.types.contains(type)) {
        return DocumentUploadFailure.typeNotAllowed;
      }
    }
    final Object? answer;
    try {
      answer = await api.post(
        '/documents',
        body: {
          ...fields,
          'name': name.trim(),
          'original_name': fileName.trim().isEmpty ? name.trim() : fileName,
          'content_data': 'data:$type;base64,${base64Encode(bytes)}',
        },
        idempotencyKey: key,
      );
    } on ApiException catch (error) {
      // The size was checked against what the server takes: whoever calls
      // the file too large now stands in front of it.
      if (limits != null && error.statusCode == 413) {
        return DocumentUploadFailure.tooLargeInBetween;
      }
      rethrow;
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final rowId = data is Map<String, dynamic> ? documentRowId(data) : null;
    if (data is Map<String, dynamic> && rowId != null) {
      await store.put(documentsArea, rowId, documentRow(data));
      if (data['id'] case final int document) filed?.call(document);
    }
    return null;
  }

  /// What a refusal sets in motion besides its message.
  Future<DocumentUploadFailure> _refused(ApiException error) async {
    final failure = documentUploadFailureOf(error);
    switch (failure) {
      case DocumentUploadFailure.signedOut:
        await sessionEnded();
      case DocumentUploadFailure.readOnly || DocumentUploadFailure.noAccess:
        await refreshRights();
      default:
        break;
    }
    return failure;
  }
}
