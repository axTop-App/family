import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/admin/admin_vault.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/lock/app_lock.dart';
import 'package:yuvomi_mobile/core/providers.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/fake_vault.dart';
import '../support/memory_session_store.dart';

const appPrompt = VaultPrompt(title: 'App entsperren', subtitle: '');
const adminPrompt = VaultPrompt(title: 'Verwaltung', subtitle: 'Ada');

/// The lock of the app and the administration, one asking for both.
void main() {
  late FakeServer server;
  late FakeVault vault;
  late MemorySessionStore store;
  late AppDatabase db;

  setUp(() {
    server = FakeServer()..role = 'admin';
    vault = FakeVault();
    db = AppDatabase(NativeDatabase.memory());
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

  Future<ProviderContainer> app({int? lockAtStart = 5}) async {
    final container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(store),
        databaseProvider.overrideWithValue(db),
        reminderNotifierProvider.overrideWithValue(FakeNotifier()),
        backgroundJobsProvider.overrideWithValue(FakeJobs()),
        httpClientFactoryProvider.overrideWithValue(() => server.client),
        adminVaultProvider.overrideWithValue(vault),
        appLockAtStartProvider.overrideWithValue(lockAtStart),
        // A minute of the administration is a millisecond in here.
        adminHoldProvider.overrideWithValue(
          (minutes) => Duration(milliseconds: minutes),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authProvider.future);
    await container.read(adminUnlockProvider.notifier).loaded;
    return container;
  }

  AppLock lock(ProviderContainer c) => c.read(appLockProvider.notifier);
  AdminUnlock admin(ProviderContainer c) =>
      c.read(adminUnlockProvider.notifier);
  AdminState adminState(ProviderContainer c) => c.read(adminUnlockProvider);

  /// Lets the server answer what went out without being waited for.
  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  final noon = DateTime(2026, 12, 14, 12);

  /// Away for longer than the lock allows: the app locks on return.
  void away(ProviderContainer c) {
    lock(c).left(noon);
    lock(c).returned(noon.add(const Duration(minutes: 10)));
  }

  /// The app unlocked once, the administration signed in with it, and the
  /// app locked again after a while away.
  Future<ProviderContainer> kept() async {
    final c = await app();
    await lock(c).unlock(appPrompt);
    expect(await admin(c).signIn('password', adminPrompt), isNull);
    away(c);
    expect(c.read(appLockProvider).locked, isTrue);
    expect(adminState(c).stage, AdminStage.locked);
    vault.prompts.clear();
    server.requests.clear();
    return c;
  }

  test('one asking opens the app and the administration', () async {
    final c = await kept();

    await lock(c).unlock(appPrompt);
    await settle();

    expect(vault.prompts, [appPrompt]);
    expect(c.read(appLockProvider).locked, isFalse);
    expect(adminState(c).stage, AdminStage.open);
    expect(adminState(c).admin, isTrue);
    expect(server.requests, contains('GET /auth/me'));
  });

  test('only fingerprint or face: the asking for the app leaves the '
      'administration locked; it asks on its own and then holds with the '
      'app', () async {
    store.biometricOnly = true;
    final c = await kept();

    await lock(c).unlock(appPrompt);
    await settle();

    expect(vault.prompts, [appPrompt]);
    expect(vault.asked.last, 'confirm');
    expect(c.read(appLockProvider).locked, isFalse);
    expect(adminState(c).stage, AdminStage.locked);
    expect(server.requests, isNot(contains('GET /auth/me')));

    expect(await admin(c).unlock(adminPrompt), isNull);
    expect(vault.prompts.last, adminPrompt.strict);
    expect(adminState(c).withApp, isTrue);

    away(c);
    expect(adminState(c).stage, AdminStage.locked);
  });

  test('with the lock of the app it holds without a time and locks with '
      'the app', () async {
    final c = await kept();
    await lock(c).unlock(appPrompt);
    await settle();

    expect(adminState(c).withApp, isTrue);
    expect(adminState(c).until, isNull);
    // Fifteen "minutes" of the administration are over long since.
    await Future<void>.delayed(const Duration(milliseconds: 40));
    admin(c).check();
    expect(adminState(c).stage, AdminStage.open);
    expect(admin(c).client(), isNotNull);

    away(c);
    expect(adminState(c).stage, AdminStage.locked);
    expect(admin(c).client(), isNull);
  });

  test('signed in while the app is unlocked, it holds with the app', () async {
    final c = await app();
    await lock(c).unlock(appPrompt);

    await admin(c).signIn('password', adminPrompt);

    expect(adminState(c).withApp, isTrue);
    expect(adminState(c).until, isNull);
  });

  test('nothing kept: one asking for the app, the administration stays '
      'signed out', () async {
    final c = await app();

    await lock(c).unlock(appPrompt);

    expect(vault.prompts, [appPrompt]);
    expect(c.read(appLockProvider).locked, isFalse);
    expect(adminState(c).stage, AdminStage.none);
  });

  test('a key that is gone: the system asks once for the app, the '
      'administration wants the password', () async {
    final c = await kept();
    // The device forgets what it kept when a fingerprint comes in, before
    // the system asks.
    vault.secret = null;

    await lock(c).unlock(appPrompt);
    await settle();

    expect(vault.prompts, [appPrompt]);
    expect(c.read(appLockProvider).locked, isFalse);
    expect(adminState(c).stage, AdminStage.none);
  });

  test('who gives up stays outside, the administration locked', () async {
    final c = await kept();
    vault.fault = VaultFault.canceled;

    await lock(c).unlock(appPrompt);
    await settle();

    expect(c.read(appLockProvider).locked, isTrue);
    expect(c.read(appLockProvider).problem, isNull);
    expect(adminState(c).stage, AdminStage.locked);
    expect(vault.secret, isNotNull);
    expect(server.requests, isNot(contains('GET /auth/me')));
  });

  test('too many tries keep the app locked and say so', () async {
    final c = await kept();
    vault.fault = VaultFault.lockout;

    await lock(c).unlock(appPrompt);

    expect(c.read(appLockProvider).locked, isTrue);
    expect(c.read(appLockProvider).problem, AppLockProblem.lockout);
    expect(adminState(c).stage, AdminStage.locked);
  });

  test('without a connection the app opens; later the administration opens '
      'without asking again', () async {
    final c = await kept();
    server.offline = true;

    await lock(c).unlock(appPrompt);
    await settle();

    expect(c.read(appLockProvider).locked, isFalse);
    expect(adminState(c).stage, AdminStage.locked);

    server.offline = false;
    expect(await admin(c).unlock(adminPrompt), isNull);
    expect(vault.prompts, [appPrompt]);
    expect(adminState(c).stage, AdminStage.open);
  });

  test('what the app set free is gone once it locks', () async {
    final c = await kept();
    server.offline = true;
    await lock(c).unlock(appPrompt);
    await settle();
    away(c);
    server.offline = false;
    vault.prompts.clear();

    expect(await admin(c).unlock(adminPrompt), isNull);

    expect(vault.prompts, [adminPrompt]);
  });

  test(
    'a sign-in the server ended is forgotten and the app still opens',
    () async {
      final c = await kept();
      server.browserSessions.clear();

      await lock(c).unlock(appPrompt);
      await settle();

      expect(c.read(appLockProvider).locked, isFalse);
      expect(adminState(c).stage, AdminStage.none);
      expect(vault.secret, isNull);
    },
  );

  test(
    'turning the lock off gives the open administration the chosen time',
    () async {
      final c = await app();
      await lock(c).unlock(appPrompt);
      await admin(c).signIn('password', adminPrompt);

      expect(await lock(c).turnOff(appPrompt), isNull);

      expect(adminState(c).withApp, isFalse);
      expect(adminState(c).until, isNotNull);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(adminState(c).stage, AdminStage.locked);
    },
  );

  test(
    'turning the lock on lets an open administration hold with the app',
    () async {
      final c = await app(lockAtStart: null);
      await admin(c).signIn('password', adminPrompt);
      expect(adminState(c).until, isNotNull);

      expect(await lock(c).turnOn(5, appPrompt), isNull);

      expect(adminState(c).withApp, isTrue);
      expect(adminState(c).until, isNull);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(adminState(c).stage, AdminStage.open);
    },
  );

  test(
    'without the lock of the app it holds the chosen time, as before',
    () async {
      final c = await app(lockAtStart: null);

      await admin(c).signIn('password', adminPrompt);

      expect(adminState(c).withApp, isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(adminState(c).stage, AdminStage.locked);
    },
  );
}
