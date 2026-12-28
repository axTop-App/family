import 'package:http/http.dart' as http;

import 'api_client.dart';
import 'api_exception.dart';
import 'home_network.dart';

/// The lowest `client_api` this app can work with.
const requiredClientApi = 1;

/// What a server says about itself before anyone signs in.
class ServerInfo {
  const ServerInfo({
    required this.server,
    required this.appName,
    required this.clientApi,
    required this.setupRequired,
    required this.passwordLoginEnabled,
    required this.ssoEnabled,
    this.ssoHomeAssistant = false,
    this.passwordResetEnabled = true,
  });

  final Uri server;
  final String appName;
  final int clientApi;
  final bool setupRequired;
  final bool passwordLoginEnabled;
  final bool ssoEnabled;

  /// Whether the single sign-on of the server is Home Assistant. A server
  /// that names no source (before 2.97.0) or another one counts as plain
  /// single sign-on.
  final bool ssoHomeAssistant;

  /// Whether the household sends links to reset a forgotten password. A
  /// server that does not say counts as offering it, as in the web app.
  final bool passwordResetEnabled;

  bool get isSupported => clientApi >= requiredClientApi;
}

class SessionUser {
  const SessionUser({
    required this.id,
    required this.username,
    required this.displayName,
    required this.avatarColor,
    this.role = 'member',
  });

  factory SessionUser.fromJson(Map<String, dynamic> json) => SessionUser(
    id: json['id'] as int,
    username: json['username'] as String? ?? '',
    displayName: json['display_name'] as String? ?? '',
    avatarColor: json['avatar_color'] as String? ?? '#6C3AED',
    role: json['role'] as String? ?? 'member',
  );

  final int id;
  final String username;
  final String displayName;
  final String avatarColor;

  /// `admin` or `member`, as the account is set up in the household. The
  /// server treats a signed-in device as a member whatever this says, so it
  /// opens nothing; it tells the app whom to point to the web app. `member`
  /// for a sign-in that was stored before the app asked for it.
  final String role;

  bool get isAdmin => role == 'admin';

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'display_name': displayName,
    'avatar_color': avatarColor,
    'role': role,
  };
}

/// The signed-in person and what they may do, as `/auth/me` reports it.
class Account {
  const Account({
    required this.user,
    required this.modules,
    this.capabilities = const {},
  });

  factory Account.fromJson(Map<String, dynamic> json) {
    final permissions = json['permissions'];
    Map<String, String> named(String field) {
      final values = permissions is Map<String, dynamic>
          ? permissions[field]
          : null;
      return values is Map<String, dynamic>
          ? values.map((key, value) => MapEntry(key, '$value'))
          : const {};
    }

    return Account(
      user: SessionUser.fromJson(json['user'] as Map<String, dynamic>),
      modules: named('modules'),
      capabilities: named('capabilities'),
    );
  }

  final SessionUser user;

  /// Module key to `write`, `read` or `none`.
  final Map<String, String> modules;

  /// What the account may do beyond reading and writing a module, such as
  /// `calendar_edit_others`: key to `allow` or `none`. Empty for a sign-in
  /// that was stored before the app asked for it.
  final Map<String, String> capabilities;

  Map<String, dynamic> toJson() => {
    'user': user.toJson(),
    'permissions': {'modules': modules, 'capabilities': capabilities},
  };
}

class DeviceCredential {
  const DeviceCredential(this.credential);
  final String credential;
}

/// Thrown by [PasswordSignIn.start] when the account has two-factor
/// authentication turned on and a code has to follow.
class SecondFactorRequired implements Exception {
  const SecondFactorRequired();
}

/// Normalises what a person types as the server address into an origin.
/// Returns `null` when it cannot be read as an http(s) address.
Uri? parseServerAddress(String input) {
  var text = input.trim();
  if (text.isEmpty) return null;
  if (!text.contains('://')) text = 'https://$text';
  final uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty) return null;
  if (uri.scheme != 'https' && uri.scheme != 'http') return null;
  var path = uri.path;
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: path,
  );
}

/// The server of the first invitation link in [text], or `null`. The web app
/// sends such links as `<server>/join?token=…`.
Uri? invitingServer(String text) {
  for (final match in RegExp(r'https?://[^\s<>"]+').allMatches(text)) {
    final raw = match.group(0)!.replaceFirst(RegExp(r'[).,;:!?\]>]+$'), '');
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.host.isEmpty) continue;
    final token = uri.queryParameters['token']?.trim();
    final path = uri.path.endsWith('/')
        ? uri.path.substring(0, uri.path.length - 1)
        : uri.path;
    if (token == null || token.isEmpty || !path.endsWith('/join')) continue;
    final server = parseServerAddress(
      Uri(
        scheme: uri.scheme,
        host: uri.host,
        port: uri.hasPort ? uri.port : null,
        path: path.substring(0, path.length - '/join'.length),
      ).toString(),
    );
    if (server != null) return server;
  }
  return null;
}

/// How many characters a pairing code of a wall display has, without
/// spaces and dashes, which the server ignores like the case.
const displayCodeLength = 10;

/// Whether [code] has the length of a pairing code of a wall display. A
/// code of another length is not sent: it would cost one of the few tries.
bool displayCodeComplete(String code) =>
    code.replaceAll(RegExp(r'[\s-]'), '').length == displayCodeLength;

/// Pairs the device as a wall display with a [code] from the
/// administration and answers the display's credential. [label] names the
/// device there. A code the server does not take is an [ApiException] with
/// status 400.
Future<String> pairDisplay(
  Uri server, {
  required String code,
  String? label,
  http.Client? httpClient,
}) async {
  final api = ApiClient(server: server, httpClient: httpClient);
  try {
    final name = label?.trim();
    await api.post(
      '/displays/pair',
      body: {
        'code': code.trim(),
        'label': name == null || name.isEmpty ? null : name,
      },
    );
    final credential = api.cookie(displayCookie);
    if (credential == null || credential.isEmpty) {
      throw const ApiException(
        ApiErrorKind.protocol,
        message: 'paired without a credential',
      );
    }
    return credential;
  } finally {
    api.close();
  }
}

/// The address goes over the internet without encryption: a password, a code
/// and later the credential could be read on the way.
class UnencryptedServer extends ApiException {
  const UnencryptedServer() : super(ApiErrorKind.rejected);
}

/// Asks a server whether it is a Yuvomi instance this app can use. Every
/// way to sign in comes through here first, so this is where an address
/// without encryption outside the home network ends ([UnencryptedServer]);
/// nothing is sent there.
Future<ServerInfo> probeServer(Uri server, {http.Client? httpClient}) async {
  if (server.scheme != 'https' && !inHomeNetwork(server)) {
    throw const UnencryptedServer();
  }
  final api = ApiClient(server: server, httpClient: httpClient);
  final version = await api.get('/version');
  if (version is! Map<String, dynamic> || version['product'] != 'yuvomi') {
    throw const ApiException(
      ApiErrorKind.protocol,
      message: 'not a Yuvomi server',
    );
  }
  var passwordLogin = true;
  var sso = false;
  var homeAssistant = false;
  try {
    final ways = await api.get('/auth/oidc/config');
    if (ways is Map<String, dynamic>) {
      passwordLogin = ways['password_login_enabled'] != false;
      sso = ways['enabled'] == true;
      homeAssistant = sso && ways['provider'] == 'homeassistant';
    }
  } on ApiException catch (e) {
    // Older servers may not have the route; a password form is the default.
    if (e.isTransient) rethrow;
  }
  return ServerInfo(
    server: server,
    appName: version['app_name'] as String? ?? 'Yuvomi',
    clientApi: version['client_api'] as int? ?? 0,
    setupRequired: version['setup_required'] == true,
    passwordLoginEnabled: passwordLogin,
    ssoEnabled: sso,
    ssoHomeAssistant: homeAssistant,
    passwordResetEnabled: version['password_reset_enabled'] != false,
  );
}

/// Asks [server] to mail a link for a new password to the account named by
/// [identifier], a user name or an e-mail address. The answer is the same
/// whether the account exists or not.
Future<void> requestPasswordReset(
  Uri server,
  String identifier, {
  http.Client? httpClient,
}) async {
  final api = ApiClient(server: server, httpClient: httpClient);
  try {
    await api.post(
      '/auth/forgot-password',
      body: {'identifier': identifier.trim()},
    );
  } finally {
    api.close();
  }
}

/// Whether [token] from a reset link still lets its account choose a new
/// password; the server does not use it up.
Future<bool> checkPasswordReset(
  Uri server,
  String token, {
  http.Client? httpClient,
}) async {
  final api = ApiClient(server: server, httpClient: httpClient);
  try {
    final answer = await api.post(
      '/auth/reset-password/check',
      body: {'token': token},
    );
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    return data is Map<String, dynamic> && data['valid'] == true;
  } finally {
    api.close();
  }
}

/// Why a new password was not taken.
enum PasswordResetFailure {
  /// The link is unknown, used or expired.
  invalidLink,

  /// Fewer than 8 characters.
  tooShort,
}

/// Sets [password] for the account of [token]; the server ends its other
/// sessions. Answers why not where it refused, and throws [ApiException]
/// for anything else.
Future<PasswordResetFailure?> resetPassword(
  Uri server, {
  required String token,
  required String password,
  http.Client? httpClient,
}) async {
  final api = ApiClient(server: server, httpClient: httpClient);
  try {
    await api.post(
      '/auth/reset-password',
      body: {'token': token, 'password': password},
    );
    return null;
  } on ApiException catch (error) {
    if (error.kind != ApiErrorKind.rejected) rethrow;
    return (error.message ?? '').contains('at least 8')
        ? PasswordResetFailure.tooShort
        : PasswordResetFailure.invalidLink;
  } finally {
    api.close();
  }
}

/// The token of a reset link pasted whole (`…/reset-password?token=…`) or
/// alone; `null` where there is none.
String? resetTokenOf(String text) {
  final trimmed = text.trim();
  final inLink = RegExp(r'[?&]token=([A-Za-z0-9_-]+)').firstMatch(trimmed);
  if (inLink != null) return inLink.group(1);
  return RegExp(r'^[A-Za-z0-9_-]{16,}$').hasMatch(trimmed) ? trimmed : null;
}

/// Signs in with a password and exchanges the browser-style session for a
/// device credential. The session only lives for the length of this exchange.
class PasswordSignIn {
  PasswordSignIn(Uri server, {http.Client? httpClient})
    : _api = ApiClient(server: server, httpClient: httpClient);

  final ApiClient _api;

  /// Throws [SecondFactorRequired] when a code has to follow via
  /// [verifySecondFactor].
  Future<void> start(String username, String password) async {
    final answer = await _api.post(
      '/auth/login',
      body: {'username': username, 'password': password},
    );
    _accept(answer);
  }

  Future<void> verifySecondFactor(String code) async {
    final answer = await _api.post('/auth/2fa/verify', body: {'code': code});
    _accept(answer);
  }

  void _accept(dynamic answer) {
    if (answer is! Map<String, dynamic>) {
      throw const ApiException(ApiErrorKind.protocol);
    }
    if (answer['twoFactorRequired'] == true) {
      throw const SecondFactorRequired();
    }
    final csrf = answer['csrfToken'];
    if (csrf is! String) throw const ApiException(ApiErrorKind.protocol);
    _api.csrfToken = csrf;
  }

  /// Creates the device credential and ends the temporary session.
  Future<DeviceCredential> finish({
    required String deviceName,
    required String deviceId,
    required String platform,
  }) async {
    final answer = await _api.post(
      '/auth/devices',
      body: {'name': deviceName, 'platform': platform, 'device_id': deviceId},
    );
    final credential = _credentialFrom(answer);
    try {
      await _api.post('/auth/logout');
    } on ApiException {
      // The session ends on its own; the device credential is what counts.
    }
    return credential;
  }
}

/// Exchanges a pairing code from the web app for a device credential.
Future<DeviceCredential> redeemPairingCode(
  Uri server, {
  required String code,
  required String deviceName,
  required String deviceId,
  required String platform,
  http.Client? httpClient,
}) async {
  final api = ApiClient(server: server, httpClient: httpClient);
  final answer = await api.post(
    '/auth/devices/pair/redeem',
    body: {
      'code': code,
      'name': deviceName,
      'platform': platform,
      'device_id': deviceId,
    },
  );
  return _credentialFrom(answer);
}

DeviceCredential _credentialFrom(dynamic answer) {
  final credential = answer is Map<String, dynamic>
      ? answer['credential']
      : null;
  if (credential is! String || credential.isEmpty) {
    throw const ApiException(ApiErrorKind.protocol);
  }
  return DeviceCredential(credential);
}

Future<Account> fetchAccount(ApiClient api) async {
  final answer = await api.get('/auth/me');
  if (answer is! Map<String, dynamic>) {
    throw const ApiException(ApiErrorKind.protocol);
  }
  return Account.fromJson(answer);
}

/// Ends the credential of this device on the server.
Future<void> signOutDevice(ApiClient api) =>
    api.delete('/auth/devices/current');
