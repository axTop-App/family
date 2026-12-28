import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';

/// Where the server keeps documents, as `selected_upload_backend` and
/// `active_upload_backend` of `/documents/storage/config` name it.
enum StorageBackend {
  /// In the database, the server's default.
  database('local'),
  webdav('webdav'),
  drive('google_drive'),

  /// A folder the server's environment mounts; it wins over the choice and
  /// is never chosen here.
  localFolder('local_folder');

  const StorageBackend(this.wire);

  final String wire;

  static StorageBackend of(Object? value) => switch (value) {
    'webdav' => webdav,
    'google_drive' => drive,
    'local_folder' => localFolder,
    _ => database,
  };
}

/// Google Drive as storage of the documents.
class DriveStorage {
  const DriveStorage({
    this.configured = false,
    this.connected = false,
    this.email,
    this.folder = 'Yuvomi/Documents',
    this.documents = 0,
    this.lastTest,
    this.lastError,
    this.canDisconnect = true,
  });

  static DriveStorage of(Object? row) {
    if (row is! Map) return const DriveStorage();
    final email = row['account_email'];
    final folder = row['folder_name'];
    final count = row['document_count'];
    final test = row['last_test'];
    final error = row['last_error'];
    return DriveStorage(
      configured: row['configured'] == true,
      connected: row['connected'] == true,
      email: email is String && email.isNotEmpty ? email : null,
      folder: folder is String && folder.isNotEmpty
          ? folder
          : 'Yuvomi/Documents',
      documents: count is int ? count : 0,
      lastTest: test is String ? DateTime.tryParse(test) : null,
      lastError: error is String && error.isNotEmpty ? error : null,
      canDisconnect: row['can_disconnect'] != false,
    );
  }

  /// Whether the server's `.env` names the sign-in with Google.
  final bool configured;
  final bool connected;
  final String? email;
  final String folder;

  /// How many documents lie in Drive.
  final int documents;
  final DateTime? lastTest;
  final String? lastError;

  /// `false` while documents lie in Drive.
  final bool canDisconnect;

  bool get ready => configured && connected;
}

/// What `GET /documents/storage/config` says.
class StorageConfig {
  const StorageConfig({
    this.enabled = false,
    this.configured = false,
    this.selected = StorageBackend.database,
    this.active = StorageBackend.database,
    this.target,
    this.localPath = '/documents',
    this.webdavDocuments = 0,
    this.drive = const DriveStorage(),
    this.lastTest,
    this.lastError,
    this.url = '',
    this.username = '',
    this.path = '',
    this.passwordSet = false,
    this.fixed = const {},
  });

  static StorageConfig of(Object? answer) {
    final data = answer is Map ? answer['data'] : null;
    if (data is! Map) return const StorageConfig();
    String text(String key) => data[key] is String ? data[key] as String : '';
    final env = data['env_controlled'];
    final target = data['effective_target'];
    final count = data['webdav_document_count'];
    final test = data['last_test'];
    final error = data['last_error'];
    final enabled = data['enabled'] == true;
    final local = text('local_path');
    return StorageConfig(
      enabled: enabled,
      configured: data['configured'] == true,
      selected: data['selected_upload_backend'] == null
          ? (enabled ? StorageBackend.webdav : StorageBackend.database)
          : StorageBackend.of(data['selected_upload_backend']),
      active: StorageBackend.of(
        data['active_upload_backend'] ?? data['selected_upload_backend'],
      ),
      target: target is String && target.isNotEmpty ? target : null,
      localPath: local.isEmpty ? '/documents' : local,
      webdavDocuments: count is int ? count : 0,
      drive: DriveStorage.of(data['google_drive']),
      lastTest: test is String ? DateTime.tryParse(test) : null,
      lastError: error is String && error.isNotEmpty ? error : null,
      url: text('url'),
      username: text('username'),
      path: text('base_path'),
      passwordSet: data['password_configured'] == true,
      fixed: {
        if (env is Map)
          for (final MapEntry(:key, :value) in env.entries)
            if (key is String && value == true) key,
      },
    );
  }

  /// WebDAV switched on.
  final bool enabled;

  /// WebDAV has address, user, password and path.
  final bool configured;

  /// The upload target chosen, and the one new documents go to: a folder
  /// of the environment wins over the choice.
  final StorageBackend selected;
  final StorageBackend active;

  /// Where new documents go, as the server names it.
  final String? target;
  final String localPath;

  /// How many documents lie on WebDAV.
  final int webdavDocuments;
  final DriveStorage drive;

  /// The last test and error of WebDAV.
  final DateTime? lastTest;
  final String? lastError;

  final String url;
  final String username;
  final String path;

  /// Whether a password is kept; it is never sent back.
  final bool passwordSet;

  /// Fields the server's environment sets: `enabled`, `url`, `username`,
  /// `password`, `path`. They cannot be changed here.
  final Set<String> fixed;

  bool get webdavReady => enabled && configured;

  /// Whether [backend] may be chosen as upload target.
  bool offers(StorageBackend backend) => switch (backend) {
    StorageBackend.database => true,
    StorageBackend.webdav => webdavReady,
    StorageBackend.drive => drive.ready,
    StorageBackend.localFolder => false,
  };
}

/// The WebDAV fields as the page holds them.
class WebdavDraft {
  const WebdavDraft({
    required this.enabled,
    required this.url,
    required this.username,
    required this.path,
    this.password = '',
  });

  final bool enabled;
  final String url;
  final String username;
  final String path;

  /// A new password; empty keeps the one the server has.
  final String password;

  /// What `PUT /documents/storage/config` and `POST …/test` get: what the
  /// environment does not set, the password only where one was typed.
  Map<String, Object?> body(StorageConfig current) => {
    if (!current.fixed.contains('enabled')) 'enabled': enabled,
    if (!current.fixed.contains('url')) 'url': url.trim(),
    if (!current.fixed.contains('username')) 'username': username.trim(),
    if (!current.fixed.contains('path')) 'path': path.trim(),
    if (!current.fixed.contains('password') && password.isNotEmpty)
      'password': password,
  };

  /// Whether saving changes how existing documents on WebDAV are reached,
  /// which the server lets through only when confirmed.
  bool touchesDocuments(StorageConfig current) {
    if (current.webdavDocuments < 1) return false;
    final sent = body(current);
    return (sent.containsKey('url') && sent['url'] != current.url) ||
        (sent.containsKey('username') &&
            sent['username'] != current.username) ||
        (sent.containsKey('path') && sent['path'] != current.path) ||
        sent.containsKey('password');
  }
}

/// Why the document storage did not do what was asked.
enum StorageFailure {
  /// Changing how existing documents are reached wants a confirmation.
  confirm,

  /// The new data cannot read an existing document.
  unreadable,

  /// Address, user, password or path cannot go while documents lie there.
  required,

  /// WebDAV must stay switched on and complete while it is the target.
  webdavNotReady,

  /// Google Drive is not connected.
  driveNotReady,

  /// The address names the server's own network.
  privateNetwork,

  /// The name of the server does not resolve.
  unresolved,
  invalidUrl,
  invalidPath,

  /// The WebDAV server or Google refused or could not be reached.
  remote,

  /// Something else; [StorageException.message] has the server's words.
  other,
}

class StorageException implements Exception {
  const StorageException(this.failure, {this.detail, this.message});

  final StorageFailure failure;

  /// With [StorageFailure.remote]: the class, as `HTTP 401` or
  /// `ECONNREFUSED`.
  final String? detail;

  /// With [StorageFailure.other]: the server's own sentence.
  final String? message;

  @override
  String toString() => 'StorageException($failure, $detail, $message)';
}

/// The document storage of the household, read and set with the
/// administration: a signed-in device may not (403 `device_credential`).
class DocumentStorageAdmin {
  DocumentStorageAdmin(this._ref);

  final Ref _ref;

  Future<StorageConfig> load() => _run(
    (api) async => StorageConfig.of(await api.get('/documents/storage/config')),
  );

  /// Lets the server write, read and delete a probe with [draft].
  Future<void> test(WebdavDraft draft, StorageConfig current) => _run(
    (api) => api.post('/documents/storage/test', body: draft.body(current)),
  );

  Future<StorageConfig> save(
    WebdavDraft draft,
    StorageConfig current, {
    bool confirmed = false,
  }) => _put({
    ...draft.body(current),
    'confirm_existing_access': ?confirmed ? true : null,
  });

  /// Where new documents go from now on.
  Future<StorageConfig> choose(StorageBackend backend) =>
      _put({'selected_upload_backend': backend.wire});

  Future<void> testDrive() => _run(
    (api) => api.post('/documents/storage/google-drive/test', body: const {}),
  );

  Future<void> disconnectDrive() =>
      _run((api) => api.delete('/documents/storage/google-drive/disconnect'));

  Future<StorageConfig> _put(Map<String, Object?> body) => _run(
    (api) async => StorageConfig.of(
      await api.put('/documents/storage/config', body: body),
    ),
  );

  Future<T> _run<T>(Future<T> Function(ApiClient api) action) =>
      _ref.read(ownAccountProvider).administered((api) async {
        try {
          return await action(api);
        } on ApiException catch (e) {
          final failure = failureOf(e);
          if (failure == null) rethrow;
          throw StorageException(
            failure,
            detail: e.detail,
            message: failure == StorageFailure.other ? e.message : null,
          );
        }
      });

  /// The server names these cases only in `storage_code` and its English
  /// sentence, not in `reason`.
  static StorageFailure? failureOf(ApiException e) {
    final code = e.storageCode;
    final said = e.message ?? '';
    if (e.reason == 'documents_storage_failed' ||
        code == 'DOCUMENT_STORAGE_CONNECTION_TEST_FAILED') {
      return StorageFailure.remote;
    }
    switch (code) {
      case 'DOCUMENT_STORAGE_CONFIG_PROTECTED':
        if (said.contains('confirmation')) return StorageFailure.confirm;
        if (said.contains('cannot be removed')) return StorageFailure.required;
        return StorageFailure.unreadable;
      case 'DOCUMENT_STORAGE_NOT_CONFIGURED':
        return said.contains('Google Drive')
            ? StorageFailure.driveNotReady
            : StorageFailure.webdavNotReady;
      case 'DOCUMENT_STORAGE_INVALID_CONFIG':
        if (said.contains('private network') ||
            said.contains('public network')) {
          return StorageFailure.privateNetwork;
        }
        if (said.contains('resolve')) return StorageFailure.unresolved;
        if (said.contains('base path')) return StorageFailure.invalidPath;
        if (said.contains('URL')) return StorageFailure.invalidUrl;
        return StorageFailure.other;
      case final String _:
        return StorageFailure.other;
    }
    return null;
  }
}

final documentStorageAdminProvider = Provider<DocumentStorageAdmin>(
  DocumentStorageAdmin.new,
);
