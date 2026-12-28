import '../api/api_client.dart';
import '../api/api_exception.dart';

/// The longest code the field takes: a code of the authenticator app has
/// six digits, a recovery code eleven characters.
const twoFactorCodeMax = 20;

/// How the second factor of the own account stands.
class TwoFactorStatus {
  const TwoFactorStatus({
    this.enabled = false,
    this.pending = false,
    this.recoveryRemaining = 0,
    this.required = false,
  });

  /// From `data` of `GET /auth/2fa` and of the answer to switching it off.
  factory TwoFactorStatus.fromJson(Map<String, dynamic> data) =>
      TwoFactorStatus(
        enabled: data['enabled'] == true,
        pending: data['pending'] == true,
        recoveryRemaining: data['recovery_remaining'] is int
            ? data['recovery_remaining'] as int
            : 0,
        required: data['required'] == true,
      );

  final bool enabled;

  /// Set up, but not confirmed with a code: counts as off.
  final bool pending;
  final int recoveryRemaining;

  /// The household wants every account to have one: it cannot be switched
  /// off.
  final bool required;
}

/// What a new setup brings: the secret, the link for an authenticator
/// app and the QR code of that link as an SVG data URL.
class TwoFactorSetup {
  const TwoFactorSetup({
    required this.secret,
    required this.uri,
    required this.qr,
  });

  final String secret;
  final String uri;
  final String qr;
}

/// The second factor is on: the recovery codes, shown once, and whether
/// this device could not sign in anew afterwards.
class TwoFactorEnabled {
  const TwoFactorEnabled(this.codes, {this.deviceLeft = false});

  final List<String> codes;
  final bool deviceLeft;
}

Map<String, dynamic> _dataOf(dynamic answer) {
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  if (data is! Map<String, dynamic>) {
    throw const ApiException(ApiErrorKind.protocol);
  }
  return data;
}

List<String> _codesOf(dynamic answer) {
  final codes = _dataOf(answer)['recovery_codes'];
  if (codes is! List || codes.any((c) => c is! String)) {
    throw const ApiException(ApiErrorKind.protocol);
  }
  return [for (final code in codes) code as String];
}

/// Reads how the second factor stands. [api] is the client of the open
/// administration, as for every call here.
Future<TwoFactorStatus> readTwoFactor(ApiClient api) async =>
    TwoFactorStatus.fromJson(_dataOf(await api.get('/auth/2fa')));

/// Begins a setup: a new secret, which replaces one that was never
/// confirmed.
Future<TwoFactorSetup> beginTwoFactor(ApiClient api) async {
  final data = _dataOf(await api.post('/auth/2fa/setup', body: const {}));
  final secret = data['secret'];
  final uri = data['uri'];
  final qr = data['qr'];
  if (secret is! String || uri is! String) {
    throw const ApiException(ApiErrorKind.protocol);
  }
  return TwoFactorSetup(secret: secret, uri: uri, qr: qr is String ? qr : '');
}

/// Confirms the setup with [code] and answers the recovery codes. The
/// server then ends every other sign-in and every device of the account.
Future<List<String>> confirmTwoFactor(ApiClient api, String code) async =>
    _codesOf(await api.post('/auth/2fa/enable', body: {'code': code}));

/// A new set of recovery codes, for [code] of the app or a recovery code;
/// the old ones no longer hold.
Future<List<String>> renewRecoveryCodes(ApiClient api, String code) async =>
    _codesOf(await api.post('/auth/2fa/recovery-codes', body: {'code': code}));

/// Switches the second factor off, for [code] of the app or a recovery
/// code.
Future<TwoFactorStatus> disableTwoFactorOf(ApiClient api, String code) async =>
    TwoFactorStatus.fromJson(
      _dataOf(await api.post('/auth/2fa/disable', body: {'code': code})),
    );
