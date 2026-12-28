import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';
import 'own_account.dart';

/// How long a pairing code holds at the server.
const pairingCodeLife = Duration(minutes: 5);

/// A device signed in with the own account, as `GET /auth/devices` names
/// it.
class SignedInDevice {
  const SignedInDevice({
    required this.id,
    required this.name,
    required this.platform,
    this.lastUsedAt,
    this.current = false,
  });

  /// `null` for an entry that is not a device.
  static SignedInDevice? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = json['id'];
    if (id is! int) return null;
    final name = json['name'];
    final platform = json['platform'];
    final used = json['last_used_at'];
    return SignedInDevice(
      id: id,
      name: name is String ? name : '',
      platform: platform is String ? platform : '',
      lastUsedAt: used is String ? DateTime.tryParse(used) : null,
      current: json['current'] == true,
    );
  }

  final int id;
  final String name;

  /// `android`, `ios`, or what else the server names.
  final String platform;
  final DateTime? lastUsedAt;

  /// This device.
  final bool current;
}

/// A code another device signs in with as this account, once, until
/// [deadline].
class PairingCode {
  const PairingCode({
    required this.code,
    required this.link,
    required this.qr,
    required this.deadline,
  });

  final String code;

  /// `yuvomi://pair?server=…&code=…`
  final String link;

  /// The link as QR code, an SVG as data URL.
  final String qr;

  /// When the page counts it as run out: its life from when it came, not
  /// the server's time against the clock of this device, which may be
  /// wrong.
  final DateTime deadline;
}

/// [code] in groups of five, to be typed in, as the web app shows it.
String groupPairingCode(String code) {
  final plain = code.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
  return [
    for (var i = 0; i < plain.length; i += 5)
      plain.substring(i, i + 5 > plain.length ? plain.length : i + 5),
  ].join(' ');
}

/// The devices of the account, read with the device's credential.
Future<List<SignedInDevice>> readOwnDevices(ApiClient api) async {
  final answer = await api.get('/auth/devices');
  final list = answer is Map<String, dynamic> ? answer['data'] : null;
  if (list is! List) throw const ApiException(ApiErrorKind.protocol);
  return [for (final entry in list) ?SignedInDevice.fromJson(entry)];
}

/// Asks the server for a pairing code for [server], the address other
/// devices reach it at. Only with the sign-in of the administration.
Future<PairingCode> issuePairingCode(
  ApiClient api,
  Uri server, {
  DateTime Function()? clock,
}) async {
  final answer = await api.post(
    '/auth/devices/pair',
    body: {'server': server.origin},
  );
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  if (data is! Map<String, dynamic>) {
    throw const ApiException(ApiErrorKind.protocol);
  }
  final code = data['code'];
  final link = data['link'];
  final qr = data['qr'];
  if (code is! String || code.isEmpty || link is! String) {
    throw const ApiException(ApiErrorKind.protocol);
  }
  return PairingCode(
    code: code,
    link: link,
    qr: qr is String ? qr : '',
    deadline: (clock ?? DateTime.now)().add(pairingCodeLife),
  );
}

/// The own devices: read and sign out with this device's credential, a
/// pairing code with the administration.
class OwnDevices {
  OwnDevices(this._ref);

  final Ref _ref;

  Future<T> _device<T>(Future<T> Function(ApiClient api) action) async {
    final api = _ref.read(apiClientProvider);
    if (api == null) throw const AccountException(AccountFailure.ended);
    try {
      return await action(api);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        // The server no longer knows this device: back to the sign-in.
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const AccountException(AccountFailure.ended);
      }
      throw AccountException.of(e);
    }
  }

  Future<List<SignedInDevice>> list() => _device(readOwnDevices);

  /// Signs [device] out; one already gone counts as signed out.
  Future<void> signOut(SignedInDevice device) => _device((api) async {
    try {
      await api.delete('/auth/devices/${device.id}');
    } on ApiException catch (e) {
      if (e.kind != ApiErrorKind.notFound) rethrow;
    }
  });

  /// A new pairing code; the one before stops holding. Its life counts
  /// from when it came, by [clock].
  Future<PairingCode> pair({DateTime Function()? clock}) {
    final server = _ref.read(authProvider).value?.server;
    if (server == null) {
      throw const AccountException(AccountFailure.ended);
    }
    return _ref
        .read(ownAccountProvider)
        .administered((api) => issuePairingCode(api, server, clock: clock));
  }
}

final ownDevicesProvider = Provider<OwnDevices>(OwnDevices.new);
