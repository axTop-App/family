import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';

import 'support/fake_server.dart';

/// What the device keeps of a sign-in across a restart of the app.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Session session(SessionUser user) => Session(
    server: Uri.parse('https://yuvomi.test'),
    credential: 'device-credential',
    account: Account(
      user: user,
      modules: const {'tasks': 'write', 'rewards': 'read'},
      capabilities: const {'calendar_edit_others': 'none'},
    ),
  );

  test('a sign-in with the role of an admin survives being stored and '
      'read', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final store = SecureSessionStore();

    await store.write(
      session(
        const SessionUser(
          id: 1,
          username: 'dev',
          displayName: 'Dev Admin',
          avatarColor: '#FF2D55',
          role: 'admin',
        ),
      ),
    );
    final read = await SecureSessionStore().read();

    expect(read!.account.user.role, 'admin');
    expect(read.account.user.isAdmin, isTrue);
    expect(read.account.user.displayName, 'Dev Admin');
    expect(read.canRead('rewards'), isTrue);
    expect(read.canWrite('rewards'), isFalse);
    expect(read.mayEditOthers('calendar'), isFalse);
  });

  test('a sign-in stored before the app asked for the role is read as a '
      'member', () async {
    // As a version of the app before this one wrote it.
    FlutterSecureStorage.setMockInitialValues({
      'session': jsonEncode({
        'server': 'https://yuvomi.test',
        'credential': 'device-credential',
        'account': {
          'user': {
            'id': 1,
            'username': 'dev',
            'display_name': 'Dev Admin',
            'avatar_color': '#FF2D55',
          },
          'permissions': {
            'modules': {'tasks': 'write'},
            'capabilities': <String, String>{},
          },
        },
      }),
    });

    final read = await SecureSessionStore().read();

    expect(read!.account.user.role, 'member');
    expect(read.account.user.isAdmin, isFalse);
    expect(read.account.user.id, 1);
    expect(read.canWrite('tasks'), isTrue);
  });

  test('the account as the server reports it carries the role, also on a '
      'device that is never treated as an admin', () async {
    final server = FakeServer()..role = 'admin';
    final account = await fetchAccount(
      ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
    );

    expect(account.user.role, 'admin');
    expect(account.modules['rewards'], 'write');

    server.role = 'member';
    final member = await fetchAccount(
      ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
    );
    expect(member.user.isAdmin, isFalse);
  });

  test('what the household has switched off survives being stored and read, '
      'counts as no access and keeps across a refreshed account', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const user = SessionUser(
      id: 1,
      username: 'dev',
      displayName: 'Dev Admin',
      avatarColor: '#FF2D55',
    );
    await SecureSessionStore().write(
      session(user).withDisabledModules({'rewards', 'birthdays'}),
    );
    final read = (await SecureSessionStore().read())!;

    expect(read.disabledModules, {'rewards', 'birthdays'});
    expect(read.switchedOff('rewards'), isTrue);
    expect(read.moduleAccess('rewards'), 'none');
    expect(read.canRead('rewards'), isFalse);
    expect(read.canWrite('tasks'), isTrue);
    expect(read.switchedOff('tasks'), isFalse);
    expect(read.withAccount(read.account).switchedOff('rewards'), isTrue);
  });

  test('a sign-in stored before the app knew the switch has nothing '
      'switched off', () async {
    final stored = session(
      const SessionUser(
        id: 1,
        username: 'dev',
        displayName: 'Dev Admin',
        avatarColor: '#FF2D55',
      ),
    ).toJson()..remove('disabled_modules');
    FlutterSecureStorage.setMockInitialValues({'session': jsonEncode(stored)});

    final read = (await SecureSessionStore().read())!;

    expect(read.disabledModules, isEmpty);
    expect(read.canRead('rewards'), isTrue);
  });

  test('unlocking the administration holds a quarter of an hour until '
      'another time is chosen, and the choice survives signing out', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final store = SecureSessionStore();
    expect(await store.adminMinutes(), 15);

    await store.setAdminMinutes(5);
    await store.clear();

    expect(await SecureSessionStore().adminMinutes(), 5);
  });

  test('the administration takes the lock of the device until the person '
      'wants a fingerprint or face alone, and the choice survives signing '
      'out', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final store = SecureSessionStore();
    expect(await store.adminBiometricOnly(), isFalse);

    await store.setAdminBiometricOnly(true);
    await store.clear();
    expect(await SecureSessionStore().adminBiometricOnly(), isTrue);

    await store.setAdminBiometricOnly(false);
    expect(await SecureSessionStore().adminBiometricOnly(), isFalse);
  });

  test('a time the app does not offer is read as the quarter of an '
      'hour', () async {
    FlutterSecureStorage.setMockInitialValues({'admin_minutes': '7'});

    expect(await SecureSessionStore().adminMinutes(), 15);
  });
}
