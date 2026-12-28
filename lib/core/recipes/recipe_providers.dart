import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';

/// The services recipes can be mirrored from.
enum RecipeService {
  mealie('mealie'),
  tandoor('tandoor');

  const RecipeService(this.wire);

  final String wire;

  static RecipeService of(Object? value) =>
      value == 'tandoor' ? tandoor : mealie;
}

/// Why a run or a refusal failed, as the server names it in `reason`. The
/// page words each case itself, never with the server's sentence.
enum RecipeProviderFailure {
  gone('recipe_providers_account_not_found'),
  urlInvalid('recipe_providers_url_invalid'),
  externalUrlInvalid('recipe_providers_external_url_invalid'),
  privateNetwork('recipe_providers_private_network'),
  connectionFailed('recipe_providers_connection_failed'),
  exists('recipe_providers_account_exists'),
  syncAuth('recipe_providers_sync_auth_failed'),
  syncWrongUrl('recipe_providers_sync_wrong_url'),
  syncStatus('recipe_providers_sync_http_status'),
  syncTimeout('recipe_providers_sync_timeout'),
  syncUnreachable('recipe_providers_sync_unreachable'),
  syncCertificate('recipe_providers_sync_certificate'),
  syncBadResponse('recipe_providers_sync_bad_response'),

  /// A run failed without a case the app knows.
  syncUnknown(null);

  const RecipeProviderFailure(this.reason);

  final String? reason;

  static RecipeProviderFailure? of(String? reason) {
    if (reason == null) return null;
    for (final failure in values) {
      if (failure.reason == reason) return failure;
    }
    return null;
  }
}

/// A recipe service account as `GET /recipe-providers/status` lists it.
class RecipeProvider {
  const RecipeProvider({
    required this.id,
    required this.name,
    required this.service,
    required this.url,
    this.externalUrl,
    this.enabled = true,
    this.lastSync,
    this.failure,
    this.failureStatus,
    this.recipes = 0,
  });

  static RecipeProvider? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final name = row['name'];
    if (id is! int || name is! String) return null;
    final url = row['baseUrl'];
    final external = row['externalUrl'];
    final last = row['lastSync'];
    final error = row['lastError'];
    final params = row['lastErrorParams'];
    final status = params is Map ? params['status'] : null;
    final count = row['recipeCount'];
    final failed = error is String && error.isNotEmpty;
    return RecipeProvider(
      id: id,
      name: name,
      service: RecipeService.of(row['provider']),
      url: url is String ? url : '',
      externalUrl: external is String && external.isNotEmpty ? external : null,
      enabled: row['enabled'] != false && row['enabled'] != 0,
      lastSync: last is String ? DateTime.tryParse(last) : null,
      failure: failed
          ? RecipeProviderFailure.of(row['lastErrorReason'] as String?) ??
                RecipeProviderFailure.syncUnknown
          : null,
      failureStatus: failed && status is int ? status : null,
      recipes: count is int ? count : 0,
    );
  }

  final int id;
  final String name;
  final RecipeService service;
  final String url;

  /// Where the "open in" links lead; `null` uses [url].
  final String? externalUrl;
  final bool enabled;
  final DateTime? lastSync;

  /// Why the last run failed; `null` while the last run went well.
  final RecipeProviderFailure? failure;

  /// For [RecipeProviderFailure.syncStatus]: the status the service gave.
  final int? failureStatus;

  /// How many recipes are mirrored from this account.
  final int recipes;
}

/// What the form holds for a new account.
class RecipeProviderDraft {
  const RecipeProviderDraft({
    required this.service,
    required this.name,
    required this.url,
    required this.token,
    this.externalUrl = '',
  });

  final RecipeService service;
  final String name;
  final String url;
  final String externalUrl;

  /// Sent as typed.
  final String token;

  bool get complete =>
      name.trim().isNotEmpty && url.trim().isNotEmpty && token.isNotEmpty;

  Map<String, Object?> get body => {
    'provider': service.wire,
    'name': name.trim(),
    'base_url': url.trim(),
    if (externalUrl.trim().isNotEmpty) 'external_url': externalUrl.trim(),
    'api_token': token,
  };
}

class RecipeProviderException implements Exception {
  const RecipeProviderException(this.failure);

  final RecipeProviderFailure failure;

  @override
  String toString() => 'RecipeProviderException(${failure.name})';
}

/// The recipe service accounts of the household, with the administration
/// (measured: a device gets 403 `device_credential`, a member 403
/// `admin_required`; only the status is open to them).
class RecipeProviders {
  RecipeProviders(this._ref);

  final Ref _ref;

  Future<T> _run<T>(Future<T> Function(ApiClient api) action) =>
      _ref.read(ownAccountProvider).administered((api) async {
        try {
          return await action(api);
        } on ApiException catch (e) {
          final failure = RecipeProviderFailure.of(e.reason);
          if (failure != null) throw RecipeProviderException(failure);
          rethrow;
        }
      });

  Future<List<RecipeProvider>> status() => _run((api) async {
    final answer = await api.get('/recipe-providers/status');
    final rows = answer is Map ? answer['data'] : null;
    return [
      if (rows is List)
        for (final row in rows) ?RecipeProvider.of(row),
    ];
  });

  /// The server tries the connection first.
  Future<void> add(RecipeProviderDraft draft) =>
      _run((api) => api.post('/recipe-providers/accounts', body: draft.body));

  Future<void> setEnabled(RecipeProvider account, {required bool enabled}) =>
      _run(
        (api) => api.patch(
          '/recipe-providers/accounts/${account.id}',
          body: {'enabled': enabled},
        ),
      );

  /// An empty [url] leads the links to the server address again.
  Future<void> setExternalUrl(RecipeProvider account, String url) => _run(
    (api) => api.patch(
      '/recipe-providers/accounts/${account.id}',
      body: {'external_url': url.trim()},
    ),
  );

  Future<void> remove(RecipeProvider account) =>
      _run((api) => api.delete('/recipe-providers/accounts/${account.id}'));

  /// Answers 200 also where the run failed; throws the case then.
  Future<void> sync(RecipeProvider account) => _run((api) async {
    final answer = await api.post(
      '/recipe-providers/accounts/${account.id}/sync',
    );
    final data = answer is Map ? answer['data'] : null;
    if (data is Map && data['failed'] == true) {
      throw RecipeProviderException(
        RecipeProviderFailure.of(data['reason'] as String?) ??
            RecipeProviderFailure.syncUnknown,
      );
    }
  });
}

final recipeProvidersProvider = Provider<RecipeProviders>(RecipeProviders.new);
