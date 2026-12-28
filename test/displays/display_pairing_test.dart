import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/onboarding/onboarding_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// Pairing the app as a wall display and talking to the server as one,
/// measured on 20.12.2026.
void main() {
  final server = Uri.parse('https://yuvomi.test');

  test('a code is complete with ten characters, spaces and dashes aside', () {
    expect(displayCodeComplete('37NHJ9RNX3'), isTrue);
    expect(displayCodeComplete('37nhj-9rnx3'), isTrue);
    expect(displayCodeComplete(' 37NH J9RN X3 '), isTrue);
    expect(displayCodeComplete('37NHJ9RNX'), isFalse);
    expect(displayCodeComplete('37NHJ9RNX33'), isFalse);
  });

  group('the connection of a display', () {
    late FakeServer fake;

    late int task;

    setUp(() {
      fake = FakeServer()..displayCodes.add('37NHJ9RNX3');
      task = fake.addTask('Geschenk kaufen');
    });

    test('pairing answers the credential the cookie carries', () async {
      final credential = await pairDisplay(
        server,
        code: '37nhj-9rnx3',
        label: ' Küche ',
        httpClient: fake.client,
      );
      expect(credential, 'yuvomi_display_1');
      expect(fake.bodies['POST /displays/pair'], {
        'code': '37nhj-9rnx3',
        'label': 'Küche',
      });
    });

    test('a code the server does not take is a 400', () async {
      await expectLater(
        pairDisplay(server, code: 'AAAAAAAAAA', httpClient: fake.client),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 400)),
      );
    });

    test('the credential goes as a cookie, never as a bearer, and a change '
        'carries the token it fetched first', () async {
      final credential = await pairDisplay(
        server,
        code: '37NHJ9RNX3',
        httpClient: fake.client,
      );
      final api = ApiClient(
        server: server,
        credential: credential,
        display: true,
        httpClient: fake.client,
      );
      await api.get('/tasks');
      final read = fake.headers['GET /tasks']!;
      expect(read['Authorization'], isNull);
      expect(read['Cookie'], contains('yuvomi.display=$credential'));

      fake.requests.clear();
      final fresh = ApiClient(
        server: server,
        credential: credential,
        display: true,
        httpClient: fake.client,
      );
      await fresh.patch(
        '/tasks/$task/status',
        body: {'status': 'done', 'done_by_user_id': 2},
      );
      // Without a token yet, it asks for one before the change.
      expect(fake.requests, ['GET /auth/me', 'PATCH /tasks/$task/status']);
      final write = fake.headers['PATCH /tasks/$task/status']!;
      expect(write['X-CSRF-Token'], startsWith('token-display-'));
      expect(write['Cookie'], contains('yuvomi.sid=display-'));
    });

    test('a forgotten session is asked for anew and the change goes once '
        'more', () async {
      final credential = await pairDisplay(
        server,
        code: '37NHJ9RNX3',
        httpClient: fake.client,
      );
      final api = ApiClient(
        server: server,
        credential: credential,
        display: true,
        httpClient: fake.client,
      );
      await api.get('/auth/me');
      // The server restarted and kept no session.
      fake.displaySessions.clear();
      fake.requests.clear();
      await api.patch(
        '/tasks/$task/status',
        body: {'status': 'done', 'done_by_user_id': 2},
      );
      expect(fake.requests, [
        'PATCH /tasks/$task/status',
        'GET /auth/me',
        'PATCH /tasks/$task/status',
      ]);
    });

    test('a revoked display is refused, and the cleared cookie does not '
        'replace the credential', () async {
      final credential = await pairDisplay(
        server,
        code: '37NHJ9RNX3',
        httpClient: fake.client,
      );
      final api = ApiClient(
        server: server,
        credential: credential,
        display: true,
        httpClient: fake.client,
      );
      fake.displayCredential = null;
      await expectLater(
        api.get('/tasks'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.unauthorized,
          ),
        ),
      );
      expect(api.cookie(displayCookie), isNull);
      fake.displayCredential = credential;
      await api.get('/tasks');
      expect(
        fake.headers['GET /tasks']!['Cookie'],
        contains('yuvomi.display=$credential'),
      );
    });
  });

  group('pairing on the sign-in', () {
    late FakeServer fake;
    late AppDatabase db;
    late MemorySessionStore store;

    setUp(() {
      fake = FakeServer()..displayCodes.add('37NHJ9RNX3');
      db = AppDatabase(NativeDatabase.memory());
      store = MemorySessionStore();
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
    }

    Future<ProviderContainer> show(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(store),
            databaseProvider.overrideWithValue(db),
            httpClientFactoryProvider.overrideWithValue(() => fake.client),
            reminderNotifierProvider.overrideWithValue(FakeNotifier()),
            backgroundJobsProvider.overrideWithValue(FakeJobs()),
          ],
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const OnboardingScreen(),
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
        await db.close();
      });
      await settle(tester);
      return ProviderScope.containerOf(
        tester.element(find.byType(OnboardingScreen)),
      );
    }

    Finder byKey(String key) => find.byKey(ValueKey(key));

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await settle(tester);
    }

    Future<void> toPairing(WidgetTester tester) async {
      await tester.enterText(find.byType(TextField).first, 'yuvomi.test');
      await tap(tester, find.text('Verbinden'));
      await tap(tester, byKey('display pair open'));
      expect(find.text('Tablet koppeln'), findsOneWidget);
    }

    testWidgets('a code from the administration pairs the device as a '
        'display', (tester) async {
      final app = await show(tester);
      await toPairing(tester);
      await tester.enterText(byKey('display code'), '37nhj9rnx3');
      await tester.enterText(byKey('display label'), 'Küche');
      await tap(tester, find.text('Koppeln'));

      final session = app.read(authProvider).value!;
      expect(session.display, isTrue);
      expect(session.credential, 'yuvomi_display_1');
      expect(session.account.user.displayName, 'Küche');
      expect(session.canRead('tasks'), isTrue);
      expect(session.canWrite('tasks'), isFalse);
      expect(fake.bodies['POST /displays/pair'], {
        'code': '37nhj9rnx3',
        'label': 'Küche',
      });
      // What the device keeps survives a restart as a display.
      expect((await store.read())!.display, isTrue);
    });

    testWidgets('an empty code and one of the wrong length are not sent', (
      tester,
    ) async {
      await show(tester);
      await toPairing(tester);
      await tap(tester, find.text('Koppeln'));
      expect(
        find.text('Gib den Kopplungscode aus den Einstellungen ein.'),
        findsOneWidget,
      );
      await tester.enterText(byKey('display code'), '37NHJ9RNX');
      await tap(tester, find.text('Koppeln'));
      expect(
        find.text(
          'Der Kopplungscode hat zehn Zeichen. Prüfe, ob eins fehlt oder zu '
          'viel ist.',
        ),
        findsOneWidget,
      );
      expect(fake.requests, isNot(contains('POST /displays/pair')));
    });

    testWidgets('a code the server does not take says so at the field', (
      tester,
    ) async {
      final app = await show(tester);
      await toPairing(tester);
      await tester.enterText(byKey('display code'), 'AAAAA-AAAAA');
      await tap(tester, find.text('Koppeln'));
      expect(find.text('Dieser Kopplungscode gilt nicht.'), findsOneWidget);
      expect(app.read(authProvider).value, isNull);
    });

    testWidgets('a display whose pairing ended opens the pairing again, '
        'with why', (tester) async {
      await store.setEndedDisplay('https://yuvomi.test');
      final app = await show(tester);
      // As in the app, where the sign-in waits for what the device holds.
      await tester.runAsync(() => app.read(authProvider.future));
      await settle(tester);
      expect(find.text('Tablet koppeln'), findsOneWidget);
      expect(byKey('display ended'), findsOneWidget);
      expect(
        find.text(
          'Dieses Tablet ist nicht mehr gekoppelt. Hol in der Verwaltung '
          'einen neuen Kopplungscode.',
        ),
        findsOneWidget,
      );
    });
  });
}
