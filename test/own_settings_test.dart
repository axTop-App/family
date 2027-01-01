import 'package:flutter/foundation.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/format_settings.dart';
import 'package:yuvomi_mobile/core/screensaver/screensaver.dart';
import 'package:yuvomi_mobile/core/today/wall_mode.dart';
import 'package:yuvomi_mobile/core/account/bar_order.dart';
import 'package:yuvomi_mobile/core/account/hidden_areas.dart';
import 'package:yuvomi_mobile/core/account/own_account.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/app_look.dart';
import 'package:yuvomi_mobile/core/look/large_text.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/daily_summary_settings.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_origins.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_texts.dart';
import 'package:yuvomi_mobile/core/sync/sync_controller.dart';
import 'package:yuvomi_mobile/features/more/more_screen.dart';
import 'package:yuvomi_mobile/features/more/own_settings_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import 'support/fake_jobs.dart';
import 'support/fake_notifier.dart';
import 'support/fake_server.dart';
import 'support/memory_session_store.dart';

/// The own settings: look and language on the device, the areas the
/// navigation leaves out.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeServer server;
  late AppDatabase db;
  late MemorySessionStore store;

  Session session({
    Set<String> disabled = const {},
    Set<String> hidden = const {},
    bool contacts = true,
  }) => Session(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    account: Account(
      user: const SessionUser(
        id: 1,
        username: 'ada',
        displayName: 'Ada',
        avatarColor: '#FF2D55',
      ),
      modules: {
        'tasks': 'write',
        'shopping': 'write',
        'calendar': 'write',
        'notes': 'write',
        if (contacts) 'contacts': 'read',
        'meals': 'write',
      },
    ),
    disabledModules: disabled,
    hiddenModules: hidden,
  );

  List<Override> overrides() => [
    sessionStoreProvider.overrideWithValue(store),
    databaseProvider.overrideWithValue(db),
    httpClientFactoryProvider.overrideWithValue(() => server.client),
    reminderNotifierProvider.overrideWithValue(FakeNotifier()),
    backgroundJobsProvider.overrideWithValue(FakeJobs()),
  ];

  setUpAll(initializeDateFormatting);

  setUp(() {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
    store = MemorySessionStore(session());
    chosenAppLanguage = null;
  });

  tearDown(() async {
    chosenAppLanguage = null;
    await db.close();
  });

  Future<ProviderContainer> app() async {
    final container = ProviderContainer(overrides: overrides());
    addTearDown(container.dispose);
    await container.read(authProvider.future);
    return container;
  }

  group('look and language', () {
    test('follow the system until chosen, and stay on the device', () async {
      final c = await app();

      expect(await c.read(appLookProvider.future), isA<AppLook>());
      expect(c.read(appLookProvider).value!.language, isNull);
      expect(c.read(appLookProvider).value!.theme, AppThemeChoice.system);

      await c.read(appLookProvider.notifier).setLanguage('en');
      await c.read(appLookProvider.notifier).setTheme(AppThemeChoice.dark);

      expect(store.language, 'en');
      expect(store.theme, 'dark');
      expect(chosenAppLanguage, 'en');
      expect(c.read(appLookProvider).value!.locale, const Locale('en'));
      expect(c.read(appLookProvider).value!.theme.mode, ThemeMode.dark);

      // A restart reads them again; signing out leaves them.
      await c.read(authProvider.notifier).signOut();
      final again = await app();
      final look = await again.read(appLookProvider.future);
      expect(look.language, 'en');
      expect(look.theme, AppThemeChoice.dark);
    });

    test('a language the app does not speak counts as the system', () async {
      store.language = 'fr';
      final c = await app();

      expect((await c.read(appLookProvider.future)).language, isNull);
      await loadChosenAppLanguage(store);
      expect(chosenAppLanguage, isNull);
    });

    test('back to the system forgets the choice', () async {
      store.language = 'en';
      final c = await app();
      await c.read(appLookProvider.future);

      await c.read(appLookProvider.notifier).setLanguage(null);

      expect(store.language, isNull);
      expect(chosenAppLanguage, isNull);
    });

    test('notifications speak the chosen language', () async {
      chosenAppLanguage = null;
      expect(reminderLocalizations([const Locale('de')]).localeName, 'de');

      chosenAppLanguage = 'en';
      expect(reminderLocalizations().localeName, 'en');
      chosenAppLanguage = 'de';
      expect(reminderLocalizations().localeName, 'de');
    });
  });

  test('larger text with a credential the server no longer takes ends the '
      'sign-in', () async {
    final c = await app();
    await db.writeMeta(largeTextKey, '0');
    server.credential = 'another';

    await expectLater(
      c.read(largeTextSavingProvider).save(true),
      throwsA(
        isA<AccountException>().having(
          (e) => e.failure,
          'failure',
          AccountFailure.ended,
        ),
      ),
    );
    expect(c.read(authProvider).value, isNull);
    expect(c.read(sessionEndedProvider), isTrue);
  });

  group('the hidden areas', () {
    test('are kept with the sign-in', () {
      final json = session(hidden: {'notes', 'calendar'}).toJson();
      final back = Session.fromJson(json)!;

      expect(back.hiddenModules, {'notes', 'calendar'});
      expect(back.hidden('notes'), isTrue);
      expect(back.withAccount(back.account).hiddenModules, hasLength(2));
      expect(back.withCredential('x').hiddenModules, hasLength(2));
      expect(back.withDisabledModules({}).hiddenModules, hasLength(2));
      // A sign-in kept before there were any.
      expect(
        Session.fromJson(json..remove('hidden_modules'))!.hiddenModules,
        isEmpty,
      );
    });

    test('follow what the server says after a sync', () async {
      final c = await app();
      c.listen(syncProvider, (_, _) {});
      server.hiddenModules = ['contacts'];

      await c.read(syncProvider.notifier).syncNow();

      expect(c.read(authProvider).value!.hidden('contacts'), isTrue);
      expect((await store.read())!.hidden('contacts'), isTrue);

      server.hiddenModules = [];
      await c.read(syncProvider.notifier).syncNow();
      expect(c.read(authProvider).value!.hiddenModules, isEmpty);
    });

    test('stay as they are where the server does not name them', () async {
      store = MemorySessionStore(session(hidden: {'notes'}));
      final c = await app();
      c.listen(syncProvider, (_, _) {});
      server.hiddenModules = null;

      await c.read(syncProvider.notifier).syncNow();

      expect(c.read(authProvider).value!.hidden('notes'), isTrue);
    });

    test('are saved at the server with the device', () async {
      final c = await app();

      final kept = await c.read(hiddenAreasProvider).save({
        'notes',
        'shopping',
      });

      expect(server.bodies['PUT /preferences'], {
        'hidden_modules': ['notes', 'shopping'],
      });
      expect(kept, {'notes', 'shopping'});
      expect(c.read(authProvider).value!.hiddenModules, {'notes', 'shopping'});
    });

    test('without a connection nothing changes', () async {
      store = MemorySessionStore(session(hidden: {'notes'}));
      final c = await app();
      server.offline = true;

      try {
        await c.read(hiddenAreasProvider).save({});
        fail('nothing was refused');
      } on AccountException catch (e) {
        expect(e.failure, AccountFailure.offline);
      }
      expect(c.read(authProvider).value!.hidden('notes'), isTrue);
    });
  });

  group('the bar below', () {
    test('a choice keeps what is not there right now, as far as there is '
        'room', () {
      List<String> kept(
        List<String> stored,
        List<String> shown,
        String name, {
        Set<String> hidden = const {},
      }) => placesAfterChoice(
        stored: stored,
        shown: shown,
        name: name,
        available: const {'calendar', 'tasks', 'kitchen', 'notes'},
        hidden: hidden,
      );
      // Nothing is missing: what the bar shows.
      expect(kept(['tasks'], ['tasks', 'notes', 'kitchen'], 'notes'), [
        'tasks',
        'notes',
        'kitchen',
      ]);
      const stored = ['calendar', 'budget', 'tasks'];
      expect(kept(stored, ['notes', 'tasks', 'kitchen'], 'notes'), [
        'notes',
        'budget',
        'tasks',
      ]);
      // All three chosen: no room is left.
      expect(kept(stored, ['calendar', 'tasks', 'notes'], 'notes'), [
        'calendar',
        'tasks',
        'notes',
      ]);
      // The person hid it: its place is free.
      expect(
        kept(
          stored,
          ['notes', 'tasks', 'kitchen'],
          'notes',
          hidden: {'budget'},
        ),
        ['notes', 'tasks', 'kitchen'],
      );
      // Two are missing and one fits: the earliest gives way.
      expect(
        kept(
          ['budget', 'health', 'tasks'],
          ['tasks', 'notes', 'kitchen'],
          'notes',
        ),
        ['health', 'tasks', 'notes'],
      );
    });

    test('takes the own choice, then calendar, tasks and the kitchen, '
        'then what follows in the order of "More"', () {
      final all = barCandidates(session(), const []);
      expect(all, [
        'calendar',
        'tasks',
        'notes',
        'kitchen',
        'contacts',
        'birthdays',
      ]);
      expect(resolveBar(const [], all), ['calendar', 'tasks', 'kitchen']);
      expect(resolveBar(const ['notes', 'kitchen', 'calendar'], all), [
        'notes',
        'kitchen',
        'calendar',
      ]);
      // What is not open goes, and a name counts once.
      expect(resolveBar(const ['budget', 'contacts', 'contacts'], all), [
        'contacts',
        'calendar',
        'tasks',
      ]);
      expect(
        resolveBar(const ['notes', 'contacts', 'birthdays', 'kitchen'], all),
        ['notes', 'contacts', 'birthdays'],
      );
      // The own order of the areas is the order that fills up.
      expect(barCandidates(session(), const ['notes', 'tasks']).take(3), [
        'notes',
        'tasks',
        'calendar',
      ]);
    });

    test('leaves out what is hidden, switched off or closed to the account; '
        'the kitchen stays while one of its parts is open', () {
      final hidden = barCandidates(
        session(hidden: {'tasks', 'meals', 'recipes'}),
        const [],
      );
      expect(hidden, ['calendar', 'notes', 'kitchen', 'contacts', 'birthdays']);
      expect(resolveBar(const [], hidden), ['calendar', 'kitchen', 'notes']);

      final off = session(disabled: {'shopping', 'meals', 'calendar'});
      expect(barCandidates(off, const []), ['tasks', 'notes', 'contacts']);
      expect(kitchenParts(off), isEmpty);
      expect(kitchenParts(session(disabled: {'shopping'})), [
        'meals',
        'recipes',
      ]);
    });
  });

  test('"More" leaves hidden areas out, of the app and of the web app', () {
    final ada = session(hidden: {'notes', 'meals'});

    expect(areaInMore(ada, 'contacts'), isTrue);
    expect(areaInMore(ada, 'notes'), isFalse);
    // No right, no entry, hidden or not.
    expect(areaInMore(ada, 'inventory'), isFalse);
    final web = webAreasInMore(ada).toList();
    // The recipes are an area of the app since Nr. 50, with a switch of
    // their own: hiding the kitchen's meals leaves them.
    expect(web, isNot(contains(WebArea.recipes)));
    expect(recipesInMore(ada), isTrue);
    // The birthdays are an area of the app since Nr. 33.
    expect(web, isNot(contains(WebArea.birthdays)));
    expect(web, isNot(contains(WebArea.meals)));
    // The household help is an area of the app since Nr. 49.
    expect(web, isNot(contains(WebArea.housekeeping)));
    expect(recipesInMore(session(hidden: {'recipes'})), isFalse);
  });

  group('the page', () {
    Future<ProviderContainer> show(
      WidgetTester tester, {
      String locale = 'de',
    }) async {
      tester.view
        ..physicalSize = const Size(800, 4400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(),
          child: MaterialApp(
            locale: Locale(locale),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const OwnSettingsScreen(),
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        // The database lets go of what the page watched on the next turn.
        await tester.pump(const Duration(seconds: 1));
      });
      await tester.pumpAndSettle();
      return ProviderScope.containerOf(
        tester.element(find.byType(OwnSettingsScreen)),
      );
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pumpAndSettle();
    }

    SwitchListTile area(WidgetTester tester, String label) => tester
        .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, label));

    testWidgets('lists the areas the account may see and the household '
        'has not switched off', (tester) async {
      store = MemorySessionStore(session(disabled: {'meals'}));
      await show(tester);

      expect(find.text('Eigene Einstellungen'), findsOneWidget);
      for (final shown in ['Aufgaben', 'Einkauf', 'Kalender', 'Notizen']) {
        expect(find.widgetWithText(SwitchListTile, shown), findsOneWidget);
      }
      // Read access is enough; birthdays follow the calendar.
      expect(find.widgetWithText(SwitchListTile, 'Kontakte'), findsOneWidget);
      expect(find.widgetWithText(SwitchListTile, 'Geburtstage'), findsOne);
      // Switched off, or no right.
      expect(find.widgetWithText(SwitchListTile, 'Mahlzeiten'), findsNothing);
      expect(find.widgetWithText(SwitchListTile, 'Inventar'), findsNothing);
    });

    testWidgets('puts the family name of contacts first, for everybody', (
      tester,
    ) async {
      await db.writeMeta('contact_name_order', 'given_first');
      await show(tester);
      final toggle = find.byKey(const ValueKey('family name first'));
      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);

      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await settle(tester);
      expect(server.bodies['PUT /preferences'], {
        'contact_name_order': 'family_first',
      });
      expect(server.contactNameOrder, 'family_first');
      // The names come from the server turned around: they are read anew.
      expect(server.requests.last, isNot('PUT /preferences'));
      expect(server.requests, contains('GET /contacts'));
      expect(tester.widget<SwitchListTile>(toggle).value, isTrue);

      server.offline = true;
      await tester.tap(toggle);
      await settle(tester);
      expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    });

    testWidgets('the device keeps the order at once, without a sync', (
      tester,
    ) async {
      await db.writeMeta('contact_name_order', 'given_first');
      final c = await show(tester);
      await c.read(formatSettingsProvider).save(contactNames: 'family_first');
      expect(await db.readMeta('contact_name_order'), 'family_first');
    });

    testWidgets('has no order of names at an older server', (tester) async {
      server.version = '2.95.0';
      await show(tester);
      expect(find.byKey(const ValueKey('family name first')), findsNothing);
    });

    testWidgets('has no order of names without the contacts', (tester) async {
      await db.writeMeta('contact_name_order', 'given_first');
      store = MemorySessionStore(session(disabled: {'contacts'}));
      await show(tester);
      expect(find.byKey(const ValueKey('family name first')), findsNothing);
    });

    testWidgets('nor without the right to them', (tester) async {
      await db.writeMeta('contact_name_order', 'given_first');
      store = MemorySessionStore(session(contacts: false));
      await show(tester);
      expect(find.byKey(const ValueKey('family name first')), findsNothing);
    });

    for (final (platform, names) in [
      (TargetPlatform.android, findsOneWidget),
      (TargetPlatform.iOS, findsNothing),
    ]) {
      testWidgets('the advice on saving battery on ${platform.name}', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = platform;
        await show(tester);
        expect(find.textContaining('kommt eine Erinnerung doppelt'), findsOne);
        expect(find.textContaining('Akku-Einstellungen'), names);
        debugDefaultTargetPlatformOverride = null;
      });
    }

    testWidgets('hides an area and shows it again', (tester) async {
      final c = await show(tester);

      await tester.tap(find.widgetWithText(SwitchListTile, 'Notizen'));
      await settle(tester);

      expect(server.hiddenModules, ['notes']);
      expect(area(tester, 'Notizen').value, isFalse);
      expect(c.read(authProvider).value!.hidden('notes'), isTrue);

      await tester.tap(find.widgetWithText(SwitchListTile, 'Notizen'));
      await settle(tester);
      expect(server.hiddenModules, isEmpty);
      expect(area(tester, 'Notizen').value, isTrue);
    });

    testWidgets('without a connection the switch goes back and says why', (
      tester,
    ) async {
      await show(tester);
      server.offline = true;

      await tester.tap(find.widgetWithText(SwitchListTile, 'Notizen'));
      await settle(tester);

      expect(area(tester, 'Notizen').value, isTrue);
      expect(
        find.text('Das geht nur mit Verbindung zum Server.'),
        findsOneWidget,
      );
    });

    testWidgets('chooses a place of the bar below', (tester) async {
      final c = await show(tester);

      expect(find.text('Untere Leiste'), findsOneWidget);
      for (final (place, name) in [
        (0, 'calendar'),
        (1, 'tasks'),
        (2, 'kitchen'),
      ]) {
        expect(find.byKey(ValueKey('bar place $place $name')), findsOneWidget);
      }
      await tester.ensureVisible(
        find.byKey(const ValueKey('bar place 2 kitchen')),
      );
      await tester.tap(find.byKey(const ValueKey('bar place 2 kitchen')));
      await tester.pumpAndSettle();
      // What stands at another place stays there, and looks so.
      expect(
        tester.widget<Text>(find.text('Aufgaben').last).style?.color?.a,
        lessThan(0.5),
      );
      expect(tester.widget<Text>(find.text('Notizen').last).style, isNull);
      await tester.tap(find.text('Aufgaben').last, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(server.mobileNavOrder, isEmpty);
      await tester.tap(find.text('Notizen').last);
      await settle(tester);

      expect(server.mobileNavOrder, ['calendar', 'tasks', 'notes']);
      expect(c.read(barProvider), ['calendar', 'tasks', 'notes']);
      expect(find.byKey(const ValueKey('bar place 2 notes')), findsOneWidget);
    });

    testWidgets('a place of an area switched off for now is kept beside a new '
        'choice', (tester) async {
      await db.writeMeta(
        'mobile_nav_order',
        '["inventory","calendar","tasks"]',
      );
      final c = await show(tester);
      expect(c.read(barProvider), ['calendar', 'tasks', 'kitchen']);
      await tester.ensureVisible(
        find.byKey(const ValueKey('bar place 1 tasks')),
      );
      await tester.tap(find.byKey(const ValueKey('bar place 1 tasks')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Notizen').last);
      await settle(tester);
      expect(server.mobileNavOrder, ['inventory', 'calendar', 'notes']);
      expect(c.read(barProvider).take(2), ['calendar', 'notes']);
    });

    testWidgets('without a connection the place stays and the page says why', (
      tester,
    ) async {
      final c = await show(tester);
      server.offline = true;

      await tester.ensureVisible(
        find.byKey(const ValueKey('bar place 2 kitchen')),
      );
      await tester.tap(find.byKey(const ValueKey('bar place 2 kitchen')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Notizen').last);
      await settle(tester);

      expect(c.read(barProvider), ['calendar', 'tasks', 'kitchen']);
      // The field shows the kitchen again, not what was chosen.
      expect(
        tester
            .state<FormFieldState<String>>(
              find.byKey(const ValueKey('bar place 2 kitchen')),
            )
            .value,
        'kitchen',
      );
      expect(
        find.text('Das geht nur mit Verbindung zum Server.'),
        findsOneWidget,
      );
    });

    testWidgets('chooses look and language', (tester) async {
      final c = await show(tester);

      await tester.tap(find.text('Dunkel'));
      await settle(tester);
      expect(store.theme, 'dark');
      expect(c.read(appLookProvider).value!.theme, AppThemeChoice.dark);

      await tester.tap(find.text('English'));
      await settle(tester);
      expect(store.language, 'en');

      await tester.tap(find.text('Wie das System'));
      await settle(tester);
      expect(store.language, isNull);
    });

    testWidgets('the daily summary speaks the language chosen', (tester) async {
      server.dailySummary = {'enabled': true, 'time': '07:00', 'locale': 'de'};
      final c = await show(tester);
      await c.read(dailySummarySettingsProvider).read();

      await tester.tap(find.text('English'));
      await settle(tester);
      expect(server.dailySummary!['locale'], 'en');
    });

    testWidgets('larger text is a choice of the account; without a yes it '
        'goes back', (tester) async {
      await db.writeMeta(largeTextKey, '0');
      await show(tester);
      final toggle = find.byKey(const ValueKey('large text'));
      await tester.tap(toggle);
      await settle(tester);
      expect(server.bodies['PUT /preferences'], {'large_text': true});
      expect(await db.readMeta(largeTextKey), '1');
      expect(tester.widget<SwitchListTile>(toggle).value, isTrue);

      server.offline = true;
      await tester.tap(toggle);
      await settle(tester);
      expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
      expect(await db.readMeta(largeTextKey), '1');
      expect(
        find.text('Das geht nur mit Verbindung zum Server.'),
        findsOneWidget,
      );
    });

    testWidgets('an older server has no larger text', (tester) async {
      await db.writeMeta(largeTextKey, '');
      await show(tester);
      expect(find.byKey(const ValueKey('large text')), findsNothing);
    });

    testWidgets('the wall mode of this device and its night hours', (
      tester,
    ) async {
      final c = await show(tester);
      await tester.ensureVisible(find.byKey(const Key('wall mode switch')));
      await tester.tap(find.byKey(const Key('wall mode switch')));
      await settle(tester);
      expect(store.wall, isTrue);
      expect(c.read(wallModeProvider).value, isTrue);
      expect(
        find.text('Wand-Modus an - sichtbar unter Heute.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('wall night from')));
      await settle(tester);
      await tester.tap(find.text('21:00').last);
      await settle(tester);
      expect(store.night, '21-6');
      expect(c.read(nightHoursProvider), (from: 21, until: 6));
      // The hour the other end stands on cannot be chosen.
      await tester.tap(find.byKey(const Key('wall night until')));
      await settle(tester);
      await tester.tap(find.text('21:00').last, warnIfMissed: false);
      await settle(tester);
      expect(store.night, '21-6');
      await tester.tap(find.text('07:00').last);
      await settle(tester);
      expect(store.night, '21-7');

      await tester.tap(find.byKey(const Key('wall mode switch')));
      await settle(tester);
      expect(store.wall, isFalse);
      expect(find.text('Wand-Modus aus.'), findsOneWidget);
    });

    testWidgets('the photo screensaver of this device, once there are '
        'photos', (tester) async {
      await show(tester);
      final off = find.byKey(const Key('screensaver off'));
      await tester.ensureVisible(off);
      expect(find.text('Foto-Bildschirmschoner'), findsOneWidget);
      // Only an admin is shown the way to Immich.
      expect(find.text('Immich verbinden'), findsNothing);

      await tester.runAsync(() => db.writeMeta(screensaverEnabledKey, '1'));
      await settle(tester);
      expect(off, findsNothing);
      final idle = find.byKey(const Key('screensaver idle'));
      await tester.ensureVisible(idle);
      expect(find.text('5 Minuten'), findsOneWidget);
      await tester.tap(idle);
      await settle(tester);
      await tester.tap(find.text('1 Minute').last);
      await settle(tester);
      expect(store.idle, 60);
      expect(
        find.text(
          'Wartezeit des Bildschirmschoners auf diesem Gerät: 1 Minute.',
        ),
        findsOneWidget,
      );

      await tester.tap(idle);
      await settle(tester);
      await tester.tap(find.text('Nie').last);
      await settle(tester);
      expect(store.idle, 0);
      expect(
        find.text('Wartezeit des Bildschirmschoners auf diesem Gerät: Nie.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('screensaver night only')));
      await settle(tester);
      expect(store.nightOnly, isTrue);

      await tester.ensureVisible(find.byKey(const Key('screensaver cover')));
      await tester.tap(find.byKey(const Key('screensaver clock')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('screensaver cover')));
      await settle(tester);
      expect(store.clock, isFalse);
      expect(store.cover, isTrue);
      expect(
        find.text(
          'Für dieses Gerät gespeichert. Gilt ab dem nächsten Start des '
          'Bildschirmschoners.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('in English', (tester) async {
      await show(tester, locale: 'en');

      expect(find.text('My settings'), findsOneWidget);
      expect(find.text('Like the system'), findsOneWidget);
      expect(find.text('Deutsch'), findsOneWidget);
      expect(find.widgetWithText(SwitchListTile, 'Notes'), findsOneWidget);
    });
  });
}
