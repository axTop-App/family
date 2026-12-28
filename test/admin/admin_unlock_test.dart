import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/admin/admin_vault.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/fake_vault.dart';
import '../support/memory_session_store.dart';

const prompt = VaultPrompt(title: 'Verwaltung', subtitle: 'Wer ist da?');

void main() {
  late FakeServer server;
  late FakeVault vault;
  late MemorySessionStore store;
  late AppDatabase db;

  /// How long a minute of unlocking lasts in here.
  var minute = const Duration(minutes: 1);

  setUp(() {
    server = FakeServer()..role = 'admin';
    vault = FakeVault();
    db = AppDatabase(NativeDatabase.memory());
    minute = const Duration(minutes: 1);
    store = MemorySessionStore(
      Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        account: const Account(
          user: SessionUser(
            id: 1,
            username: 'ada',
            displayName: 'Ada',
            avatarColor: '#FF2D55',
            role: 'admin',
          ),
          modules: {'tasks': 'write'},
        ),
      ),
    );
  });

  tearDown(() => db.close());

  Future<ProviderContainer> app() async {
    final container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(store),
        databaseProvider.overrideWithValue(db),
        reminderNotifierProvider.overrideWithValue(FakeNotifier()),
        backgroundJobsProvider.overrideWithValue(FakeJobs()),
        httpClientFactoryProvider.overrideWithValue(() => server.client),
        adminVaultProvider.overrideWithValue(vault),
        adminHoldProvider.overrideWithValue((minutes) => minute * minutes),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authProvider.future);
    await container.read(adminUnlockProvider.notifier).loaded;
    return container;
  }

  AdminUnlock unlock(ProviderContainer c) =>
      c.read(adminUnlockProvider.notifier);
  AdminState state(ProviderContainer c) => c.read(adminUnlockProvider);

  group('signing in', () {
    test('nobody is signed in at first', () async {
      final c = await app();

      expect(state(c).stage, AdminStage.none);
      expect(state(c).ready, VaultReady.ok);
      expect(state(c).minutes, 15);
      expect(unlock(c).client(), isNull);
    });

    test('the password of the account of the device opens it', () async {
      final c = await app();

      expect(await unlock(c).signIn('password', prompt), isNull);

      expect(server.bodies['POST /auth/login'], {
        'username': 'ada',
        'password': 'password',
      });
      expect(state(c).stage, AdminStage.open);
      expect(state(c).admin, isTrue);
      expect(state(c).account?.user.id, 1);
      expect(state(c).kept, isTrue);
      expect(state(c).until, isNotNull);
      // Kept is the cookie alone, and the system asked before it was.
      expect(vault.secret, server.browserSessions.keys.single);
      expect(vault.prompts, [prompt]);
    });

    test('its requests carry the cookie and the CSRF token', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      final api = unlock(c).client()!;

      await api.get('/auth/me');
      await api.post('/auth/logout');

      final sid = vault.secret!;
      expect(server.headers['GET /auth/me']?['Cookie'], contains(sid));
      expect(server.headers['GET /auth/me']?['Authorization'], isNull);
      expect(server.headers['POST /auth/logout']?['X-CSRF-Token'], 'csrf-1');
    });

    test('an account without the rights of an admin is told so', () async {
      server.role = 'member';
      final c = await app();

      await unlock(c).signIn('password', prompt);

      expect(state(c).stage, AdminStage.open);
      expect(state(c).admin, isFalse);
    });

    test('a wrong password is refused', () async {
      final c = await app();

      expect(
        await unlock(c).signIn('falsch', prompt),
        AdminFailure.wrongPassword,
      );

      expect(state(c).stage, AdminStage.none);
      expect(vault.secret, isNull);
      expect(vault.prompts, isEmpty);
    });

    test('too many tries are told apart from a wrong password', () async {
      server.failures.add((method: 'POST', path: '/auth/login', status: 429));
      final c = await app();

      expect(await unlock(c).signIn('password', prompt), AdminFailure.tooMany);
    });

    test('a server that takes no passwords says so', () async {
      server.refusals.add((
        method: 'POST',
        path: '/auth/login',
        status: 403,
        reason: 'password_login_disabled',
      ));
      final c = await app();

      expect(
        await unlock(c).signIn('password', prompt),
        AdminFailure.passwordOff,
      );
    });

    test('an account that may not sign in says so', () async {
      server.refusals.add((
        method: 'POST',
        path: '/auth/login',
        status: 403,
        reason: 'account_cannot_sign_in',
      ));
      final c = await app();

      expect(
        await unlock(c).signIn('password', prompt),
        AdminFailure.cannotSignIn,
      );
    });

    test('without a connection nothing happens', () async {
      server.offline = true;
      final c = await app();

      expect(await unlock(c).signIn('password', prompt), AdminFailure.offline);
      expect(state(c).stage, AdminStage.none);
    });

    test('a sign-in of another account is ended and not kept', () async {
      server.passwordUserId = 2;
      final c = await app();

      expect(
        await unlock(c).signIn('password', prompt),
        AdminFailure.otherAccount,
      );

      expect(state(c).stage, AdminStage.none);
      expect(vault.secret, isNull);
      expect(server.browserSessions, isEmpty);
    });

    test('who does not answer the system is in, but nothing is kept', () async {
      vault.fault = VaultFault.canceled;
      final c = await app();

      expect(await unlock(c).signIn('password', prompt), isNull);

      expect(state(c).stage, AdminStage.open);
      expect(state(c).kept, isFalse);
      expect(vault.secret, isNull);
    });
  });

  group('the second factor', () {
    setUp(() => server.secondFactor = true);

    test('is asked for before anything opens', () async {
      final c = await app();

      expect(await unlock(c).signIn('password', prompt), isNull);

      expect(state(c).stage, AdminStage.none);
      expect(state(c).codeAsked, isTrue);
      expect(server.browserSessions, isEmpty);
      expect(vault.prompts, isEmpty);
    });

    test('the right code opens', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);

      expect(await unlock(c).verify('123456', prompt), isNull);

      expect(state(c).stage, AdminStage.open);
      expect(state(c).codeAsked, isFalse);
      expect(vault.secret, server.browserSessions.keys.single);
    });

    test('a wrong code can be followed by the right one', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);

      expect(await unlock(c).verify('000000', prompt), AdminFailure.wrongCode);
      expect(state(c).codeAsked, isTrue);

      expect(await unlock(c).verify('123456', prompt), isNull);
      expect(state(c).stage, AdminStage.open);
    });

    test('a pause the server wants keeps the code step', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      server.failures.add((
        method: 'POST',
        path: '/auth/2fa/verify',
        status: 429,
      ));

      expect(await unlock(c).verify('123456', prompt), AdminFailure.tooMany);
      expect(state(c).codeAsked, isTrue);

      expect(await unlock(c).verify('123456', prompt), isNull);
    });

    test('a sign-in the server forgot starts over', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      server.refusals.add((
        method: 'POST',
        path: '/auth/2fa/verify',
        status: 401,
        reason: 'two_factor_no_pending_sign_in',
      ));

      expect(await unlock(c).verify('123456', prompt), AdminFailure.failed);

      expect(state(c).codeAsked, isFalse);
      expect(state(c).stage, AdminStage.none);
    });

    test('going back leaves the code step', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);

      unlock(c).cancelCode();

      expect(state(c).codeAsked, isFalse);
      expect(await unlock(c).verify('123456', prompt), AdminFailure.failed);
    });
  });

  group('only fingerprint or face', () {
    const ask = VaultPrompt(
      title: 'Nur Fingerabdruck oder Gesicht',
      subtitle: 'Ada',
    );

    test('is off until it is turned on, and turning it on asks for a '
        'fingerprint alone', () async {
      final c = await app();
      expect(state(c).strict, isFalse);

      expect(await unlock(c).setStrict(true, ask), isNull);

      expect(vault.prompts, [ask.strict]);
      expect(vault.prompts.single.biometricOnly, isTrue);
      expect(vault.asked, ['confirm']);
      expect(state(c).strict, isTrue);
      expect(store.biometricOnly, isTrue);
    });

    test('who does not pass there changes nothing', () async {
      final c = await app();

      vault.fault = VaultFault.canceled;
      expect(await unlock(c).setStrict(true, ask), AdminFailure.canceled);
      vault.fault = VaultFault.lockout;
      expect(await unlock(c).setStrict(true, ask), AdminFailure.lockout);

      expect(state(c).strict, isFalse);
      expect(store.biometricOnly, isFalse);
    });

    test('it is read when the app starts', () async {
      store.biometricOnly = true;
      final c = await app();

      expect(state(c).strict, isTrue);
    });

    test('without a fingerprint or face it cannot be turned on', () async {
      vault.enrolled = false;
      final c = await app();

      expect(await unlock(c).setStrict(true, ask), AdminFailure.failed);

      expect(vault.prompts, isEmpty);
      expect(state(c).strict, isFalse);
      expect(store.biometricOnly, isFalse);

      // Nor with the administration open.
      await unlock(c).signIn('password', prompt);
      expect(state(c).stage, AdminStage.open);
      expect(await unlock(c).setStrict(true, ask), AdminFailure.failed);
      expect(state(c).strict, isFalse);
      expect(store.biometricOnly, isFalse);
    });

    test('a question for a fingerprint alone is another question', () {
      expect(ask.strict, isNot(ask));
      expect(ask.strict.biometricOnly, isTrue);
      expect(ask.strict.title, ask.title);
      expect(ask.strict.subtitle, ask.subtitle);
      expect(ask.strict.strict, ask.strict);
    });

    test('unlocking, confirming a booking and signing out ask for a '
        'fingerprint alone; keeping after the password does not', () async {
      store.biometricOnly = true;
      final c = await app();
      await unlock(c).signIn('password', prompt);
      expect(vault.prompts, [prompt]);
      expect(state(c).kept, isTrue);
      expect(state(c).strict, isTrue);
      vault.prompts.clear();

      expect(await unlock(c).confirm(prompt), isNull);
      await unlock(c).lock();
      expect(await unlock(c).unlock(prompt), isNull);
      expect(state(c).strict, isTrue);
      await unlock(c).lock();
      expect(await unlock(c).signOut(prompt), AdminSignOut.done);

      expect(vault.prompts, [prompt.strict, prompt.strict, prompt.strict]);
      expect(
        [for (final asked in vault.prompts) asked.biometricOnly],
        [true, true, true],
      );
      expect(state(c).strict, isTrue);
    });

    test('without it they take the lock of the device as well', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      vault.prompts.clear();

      expect(await unlock(c).confirm(prompt), isNull);
      await unlock(c).lock();
      expect(await unlock(c).unlock(prompt), isNull);

      expect(
        [for (final asked in vault.prompts) asked.biometricOnly],
        [false, false],
      );
    });

    test('the lock of the app does not open it then', () async {
      store.biometricOnly = true;
      final c = await app();
      await unlock(c).signIn('password', prompt);
      await unlock(c).lock();
      vault.prompts.clear();

      expect(await unlock(c).unlockWithApp(prompt), isFalse);

      expect(vault.prompts, isEmpty);
      expect(state(c).stage, AdminStage.locked);
    });

    test('turning it off asks for a fingerprint alone as well', () async {
      store.biometricOnly = true;
      final c = await app();

      vault.fault = VaultFault.canceled;
      expect(await unlock(c).setStrict(false, ask), AdminFailure.canceled);
      expect(state(c).strict, isTrue);
      expect(store.biometricOnly, isTrue);

      expect(await unlock(c).setStrict(false, ask), isNull);
      expect(vault.prompts, [ask.strict, ask.strict]);
      expect(state(c).strict, isFalse);
      expect(store.biometricOnly, isFalse);
    });

    test('with no fingerprint left nothing is kept after the password, '
        'nothing is booked, and it is turned off only while the '
        'administration is open', () async {
      store.biometricOnly = true;
      vault.enrolled = false;
      final c = await app();

      expect(await unlock(c).setStrict(false, ask), AdminFailure.failed);
      expect(state(c).strict, isTrue);

      expect(await unlock(c).signIn('password', prompt), isNull);
      expect(state(c).stage, AdminStage.open);
      expect(state(c).kept, isFalse);
      expect(vault.secret, isNull);
      expect(vault.prompts, isEmpty);
      // The system has nothing to ask with.
      expect(await unlock(c).confirm(prompt), AdminFailure.failed);

      expect(await unlock(c).setStrict(false, ask), isNull);
      expect(state(c).strict, isFalse);
      expect(store.biometricOnly, isFalse);
      expect(vault.prompts, [prompt.strict]);
      expect(state(c).stage, AdminStage.open);
    });
  });

  group('before a booking', () {
    const ask = VaultPrompt(title: 'Buchung bestätigen', subtitle: 'Ada');

    test('the system asks although the administration is open', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      vault.prompts.clear();

      expect(await unlock(c).confirm(ask), isNull);

      expect(vault.prompts, [ask]);
      // The key of the vault is asked for, as for unlocking.
      expect(vault.asked.last, 'open');
      expect(state(c).stage, AdminStage.open);
    });

    test('who gives up, is locked out or cannot be asked does not '
        'pass', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);

      vault.fault = VaultFault.canceled;
      expect(await unlock(c).confirm(ask), AdminFailure.canceled);
      vault.fault = VaultFault.lockout;
      expect(await unlock(c).confirm(ask), AdminFailure.lockout);
      vault.fault = VaultFault.unavailable;
      expect(await unlock(c).confirm(ask), AdminFailure.failed);
      // The administration itself stays as it was.
      expect(state(c).stage, AdminStage.open);
    });

    test('a fingerprint enrolled meanwhile does not pass: the sign-in is '
        'given up and ends on the server', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      expect(server.browserSessions, hasLength(1));

      vault.fault = VaultFault.invalidated;
      expect(await unlock(c).confirm(ask), AdminFailure.keyGone);

      expect(state(c).stage, AdminStage.none);
      expect(vault.secret, isNull);
      expect(server.browserSessions, isEmpty);
    });

    test('where nothing is kept the system asks without a key', () async {
      final c = await app();
      vault.fault = VaultFault.canceled;
      await unlock(c).signIn('password', prompt);
      expect(state(c).kept, isFalse);
      vault.prompts.clear();

      expect(await unlock(c).confirm(ask), isNull);
      expect(vault.prompts, [ask]);
      expect(vault.asked.last, 'confirm');

      vault.fault = VaultFault.canceled;
      expect(await unlock(c).confirm(ask), AdminFailure.canceled);
      expect(state(c).stage, AdminStage.open);
    });

    test('locked, it asks nothing: unlocking is the question', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      await unlock(c).lock();
      vault.prompts.clear();

      expect(await unlock(c).confirm(ask), isNull);

      expect(vault.prompts, isEmpty);
      expect(state(c).stage, AdminStage.locked);
    });

    test('once the time is over it asks nothing either', () async {
      minute = Duration.zero;
      final c = await app();
      await unlock(c).signIn('password', prompt);
      vault.prompts.clear();

      expect(await unlock(c).confirm(ask), isNull);

      expect(vault.prompts, isEmpty);
    });

    test('a device without a lock has nothing to ask with', () async {
      vault.state = VaultReady.noLock;
      final c = await app();
      await unlock(c).signIn('password', prompt);
      expect(state(c).stage, AdminStage.open);

      expect(await unlock(c).confirm(ask), isNull);

      expect(vault.prompts, isEmpty);
    });
  });

  group('locking and unlocking', () {
    test('locking keeps the sign-in and gives no client', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);

      await unlock(c).lock();

      expect(state(c).stage, AdminStage.locked);
      expect(state(c).account, isNull);
      expect(unlock(c).client(), isNull);
      expect(server.browserSessions, hasLength(1));
      expect(vault.secret, isNotNull);
    });

    test('unlocking needs no password and asks the server', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      await unlock(c).lock();
      server.requests.clear();

      expect(await unlock(c).unlock(prompt), isNull);

      expect(server.requests, ['GET /auth/me']);
      expect(state(c).stage, AdminStage.open);
      expect(state(c).admin, isTrue);
      expect(state(c).kept, isTrue);
      expect(vault.prompts, hasLength(2));
      // The token for writing came with the answer.
      await unlock(c).client()!.post('/auth/logout');
      expect(server.browserSessions, isEmpty);
    });

    test('a newly started app finds the sign-in locked', () async {
      final first = await app();
      await unlock(first).signIn('password', prompt);
      first.dispose();

      final c = await app();

      expect(state(c).stage, AdminStage.locked);
      expect(await unlock(c).unlock(prompt), isNull);
      expect(state(c).stage, AdminStage.open);
    });

    test('giving up when the system asks leaves it locked', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      await unlock(c).lock();
      vault.fault = VaultFault.canceled;

      expect(await unlock(c).unlock(prompt), AdminFailure.canceled);

      expect(state(c).stage, AdminStage.locked);
      expect(vault.secret, isNotNull);
    });

    test('too many tries at the system leave it locked', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      await unlock(c).lock();
      vault.fault = VaultFault.lockout;

      expect(await unlock(c).unlock(prompt), AdminFailure.lockout);
      expect(state(c).stage, AdminStage.locked);
    });

    test('without a connection it stays locked and kept', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      await unlock(c).lock();
      server.offline = true;

      expect(await unlock(c).unlock(prompt), AdminFailure.offline);

      expect(state(c).stage, AdminStage.locked);
      expect(vault.secret, isNotNull);
    });

    test('it locks by itself when the chosen time is over', () async {
      minute = const Duration(milliseconds: 4);
      store.minutes = 5;
      final c = await app();
      await unlock(c).signIn('password', prompt);
      expect(state(c).stage, AdminStage.open);

      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(state(c).stage, AdminStage.locked);
      expect(unlock(c).client(), isNull);
    });

    test('once the time is over nothing goes out, also before a timer '
        'said so', () async {
      minute = Duration.zero;
      final c = await app();
      await unlock(c).signIn('password', prompt);
      expect(state(c).stage, AdminStage.open);

      expect(unlock(c).client(), isNull);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(state(c).stage, AdminStage.locked);
    });

    test('looking at it after the time is over locks it', () async {
      minute = Duration.zero;
      final c = await app();
      await unlock(c).signIn('password', prompt);

      unlock(c).check();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(state(c).stage, AdminStage.locked);
    });

    test('the chosen time stays on the device and counts from the '
        'next unlocking', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      final until = state(c).until!;

      await unlock(c).setMinutes(60);

      expect(store.minutes, 60);
      expect(state(c).minutes, 60);
      expect(state(c).until, until);
      await unlock(c).lock();
      await unlock(c).unlock(prompt);
      expect(
        state(c).until!.difference(DateTime.now()).inMinutes,
        inInclusiveRange(58, 60),
      );
    });

    test('a time that is not offered is not taken', () async {
      final c = await app();

      await unlock(c).setMinutes(600);

      expect(state(c).minutes, 15);
      expect(store.minutes, 15);
    });
  });

  group('when the password is needed again', () {
    test('the server ended the sign-in', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      await unlock(c).lock();
      server.browserSessions.clear();

      expect(await unlock(c).unlock(prompt), AdminFailure.ended);

      expect(state(c).stage, AdminStage.none);
      expect(vault.secret, isNull);
    });

    test('the key of the device is gone for good', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      await unlock(c).lock();
      vault.fault = VaultFault.invalidated;

      expect(await unlock(c).unlock(prompt), AdminFailure.keyGone);

      expect(state(c).stage, AdminStage.none);
      expect(vault.secret, isNull);
    });

    test('a function runs with the requests of the open sign-in', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);

      final me = await unlock(c).run((api) => api.get('/auth/me'));

      expect((me as Map<String, dynamic>)['permissions']['admin'], isTrue);
    });

    test('a function does not run while it is closed', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      await unlock(c).lock();
      server.requests.clear();

      await expectLater(
        unlock(c).run((api) => api.get('/auth/me')),
        throwsA(isA<AdminClosed>().having((e) => e.ended, 'ended', isFalse)),
      );

      expect(server.requests, isEmpty);
      expect(state(c).stage, AdminStage.locked);
    });

    test('a function the server answers 401 ends the sign-in', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      server.browserSessions.clear();

      await expectLater(
        unlock(c).run((api) => api.get('/auth/me')),
        throwsA(isA<AdminClosed>().having((e) => e.ended, 'ended', isTrue)),
      );

      expect(state(c).stage, AdminStage.none);
      expect(vault.secret, isNull);
      expect(unlock(c).client(), isNull);
      // Nothing was left to end over there.
      expect(server.requests, isNot(contains('POST /auth/logout')));
    });

    test('any other refusal leaves the sign-in open', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      server.failures.add((method: 'GET', path: '/auth/me', status: 503));

      await expectLater(
        unlock(c).run((api) => api.get('/auth/me')),
        throwsA(isA<ApiException>()),
      );

      expect(state(c).stage, AdminStage.open);
    });

    test('signing the administration out ends it on the server', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);

      expect(await unlock(c).signOut(prompt), AdminSignOut.done);

      expect(state(c).stage, AdminStage.none);
      expect(vault.secret, isNull);
      expect(server.browserSessions, isEmpty);
      expect(unlock(c).client(), isNull);
    });

    test('signing out without a connection forgets it and says that the '
        'server did not hear of it', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      server.offline = true;

      expect(await unlock(c).signOut(prompt), AdminSignOut.notReached);

      expect(state(c).stage, AdminStage.none);
      expect(vault.secret, isNull);
      expect(server.browserSessions, hasLength(1));
    });

    test('signing out with nobody signed in is done at once', () async {
      final c = await app();

      expect(await unlock(c).signOut(prompt), AdminSignOut.done);
      expect(server.requests, isEmpty);
    });

    test('signing out while locked asks the system first', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      await unlock(c).lock();

      expect(await unlock(c).signOut(prompt), AdminSignOut.done);

      expect(vault.prompts, hasLength(2));
      expect(server.browserSessions, isEmpty);
      expect(vault.secret, isNull);
      expect(state(c).stage, AdminStage.none);
    });

    test('signing out while locked, after the server ended it, is '
        'done', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      await unlock(c).lock();
      server.browserSessions.clear();

      expect(await unlock(c).signOut(prompt), AdminSignOut.done);
      expect(vault.secret, isNull);
    });

    test('signing out while locked with the key gone forgets it; the '
        'server did not hear of it', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      await unlock(c).lock();
      vault.fault = VaultFault.invalidated;

      expect(await unlock(c).signOut(prompt), AdminSignOut.notReached);

      expect(state(c).stage, AdminStage.none);
      expect(vault.secret, isNull);
      expect(server.browserSessions, hasLength(1));
    });

    test('signing out while locked can be given up', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      await unlock(c).lock();
      vault.fault = VaultFault.canceled;

      expect(await unlock(c).signOut(prompt), AdminSignOut.canceled);

      expect(state(c).stage, AdminStage.locked);
      expect(server.browserSessions, hasLength(1));
    });

    test('the device signs out: the administration goes with it', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);

      await c.read(authProvider.notifier).signOut();

      expect(state(c).stage, AdminStage.none);
      expect(vault.secret, isNull);
      expect(server.browserSessions, isEmpty);
    });

    test('the device signs out while it is locked: nothing is kept', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      await unlock(c).lock();

      await c.read(authProvider.notifier).signOut();

      expect(state(c).stage, AdminStage.none);
      expect(vault.secret, isNull);
      // Nobody was asked; the sign-in runs out on the server.
      expect(vault.prompts, hasLength(1));
    });

    test('the device signs out while the system asks whether to keep '
        'it: it does not open', () async {
      final c = await app();
      vault.whileAsking = () => c.read(authProvider.notifier).signOut();

      expect(await unlock(c).signIn('password', prompt), AdminFailure.failed);

      expect(state(c).stage, AdminStage.none);
      expect(unlock(c).client(), isNull);
      expect(vault.secret, isNull);
      expect(server.browserSessions, isEmpty);
    });

    test('the device signs out while the system asks to unlock: it does '
        'not open', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      await unlock(c).lock();
      vault.whileAsking = () => c.read(authProvider.notifier).signOut();

      expect(await unlock(c).unlock(prompt), AdminFailure.failed);

      expect(state(c).stage, AdminStage.none);
      expect(unlock(c).client(), isNull);
      expect(vault.secret, isNull);
    });

    test('the server ended the device: nothing is kept either', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);
      await unlock(c).lock();

      await c.read(authProvider.notifier).sessionEnded();

      expect(state(c).stage, AdminStage.none);
      expect(vault.secret, isNull);
    });
  });

  group('a device without a lock', () {
    setUp(() => vault.state = VaultReady.noLock);

    test('is asked again once it may have got one', () async {
      final c = await app();
      expect(state(c).ready, VaultReady.noLock);
      vault.state = VaultReady.ok;

      await unlock(c).refresh();

      expect(state(c).ready, VaultReady.ok);
      await unlock(c).signIn('password', prompt);
      expect(state(c).kept, isTrue);
    });

    test('forgets what it kept while it had one', () async {
      vault.secret = 'kept-before';

      final c = await app();

      expect(state(c).stage, AdminStage.none);
      expect(vault.secret, isNull);
    });

    test('keeps nothing', () async {
      final c = await app();

      expect(await unlock(c).signIn('password', prompt), isNull);

      expect(state(c).stage, AdminStage.open);
      expect(state(c).ready, VaultReady.noLock);
      expect(state(c).kept, isFalse);
      expect(vault.secret, isNull);
      expect(vault.prompts, isEmpty);
    });

    test('locking ends the sign-in on the server', () async {
      final c = await app();
      await unlock(c).signIn('password', prompt);

      await unlock(c).lock();

      expect(state(c).stage, AdminStage.none);
      expect(server.browserSessions, isEmpty);
    });

    test('so does the end of the chosen time', () async {
      minute = const Duration(milliseconds: 4);
      store.minutes = 1;
      final c = await app();
      await unlock(c).signIn('password', prompt);

      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(state(c).stage, AdminStage.none);
      expect(server.browserSessions, isEmpty);
    });
  });
}
