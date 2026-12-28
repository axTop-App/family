// The Immich server the photo screensaver of the wall displays shows
// pictures from. Only an admin sets it up, with the administration; the
// key stays on the server (measured on 19.12.2026).

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_exception.dart';

/// The fields of the setup, as the server names them in `envControlled`.
enum ImmichField { url, apiKey, albumId }

/// The setup as `GET /screensaver/config` names it, without the key.
class ImmichConfig {
  const ImmichConfig({
    this.url = '',
    this.albumId = '',
    this.apiKeySet = false,
    this.enabled = false,
    this.fromEnvironment = const {},
  });

  factory ImmichConfig.of(Object? data) {
    if (data is! Map) return const ImmichConfig();
    final env = data['envControlled'];
    String text(Object? value) => value is String ? value : '';
    return ImmichConfig(
      url: text(data['url']),
      albumId: text(data['albumId']),
      apiKeySet: data['apiKeySet'] == true,
      enabled: data['enabled'] == true,
      fromEnvironment: {
        if (env is Map)
          for (final field in ImmichField.values)
            if (env[field.name] == true) field,
      },
    );
  }

  final String url;
  final String albumId;
  final bool apiKeySet;

  /// URL and key are set: the screensaver asks Immich for pictures.
  final bool enabled;

  /// Fields the server takes from its environment: they cannot be changed
  /// here and are not sent.
  final Set<ImmichField> fromEnvironment;

  bool locked(ImmichField field) => fromEnvironment.contains(field);
}

/// What does not fit, at one field, as the server checks it.
enum ImmichProblem { urlInvalid, albumIdInvalid, apiKeyInvalid }

/// The longest URL and key the server takes.
const immichUrlMax = 2048;
const immichApiKeyMax = 1000;

final _http = RegExp(r'^https?://', caseSensitive: false);

/// An album id as the server takes it (`SCREENSAVER_PHOTO_ID_PATTERN`).
final immichAlbumId = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-'
  r'[0-9a-fA-F]{12}$',
);

/// The URL as the server keeps it: trimmed, without slashes at the end.
String immichUrlOf(String text) {
  var url = text.trim();
  while (url.endsWith('/')) {
    url = url.substring(0, url.length - 1);
  }
  return url;
}

/// The entries of the form, measured against what was loaded.
class ImmichDraft {
  const ImmichDraft({
    required this.loaded,
    this.url = '',
    this.apiKey = '',
    this.albumId = '',
  });

  factory ImmichDraft.of(ImmichConfig config) =>
      ImmichDraft(loaded: config, url: config.url, albumId: config.albumId);

  final ImmichConfig loaded;
  final String url;

  /// Empty keeps the stored key.
  final String apiKey;
  final String albumId;

  bool _free(ImmichField field) => !loaded.locked(field);

  /// The checks of the server, for the fields that are sent; one problem
  /// per field.
  Set<ImmichProblem> check() {
    final address = immichUrlOf(url);
    final album = albumId.trim();
    return {
      if (_free(ImmichField.url) &&
          address.isNotEmpty &&
          (!_http.hasMatch(address) || address.length > immichUrlMax))
        ImmichProblem.urlInvalid,
      if (_free(ImmichField.albumId) &&
          album.isNotEmpty &&
          !immichAlbumId.hasMatch(album))
        ImmichProblem.albumIdInvalid,
      if (_free(ImmichField.apiKey) && apiKey.length > immichApiKeyMax)
        ImmichProblem.apiKeyInvalid,
    };
  }

  /// What `PUT /screensaver/config` gets: the free fields; the key only
  /// when one was typed.
  Map<String, Object> get body => {
    if (_free(ImmichField.url)) 'url': immichUrlOf(url),
    if (_free(ImmichField.albumId)) 'albumId': albumId.trim(),
    if (_free(ImmichField.apiKey) && apiKey.isNotEmpty) 'apiKey': apiKey,
  };

  bool get changed =>
      immichUrlOf(url) != loaded.url ||
      albumId.trim() != loaded.albumId ||
      apiKey.isNotEmpty;
}

/// The server refused an entry; [problem] says which, `null` for any other
/// reason.
class ImmichSettingsException implements Exception {
  const ImmichSettingsException(this.problem);

  final ImmichProblem? problem;

  @override
  String toString() => 'ImmichSettingsException(${problem?.name})';
}

/// How the test of the connection went.
sealed class ImmichTestOutcome {
  const ImmichTestOutcome();
}

/// Immich answered with pictures.
class ImmichTestOk extends ImmichTestOutcome {
  const ImmichTestOk();
}

/// URL or key are missing.
class ImmichTestNotConfigured extends ImmichTestOutcome {
  const ImmichTestNotConfigured();
}

/// Immich refused the key.
class ImmichTestKeyRejected extends ImmichTestOutcome {
  const ImmichTestKeyRejected();
}

/// Immich answered with another error [status].
class ImmichTestStatus extends ImmichTestOutcome {
  const ImmichTestStatus(this.status);

  final int status;
}

/// The server could not reach Immich.
class ImmichTestUnreachable extends ImmichTestOutcome {
  const ImmichTestUnreachable();
}

/// Anything else.
class ImmichTestFailed extends ImmichTestOutcome {
  const ImmichTestFailed();
}

/// The server gives Immich 12 s; the test is awaited longer than a usual
/// answer.
const immichTestWait = Duration(seconds: 30);

/// The Immich setup of the server, for an admin with the administration
/// signed in.
class ImmichSettings {
  ImmichSettings(this._ref);

  final Ref _ref;

  Future<ImmichConfig> config() => _ref
      .read(ownAccountProvider)
      .administered(
        (api) async =>
            ImmichConfig.of(_data(await api.get('/screensaver/config'))),
      );

  /// Saves [draft] and answers the setup as the server keeps it.
  Future<ImmichConfig> save(ImmichDraft draft) =>
      _ref.read(ownAccountProvider).administered((api) async {
        try {
          await api.put('/screensaver/config', body: draft.body);
        } on ApiException catch (e) {
          if (e.statusCode != 400) rethrow;
          throw ImmichSettingsException(switch (e.reason) {
            'immich_url_invalid' => ImmichProblem.urlInvalid,
            'immich_album_id_invalid' => ImmichProblem.albumIdInvalid,
            'immich_api_key_invalid' => ImmichProblem.apiKeyInvalid,
            _ => null,
          });
        }
        // The answer names only whether it is enabled; the page shows all.
        return ImmichConfig.of(_data(await api.get('/screensaver/config')));
      });

  Future<ImmichTestOutcome> test() =>
      _ref.read(ownAccountProvider).administered((api) async {
        try {
          final result = _data(
            await api.post(
              '/screensaver/test',
              body: const {},
              within: immichTestWait,
            ),
          );
          return result is Map && result['ok'] == true
              ? const ImmichTestOk()
              : const ImmichTestFailed();
        } on ApiException catch (e) {
          // Immich's failures come as 502; they are not the connection to
          // the own server.
          switch (e.reason) {
            case 'immich_not_configured':
              return const ImmichTestNotConfigured();
            case 'immich_api_key_rejected':
              return const ImmichTestKeyRejected();
            case 'immich_http_status':
              final status = e.params?['status'];
              return status is int
                  ? ImmichTestStatus(status)
                  : const ImmichTestFailed();
            case 'immich_unreachable':
              return const ImmichTestUnreachable();
          }
          if (e.statusCode == 400 || e.statusCode == 502) {
            return const ImmichTestFailed();
          }
          rethrow;
        }
      });

  static Object? _data(Object? answer) => answer is Map ? answer['data'] : null;
}

final immichSettingsProvider = Provider<ImmichSettings>(ImmichSettings.new);
