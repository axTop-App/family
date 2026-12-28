import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/documents/document_storage_admin.dart';

/// The cases the document storage names only in `storage_code` and its
/// English sentence, and what its state says.
void main() {
  StorageFailure? failureOf(String code, String said, {int status = 400}) =>
      DocumentStorageAdmin.failureOf(
        ApiException(
          ApiErrorKind.rejected,
          statusCode: status,
          message: said,
          storageCode: code,
        ),
      );

  test('the sentences of the server tell the cases apart', () {
    const protected = 'DOCUMENT_STORAGE_CONFIG_PROTECTED';
    expect(
      failureOf(
        protected,
        'Changing WebDAV connection data requires explicit confirmation.',
      ),
      StorageFailure.confirm,
    );
    expect(
      failureOf(
        protected,
        'Required WebDAV connection data cannot be removed while documents '
        'exist.',
      ),
      StorageFailure.required,
    );
    expect(
      failureOf(
        protected,
        'An existing WebDAV document is required for configuration '
        'verification.',
      ),
      StorageFailure.unreadable,
    );
    expect(
      failureOf(
        'DOCUMENT_STORAGE_NOT_CONFIGURED',
        'Google Drive is not connected.',
      ),
      StorageFailure.driveNotReady,
    );
    expect(
      failureOf(
        'DOCUMENT_STORAGE_NOT_CONFIGURED',
        'WebDAV is selected but is not enabled.',
      ),
      StorageFailure.webdavNotReady,
    );
    const invalid = 'DOCUMENT_STORAGE_INVALID_CONFIG';
    expect(
      failureOf(
        invalid,
        'The WebDAV URL must resolve only to public network '
        'addresses.',
      ),
      StorageFailure.privateNetwork,
    );
    expect(
      failureOf(invalid, 'The WebDAV hostname could not be resolved.'),
      StorageFailure.unresolved,
    );
    expect(
      failureOf(invalid, 'The WebDAV base path contains an unsafe segment.'),
      StorageFailure.invalidPath,
    );
    expect(
      failureOf(invalid, 'WebDAV enabled must be true, false, 1, or 0.'),
      StorageFailure.other,
    );
    expect(
      DocumentStorageAdmin.failureOf(
        const ApiException(
          ApiErrorKind.server,
          statusCode: 502,
          reason: 'documents_storage_failed',
          detail: 'HTTP 401',
        ),
      ),
      StorageFailure.remote,
    );
    expect(
      DocumentStorageAdmin.failureOf(
        const ApiException(ApiErrorKind.forbidden, reason: 'admin_required'),
      ),
      isNull,
    );
  });

  test('a folder of the environment wins over the choice', () {
    final config = StorageConfig.of({
      'data': {
        'selected_upload_backend': 'webdav',
        'active_upload_backend': 'local_folder',
        'local_path': '/srv/docs',
        'enabled': true,
        'configured': true,
        'env_controlled': {'enabled': false, 'url': true},
        'google_drive': {'configured': true, 'connected': false},
      },
    });

    expect(config.selected, StorageBackend.webdav);
    expect(config.active, StorageBackend.localFolder);
    expect(config.localPath, '/srv/docs');
    expect(config.fixed, {'url'});
    expect(config.offers(StorageBackend.webdav), isTrue);
    expect(config.offers(StorageBackend.drive), isFalse);
  });

  test('the password goes only where one was typed', () {
    const current = StorageConfig(
      url: 'https://dav.example.org',
      username: 'anna',
      path: 'docs',
      passwordSet: true,
      webdavDocuments: 1,
      fixed: {'enabled'},
    );
    const same = WebdavDraft(
      enabled: true,
      url: 'https://dav.example.org',
      username: 'anna',
      path: 'docs',
    );

    expect(same.body(current), {
      'url': 'https://dav.example.org',
      'username': 'anna',
      'path': 'docs',
    });
    expect(same.touchesDocuments(current), isFalse);
    const typed = WebdavDraft(
      enabled: true,
      url: 'https://dav.example.org',
      username: 'anna',
      path: 'docs',
      password: 'neu',
    );
    expect(typed.touchesDocuments(current), isTrue);
  });
}
