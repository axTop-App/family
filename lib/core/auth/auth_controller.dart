import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../admin/admin_unlock.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/auth_api.dart';
import '../providers.dart';
import '../reminders/reminder_service.dart';
import 'session.dart';

const _ownerKey = 'owner';

/// The signed-in device, or `null` when nobody is signed in.
final authProvider = AsyncNotifierProvider<AuthController, Session?>(
  AuthController.new,
);

/// Set when the server ended the sign-in (signed out elsewhere, 90 days
/// without use), so the sign-in screen can say why it is showing.
final sessionEndedProvider = NotifierProvider<SessionEndedFlag, bool>(
  SessionEndedFlag.new,
);

class SessionEndedFlag extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

/// The server of a wall display whose pairing the server ended: the
/// sign-in opens the pairing again there and says why.
final endedDisplayProvider = NotifierProvider<EndedDisplay, Uri?>(
  EndedDisplay.new,
);

class EndedDisplay extends Notifier<Uri?> {
  @override
  Uri? build() => null;

  void set(Uri? server) => state = server;
}

/// For how long after a new credential a refusal still counts as one of
/// the old credential: a request that left with it may answer this late.
const _replacedGrace = Duration(seconds: 20);

class AuthController extends AsyncNotifier<Session?> {
  /// One change of the held sign-in after the other, so that each starts
  /// from what the one before left.
  Future<void> _changes = Future.value();

  /// Set while the credential of the device is being replaced, and when it
  /// last was.
  int _replacing = 0;
  DateTime? _replacedAt;

  /// Set while the person signs out: the credential ends on the server
  /// then, and a request still out answers with a refusal that is no news.
  bool _signingOut = false;

  @override
  Future<Session?> build() async {
    final store = ref.read(sessionStoreProvider);
    final session = await store.read();
    // A background run found the credential ended while the app was closed.
    if (session == null && await store.takeEndedByServer()) {
      ref.read(sessionEndedProvider.notifier).set(true);
    }
    if (session == null) {
      final display = Uri.tryParse(await store.endedDisplay() ?? '');
      if (display != null && display.hasScheme) {
        ref.read(endedDisplayProvider.notifier).set(display);
      }
    }
    return session;
  }

  Future<void> signIn(Session session) async {
    final db = ref.read(databaseProvider);
    // Data and waiting changes of the same person on the same server are
    // kept across a new sign-in; anybody else starts empty.
    if (await db.readMeta(_ownerKey) != session.owner) {
      await db.wipe();
      await _removeFiles();
      await db.writeMeta(_ownerKey, session.owner);
    }
    final store = ref.read(sessionStoreProvider);
    await store.write(session);
    await store.setEndedDisplay(null);
    ref.read(sessionEndedProvider.notifier).set(false);
    ref.read(endedDisplayProvider.notifier).set(null);
    state = AsyncData(session);
  }

  Future<void> _change(Session Function(Session session) change) {
    final run = _changes.then((_) async {
      final session = state.value;
      if (session == null) return;
      final next = change(session);
      final store = ref.read(sessionStoreProvider);
      await store.write(next);
      // Signed out meanwhile: nothing of the sign-in may come back.
      if (state.value == null) {
        await store.clear();
        return;
      }
      state = AsyncData(next);
    });
    _changes = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<void> updateAccount(Account account) =>
      _change((session) => session.withAccount(account));

  /// What the household has switched off, as the sync last read it.
  Future<void> updateDisabledModules(Set<String> disabled) =>
      _change((session) => session.withDisabledModules(disabled));

  Future<void> updateHiddenModules(Set<String> hidden) =>
      _change((session) => session.withHiddenModules(hidden));

  /// The server ends the credential of the device when the account gets a
  /// new password. [make] sets the password and answers the credential the
  /// device signs in with from then on. While it runs, and shortly after,
  /// a refusal of the old credential does not sign the device out. The
  /// data and what waits to be sent stay.
  Future<void> replaceCredential(Future<String> Function() make) async {
    _replacing++;
    try {
      final credential = await make();
      await _change((session) => session.withCredential(credential));
      _replacedAt = DateTime.now();
    } finally {
      _replacing--;
    }
  }

  bool get _credentialChanging {
    final at = _replacedAt;
    return _replacing > 0 ||
        (at != null && DateTime.now().difference(at) < _replacedGrace);
  }

  /// The files of documents and the photos of the inventory go with the
  /// data of the account.
  Future<void> _removeFiles() async {
    try {
      await ref.read(documentFilesProvider).clear();
    } catch (_) {
      // Nothing to remove, or the storage cannot be reached: the next read
      // of the documents removes what no longer belongs.
    }
    try {
      await ref.read(inventoryPhotosProvider).clear();
    } catch (_) {
      // The same: the next read of the inventory removes them.
    }
  }

  /// The person signs out: the credential ends on the server and everything
  /// held on the device goes. A wall display cannot end its pairing itself:
  /// it only forgets it, and an admin removes the device.
  Future<void> signOut() async {
    final session = state.value;
    _signingOut = true;
    try {
      if (session != null && session.display) {
        await _silence();
        await ref.read(sessionStoreProvider).clear();
        await ref.read(databaseProvider).wipe();
        await _removeFiles();
        ref.read(sessionEndedProvider.notifier).set(false);
        state = const AsyncData(null);
        return;
      }
      // While the device is still signed in: the sign-in of the
      // administration ends with it.
      await ref.read(adminUnlockProvider.notifier).forget();
      if (session != null) {
        final api = ApiClient(
          server: session.server,
          credential: session.credential,
          httpClient: ref.read(httpClientFactoryProvider)(),
        );
        try {
          await signOutDevice(api);
        } on ApiException {
          // Unreachable or already ended: the device forgets it either way.
        } finally {
          api.close();
        }
      }
      await _silence();
      await ref.read(sessionStoreProvider).clear();
      await ref.read(databaseProvider).wipe();
      await _removeFiles();
      // The person signed out; nothing ended the sign-in for them.
      ref.read(sessionEndedProvider.notifier).set(false);
      state = const AsyncData(null);
    } finally {
      _signingOut = false;
    }
  }

  /// The server no longer accepts the credential. The data stays until
  /// somebody signs in, so the same person loses nothing.
  Future<void> sessionEnded() async {
    // The refusal belongs to the credential that is being replaced, or to
    // one the person is just ending or already ended.
    final session = state.value;
    if (_credentialChanging || _signingOut || session == null) return;
    await ref.read(adminUnlockProvider.notifier).forget();
    final store = ref.read(sessionStoreProvider);
    await store.clear();
    await _silence();
    if (session.display) {
      // Revoked or removed in the administration: the tablet shows nothing
      // more until it is paired anew, and goes straight to that.
      await store.setEndedDisplay(session.server.toString());
      ref.read(endedDisplayProvider.notifier).set(session.server);
    } else {
      ref.read(sessionEndedProvider.notifier).set(true);
    }
    state = const AsyncData(null);
  }

  /// Nothing of this account may reach the person once it is signed out:
  /// every notification is taken back and nothing runs in the background.
  Future<void> _silence() async {
    // Not the app's own service: that one is built from the session this
    // controller holds and cannot be asked from in here.
    await ReminderService(
      db: ref.read(databaseProvider),
      queue: ref.read(outboxProvider),
      notifier: ref.read(reminderNotifierProvider),
      settings: ref.read(sessionStoreProvider),
    ).removeAll();
    await ref.read(backgroundJobsProvider).cancelAll();
  }
}
