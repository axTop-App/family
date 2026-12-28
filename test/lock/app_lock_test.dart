import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart'
    show adminVaultProvider;
import 'package:yuvomi_mobile/core/admin/admin_vault.dart';
import 'package:yuvomi_mobile/core/lock/app_lock.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/more/app_lock_gate.dart';
import 'package:yuvomi_mobile/features/more/app_lock_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_vault.dart';
import '../support/memory_session_store.dart';

const _prompt = VaultPrompt(title: 'App entsperren', subtitle: '');

void main() {
  late FakeVault vault;
  late MemorySessionStore store;

  setUp(() {
    vault = FakeVault();
    store = MemorySessionStore();
  });

  List<Override> overrides({int? atStart}) => [
    adminVaultProvider.overrideWithValue(vault),
    sessionStoreProvider.overrideWithValue(store),
    appLockAtStartProvider.overrideWithValue(atStart),
  ];

  ProviderContainer container({int? atStart}) {
    final c = ProviderContainer(overrides: overrides(atStart: atStart));
    addTearDown(c.dispose);
    return c;
  }

  final noon = DateTime(2026, 12, 12, 12);

  group('Regeln', () {
    test('off, as it starts, it never locks', () {
      final c = container();
      final lock = c.read(appLockProvider.notifier);
      expect(c.read(appLockProvider).locked, isFalse);
      lock.left(noon);
      lock.returned(noon.add(const Duration(hours: 5)));
      expect(c.read(appLockProvider).locked, isFalse);
    });

    test('on, it starts locked and opens once the person passes', () async {
      final c = container(atStart: 5);
      expect(c.read(appLockProvider).locked, isTrue);
      await c.read(appLockProvider.notifier).unlock(_prompt);
      expect(c.read(appLockProvider).locked, isFalse);
      expect(c.read(appLockProvider).minutes, 5);
      expect(vault.prompts.single.title, 'App entsperren');
    });

    test('it locks after the chosen time away, not before', () async {
      final c = container(atStart: 5);
      final lock = c.read(appLockProvider.notifier);
      await lock.unlock(_prompt);

      lock.left(noon);
      lock.returned(noon.add(const Duration(minutes: 4, seconds: 59)));
      expect(c.read(appLockProvider).locked, isFalse);

      lock.left(noon);
      lock.returned(noon.add(const Duration(minutes: 5)));
      expect(c.read(appLockProvider).locked, isTrue);
    });

    test('a clock turned back counts as away', () async {
      final c = container(atStart: 5);
      final lock = c.read(appLockProvider.notifier);
      await lock.unlock(_prompt);
      lock.left(noon);
      lock.returned(noon.subtract(const Duration(hours: 1)));
      expect(c.read(appLockProvider).locked, isTrue);
    });

    test('the asking itself does not count as away', () async {
      final c = container(atStart: 1);
      final lock = c.read(appLockProvider.notifier);
      vault.whileAsking = () async {
        // The system's page for the PIN covers the app.
        lock.left(noon);
        lock.returned(noon.add(const Duration(minutes: 3)));
      };
      await lock.unlock(_prompt);
      lock.returned(noon.add(const Duration(minutes: 4)));
      expect(c.read(appLockProvider).locked, isFalse);
    });

    test('giving up keeps it locked without a word; too many tries say '
        'so', () async {
      final c = container(atStart: 5);
      final lock = c.read(appLockProvider.notifier);
      vault.fault = VaultFault.canceled;
      await lock.unlock(_prompt);
      expect(c.read(appLockProvider).locked, isTrue);
      expect(c.read(appLockProvider).problem, isNull);

      vault.fault = VaultFault.lockout;
      await lock.unlock(_prompt);
      expect(c.read(appLockProvider).problem, AppLockProblem.lockout);
      expect(c.read(appLockProvider).asking, isFalse);
    });

    test(
      'without a lock of the device it opens and turns itself off',
      () async {
        store.lockMinutes = 5;
        vault.state = VaultReady.noLock;
        final c = container(atStart: 5);
        await c.read(appLockProvider.notifier).unlock(_prompt);
        expect(c.read(appLockProvider).locked, isFalse);
        expect(c.read(appLockProvider).on, isFalse);
        expect(store.lockMinutes, isNull);
        expect(vault.prompts, isEmpty);
      },
    );

    test('turning on and off asks first', () async {
      final c = container();
      final lock = c.read(appLockProvider.notifier);
      const on = VaultPrompt(title: 'App-Sperre einschalten', subtitle: '');
      const off = VaultPrompt(title: 'App-Sperre ausschalten', subtitle: '');

      vault.fault = VaultFault.canceled;
      expect(await lock.turnOn(5, on), isNull);
      expect(c.read(appLockProvider).on, isFalse);
      expect(store.lockMinutes, isNull);

      expect(await lock.turnOn(5, on), isNull);
      expect(c.read(appLockProvider).minutes, 5);
      expect(c.read(appLockProvider).locked, isFalse);
      expect(store.lockMinutes, 5);

      await lock.setMinutes(30);
      expect(store.lockMinutes, 30);

      vault.fault = VaultFault.lockout;
      expect(await lock.turnOff(off), AppLockProblem.lockout);
      expect(store.lockMinutes, 30);
      expect(await lock.turnOff(off), isNull);
      expect(c.read(appLockProvider).on, isFalse);
      expect(store.lockMinutes, isNull);
      expect(vault.prompts.map((p) => p.title), [
        'App-Sperre einschalten',
        'App-Sperre einschalten',
        'App-Sperre ausschalten',
        'App-Sperre ausschalten',
      ]);
    });

    test('turning off without a lock of the device does not ask', () async {
      final c = container(atStart: 5);
      final lock = c.read(appLockProvider.notifier);
      await lock.unlock(_prompt);
      vault.state = VaultReady.noLock;
      vault.prompts.clear();
      expect(
        await lock.turnOff(const VaultPrompt(title: 'x', subtitle: '')),
        isNull,
      );
      expect(c.read(appLockProvider).on, isFalse);
      expect(vault.prompts, isEmpty);
    });

    test('what the entry under "Mehr" says', () {
      final l = lookupAppLocalizations(const Locale('de'));
      expect(appLockSummary(l, null), 'Aus');
      expect(appLockSummary(l, 1), 'Nach 1 Minute im Hintergrund');
      expect(appLockSummary(l, 15), 'Nach 15 Minuten im Hintergrund');
      expect(appLockSummary(l, 60), 'Nach 1 Stunde im Hintergrund');
    });
  });

  group('Sperrseite', () {
    late DateTime now;

    Future<void> pump(WidgetTester tester, {int? atStart}) async {
      now = noon;
      // As in the app: the gate above a router.
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: TextButton(
                onPressed: () => context.push('/second'),
                child: const Text('Inhalt'),
              ),
            ),
          ),
          GoRoute(
            path: '/second',
            builder: (_, _) => const Scaffold(body: Text('Zweite Seite')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(atStart: atStart),
          child: MaterialApp.router(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
            builder: (context, child) => AppLockGate(
              backButtons: router.backButtonDispatcher,
              now: () => now,
              child: child,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('off, the app shows itself', (tester) async {
      await pump(tester);
      expect(find.text('Inhalt'), findsOne);
      expect(find.text('Die App ist gesperrt.'), findsNothing);
      expect(vault.prompts, isEmpty);
    });

    testWidgets('on, the system asks at once; giving up leaves it shut, '
        '"Entsperren" asks again', (tester) async {
      vault.fault = VaultFault.canceled;
      await pump(tester, atStart: 5);
      expect(vault.prompts, hasLength(1));
      expect(find.text('Die App ist gesperrt.'), findsOne);
      expect(find.bySemanticsLabel('Inhalt'), findsNothing);

      await tester.tap(find.text('Entsperren'));
      await tester.pumpAndSettle();
      expect(vault.prompts, hasLength(2));
      expect(find.text('Die App ist gesperrt.'), findsNothing);
      expect(find.bySemanticsLabel('Inhalt'), findsOne);
    });

    testWidgets('"Zurück" closes nothing beneath it', (tester) async {
      await pump(tester, atStart: 1);
      await tester.tap(find.text('Inhalt'));
      await tester.pumpAndSettle();
      expect(find.text('Zweite Seite'), findsOne);

      vault.fault = VaultFault.canceled;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = noon.add(const Duration(minutes: 2));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Die App ist gesperrt.'), findsOne);
      expect(vault.prompts, hasLength(2));

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Entsperren'));
      await tester.pumpAndSettle();
      expect(find.text('Zweite Seite'), findsOne);
    });

    testWidgets('a short while away leaves it open', (tester) async {
      await pump(tester, atStart: 5);
      expect(find.text('Die App ist gesperrt.'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = noon.add(const Duration(minutes: 2));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Die App ist gesperrt.'), findsNothing);
      expect(vault.prompts, hasLength(1));
    });
  });

  group('Einstellung', () {
    Future<void> pump(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(),
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const AppLockScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('turn on, choose a time, turn off', (tester) async {
      await pump(tester);
      expect(find.text('Sperren nach'), findsNothing);
      expect(
        find.text(
          'Benachrichtigungen und das Widget auf dem Startbildschirm zeigen '
          'weiter, was fällig ist.',
        ),
        findsOne,
      );

      await tester.tap(find.text('App sperren'));
      await tester.pumpAndSettle();
      expect(vault.prompts.single.title, 'App-Sperre einschalten');
      expect(store.lockMinutes, 5);
      expect(find.text('Sperren nach'), findsOne);

      await tester.tap(find.text('1 Minute'));
      await tester.pumpAndSettle();
      expect(store.lockMinutes, 1);

      await tester.tap(find.text('App sperren'));
      await tester.pumpAndSettle();
      expect(vault.prompts.last.title, 'App-Sperre ausschalten');
      expect(store.lockMinutes, isNull);
      expect(find.text('Sperren nach'), findsNothing);
    });

    testWidgets('on, it says that its asking opens the administration '
        'too', (tester) async {
      await pump(tester);
      await tester.tap(find.text('App sperren'));
      await tester.pumpAndSettle();

      expect(find.textContaining('öffnet dieselbe Abfrage auch sie'), findsOne);
    });

    testWidgets('where the administration takes a fingerprint alone, it '
        'says that its asking does not open it', (tester) async {
      store.biometricOnly = true;
      await pump(tester);
      await tester.tap(find.text('App sperren'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Sie nimmt nur Fingerabdruck oder Gesicht'),
        findsOne,
      );
      expect(
        find.textContaining('öffnet dieselbe Abfrage auch sie'),
        findsNothing,
      );
    });

    testWidgets('without a lock of the device it cannot be turned on', (
      tester,
    ) async {
      vault.state = VaultReady.noLock;
      await pump(tester);
      final tile = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
      expect(tile.onChanged, isNull);
      expect(
        find.textContaining('braucht dieses Gerät eine Gerätesperre'),
        findsOne,
      );
    });

    testWidgets('too many tries are said', (tester) async {
      vault.fault = VaultFault.lockout;
      await pump(tester);
      await tester.tap(find.text('App sperren'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Zu viele Versuche'), findsOne);
      expect(store.lockMinutes, isNull);
    });
  });
}
