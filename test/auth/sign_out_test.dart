import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/memory_session_store.dart';

/// Signing out on purpose is not a sign-in the server ended: the sign-in
/// screen must not say so, nor that waiting changes were kept.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final session = Session(
    server: Uri.parse('https://yuvomi.test'),
    credential: 'geraet',
    account: const Account(
      user: SessionUser(
        id: 2,
        username: 'ben',
        displayName: 'Ben',
        avatarColor: '#34C759',
      ),
      modules: {'tasks': 'write'},
    ),
  );

  test('a refusal that comes in while the person signs out, or after, says '
      'nothing of an ended sign-in', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final store = MemorySessionStore(session);
    late ProviderContainer c;
    final requests = <String>[];
    final client = MockClient((request) async {
      requests.add('${request.method} ${request.url.path}');
      if (request.url.path.endsWith('/auth/devices/current')) {
        // A sync that was still out meets the ended credential now.
        await c.read(authProvider.notifier).sessionEnded();
      }
      return http.Response('', 204);
    });
    c = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(store),
        databaseProvider.overrideWithValue(db),
        httpClientFactoryProvider.overrideWithValue(() => client),
        reminderNotifierProvider.overrideWithValue(FakeNotifier()),
        backgroundJobsProvider.overrideWithValue(FakeJobs()),
      ],
    );
    addTearDown(() async {
      c.dispose();
      await db.close();
    });

    expect(await c.read(authProvider.future), isNotNull);
    await c.read(authProvider.notifier).signOut();

    expect(requests, ['DELETE /api/v1/auth/devices/current']);
    expect(c.read(authProvider).value, isNull);
    expect(c.read(sessionEndedProvider), isFalse);

    // A request that answers only after the sign-out ended.
    await c.read(authProvider.notifier).sessionEnded();
    expect(c.read(sessionEndedProvider), isFalse);
  });

  test(
    'a refusal while signed in still ends the sign-in and says so',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final c = ProviderContainer(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
          databaseProvider.overrideWithValue(db),
          httpClientFactoryProvider.overrideWithValue(
            () => MockClient((_) async => http.Response('', 204)),
          ),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
        ],
      );
      addTearDown(() async {
        c.dispose();
        await db.close();
      });

      expect(await c.read(authProvider.future), isNotNull);
      await c.read(authProvider.notifier).sessionEnded();
      expect(c.read(authProvider).value, isNull);
      expect(c.read(sessionEndedProvider), isTrue);
    },
  );
}
