import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_defaults.dart' show TaskVisibility;
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../db/database.dart';
import '../documents/document_uploader.dart';
import '../providers.dart';
import '../share/shared_content.dart' show SharedFile;

/// The folder a file uploaded for a task goes to, as the web app names it.
const taskDocumentsFolderKey = 'tasks';

/// Why the documents of a task could not be read, attached or detached.
enum TaskDocumentFailure {
  /// No connection to the server.
  offline,

  /// The account may not read documents (`cross_module_access`).
  noDocuments,

  /// Somebody else's locked task, or the account may only read tasks.
  locked,

  /// The task is gone or no longer visible.
  gone,

  /// The server no longer knows this device.
  ended,

  /// Refused for another reason; the server's text is the detail.
  refused,
}

class TaskDocumentException implements Exception {
  const TaskDocumentException(this.failure, {this.detail});

  final TaskDocumentFailure failure;
  final String? detail;

  @override
  String toString() => 'TaskDocumentException(${failure.name}, $detail)';
}

/// A document linked to a task, as far as the account sees it.
class TaskDocument {
  const TaskDocument({
    required this.id,
    required this.name,
    this.mimeType,
    this.fileSize,
  });

  factory TaskDocument.fromJson(Map<String, dynamic> json) => TaskDocument(
    id: json['id'] as int,
    name: json['name'] as String? ?? json['original_name'] as String? ?? '',
    mimeType: json['mime_type'] as String?,
    fileSize: json['file_size'] as int?,
  );

  final int id;
  final String name;
  final String? mimeType;
  final int? fileSize;
}

List<TaskDocument> taskDocumentsOf(Object? answer) {
  final data = answer is Map ? answer['data'] : null;
  if (data is! List) return const [];
  return [
    for (final row in data.whereType<Map<String, dynamic>>())
      if (row['id'] is int) TaskDocument.fromJson(row),
  ];
}

/// Who sees a file uploaded for [task]: whoever sees the task, as in the
/// web app. For "only those involved" these are the people it is assigned
/// to and the person who created it.
Map<String, dynamic> taskDocumentVisibility(TaskRow task) {
  switch (TaskVisibility.of(task.visibility)) {
    case TaskVisibility.private:
      return {'visibility': 'private'};
    case TaskVisibility.assignees:
      final people = <int>{
        for (final id in jsonDecode(task.assigneeIds) as List)
          if (id is int) id,
        ?task.createdBy,
      };
      return {
        'visibility': 'restricted',
        'allowed_member_ids': [...people],
      };
    default:
      return {'visibility': 'family'};
  }
}

/// Reads, attaches and detaches the documents of a task; at once, not
/// through the waiting changes, as the web app does when it saves.
class TaskDocuments {
  TaskDocuments(this._ref);

  final Ref _ref;

  Future<List<TaskDocument>> linked(int serverId) async =>
      taskDocumentsOf(await _call((api) => api.get(_path(serverId))));

  /// Links [document] to the task as well; the list is read afresh, so
  /// that what somebody else linked meanwhile stays.
  Future<List<TaskDocument>> attach(int serverId, int document) async {
    final now = await linked(serverId);
    if (now.any((d) => d.id == document)) return now;
    return _put(serverId, [for (final d in now) d.id, document]);
  }

  /// Unlinks [document]; the document itself stays.
  Future<List<TaskDocument>> detach(int serverId, int document) async {
    final now = await linked(serverId);
    if (!now.any((d) => d.id == document)) return now;
    return _put(serverId, [
      for (final d in now)
        if (d.id != document) d.id,
    ]);
  }

  /// The server replaces only what the account sees: somebody else's
  /// private document stays linked.
  Future<List<TaskDocument>> _put(int serverId, List<int> ids) async =>
      taskDocumentsOf(
        await _call(
          (api) => api.put(_path(serverId), body: {'document_ids': ids}),
        ),
      );

  String _path(int serverId) => '/tasks/$serverId/documents';

  Future<dynamic> _call(Future<dynamic> Function(ApiClient api) send) async {
    var api = _ref.read(apiClientProvider);
    if (api == null) {
      // The sign-in may still be on its way when the page opens.
      await _ref.read(authProvider.future);
      api = _ref.read(apiClientProvider);
    }
    if (api == null) {
      throw const TaskDocumentException(TaskDocumentFailure.ended);
    }
    try {
      return await send(api);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const TaskDocumentException(TaskDocumentFailure.ended);
      }
      if (e.isTransient) {
        throw const TaskDocumentException(TaskDocumentFailure.offline);
      }
      throw switch (e.reason) {
        'cross_module_access' => const TaskDocumentException(
          TaskDocumentFailure.noDocuments,
        ),
        'tasks_task_not_found' => const TaskDocumentException(
          TaskDocumentFailure.gone,
        ),
        _ when e.kind == ApiErrorKind.forbidden => const TaskDocumentException(
          TaskDocumentFailure.locked,
        ),
        _ when e.kind == ApiErrorKind.notFound => const TaskDocumentException(
          TaskDocumentFailure.gone,
        ),
        _ => TaskDocumentException(
          TaskDocumentFailure.refused,
          detail: e.message,
        ),
      };
    }
  }
}

final taskDocumentsServiceProvider = Provider<TaskDocuments>(TaskDocuments.new);

/// The documents linked to the task the server knows as [serverId].
final taskDocumentsProvider = FutureProvider.autoDispose
    .family<List<TaskDocument>, int>(
      (ref, serverId) =>
          ref.read(taskDocumentsServiceProvider).linked(serverId),
    );

/// Uploads a file for a task and links it. The file is a document after
/// the first step; a second try only links it.
class TaskDocumentUpload {
  TaskDocumentUpload({
    required this.uploader,
    required this.documents,
    required this.task,
    required this.file,
  });

  final DocumentUploader uploader;
  final TaskDocuments documents;
  final TaskRow task;
  final SharedFile file;

  int? _filed;

  /// The file is a document already; what is left is linking it.
  bool get filed => _filed != null;

  Future<
    ({
      DocumentUploadFailure? upload,
      int? maxSize,
      TaskDocumentException? attach,
    })
  >
  run({
    required String name,
    required String category,
    required String folderName,
    required String key,
  }) async {
    var document = _filed;
    if (document == null) {
      final outcome = await uploader.upload(
        File(file.path),
        name: name,
        fileName: file.name,
        mime: file.mime,
        fields: {
          'category': category,
          ...taskDocumentVisibility(task),
          'folder_key': taskDocumentsFolderKey,
          'folder_name': folderName,
        },
        key: key,
      );
      final failure =
          outcome.failure ??
          (outcome.id == null ? DocumentUploadFailure.unanswered : null);
      if (failure != null) {
        return (upload: failure, maxSize: outcome.maxSize, attach: null);
      }
      document = _filed = outcome.id;
    }
    try {
      await documents.attach(task.serverId!, document!);
      return (upload: null, maxSize: null, attach: null);
    } on TaskDocumentException catch (e) {
      return (upload: null, maxSize: null, attach: e);
    }
  }
}
