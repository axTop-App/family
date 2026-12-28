import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/auth_api.dart';
import '../auth/auth_controller.dart';
import '../auth/session.dart';
import '../lock/app_lock.dart';
import '../providers.dart';
import 'admin_vault.dart';

/// The cookie a sign-in with the password is kept as.
const adminSessionCookie = 'yuvomi.sid';

/// Where the administration stands on this device.
enum AdminStage {
  /// Nobody signed in, or the sign-in is over: the password is needed.
  none,

  /// A sign-in is kept in the vault; the system sets it free.
  locked,

  /// Unlocked: requests with the rights of the account go out.
  open,
}

/// Why a step did not end with the administration open.
enum AdminFailure {
  wrongPassword,
  wrongCode,

  /// The server counts the tries and wants a pause.
  tooMany,

  /// The server takes no passwords.
  passwordOff,

  /// The account may not sign in at all.
  cannotSignIn,

  /// The password belongs to another account than the one of the device.
  otherAccount,
  offline,

  /// The server no longer knows the sign-in that was kept.
  ended,

  /// The key of the vault is gone for good, as after a new fingerprint.
  keyGone,

  /// The person gave up when the system asked.
  canceled,

  /// The system lets nobody in for a while after too many tries.
  lockout,
  failed,
}

/// How signing the administration out ended.
enum AdminSignOut {
  /// Nothing is kept, and the server ended the sign-in.
  done,

  /// Nothing is kept, but the server did not hear of it: the sign-in runs
  /// out there, or is ended in the web app.
  notReached,

  /// The person gave up when the system asked; nothing changed.
  canceled,

  /// The system lets nobody in for a while; nothing changed.
  lockout,
}

class AdminState {
  const AdminState({
    this.stage = AdminStage.none,
    this.ready = VaultReady.unsupported,
    this.minutes = adminMinutesDefault,
    this.codeAsked = false,
    this.kept = false,
    this.until,
    this.account,
    this.admin = false,
    this.withApp = false,
    this.strict = false,
  });

  final AdminStage stage;

  /// Whether the device can keep the sign-in.
  final VaultReady ready;

  /// For how long an unlocking holds.
  final int minutes;

  /// The sign-in waits for the second factor.
  final bool codeAsked;

  /// While open: whether the sign-in lies in the vault. Where it does not,
  /// it ends when the administration locks.
  final bool kept;

  /// While open: when it locks.
  final DateTime? until;

  /// While open: the account as the server sees it with this sign-in.
  final Account? account;

  /// While open: whether the server lets this sign-in act as an admin.
  /// Without it only the routes of the own account open.
  final bool admin;

  /// While open: it holds as long as the app is unlocked and locks with
  /// the lock of the whole app, instead of after a time.
  final bool withApp;

  /// Only a fingerprint or face opens the administration and confirms a
  /// booking; the lock of the device (PIN, pattern, password) does not.
  final bool strict;
}

final adminVaultProvider = Provider<AdminVault>(
  (ref) => const DeviceAdminVault(),
);

/// How long an unlocking chosen as so many minutes holds.
final adminHoldProvider = Provider<Duration Function(int minutes)>(
  (ref) =>
      (minutes) => Duration(minutes: minutes),
);

final adminUnlockProvider = NotifierProvider<AdminUnlock, AdminState>(
  AdminUnlock.new,
);

/// Thrown by [AdminUnlock.run] where the administration is not open, or
/// where the server ended its sign-in ([ended]).
class AdminClosed implements Exception {
  const AdminClosed({this.ended = false});

  final bool ended;

  @override
  String toString() => 'AdminClosed(ended: $ended)';
}

/// The second sign-in of the app: with the password, beside the credential
/// of the device, which the server never lets act as an admin or change the
/// account. It is kept in the vault of the device, so that later the
/// fingerprint or the lock of the device is enough, and it is open for the
/// time the person chose.
class AdminUnlock extends Notifier<AdminState> {
  /// The sign-in while it is open.
  ApiClient? _api;

  /// The sign-in between the password and the second factor.
  ApiClient? _signingIn;
  Timer? _timer;

  /// How long the open sign-in holds, and how much of it the device spent
  /// awake. A timer stands still while the device sleeps, so the time of
  /// day counts as well.
  Duration _hold = Duration.zero;
  final _awake = Stopwatch();

  /// A sign-in the lock of the app set free, kept in memory where the
  /// server could not be asked; the next unlocking takes it without
  /// asking again. Gone when the administration locks.
  String? _freed;

  /// Counts up whenever the administration locks. A sign-in that was set
  /// free before must not open afterwards.
  int _locks = 0;

  /// Counts up whenever the sign-in is forgotten. A step that waited for
  /// the server or the person meanwhile must not open it again.
  int _forgotten = 0;

  /// Done once the device was asked what it keeps.
  late Future<void> loaded;

  @override
  AdminState build() {
    ref.onDispose(() {
      _timer?.cancel();
      _api?.close();
      _signingIn?.close();
    });
    loaded = _look();
    return const AdminState();
  }

  Future<void> _look() async {
    final vault = ref.read(adminVaultProvider);
    final ready = await vault.ready();
    // Without its lock the device can no longer set free what it kept.
    if (ready != VaultReady.ok) await vault.forget();
    final holds = ready == VaultReady.ok && await vault.holds();
    final store = ref.read(sessionStoreProvider);
    final minutes = await store.adminMinutes();
    final strict = await store.adminBiometricOnly();
    if (!ref.mounted) return;
    state = AdminState(
      stage: holds ? AdminStage.locked : AdminStage.none,
      ready: ready,
      minutes: minutes,
      strict: strict,
    );
  }

  /// Asks the device again what it can keep, as after the person gave it a
  /// lock in the settings of the system. Only while nobody is signed in.
  Future<void> refresh() async {
    await loaded;
    if (state.stage != AdminStage.none || state.codeAsked) return;
    loaded = _look();
    await loaded;
  }

  /// The sign-in of the device, once the app has read it.
  Future<Session?> get _session => ref.read(authProvider.future);

  /// [prompt] as the person chose it: for a fingerprint or face alone
  /// where [AdminState.strict] says so.
  VaultPrompt _asks(VaultPrompt prompt) =>
      state.strict ? prompt.strict : prompt;

  ApiClient _client(Session session) => ApiClient(
    server: session.server,
    httpClient: ref.read(httpClientFactoryProvider)(),
  );

  AdminState _closed(AdminStage stage) => AdminState(
    stage: stage,
    ready: state.ready,
    minutes: state.minutes,
    strict: state.strict,
  );

  bool get _over {
    if (state.withApp) return false;
    final until = state.until;
    return until == null ||
        !DateTime.now().isBefore(until) ||
        _awake.elapsed >= _hold;
  }

  /// Locks where the time is over although no timer said so, as after the
  /// device slept.
  void check() {
    if (state.stage == AdminStage.open && _over) unawaited(lock());
  }

  /// The requests of the administration, while it is open.
  ApiClient? client() {
    if (state.stage != AdminStage.open) return null;
    if (_over) {
      unawaited(lock());
      return null;
    }
    return _api;
  }

  /// Runs [action] with the requests of the administration. Throws
  /// [AdminClosed] where it is not open. Where the server no longer knows
  /// the sign-in, the device forgets it and [AdminClosed] says so.
  Future<T> run<T>(Future<T> Function(ApiClient api) action) async {
    final api = client();
    if (api == null) throw const AdminClosed();
    try {
      return await action(api);
    } on ApiException catch (e) {
      if (e.kind != ApiErrorKind.unauthorized) rethrow;
      await ended();
      throw const AdminClosed(ended: true);
    }
  }

  /// Reads again what the open sign-in may do, as after the account gave
  /// its admin role up: the sign-in stays, for the own account alone. How
  /// long the administration holds does not change. Without a connection
  /// everything stays as it was; where the server no longer knows the
  /// sign-in, the device forgets it.
  Future<void> reread() async {
    final api = client();
    if (api == null) return;
    final Object? answer;
    try {
      answer = await api.get('/auth/me');
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) await ended();
      return;
    }
    if (!ref.mounted ||
        state.stage != AdminStage.open ||
        !identical(api, _api)) {
      return;
    }
    state = AdminState(
      stage: AdminStage.open,
      ready: state.ready,
      minutes: state.minutes,
      kept: state.kept,
      until: state.until,
      account: _accountOf(answer) ?? state.account,
      admin: _adminOf(answer),
      withApp: state.withApp,
      strict: state.strict,
    );
  }

  /// The server no longer knows the sign-in: the device forgets it. There
  /// is nothing left to end over there.
  Future<void> ended() async {
    _forgotten++;
    _freed = null;
    await loaded;
    _timer?.cancel();
    _timer = null;
    _dropSignIn();
    _api?.close();
    _api = null;
    if (!ref.mounted) return;
    state = _closed(AdminStage.none);
    await ref.read(adminVaultProvider).forget();
  }

  /// Signs in with the password of the account the device is signed in
  /// with. Where the server wants the second factor, the state says so and
  /// [verify] goes on.
  Future<AdminFailure?> signIn(String password, VaultPrompt prompt) async {
    await loaded;
    final session = await _session;
    if (session == null) return AdminFailure.failed;
    final epoch = _forgotten;
    _signingIn?.close();
    final api = _signingIn = _client(session);
    try {
      final answer = await api.post(
        '/auth/login',
        body: {'username': session.account.user.username, 'password': password},
      );
      if (answer is Map<String, dynamic> &&
          answer['twoFactorRequired'] == true) {
        state = AdminState(
          ready: state.ready,
          minutes: state.minutes,
          codeAsked: true,
          strict: state.strict,
        );
        return null;
      }
      return await _signedIn(session, api, answer, prompt, epoch);
    } on ApiException catch (e) {
      _dropSignIn();
      return _refusal(e, AdminFailure.wrongPassword);
    }
  }

  /// The second factor of a sign-in [signIn] began.
  Future<AdminFailure?> verify(String code, VaultPrompt prompt) async {
    final session = await _session;
    final api = _signingIn;
    if (session == null || api == null) {
      cancelCode();
      return AdminFailure.failed;
    }
    final epoch = _forgotten;
    try {
      final answer = await api.post('/auth/2fa/verify', body: {'code': code});
      return await _signedIn(session, api, answer, prompt, epoch);
    } on ApiException catch (e) {
      // The server forgot the password step: it has to be done again.
      if (e.reason == 'two_factor_no_pending_sign_in') {
        cancelCode();
        return AdminFailure.failed;
      }
      final failure = _refusal(e, AdminFailure.wrongCode);
      // A wrong code can be followed by the right one, and so can a pause
      // or a lost connection; the server keeps the sign-in waiting.
      const again = {
        AdminFailure.wrongCode,
        AdminFailure.offline,
        AdminFailure.tooMany,
      };
      if (!again.contains(failure)) cancelCode();
      return failure;
    }
  }

  /// Back from the second factor to the password.
  void cancelCode() {
    _dropSignIn();
    if (state.codeAsked) state = _closed(state.stage);
  }

  void _dropSignIn() {
    _signingIn?.close();
    _signingIn = null;
  }

  Future<AdminFailure?> _signedIn(
    Session session,
    ApiClient api,
    dynamic answer,
    VaultPrompt prompt,
    int epoch,
  ) async {
    _signingIn = null;
    final account = _accountOf(answer);
    final csrf = answer is Map<String, dynamic> ? answer['csrfToken'] : null;
    final cookie = api.cookie(adminSessionCookie);
    if (account == null || csrf is! String || cookie == null) {
      api.close();
      state = _closed(AdminStage.none);
      return AdminFailure.failed;
    }
    api.csrfToken = csrf;
    if (epoch != _forgotten) {
      await _end(api);
      return AdminFailure.failed;
    }
    if (account.user.id != session.account.user.id) {
      await _end(api);
      state = _closed(AdminStage.none);
      return AdminFailure.otherAccount;
    }
    // A sign-in kept before is replaced; without a lock on the device, or
    // where the person does not answer the system, nothing is kept. Nor
    // where only a fingerprint or face opens it and none is enrolled: it
    // could never be set free again.
    final vault = ref.read(adminVaultProvider);
    var kept = false;
    if (state.ready == VaultReady.ok &&
        !(state.strict && !await vault.biometric())) {
      try {
        await vault.seal(cookie, prompt);
        kept = true;
      } on VaultFailure {
        await vault.forget();
      }
    }
    // The device was signed out while the system asked.
    if (epoch != _forgotten) {
      await vault.forget();
      await _end(api);
      return AdminFailure.failed;
    }
    _open(api, account, admin: _adminOf(answer), kept: kept);
    return null;
  }

  /// Sets the sign-in kept in the vault free and asks the server whether it
  /// still holds. One the lock of the app set free already is taken
  /// without asking.
  Future<AdminFailure?> unlock(VaultPrompt prompt) async {
    await loaded;
    if (state.stage == AdminStage.open) return null;
    final session = await _session;
    if (session == null) return AdminFailure.failed;
    final epoch = _forgotten;
    final locks = _locks;
    final vault = ref.read(adminVaultProvider);
    final String cookie;
    final freed = _freed;
    if (freed != null) {
      cookie = freed;
    } else {
      try {
        cookie = await vault.open(_asks(prompt));
      } on VaultFailure catch (e) {
        switch (e.fault) {
          case VaultFault.canceled:
            return AdminFailure.canceled;
          case VaultFault.lockout:
            return AdminFailure.lockout;
          case VaultFault.unavailable:
            return AdminFailure.failed;
          case VaultFault.invalidated || VaultFault.none:
            await vault.forget();
            state = _closed(AdminStage.none);
            return AdminFailure.keyGone;
        }
      }
    }
    return _openKept(session, cookie, epoch, locks);
  }

  /// Before points or money are booked: the person proves who they are,
  /// although the administration is open. `null` where they did, and where
  /// there is nothing to ask: it is not open (unlocking asks then), or the
  /// device has no lock the system could ask for.
  ///
  /// Where the sign-in is kept, the key of the vault is asked for, not the
  /// system alone: a fingerprint enrolled since then does not pass. The
  /// vault gives the sign-in up then, and the open one ends with it.
  Future<AdminFailure?> confirm(VaultPrompt prompt) async {
    await loaded;
    if (state.stage != AdminStage.open || _over) return null;
    if (state.ready != VaultReady.ok) return null;
    final vault = ref.read(adminVaultProvider);
    try {
      if (state.kept) {
        await vault.open(_asks(prompt));
      } else {
        await vault.confirm(_asks(prompt));
      }
      return null;
    } on VaultFailure catch (e) {
      switch (e.fault) {
        case VaultFault.canceled:
          return AdminFailure.canceled;
        case VaultFault.lockout:
          return AdminFailure.lockout;
        case VaultFault.unavailable:
          return AdminFailure.failed;
        case VaultFault.invalidated || VaultFault.none:
          await forget();
          return AdminFailure.keyGone;
      }
    }
  }

  /// For the lock of the whole app: where a sign-in is kept, sets it free
  /// with the asking that opens the app, so that the system asks only once,
  /// and opens it afterwards without waiting for the server. `false` where
  /// nothing is kept, or no longer (the vault says so before the system
  /// asks): the app then asks on its own. So it does where only a
  /// fingerprint or face opens the administration: the app also opens with
  /// the lock of the device. Throws [VaultFailure] where the person was
  /// not let in.
  Future<bool> unlockWithApp(VaultPrompt prompt) async {
    await loaded;
    if (state.stage != AdminStage.locked || state.strict) return false;
    final session = await _session;
    if (session == null) return false;
    final epoch = _forgotten;
    final locks = _locks;
    final vault = ref.read(adminVaultProvider);
    final String cookie;
    try {
      cookie = await vault.open(prompt);
    } on VaultFailure catch (e) {
      if (e.fault != VaultFault.invalidated && e.fault != VaultFault.none) {
        rethrow;
      }
      await vault.forget();
      if (ref.mounted) state = _closed(AdminStage.none);
      return false;
    }
    unawaited(_openKept(session, cookie, epoch, locks));
    return true;
  }

  /// Asks the server whether the sign-in [cookie] still holds and opens it.
  Future<AdminFailure?> _openKept(
    Session session,
    String cookie,
    int epoch,
    int locks,
  ) async {
    final vault = ref.read(adminVaultProvider);
    final api = _client(session)..setCookie(adminSessionCookie, cookie);
    try {
      final answer = await api.get('/auth/me');
      final account = _accountOf(answer);
      final csrf = answer is Map<String, dynamic> ? answer['csrfToken'] : null;
      if (account == null || csrf is! String) {
        api.close();
        return AdminFailure.failed;
      }
      if (account.user.id != session.account.user.id) {
        await _end(api);
        await vault.forget();
        state = _closed(AdminStage.none);
        return AdminFailure.otherAccount;
      }
      api.csrfToken = csrf;
      // The device was signed out while the system or the server was asked.
      if (epoch != _forgotten) {
        await _end(api);
        return AdminFailure.failed;
      }
      // It locked meanwhile; the sign-in stays kept.
      if (locks != _locks) {
        api.close();
        return AdminFailure.failed;
      }
      _freed = null;
      _open(api, account, admin: _adminOf(answer), kept: true);
      return null;
    } on ApiException catch (e) {
      api.close();
      if (e.kind == ApiErrorKind.unauthorized) {
        _freed = null;
        await vault.forget();
        state = _closed(AdminStage.none);
        return AdminFailure.ended;
      }
      final failure = _refusal(e, AdminFailure.ended);
      if (epoch == _forgotten && locks == _locks) _freed = cookie;
      return failure;
    }
  }

  void _open(
    ApiClient api,
    Account account, {
    required bool admin,
    required bool kept,
  }) {
    _api?.close();
    _api = api;
    _startHold(account: account, admin: admin, kept: kept);
  }

  /// Starts how long the open administration holds: with the lock of the
  /// app where it is on, otherwise the chosen time from now.
  void _startHold({
    required Account? account,
    required bool admin,
    required bool kept,
  }) {
    _timer?.cancel();
    _timer = null;
    final minutes = state.minutes;
    final withApp = ref.read(appLockProvider).on;
    DateTime? until;
    if (!withApp) {
      final hold = ref.read(adminHoldProvider)(minutes);
      _hold = hold;
      _awake
        ..reset()
        ..start();
      _timer = Timer(hold, () => unawaited(lock()));
      until = DateTime.now().add(hold);
    }
    state = AdminState(
      stage: AdminStage.open,
      ready: state.ready,
      minutes: minutes,
      kept: kept,
      until: until,
      account: account,
      admin: admin,
      withApp: withApp,
      strict: state.strict,
    );
  }

  /// The lock of the app went on or off: an open administration follows
  /// it from now on, with the app or with the chosen time.
  void followAppLock() {
    if (state.stage != AdminStage.open) return;
    if (state.withApp == ref.read(appLockProvider).on) return;
    _startHold(account: state.account, admin: state.admin, kept: state.kept);
  }

  /// Locks at once. A sign-in that is not kept in the vault ends with it,
  /// on the server too.
  Future<void> lock() async {
    _timer?.cancel();
    _timer = null;
    _locks++;
    _freed = null;
    final api = _api;
    _api = null;
    if (api == null) return;
    if (state.kept) {
      api.close();
      state = _closed(AdminStage.locked);
    } else {
      state = _closed(AdminStage.none);
      await _end(api);
    }
  }

  /// The person signs the administration out: the sign-in ends on the
  /// server and nothing of it stays on the device. Only the sign-in itself
  /// can end it on the server, so where it is locked, the system asks
  /// first; who gives up there changes nothing.
  Future<AdminSignOut> signOut(VaultPrompt prompt) async {
    await loaded;
    final session = await _session;
    final vault = ref.read(adminVaultProvider);
    var api = _api;
    final locked = state.stage == AdminStage.locked;
    if (locked && session != null) {
      try {
        final cookie = await vault.open(_asks(prompt));
        api = _client(session)..setCookie(adminSessionCookie, cookie);
      } on VaultFailure catch (e) {
        if (e.fault == VaultFault.canceled) return AdminSignOut.canceled;
        if (e.fault == VaultFault.lockout) return AdminSignOut.lockout;
        // What the device can no longer read, it can only forget.
      }
    }
    _forgotten++;
    _freed = null;
    _timer?.cancel();
    _timer = null;
    _dropSignIn();
    _api = null;
    state = _closed(AdminStage.none);
    await vault.forget();
    if (api == null) {
      return locked ? AdminSignOut.notReached : AdminSignOut.done;
    }
    return await _end(api) ? AdminSignOut.done : AdminSignOut.notReached;
  }

  /// Forgets the sign-in without asking, as when the device signs out. An
  /// open one ends on the server; a locked one cannot be reached and runs
  /// out there.
  Future<void> forget() async {
    _forgotten++;
    _freed = null;
    await loaded;
    _timer?.cancel();
    _timer = null;
    _dropSignIn();
    final api = _api;
    _api = null;
    if (!ref.mounted) return;
    state = _closed(AdminStage.none);
    await ref.read(adminVaultProvider).forget();
    if (api != null) await _end(api);
  }

  /// For how long an unlocking holds from the next one on.
  Future<void> setMinutes(int minutes) async {
    if (!adminMinutesChoices.contains(minutes)) return;
    await ref.read(sessionStoreProvider).setAdminMinutes(minutes);
    state = AdminState(
      stage: state.stage,
      ready: state.ready,
      minutes: minutes,
      codeAsked: state.codeAsked,
      kept: state.kept,
      until: state.until,
      account: state.account,
      admin: state.admin,
      withApp: state.withApp,
      strict: state.strict,
    );
  }

  /// Whether only a fingerprint or face opens the administration from now
  /// on. The system asks for one first, to turn it on (so that it is known
  /// to work here) as to turn it off. Where none is enrolled, it cannot be
  /// turned on, and it can be turned off only while the administration is
  /// open: with it on, only a fingerprint or the password opened it.
  Future<AdminFailure?> setStrict(bool on, VaultPrompt prompt) async {
    await loaded;
    if (on == state.strict) return null;
    final vault = ref.read(adminVaultProvider);
    if (await vault.biometric()) {
      try {
        await vault.confirm(prompt.strict);
      } on VaultFailure catch (e) {
        return switch (e.fault) {
          VaultFault.canceled => AdminFailure.canceled,
          VaultFault.lockout => AdminFailure.lockout,
          _ => AdminFailure.failed,
        };
      }
    } else if (on || state.stage != AdminStage.open || _over) {
      return AdminFailure.failed;
    }
    await ref.read(sessionStoreProvider).setAdminBiometricOnly(on);
    if (!ref.mounted) return null;
    state = AdminState(
      stage: state.stage,
      ready: state.ready,
      minutes: state.minutes,
      codeAsked: state.codeAsked,
      kept: state.kept,
      until: state.until,
      account: state.account,
      admin: state.admin,
      withApp: state.withApp,
      strict: on,
    );
    return null;
  }

  /// Ends the sign-in on the server and closes [api]. `false` where the
  /// server did not hear of it; the device forgets it either way.
  Future<bool> _end(ApiClient api) async {
    try {
      // A sign-in that comes straight from the vault has no token yet.
      if (api.csrfToken == null) {
        final me = await api.get('/auth/me');
        final csrf = me is Map<String, dynamic> ? me['csrfToken'] : null;
        if (csrf is String) api.csrfToken = csrf;
      }
      await api.post('/auth/logout');
      return true;
    } on ApiException catch (e) {
      // Over already is as good as ended.
      return e.kind == ApiErrorKind.unauthorized;
    } finally {
      api.close();
    }
  }

  bool _adminOf(dynamic answer) {
    final permissions = answer is Map<String, dynamic>
        ? answer['permissions']
        : null;
    return permissions is Map<String, dynamic> && permissions['admin'] == true;
  }

  Account? _accountOf(dynamic answer) {
    if (answer is! Map<String, dynamic> || answer['user'] is! Map) return null;
    try {
      return Account.fromJson(answer);
    } on TypeError {
      return null;
    }
  }

  AdminFailure _refusal(ApiException e, AdminFailure wrong) {
    return switch (e.kind) {
      ApiErrorKind.unauthorized => wrong,
      ApiErrorKind.rateLimited => AdminFailure.tooMany,
      ApiErrorKind.network || ApiErrorKind.server => AdminFailure.offline,
      ApiErrorKind.forbidden when e.reason == 'password_login_disabled' =>
        AdminFailure.passwordOff,
      ApiErrorKind.forbidden => AdminFailure.cannotSignIn,
      _ => AdminFailure.failed,
    };
  }
}
