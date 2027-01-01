import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/feeds/feed_links.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/more/feed_links_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

Session _session(
  FakeServer server,
  Map<String, String> modules, {
  Set<String> disabled = const {},
}) => Session(
  server: Uri.parse('https://yuvomi.test'),
  credential: server.credential,
  account: Account(
    user: const SessionUser(
      id: 2,
      username: 'ben',
      displayName: 'Ben',
      avatarColor: '#34C759',
    ),
    modules: modules,
  ),
  disabledModules: disabled,
);

const _all = {
  'calendar': 'write',
  'meals': 'write',
  'inventory': 'write',
  'schedule': 'write',
  'waste': 'write',
  'health': 'write',
};

/// The personal feeds of the web app: on, off, a new address, the calendar's
/// options and the kinds of waste.
void main() {
  group('feeds', () {
    test('a feed shows where the app shows its area', () {
      final server = FakeServer();
      expect(feedKindsFor(_session(server, _all)), FeedKind.values);
      expect(
        feedKindsFor(
          _session(
            server,
            const {'calendar': 'read', 'waste': 'read', 'health': 'none'},
            disabled: const {'birthdays'},
          ),
        ),
        [FeedKind.calendar, FeedKind.waste],
      );
    });

    test('the state, the short address and the one to subscribe to', () {
      expect(FeedState.of({'data': null}).on, isFalse);
      expect(
        FeedState.of({
          'data': {'token': null},
        }).on,
        isFalse,
      );
      final calendar = FeedState.of({
        'data': {
          'token': 'abcdefghijklmnop',
          'url': 'http://10.0.2.2:3056/feed/calendar/abcdefghijklmnop.ics',
          'showAssignees': true,
        },
      });
      expect(calendar.on, isTrue);
      expect(calendar.showAssignees, isTrue);
      // Without a value the web app counts birthdays in.
      expect(calendar.includeBirthdays, isTrue);
      expect(
        feedShortUrl(calendar.url!),
        'http://10.0.2.2:3056/feed/calendar/abcdef….ics',
      );
      expect(
        feedSubscribeUri(calendar.url!).toString(),
        'webcal://10.0.2.2:3056/feed/calendar/abcdefghijklmnop.ics',
      );
      expect(
        FeedState.of({
          'data': {
            'token': 't',
            'url': 'https://y.test/feed/waste/t.ics',
            'type_ids': [2],
          },
        }).typeIds,
        [2],
      );
    });

    test('the writer turns on, renews, sets and turns off as the server '
        'allows', () async {
      final server = FakeServer()..addWasteType(1, 'Restmüll');
      var rightsRead = 0;
      final writer = FeedWriter(
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
        sessionEnded: () async {},
        refreshRights: () async => rightsRead++,
      );
      expect((await writer.read(FeedKind.calendar)).on, isFalse);
      final on = await writer.renew(FeedKind.calendar);
      expect(on.url, startsWith('https://yuvomi.test/feed/calendar/'));
      await writer.calendarOptions(includeBirthdays: false);
      final renewed = await writer.renew(FeedKind.calendar);
      expect(renewed.url, isNot(on.url));
      expect(renewed.includeBirthdays, isFalse);
      await writer.disable(FeedKind.calendar);
      expect((await writer.read(FeedKind.calendar)).on, isFalse);

      await expectLater(
        writer.wasteTypes([1]),
        throwsA(
          isA<FeedException>().having(
            (e) => e.failure,
            'failure',
            FeedFailure.gone,
          ),
        ),
      );
      await writer.renew(FeedKind.waste);
      expect((await writer.wasteTypes([1])).typeIds, [1]);
      expect(await writer.readWasteKinds(), [(id: 1, name: 'Restmüll')]);

      server.areaAccess['inventory'] = 'read';
      expect((await writer.read(FeedKind.inventory)).on, isFalse);
      await expectLater(
        writer.renew(FeedKind.inventory),
        throwsA(
          isA<FeedException>().having(
            (e) => e.failure,
            'failure',
            FeedFailure.readOnly,
          ),
        ),
      );
      // The device thought it allowed: it reads the rights again.
      expect(rightsRead, 1);
    });
  });

  group('the page', () {
    late FakeServer server;
    late AppDatabase db;
    late List<String> copied;
    late List<Uri> subscribed;
    late bool calendarAppThere;

    setUp(() {
      server = FakeServer()
        ..addWasteType(1, 'Restmüll')
        ..addWasteType(2, 'Papier');
      db = AppDatabase(NativeDatabase.memory());
      copied = [];
      subscribed = [];
      calendarAppThere = true;
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pumpAndSettle();
    }

    Future<void> show(
      WidgetTester tester, {
      Map<String, String> modules = _all,
      FeedKind? focus,
      Size size = const Size(800, 6000),
    }) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(_session(server, modules)),
            ),
            databaseProvider.overrideWithValue(db),
            httpClientFactoryProvider.overrideWithValue(() => server.client),
            reminderNotifierProvider.overrideWithValue(FakeNotifier()),
            backgroundJobsProvider.overrideWithValue(FakeJobs()),
            feedCopierProvider.overrideWithValue(
              (address) async => copied.add(address),
            ),
            feedSubscriberProvider.overrideWithValue((address) async {
              subscribed.add(address);
              return calendarAppThere;
            }),
          ],
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: FeedLinksScreen(focus: focus),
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

    Finder inFeed(String kind, Finder matching) => find.descendant(
      of: find.byKey(ValueKey('feed $kind')),
      matching: matching,
    );

    testWidgets('the calendar feed goes on, is copied, subscribed, renewed, '
        'set and turned off', (tester) async {
      await show(tester);
      for (final title in [
        'Kalender-Feed exportieren',
        'Geburtstagskalender exportieren',
        'Fristen exportieren',
        'Schichtplan exportieren',
        'Feed für Abholungen',
        'Zyklus exportieren',
      ]) {
        expect(find.text(title), findsOneWidget);
      }
      expect(find.text('Adresse kopieren'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('feed switch calendar')));
      await settle(tester);
      final first = server.feeds['calendar']!['token'] as String;
      expect(
        find.text(
          'https://yuvomi.test/feed/calendar/${first.substring(0, 6)}….ics',
        ),
        findsOneWidget,
      );
      expect(find.textContaining(first), findsNothing);

      await tester.tap(inFeed('calendar', find.text('Adresse kopieren')));
      await settle(tester);
      expect(copied, ['https://yuvomi.test/feed/calendar/$first.ics']);
      expect(find.text('Adresse kopiert'), findsOneWidget);

      await tester.tap(
        inFeed('calendar', find.text('In Kalender-App abonnieren')),
      );
      await settle(tester);
      expect(
        subscribed.single.toString(),
        'webcal://yuvomi.test/feed/calendar/$first.ics',
      );
      calendarAppThere = false;
      await tester.tap(
        inFeed('calendar', find.text('In Kalender-App abonnieren')),
      );
      await settle(tester);
      expect(
        find.textContaining('Keine App auf diesem Gerät nimmt Kalender-Abos'),
        findsOneWidget,
      );

      await tester.tap(
        inFeed('calendar', find.text('Geburtstage einschließen')),
      );
      await settle(tester);
      expect(server.feeds['calendar']!['includeBirthdays'], isFalse);
      expect(find.text('Gespeichert'), findsOneWidget);

      await tester.tap(inFeed('calendar', find.text('Neuen Link erzeugen')));
      await settle(tester);
      expect(
        find.text(
          'Neuen Link erzeugen? Der alte Link funktioniert danach '
          'nicht mehr.',
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.widgetWithText(FilledButton, 'Neuen Link erzeugen'),
      );
      await settle(tester);
      final second = server.feeds['calendar']!['token'] as String;
      expect(second, isNot(first));
      expect(find.text('Neuer Link erzeugt'), findsOneWidget);
      expect(find.textContaining(second.substring(0, 6)), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('feed switch calendar')));
      await settle(tester);
      expect(
        find.text(
          'Feed deaktivieren? Bestehende Abos erhalten keine Updates '
          'mehr.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Feed deaktivieren'));
      await settle(tester);
      expect(server.feeds.containsKey('calendar'), isFalse);
      expect(inFeed('calendar', find.text('Adresse kopieren')), findsNothing);
    });

    testWidgets('the meal plan has a feed of its own', (tester) async {
      await show(tester);
      expect(
        inFeed('meals', find.text('Feed für den Essensplan')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('feed switch meals')));
      await settle(tester);
      expect(server.feeds['meals'], isNotNull);
      await tester.tap(
        inFeed('meals', find.text('In Kalender-App abonnieren')),
      );
      await settle(tester);
      expect(subscribed.single.toString(), contains('/feed/meals/'));
      expect(subscribed.single.scheme, 'webcal');
    });

    testWidgets('an older server is not asked for the feed of the meal plan', (
      tester,
    ) async {
      server.version = '2.95.0';
      await show(tester);
      expect(find.byKey(const ValueKey('feed calendar')), findsOneWidget);
      expect(find.byKey(const ValueKey('feed meals')), findsNothing);
      expect(server.requests, isNot(contains('GET /meals/feed')));
    });

    testWidgets('the waste feed takes kinds; the last one stays', (
      tester,
    ) async {
      server.feeds['waste'] = {'token': 'wastetoken1', 'type_ids': null};
      await show(tester);
      final paper = find.byKey(const ValueKey('feed waste 2'));
      final rest = find.byKey(const ValueKey('feed waste 1'));
      expect(tester.widget<CheckboxListTile>(paper).value, isTrue);

      await tester.tap(paper);
      await settle(tester);
      expect(server.feeds['waste']!['type_ids'], [1]);
      expect(tester.widget<CheckboxListTile>(paper).value, isFalse);
      // The last kind cannot go: none would mean all of them.
      expect(tester.widget<CheckboxListTile>(rest).onChanged, isNull);

      await tester.tap(paper);
      await settle(tester);
      expect(server.feeds['waste']!['type_ids'], isNull);
    });

    testWidgets('with reading only the own feed can be ended, for good', (
      tester,
    ) async {
      server
        ..areaAccess['waste'] = 'read'
        ..feeds['waste'] = {'token': 'wastetoken1', 'type_ids': null};
      await show(tester, modules: const {'waste': 'read'});
      final toggle = find.byKey(const ValueKey('feed switch waste'));
      expect(find.text('Neuen Link erzeugen'), findsNothing);
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const ValueKey('feed waste 2')),
            )
            .onChanged,
        isNull,
      );

      await tester.tap(toggle);
      await settle(tester);
      expect(
        find.textContaining('kannst ihn nicht selbst wieder einschalten'),
        findsOneWidget,
      );
      await tester.tap(find.text('Feed deaktivieren').last);
      await settle(tester);

      expect(server.feeds, isNot(contains('waste')));
      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
      expect(tester.widget<SwitchListTile>(toggle).onChanged, isNull);
    });

    testWidgets('with reading only an older server lets nobody end it', (
      tester,
    ) async {
      server
        ..version = '2.95.0'
        ..areaAccess['waste'] = 'read'
        ..feeds['waste'] = {'token': 'wastetoken1', 'type_ids': null};
      await show(tester, modules: const {'waste': 'read', 'schedule': 'none'});
      expect(find.text('Schichtplan exportieren'), findsNothing);
      expect(find.text('Kalender-Feed exportieren'), findsNothing);
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const ValueKey('feed switch waste')),
            )
            .onChanged,
        isNull,
      );
      expect(find.text('Du hast hier nur Leserechte.'), findsOneWidget);
      expect(find.text('Adresse kopieren'), findsOneWidget);
      expect(find.text('Neuen Link erzeugen'), findsNothing);
    });

    testWidgets('a feed asked for is scrolled into view', (tester) async {
      await show(tester, focus: FeedKind.cycle, size: const Size(800, 900));
      final cycle = find.byKey(const ValueKey('feed cycle'));
      expect(cycle.hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(cycle).dy, lessThan(900));
      await tester.pumpWidget(const SizedBox());
      await show(tester, size: const Size(800, 900));
      expect(
        find.byKey(const ValueKey('feed cycle')).hitTestable(),
        findsNothing,
      );
    });

    testWidgets('without a connection the page says so', (tester) async {
      server.offline = true;
      await show(tester);
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await settle(tester);
      expect(find.text('Kalender-Feed exportieren'), findsOneWidget);
    });
  });
}
