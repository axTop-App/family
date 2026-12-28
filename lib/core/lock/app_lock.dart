import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../admin/admin_unlock.dart'
    show AdminUnlock, adminUnlockProvider, adminVaultProvider;
import '../admin/admin_vault.dart';
import '../auth/session.dart';
import '../providers.dart';

// The lock of the whole app: off until the person turns it on, then asked
// for by the system after a start and after a while in the background. It
// guards nothing with a key of its own; it keeps eyes off what the app
// shows. Where the administration is kept, the same asking sets it free,
// and it locks with the app.

/// What kept the person out, besides giving up.
enum AppLockProblem {
  /// Too many tries; the system lets nobody in for a while.
  lockout,

  /// The system could not ask.
  unavailable,
}

class AppLockState {
  const AppLockState({
    this.minutes,
    this.locked = false,
    this.asking = false,
    this.problem,
  });

  /// After how long in the background the app locks itself; `null` while
  /// the lock is off.
  final int? minutes;

  /// Whether the lock covers the app.
  final bool locked;

  /// Whether the system is asking the person just now.
  final bool asking;

  /// Why the last asking let nobody in; `null` also where the person gave
  /// up.
  final AppLockProblem? problem;

  bool get on => minutes != null;
}

/// The lock as it was read before the first frame, so that a locked app
/// shows nothing of itself; see `main.dart`.
final appLockAtStartProvider = Provider<int?>((ref) => null);

final appLockProvider = NotifierProvider<AppLock, AppLockState>(AppLock.new);

class AppLock extends Notifier<AppLockState> {
  /// When the app went out of sight; `null` while it is in sight.
  DateTime? _leftAt;

  @override
  AppLockState build() {
    final minutes = ref.read(appLockAtStartProvider);
    return AppLockState(minutes: minutes, locked: minutes != null);
  }

  AdminVault get _vault => ref.read(adminVaultProvider);
  AdminUnlock get _admin => ref.read(adminUnlockProvider.notifier);
  SessionStore get _store => ref.read(sessionStoreProvider);

  static AppLockProblem? _problemOf(VaultFailure failure) =>
      switch (failure.fault) {
        VaultFault.canceled => null,
        VaultFault.lockout => AppLockProblem.lockout,
        _ => AppLockProblem.unavailable,
      };

  /// The app went out of sight at [now]. The asking of the system itself
  /// takes the app out of sight for a moment; that does not count.
  void left(DateTime now) {
    if (state.asking || !state.on || state.locked) return;
    _leftAt ??= now;
  }

  /// The app is in sight again at [now]. It locks itself where it was away
  /// for the chosen time or longer; the clock counts, not a timer, which
  /// stands while the device sleeps.
  void returned(DateTime now) {
    final left = _leftAt;
    final minutes = state.minutes;
    if (state.asking) return;
    _leftAt = null;
    if (minutes == null || left == null) return;
    if (!now.difference(left).isNegative &&
        now.difference(left) < Duration(minutes: minutes)) {
      return;
    }
    state = AppLockState(minutes: minutes, locked: true);
    unawaited(_admin.lock());
  }

  /// Asks the person and opens the app where they pass; a kept sign-in of
  /// the administration is set free by the same asking. Where the device
  /// has no lock any more, the app opens without asking and the lock goes
  /// off: whoever removed the lock of the device knew it.
  Future<void> unlock(VaultPrompt prompt) async {
    if (!state.locked || state.asking) return;
    final minutes = state.minutes;
    state = AppLockState(minutes: minutes, locked: true, asking: true);
    if (await _vault.ready() != VaultReady.ok) {
      await _store.setAppLockMinutes(null);
      _leftAt = null;
      state = const AppLockState();
      return;
    }
    try {
      if (!await _admin.unlockWithApp(prompt)) await _vault.confirm(prompt);
      _leftAt = null;
      state = AppLockState(minutes: state.minutes);
    } on VaultFailure catch (e) {
      state = AppLockState(
        minutes: state.minutes,
        locked: true,
        problem: _problemOf(e),
      );
    }
  }

  /// Turns the lock on with [minutes] once the person passed; the problem
  /// where they did not, `null` also where they gave up.
  Future<AppLockProblem?> turnOn(int minutes, VaultPrompt prompt) =>
      _asked(prompt, () async {
        await _store.setAppLockMinutes(minutes);
        state = AppLockState(minutes: minutes);
        _admin.followAppLock();
      });

  /// Turns the lock off once the person passed; without asking where the
  /// device has no lock any more.
  Future<AppLockProblem?> turnOff(VaultPrompt prompt) async {
    Future<void> off() async {
      await _store.setAppLockMinutes(null);
      _leftAt = null;
      state = const AppLockState();
      _admin.followAppLock();
    }

    if (state.asking || state.locked) return AppLockProblem.unavailable;
    if (await _vault.ready() != VaultReady.ok) {
      await off();
      return null;
    }
    return _asked(prompt, off);
  }

  /// Another time in the background, without asking: the app is open.
  Future<void> setMinutes(int minutes) async {
    if (!state.on || state.locked) return;
    await _store.setAppLockMinutes(minutes);
    state = AppLockState(minutes: minutes);
  }

  Future<AppLockProblem?> _asked(
    VaultPrompt prompt,
    Future<void> Function() then,
  ) async {
    if (state.asking || state.locked) return AppLockProblem.unavailable;
    final before = state;
    state = AppLockState(minutes: before.minutes, asking: true);
    try {
      await _vault.confirm(prompt);
    } on VaultFailure catch (e) {
      state = AppLockState(minutes: before.minutes);
      return _problemOf(e);
    }
    await then();
    return null;
  }
}
