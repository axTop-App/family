import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/api/home_network.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/onboarding/onboarding_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

const _refused =
    'Außerhalb des Heimnetzes verbindet sich die App nur über https://, '
    'damit niemand Passwort und Daten mitliest.';

void main() {
  group('inHomeNetwork', () {
    for (final host in [
      'localhost',
      '127.0.0.1',
      '127.8.9.1',
      '[::1]',
      '10.0.2.2',
      '172.16.0.1',
      '172.31.255.255',
      '192.168.1.5',
      '169.254.7.7',
      '100.64.0.1',
      '100.127.1.1',
      '[fc00::1]',
      '[fd12:3456::1]',
      '[fe80::1]',
      '[febf::1]',
      'nas',
      'NAS',
      'nas.local',
      'nas.local.',
      'yuvomi.fritz.box',
      'yuvomi.lan',
      'yuvomi.home.arpa',
      'nas.tail1234.ts.net',
      'nas.netbird.cloud',
    ]) {
      test('$host lies in it', () {
        expect(inHomeNetwork(Uri.parse('http://$host:3000/x')), isTrue);
      });
    }

    for (final host in [
      'familie.example.com',
      'falle.local.example.com',
      'fritz.box.example.com',
      'meinfritz.box',
      '8.8.8.8',
      '9.255.255.255',
      '11.0.0.1',
      '100.63.255.255',
      '100.128.0.1',
      '172.15.0.1',
      '172.32.0.1',
      '192.167.1.1',
      '192.169.1.1',
      '169.253.1.1',
      '134744072',
      '0x08080808',
      '0x8.8.8.8',
      '[2001:db8::1]',
      '[fec0::1]',
      '[fb00::1]',
      '[::ffff:8.8.8.8]',
    ]) {
      test('$host does not', () {
        expect(inHomeNetwork(Uri.parse('http://$host')), isFalse);
      });
    }
  });

  group('probeServer', () {
    test('asks an address in the internet nothing over http', () async {
      final server = FakeServer();
      await expectLater(
        probeServer(
          Uri.parse('http://familie.example.com'),
          httpClient: server.client,
        ),
        throwsA(isA<UnencryptedServer>()),
      );
      expect(server.requests, isEmpty);
    });

    test('asks it over https, and the home network over http', () async {
      for (final address in [
        'https://familie.example.com',
        'http://192.168.1.5:3000',
      ]) {
        final server = FakeServer();
        final info = await probeServer(
          Uri.parse(address),
          httpClient: server.client,
        );
        expect(info.server.toString(), address);
        expect(server.requests, isNotEmpty);
      }
    });
  });

  group('Anmeldeseite', () {
    late FakeServer server;
    late AppDatabase db;

    setUp(() {
      server = FakeServer();
      db = AppDatabase(NativeDatabase.memory());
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

    Future<void> open(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(MemorySessionStore()),
            databaseProvider.overrideWithValue(db),
            httpClientFactoryProvider.overrideWithValue(() => server.client),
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
    }

    testWidgets('an address in the internet stays at the address', (
      tester,
    ) async {
      await open(tester);
      await tester.enterText(
        find.byType(TextField).first,
        'http://familie.example.com',
      );
      await tester.tap(find.text('Verbinden'));
      await settle(tester);
      expect(find.text(_refused), findsOneWidget);
      expect(find.text('Verbinden'), findsOneWidget);
      expect(server.requests, isEmpty);
    });

    testWidgets('the home network warns and connects', (tester) async {
      await open(tester);
      await tester.enterText(
        find.byType(TextField).first,
        'http://192.168.1.5:3000',
      );
      await tester.pump();
      expect(
        find.text(
          'Diese Adresse ist nicht verschlüsselt (http). Passwort und Daten '
          'lassen sich im Netzwerk mitlesen.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Verbinden'));
      await settle(tester);
      expect(find.text(_refused), findsNothing);
      expect(find.text('Anmelden'), findsWidgets);
    });

    testWidgets('a pairing link sends its code nowhere', (tester) async {
      await open(tester);
      ProviderScope.containerOf(tester.element(find.byType(OnboardingScreen)))
          .read(pendingPairLinkProvider.notifier)
          .set(
            PairLink.parse(
              Uri.parse(
                'yuvomi://pair?server=http%3A%2F%2Ffamilie.example.com'
                '&code=ABCD-1234',
              ),
            ),
          );
      await settle(tester);
      await tester.tap(find.text('Koppeln'));
      await settle(tester);
      expect(find.text(_refused), findsOneWidget);
      expect(server.requests, isEmpty);
    });

    testWidgets('an invitation there stays unencrypted and refused', (
      tester,
    ) async {
      await open(tester);
      await tester.enterText(
        find.byType(TextField).first,
        'http://familie.example.com/join?token=f00',
      );
      await tester.tap(find.text('Verbinden'));
      await settle(tester);
      expect(server.requests, isEmpty);
      await tester.tap(find.text('Verbinden'));
      await settle(tester);
      expect(find.text(_refused), findsOneWidget);
      expect(server.requests, isEmpty);
    });
  });
}
