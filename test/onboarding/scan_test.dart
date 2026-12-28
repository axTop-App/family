import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/auth/qr_scanner.dart';
import 'package:yuvomi_mobile/core/auth/scanner_license.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/onboarding/onboarding_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

class _Scanner implements QrScanner {
  String? text;
  QrScanFailure? failure;
  final hints = <String>[];

  @override
  Future<String?> scan({required String hint, required String cancel}) async {
    hints.add('$hint|$cancel');
    if (failure case final failure?) throw QrScanException(failure);
    return text;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DeviceQrScanner', () {
    const channel = MethodChannel('yuvomi/scan');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    Future<String?> scan() =>
        const DeviceQrScanner().scan(hint: 'Hinweis', cancel: 'Zurück');

    test('hands over the texts and answers the text of the code', () async {
      MethodCall? asked;
      messenger.setMockMethodCallHandler(channel, (call) async {
        asked = call;
        return 'yuvomi://pair';
      });
      expect(await scan(), 'yuvomi://pair');
      expect(asked!.method, 'scan');
      expect(asked!.arguments, {'hint': 'Hinweis', 'cancel': 'Zurück'});
    });

    test('answers nothing when the person gave up', () async {
      messenger.setMockMethodCallHandler(channel, (_) async => null);
      expect(await scan(), isNull);
    });

    for (final (code, failure) in [
      ('denied', QrScanFailure.denied),
      ('no_camera', QrScanFailure.noCamera),
      ('failed', QrScanFailure.failed),
      ('other', QrScanFailure.failed),
    ]) {
      test('$code is ${failure.name}', () async {
        messenger.setMockMethodCallHandler(
          channel,
          (_) async => throw PlatformException(code: code),
        );
        await expectLater(
          scan(),
          throwsA(
            isA<QrScanException>().having((e) => e.failure, 'failure', failure),
          ),
        );
      });
    }

    test('fails where nothing answers', () async {
      await expectLater(scan(), throwsA(isA<QrScanException>()));
    });
  });

  test('the licences name what reads the code', () async {
    registerScannerLicense();
    final entries = await LicenseRegistry.licenses
        .where((entry) => entry.packages.contains('ZXing'))
        .toList();
    expect(entries.single.packages, ['CameraX', 'ZXing']);
    expect(entries.single.paragraphs.first.text, contains('Apache License'));
  });

  group('Anmeldeseite', () {
    late FakeServer server;
    late AppDatabase db;
    late _Scanner scanner;

    setUp(() {
      server = FakeServer();
      db = AppDatabase(NativeDatabase.memory());
      scanner = _Scanner();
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

    Future<void> scan(WidgetTester tester) async {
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
            qrScannerProvider.overrideWithValue(scanner),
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
      await tester.tap(find.text('QR-Code scannen'));
      await settle(tester);
    }

    testWidgets('a pairing link asks first and then pairs', (tester) async {
      scanner.text =
          ' yuvomi://pair?server=https%3A%2F%2Fyuvomi.test&code=ABCD-1234\n';
      await scan(tester);
      expect(scanner.hints.single, contains('Angemeldete Geräte'));
      expect(scanner.hints.single, endsWith('|Abbrechen'));
      expect(
        find.text('Diese App wird mit https://yuvomi.test verbunden.'),
        findsOneWidget,
      );
      expect(server.requests, isEmpty);
      await tester.tap(find.text('Koppeln'));
      await settle(tester);
      expect(server.requests, contains('POST /auth/devices/pair/redeem'));
    });

    testWidgets('declining the server asks it nothing', (tester) async {
      scanner.text =
          'yuvomi://pair?server=https%3A%2F%2Fyuvomi.test&code=ABCD-1234';
      await scan(tester);
      await tester.tap(find.text('Abbrechen'));
      await settle(tester);
      expect(server.requests, isEmpty);
      expect(find.text('Verbinden'), findsOneWidget);
    });

    testWidgets('an invitation belongs in the browser', (tester) async {
      scanner.text = 'https://yuvomi.test/join?token=f00';
      await scan(tester);
      expect(find.byKey(const ValueKey('invite in browser')), findsOneWidget);
      expect(server.requests, isEmpty);
    });

    testWidgets('another code is named as such', (tester) async {
      for (final text in [
        'https://yuvomi.test',
        'WIFI:S:Gast;;',
        'yuvomi://open/tasks/new',
        'yuvomi://pair?server=https%3A%2F%2Fyuvomi.test',
        ':::',
      ]) {
        scanner.text = text;
        if (scanner.hints.isEmpty) {
          await scan(tester);
        } else {
          await tester.tap(find.text('QR-Code scannen'));
          await settle(tester);
        }
        expect(
          find.text('Dieser QR-Code ist nicht von Yuvomi.'),
          findsOneWidget,
          reason: text,
        );
      }
      expect(server.requests, isEmpty);
    });

    testWidgets('giving up says nothing', (tester) async {
      await scan(tester);
      expect(find.text('Dieser QR-Code ist nicht von Yuvomi.'), findsNothing);
      expect(find.text('QR-Code scannen'), findsOneWidget);
    });

    for (final (failure, text) in [
      (
        QrScanFailure.denied,
        'Die Kamera ist für die App nicht erlaubt. Gib sie in den '
            'Einstellungen des Geräts frei.',
      ),
      (
        QrScanFailure.noCamera,
        'Dieses Gerät hat keine Kamera. Gib Adresse und Code von Hand ein.',
      ),
      (
        QrScanFailure.failed,
        'Die Kamera ließ sich nicht starten. Versuche es noch einmal, oder '
            'gib Adresse und Code von Hand ein.',
      ),
    ]) {
      testWidgets('says so when it is ${failure.name}', (tester) async {
        scanner.failure = failure;
        await scan(tester);
        expect(find.text(text), findsOneWidget);
      });
    }

    testWidgets('the step with the code offers it as well', (tester) async {
      server.passwordLogin = false;
      await scan(tester);
      await tester.enterText(
        find.byType(TextField).first,
        'https://yuvomi.test',
      );
      await tester.tap(find.text('Verbinden'));
      await settle(tester);
      expect(find.text('Kopplungscode'), findsOneWidget);
      await tester.tap(find.text('QR-Code scannen'));
      await settle(tester);
      expect(scanner.hints, hasLength(2));
    });
  });
}
