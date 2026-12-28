import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import 'documents.dart';

/// The systems an account can come from.
enum DmsProvider {
  paperless('paperless'),
  papra('papra');

  const DmsProvider(this.wire);

  final String wire;

  static DmsProvider of(Object? value) => value == 'papra' ? papra : paperless;
}

/// A document management system the household is connected to, as
/// `GET /documents/dms/accounts` lists it. The token never comes back.
class DmsAccount {
  const DmsAccount({
    required this.id,
    required this.name,
    required this.url,
    this.provider = DmsProvider.paperless,
    this.org,
    this.lastCheck,
  });

  static DmsAccount? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final name = row['name'];
    if (id is! int || name is! String) return null;
    final url = row['base_url'];
    final org = row['org_id'];
    final check = row['last_check'];
    return DmsAccount(
      id: id,
      name: name,
      url: url is String ? url : '',
      provider: DmsProvider.of(row['provider']),
      org: org is String && org.isNotEmpty ? org : null,
      lastCheck: check is String ? DateTime.tryParse(check) : null,
    );
  }

  final int id;
  final String name;
  final String url;
  final DmsProvider provider;

  /// Papra's organisation.
  final String? org;

  /// When the connection was last tested.
  final DateTime? lastCheck;
}

/// What the form holds for a new account.
class DmsDraft {
  const DmsDraft({
    required this.provider,
    required this.name,
    required this.url,
    required this.token,
    this.org = '',
  });

  final DmsProvider provider;
  final String name;
  final String url;
  final String token;
  final String org;

  bool get complete =>
      name.trim().isNotEmpty &&
      url.trim().isNotEmpty &&
      token.trim().isNotEmpty &&
      (provider != DmsProvider.papra || org.trim().isNotEmpty);

  Map<String, Object?> get body => {
    'provider': provider.wire,
    'name': name.trim(),
    'base_url': url.trim(),
    'api_token': token.trim(),
    if (provider == DmsProvider.papra) 'org_id': org.trim(),
  };
}

/// What a test of the connection found: the status of the system, or with
/// [detail] why it could not be reached.
class DmsCheck {
  const DmsCheck({required this.ok, this.status = 0, this.detail});

  static DmsCheck of(Object? answer) {
    final data = answer is Map ? answer['data'] : null;
    if (data is! Map) return const DmsCheck(ok: false);
    final status = data['status'];
    final detail = data['detail'];
    return DmsCheck(
      ok: data['ok'] == true,
      status: status is int ? status : 0,
      detail: detail is String && detail.trim().isNotEmpty
          ? detail.trim()
          : null,
    );
  }

  final bool ok;
  final int status;
  final String? detail;
}

/// A document the DMS found, as `GET /documents/dms/search` lists it.
class DmsHit {
  const DmsHit({
    required this.id,
    required this.title,
    this.filename,
    this.created,
    this.url,
  });

  static DmsHit? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    if (id == null) return null;
    final title = row['title'];
    final filename = row['filename'];
    final created = row['created'];
    final url = row['url'];
    return DmsHit(
      id: '$id',
      title: title is String && title.isNotEmpty ? title : '#$id',
      filename: filename is String && filename.isNotEmpty ? filename : null,
      created: created is String ? DateTime.tryParse(created) : null,
      url: url is String ? url : null,
    );
  }

  /// The id in the DMS, as text.
  final String id;
  final String title;
  final String? filename;
  final DateTime? created;
  final String? url;

  /// Where the DMS shows it, if a browser can open that.
  Uri? get address => webAddress(url);
}

enum DmsFailure {
  /// A field is missing; [DmsException.message] has the server's words.
  fieldRequired,
  urlInvalid,

  /// An account with this address exists.
  exists,

  /// The account is gone meanwhile.
  gone,

  /// The DMS document is linked already.
  alreadyLinked,

  /// The DMS has no such document (any more).
  documentGone,

  /// The document lies in a DMS already.
  alreadyStored,

  /// The document is gone meanwhile.
  documentMissing,

  /// The DMS could not be reached, or the search failed.
  unreachable,

  /// The server could not read the file it was to hand over.
  storage,
}

class DmsException implements Exception {
  const DmsException(this.failure, {this.message});

  final DmsFailure failure;
  final String? message;

  @override
  String toString() => 'DmsException($failure, $message)';
}

/// The DMS accounts of the household, with the administration: a signed-in
/// device may not (403 `device_credential`).
class DmsAccounts {
  DmsAccounts(this._ref);

  final Ref _ref;

  Future<List<DmsAccount>> accounts() => _run((api) async {
    final answer = await api.get('/documents/dms/accounts');
    final rows = answer is Map ? answer['data'] : null;
    return [
      if (rows is List)
        for (final row in rows) ?DmsAccount.of(row),
    ];
  });

  Future<DmsAccount?> add(DmsDraft draft) => _run((api) async {
    final answer = await api.post('/documents/dms/accounts', body: draft.body);
    return DmsAccount.of(answer is Map ? answer['data'] : null);
  });

  /// Lets the server ask the system; it answers 200 also where that fails.
  Future<DmsCheck> test(DmsAccount account) => _run(
    (api) async => DmsCheck.of(
      await api.post('/documents/dms/accounts/${account.id}/test'),
    ),
  );

  Future<void> remove(DmsAccount account) =>
      _run((api) => api.delete('/documents/dms/accounts/${account.id}'));

  /// At most 20 documents of [account] that match [query]; an empty
  /// query lists what the DMS gives first.
  Future<List<DmsHit>> search(DmsAccount account, String query) =>
      _run((api) async {
        final answer = await api.get(
          '/documents/dms/search',
          query: {'account_id': '${account.id}', 'q': query.trim()},
        );
        final rows = answer is Map ? answer['data'] : null;
        return [
          if (rows is List)
            for (final row in rows) ?DmsHit.of(row),
        ];
      });

  /// The small picture of [hit]; Paperless has one, Papra not.
  Future<Uint8List> thumbnail(DmsAccount account, DmsHit hit) => _run(
    (api) => api.getBytes(
      '/documents/dms/thumbnail',
      query: {'account_id': account.id, 'dms_document_id': hit.id},
      within: const Duration(seconds: 30),
    ),
  );

  /// Makes [hit] a document of the household, for the family and under
  /// "other", as the web app does; the row of the new document, `null`
  /// where the answer carries none.
  Future<Map<String, dynamic>?> link(DmsAccount account, DmsHit hit) =>
      _run((api) async {
        final answer = await api.post(
          '/documents/dms/link',
          body: {
            'account_id': account.id,
            'dms_document_id': hit.id,
            'category': 'other',
            'visibility': 'family',
          },
        );
        final row = answer is Map ? answer['data'] : null;
        return row is Map<String, dynamic> ? row : null;
      });

  /// Hands the file of document [documentId] to [account]; the DMS takes
  /// it in on its own time.
  Future<void> push(DmsAccount account, int documentId) => _run(
    (api) => api.post(
      '/documents/dms/push',
      body: {'account_id': account.id, 'document_id': documentId},
    ),
  );

  Future<T> _run<T>(Future<T> Function(ApiClient api) action) =>
      _ref.read(ownAccountProvider).administered((api) async {
        try {
          return await action(api);
        } on ApiException catch (e) {
          final failure = switch (e.reason) {
            'dms_field_required' => DmsFailure.fieldRequired,
            'dms_url_invalid' => DmsFailure.urlInvalid,
            'dms_account_exists' => DmsFailure.exists,
            'dms_account_not_found' => DmsFailure.gone,
            'dms_document_already_linked' => DmsFailure.alreadyLinked,
            'dms_document_not_found' => DmsFailure.documentGone,
            'dms_document_already_stored' => DmsFailure.alreadyStored,
            'documents_document_not_found' => DmsFailure.documentMissing,
            'dms_unreachable' => DmsFailure.unreachable,
            'documents_storage_failed' => DmsFailure.storage,
            // The search fails with 502 and no reason.
            null when e.statusCode == 502 => DmsFailure.unreachable,
            _ => null,
          };
          if (failure == null) rethrow;
          throw DmsException(failure, message: e.message);
        }
      });
}

final dmsAccountsProvider = Provider<DmsAccounts>(DmsAccounts.new);
