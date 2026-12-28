import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/calendar/calendar_subscriptions.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_subscriptions_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

const _verein = 'https://feeds.example/verein.ics';

/// The ICS subscriptions, managed as in the web app.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late ApiClient api;

  setUp(() {
    server = FakeServer()..clock = () => _now.toUtc();
    server.icsFeeds[_verein] = [
      {'title': 'Sommerfest', 'start': '2026-12-19T15:00'},
    ];
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
  });

  group('the writer', () {
    late int refreshed;
    late int rightsRead;
    late SubscriptionWriter writer;

    setUp(() {
      refreshed = 0;
      rightsRead = 0;
      writer = SubscriptionWriter(
        api: api,
        refresh: () async => refreshed++,
        refreshRights: () async => rightsRead++,
        sessionEnded: () async {},
      );
    });

    test('files a subscription whose feed brings its events', () async {
      final filed = await writer.create(
        const SubscriptionDraft(
          name: ' Verein ',
          url: _verein,
          color: '#16A34A',
          shared: true,
          assignees: [2],
        ),
        key: 'k1',
      );
      expect(filed.problem, isNull);
      expect(filed.fetchProblem, isNull);
      expect(server.bodies['POST /calendar/subscriptions'], {
        'name': 'Verein',
        'url': _verein,
        'color': '#16A34A',
        'shared': true,
        'default_assignee_user_ids': [2],
      });
      final subs = await readCalendarSubscriptions(api);
      expect(subs.single.name, 'Verein');
      expect(subs.single.shared, isTrue);
      expect(subs.single.assignees, [2]);
      expect(subs.single.lastSync, isNotNull);
      expect(subs.single.ownedBy(server.userId), isTrue);
      expect(server.events.single['external_source'], 'ics');
      expect(refreshed, 1);
    });

    test('a feed that fails still files the subscription and says why; '
        'refusals name their case', () async {
      final filed = await writer.create(
        const SubscriptionDraft(
          name: 'Weg',
          url: 'https://feeds.example/fehlt.ics',
          color: '#EF4444',
        ),
        key: 'k1',
      );
      expect(filed.problem, isNull);
      expect(
        filed.fetchProblem,
        const SubscriptionProblem(SubscriptionFailure.httpStatus, 404),
      );
      expect(await readCalendarSubscriptions(api), hasLength(1));

      Future<SubscriptionProblem?> refused(String name, String url) async =>
          (await writer.create(
            SubscriptionDraft(name: name, url: url, color: '#EF4444'),
            key: name + url,
          )).problem;
      expect(
        await refused('X', 'kein link'),
        const SubscriptionProblem(SubscriptionFailure.urlInvalid),
      );
      expect(
        await refused('X', 'ftp://feeds.example/x.ics'),
        const SubscriptionProblem(SubscriptionFailure.urlScheme),
      );
      expect(
        await refused('x' * 101, _verein),
        const SubscriptionProblem(SubscriptionFailure.nameInvalid),
      );
    });

    test('sends only what changed, syncs and deletes', () async {
      await writer.create(
        const SubscriptionDraft(name: 'Verein', url: _verein, color: '#16A34A'),
        key: 'k1',
      );
      final sub = (await readCalendarSubscriptions(api)).single;

      expect(
        await writer.change(
          sub,
          const SubscriptionDraft(name: 'Verein ', color: '#16a34a'),
        ),
        isNull,
      );
      expect(server.requests.where((r) => r.startsWith('PATCH')), isEmpty);

      expect(
        await writer.change(
          sub,
          const SubscriptionDraft(
            name: 'Sportverein',
            color: '#16A34A',
            shared: true,
          ),
        ),
        isNull,
      );
      expect(server.bodies['PATCH /calendar/subscriptions/${sub.id}'], {
        'name': 'Sportverein',
        'shared': true,
      });

      server.icsFeeds[_verein] = [
        {'title': 'Sommerfest', 'start': '2026-12-19T15:00'},
        {'title': 'Jahresversammlung', 'start': '2027-01-14T19:00'},
      ];
      expect(await writer.sync(sub), isNull);
      expect(server.events, hasLength(2));
      server.icsFeeds.remove(_verein);
      expect(
        await writer.sync(sub),
        const SubscriptionProblem(SubscriptionFailure.httpStatus, 404),
      );

      expect(await writer.delete(sub), isNull);
      expect(await readCalendarSubscriptions(api), isEmpty);
      expect(server.events, isEmpty);
      expect(await writer.delete(sub), isNull);
    });

    test('says what the server refuses', () async {
      final theirs = server.addSubscription('Ferien', by: 7);
      final foreign = (await readCalendarSubscriptions(api)).single;
      expect(foreign.id, theirs);
      expect(foreign.ownedBy(server.userId), isFalse);
      expect(
        await writer.sync(foreign),
        const SubscriptionProblem(SubscriptionFailure.notOwner),
      );

      server.calendar = 'read';
      final filed = await writer.create(
        const SubscriptionDraft(name: 'Chor', url: _verein, color: '#16A34A'),
        key: 'k1',
      );
      expect(
        filed.problem,
        const SubscriptionProblem(SubscriptionFailure.notAllowed),
      );
      expect(rightsRead, 1);

      server
        ..calendar = 'write'
        ..offline = true;
      expect(
        (await writer.create(
          const SubscriptionDraft(name: 'Chor', url: _verein, color: '#16A34A'),
          key: 'k2',
        )).problem,
        const SubscriptionProblem(SubscriptionFailure.offline),
      );
    });
  });

  group('the page', () {
    late AppDatabase db;

    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    Future<void> pump(WidgetTester tester, {String right = 'write'}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      server.calendar = right;
      await tester.runAsync(
        () => db.batch((b) {
          b.insertAll(db.members, [
            MembersCompanion.insert(
              id: const Value(1),
              displayName: 'Ben',
              avatarColor: '#0A84FF',
            ),
            MembersCompanion.insert(
              id: const Value(7),
              displayName: 'Ada',
              avatarColor: '#FF2D55',
            ),
          ]);
        }),
      );
      final router = GoRouter(
        initialLocation: '/calendar/subscriptions',
        routes: [
          GoRoute(
            path: '/calendar/subscriptions',
            builder: (context, state) => const CalendarSubscriptionsScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);
      final session = Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: 'secret',
        account: Account(
          user: SessionUser(
            id: server.userId,
            username: 'ben',
            displayName: 'Ben',
            avatarColor: '#0A84FF',
          ),
          modules: {'calendar': right},
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
            apiClientProvider.overrideWithValue(api),
            clockProvider.overrideWith(_FixedClock.new),
            householdZoneProvider.overrideWith((ref) => Stream.value(null)),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      await settle(tester);
    }

    testWidgets('lists own and shared subscriptions; only one\'s own can be '
        'synced and opened', (tester) async {
      server
        ..addSubscription('Ferien', by: 7)
        ..addSubscription(
          'Verein',
          url: _verein,
          shared: false,
          lastSync: '2026-12-13T09:30:00Z',
        );
      await pump(tester);
      expect(find.text('Geteilt · Noch nicht synchronisiert'), findsOneWidget);
      expect(
        find.textContaining('Privat · Zuletzt synchronisiert:'),
        findsOneWidget,
      );
      expect(find.byTooltip('Ferien jetzt synchronisieren'), findsNothing);

      await tester.tap(find.text('Ferien'));
      await tester.pumpAndSettle();
      expect(find.text('Abonnement bearbeiten'), findsNothing);

      await tester.tap(find.byTooltip('Verein jetzt synchronisieren'));
      await settle(tester);
      expect(find.text('Abonnement synchronisiert.'), findsOneWidget);
      expect(server.events.single['title'], 'Sommerfest');
    });

    testWidgets('files a subscription with people, and says when its feed '
        'failed', (tester) async {
      await pump(tester);
      expect(find.text('Noch keine Abonnements.'), findsOneWidget);

      await tester.tap(find.text('Abonnement hinzufügen'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('subscription url')),
        'ftp://feeds.example/x.ics',
      );
      await tester.enterText(
        find.byKey(const Key('subscription name')),
        'Verein',
      );
      await tester.tap(find.text('Hinzufügen'));
      await settle(tester);
      expect(
        find.text('Die Adresse muss mit https:// beginnen.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('subscription url')),
        _verein,
      );
      await tester.tap(find.text('Standard-Zuweisung'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ada'));
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.text('Ada'), findsOneWidget);
      await tester.tap(find.text('Für alle sichtbar'));
      await tester.tap(find.text('Hinzufügen'));
      await settle(tester);
      expect(find.text('Abonnement hinzugefügt.'), findsOneWidget);
      expect(find.text('Verein'), findsOneWidget);
      expect(server.subscriptions.single['default_assignee_user_ids'], [7]);
      expect(server.subscriptions.single['shared'], 1);

      await tester.tap(find.text('Abonnement hinzufügen'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('subscription url')),
        'https://feeds.example/fehlt.ics',
      );
      await tester.enterText(find.byKey(const Key('subscription name')), 'Weg');
      await tester.tap(find.text('Hinzufügen'));
      await settle(tester);
      expect(
        find.text(
          'Synchronisierungsfehler: Die Adresse hat keinen Kalender '
          'geliefert (Antwort 404). Prüfe die Adresse oder versuche es '
          'später noch einmal.',
        ),
        findsOneWidget,
      );
      expect(find.text('Weg'), findsOneWidget);
    });

    testWidgets('changes and deletes one\'s own subscription', (tester) async {
      server.addSubscription('Verein', url: _verein);
      await pump(tester);
      await tester.tap(find.text('Verein'));
      await tester.pumpAndSettle();
      expect(find.text('Abonnement bearbeiten'), findsOneWidget);
      expect(find.text(_verein), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('subscription name')),
        'Sportverein',
      );
      await tester.tap(find.text('Speichern'));
      await settle(tester);
      expect(find.text('Abonnement aktualisiert.'), findsOneWidget);
      expect(find.text('Sportverein'), findsOneWidget);

      await tester.tap(find.text('Sportverein'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Möchtest du dieses Abonnement wirklich löschen?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Löschen').last);
      await settle(tester);
      expect(find.text('Abonnement gelöscht.'), findsOneWidget);
      expect(server.subscriptions, isEmpty);
    });

    testWidgets('only shows the subscriptions to an account that may only '
        'read the calendar', (tester) async {
      server.addSubscription('Verein', url: _verein);
      await pump(tester, right: 'read');
      expect(find.text('Verein'), findsOneWidget);
      expect(find.text('Abonnement hinzufügen'), findsNothing);
      expect(find.byTooltip('Verein jetzt synchronisieren'), findsNothing);
    });

    testWidgets('says that it needs a connection, and tries again', (
      tester,
    ) async {
      server.offline = true;
      await pump(tester);
      expect(
        find.text('Die Abonnements gehen nur mit Verbindung zum Server.'),
        findsOneWidget,
      );
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await settle(tester);
      expect(find.text('Noch keine Abonnements.'), findsOneWidget);
    });
  });
}

/// Lets the fake server answer, then the page settle.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pumpAndSettle();
  }
}
