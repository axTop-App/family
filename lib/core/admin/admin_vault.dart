import 'package:flutter/services.dart';

/// Whether the device can keep the sign-in of the administration.
enum VaultReady {
  /// A key of the system guards it, set free by fingerprint, face or the
  /// lock of the device.
  ok,

  /// The device has no lock; nothing is kept.
  noLock,

  /// The system is too old for such a key, or nothing answers.
  unsupported,
}

/// Why the vault did not do what was asked.
enum VaultFault {
  /// The person gave up.
  canceled,

  /// Too many tries; the system lets nobody in for a while.
  lockout,

  /// The system could not ask.
  unavailable,

  /// The key is gone for good, as after a new fingerprint: what it guarded
  /// can no longer be read and was removed.
  invalidated,

  /// Nothing is kept.
  none,
}

class VaultFailure implements Exception {
  const VaultFailure(this.fault);

  final VaultFault fault;

  @override
  String toString() => 'VaultFailure(${fault.name})';
}

/// What the system shows while it asks the person to prove who they are.
class VaultPrompt {
  const VaultPrompt({
    required this.title,
    required this.subtitle,
    this.biometricOnly = false,
  });

  final String title;
  final String subtitle;

  /// The system takes a fingerprint or face alone and does not offer the
  /// lock of the device (PIN, pattern, password).
  final bool biometricOnly;

  /// The same question without the lock of the device.
  VaultPrompt get strict => biometricOnly
      ? this
      : VaultPrompt(title: title, subtitle: subtitle, biometricOnly: true);

  @override
  bool operator ==(Object other) =>
      other is VaultPrompt &&
      other.title == title &&
      other.subtitle == subtitle &&
      other.biometricOnly == biometricOnly;

  @override
  int get hashCode => Object.hash(title, subtitle, biometricOnly);

  @override
  String toString() =>
      'VaultPrompt($title, $subtitle${biometricOnly ? ', biometric only' : ''})';
}

/// Keeps one secret so that only the person holding the device gets it
/// back: sealed with a key of the system that asks for fingerprint, face or
/// the lock of the device on every use.
abstract class AdminVault {
  Future<VaultReady> ready();

  /// Whether a secret is kept.
  Future<bool> holds();

  /// Whether a fingerprint or face is enrolled that the system takes
  /// without the lock of the device.
  Future<bool> biometric();

  /// Keeps [secret] in place of what was kept. The system asks first;
  /// throws [VaultFailure].
  Future<void> seal(String secret, VaultPrompt prompt);

  /// The secret kept. The system asks first; throws [VaultFailure].
  Future<String> open(VaultPrompt prompt);

  /// Removes the secret and its key.
  Future<void> forget();

  /// Only asks the person, as for the lock of the whole app; nothing is
  /// set free. Throws [VaultFailure] where they are not let in.
  Future<void> confirm(VaultPrompt prompt);
}

/// The vault of the device, see `AdminVault.kt` and `AdminVault.swift`.
class DeviceAdminVault implements AdminVault {
  const DeviceAdminVault({this.channel = const MethodChannel('yuvomi/vault')});

  final MethodChannel channel;

  @override
  Future<VaultReady> ready() async {
    try {
      return switch (await channel.invokeMethod<String>('ready')) {
        'ok' => VaultReady.ok,
        'no_lock' => VaultReady.noLock,
        _ => VaultReady.unsupported,
      };
    } on MissingPluginException {
      return VaultReady.unsupported;
    } on PlatformException {
      return VaultReady.unsupported;
    }
  }

  @override
  Future<bool> holds() async {
    try {
      return await channel.invokeMethod<bool>('holds') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> biometric() async {
    try {
      return await channel.invokeMethod<bool>('biometric') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Map<String, Object> _shown(VaultPrompt prompt) => {
    'title': prompt.title,
    'subtitle': prompt.subtitle,
    'biometricOnly': prompt.biometricOnly,
  };

  @override
  Future<void> seal(String secret, VaultPrompt prompt) => _asked(
    () => channel.invokeMethod<void>('seal', {
      'secret': secret,
      ..._shown(prompt),
    }),
  );

  @override
  Future<String> open(VaultPrompt prompt) async {
    final secret = await _asked(
      () => channel.invokeMethod<String>('open', _shown(prompt)),
    );
    if (secret == null || secret.isEmpty) {
      throw const VaultFailure(VaultFault.none);
    }
    return secret;
  }

  @override
  Future<void> forget() async {
    try {
      await channel.invokeMethod<void>('forget');
    } on MissingPluginException {
      // Nothing was ever kept here.
    } on PlatformException {
      // The same.
    }
  }

  @override
  Future<void> confirm(VaultPrompt prompt) =>
      _asked(() => channel.invokeMethod<bool>('confirm', _shown(prompt)));

  Future<T> _asked<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on PlatformException catch (e) {
      throw VaultFailure(switch (e.code) {
        'canceled' => VaultFault.canceled,
        'lockout' => VaultFault.lockout,
        'invalidated' => VaultFault.invalidated,
        'none' => VaultFault.none,
        _ => VaultFault.unavailable,
      });
    } on MissingPluginException {
      throw const VaultFailure(VaultFault.unavailable);
    }
  }
}
