import 'package:yuvomi_mobile/core/admin/admin_vault.dart';

/// An [AdminVault] that lives as long as the test and lets everybody in
/// who is asked, unless [fault] says how the asking ends.
class FakeVault implements AdminVault {
  FakeVault({this.state = VaultReady.ok, this.secret});

  VaultReady state;

  /// What is kept.
  String? secret;

  /// How the next asking ends instead of letting the person in.
  VaultFault? fault;

  /// What the system showed each time it asked.
  final prompts = <VaultPrompt>[];

  /// What each asking was for: `seal`, `open` or `confirm`.
  final asked = <String>[];

  @override
  Future<VaultReady> ready() async => state;

  @override
  Future<bool> holds() async => secret != null;

  /// Whether a fingerprint or face is enrolled.
  bool enrolled = true;

  @override
  Future<bool> biometric() async => enrolled;

  /// Runs while the system asks, before the person answers.
  Future<void> Function()? whileAsking;

  Future<void> _ask(VaultPrompt prompt, String what) async {
    prompts.add(prompt);
    asked.add(what);
    await whileAsking?.call();
    // Without a fingerprint or face the system cannot ask for one alone.
    if (prompt.biometricOnly && !enrolled) {
      throw const VaultFailure(VaultFault.unavailable);
    }
    final fault = this.fault;
    if (fault == null) return;
    this.fault = null;
    if (fault == VaultFault.invalidated) secret = null;
    throw VaultFailure(fault);
  }

  @override
  Future<void> seal(String secret, VaultPrompt prompt) async {
    await _ask(prompt, 'seal');
    this.secret = secret;
  }

  @override
  Future<String> open(VaultPrompt prompt) async {
    final secret = this.secret;
    if (secret == null) throw const VaultFailure(VaultFault.none);
    await _ask(prompt, 'open');
    return secret;
  }

  @override
  Future<void> forget() async => secret = null;

  @override
  Future<void> confirm(VaultPrompt prompt) => _ask(prompt, 'confirm');
}
