import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/birthdays/birthday_writer.dart';
import 'package:yuvomi_mobile/core/birthdays/birthdays.dart';
import 'package:yuvomi_mobile/core/contacts/contacts.dart';
import 'package:yuvomi_mobile/features/birthdays/birthdays_providers.dart';
import 'package:yuvomi_mobile/features/contacts/contact_screen.dart';
import 'package:yuvomi_mobile/features/contacts/contacts_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/leave_page.dart';
import '../support/memory_session_store.dart';

Session _session(FakeServer server, String calendar) => Session(
  server: Uri.parse('https://yuvomi.test'),
  credential: server.credential,
  account: Account(
    user: const SessionUser(
      id: 2,
      username: 'ben',
      displayName: 'Ben',
      avatarColor: '#34C759',
    ),
    modules: {'contacts': 'write', 'calendar': calendar},
  ),
);

/// Birthdays from a contact, and contacts chosen and deleted together.
void main() {
  setUpAll(() => initializeDateFormatting('de'));

  late FakeServer server;
  late AppDatabase db;
  var refreshed = 0;

  setUp(() {
    refreshed = 0;
    server = FakeServer()..userId = 2;
    db = AppDatabase(NativeDatabase.memory());
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.pumpAndSettle();
  }

  int contact(String name, {String? birthday, int? member}) {
    final id = server.addContact(name, member: member);
    server.contacts.last['birthday'] = birthday;
    return id;
  }

  Future<void> readServer() async {
    final api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    final store = AreaStore(db);
    List<Map<String, dynamic>> rows(Object? answer) => [
      if (answer is Map && answer['data'] is List)
        for (final row in answer['data'] as List)
          if (row is Map) row.cast<String, dynamic>(),
    ];
    await store.replace(contactsArea, [
      ...rows(await api.get('/contacts/categories')),
      ...rows(await api.get('/contacts')),
    ], idOf: contactRowId);
    await store.replace(
      birthdaysArea,
      await readBirthdayRows(api),
      idOf: birthdayRowId,
    );
    for (final area in [contactsArea, birthdaysArea]) {
      await db.writeMeta(
        AreaStore.readAtKey(area),
        DateTime.now().toUtc().toIso8601String(),
      );
    }
  }

  /// What a sync would leave on the device; before the app is there it
  /// runs outside the test's clock, afterwards in it, pumped along.
  Future<void> hold(WidgetTester tester, {bool running = false}) async {
    if (!running) return tester.runAsync(readServer);
    var done = false;
    unawaited(readServer().whenComplete(() => done = true));
    for (var i = 0; i < 200 && !done; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(done, isTrue);
  }

  Future<void> show(
    WidgetTester tester, {
    String start = '/',
    String calendar = 'write',
    void Function()? before,
  }) async {
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await hold(tester);
    before?.call();
    final router = GoRouter(
      initialLocation: start,
      routes: [
        GoRoute(path: '/', builder: (context, state) => const ContactsScreen()),
        GoRoute(
          path: '/more/contacts/:id',
          builder: (context, state) =>
              ContactScreen(contactId: int.parse(state.pathParameters['id']!)),
        ),
        GoRoute(
          path: '/more/birthdays/:id',
          builder: (context, state) =>
              Text('Geburtstag ${state.pathParameters['id']}'),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            MemorySessionStore(_session(server, calendar)),
          ),
          databaseProvider.overrideWithValue(db),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
          // The sync after a change is counted; [hold] stands in for it.
          birthdayWriterProvider.overrideWithValue(
            BirthdayWriter(
              api: ApiClient(
                server: Uri.parse('https://yuvomi.test'),
                credential: server.credential,
                httpClient: server.client,
              ),
              store: AreaStore(db),
              refresh: () async => refreshed++,
              refreshRights: () async {},
              sessionEnded: () async {},
            ),
          ),
        ],
        child: MaterialApp.router(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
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

  Finder byKey(String key) => find.byKey(ValueKey(key));
  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder.first);
    await settle(tester);
  }

  group('the page of a contact', () {
    testWidgets('adds the birthday of a contact to the birthdays', (
      tester,
    ) async {
      final fritz = contact('Onkel Fritz', birthday: '1960-03-02');
      await show(tester, start: '/more/contacts/$fritz');
      expect(byKey('contact birthday suggestion'), findsNothing);
      await tap(tester, byKey('contact birthday add'));

      expect(find.text('Zu Geburtstagen hinzugefügt.'), findsOneWidget);
      final made = server.birthdays.single;
      expect(made['contact_id'], fritz);
      expect(made['birth_date'], '1960-03-02');
      // The sync brings the link: the page offers the birthday instead.
      expect(refreshed, 1);
      await hold(tester, running: true);
      await settle(tester);
      expect(byKey('contact birthday add'), findsNothing);
      await tap(tester, find.byTooltip('Mehr'));
      await tap(tester, find.text('Geburtstag öffnen'));
      expect(find.text('Geburtstag ${made['id']}'), findsOneWidget);
    });

    testWidgets('links the birthday of the same day the server suggests', (
      tester,
    ) async {
      final grete = contact('Tante Grete', birthday: '1958-07-14');
      final day = server.addBirthday('Grete', '1958-07-14');
      await show(tester, start: '/more/contacts/$grete');
      expect(
        find.text('Mit Grete verknüpfen? Gleicher Geburtstag, anderer Name.'),
        findsOneWidget,
      );
      expect(byKey('contact birthday add'), findsNothing);
      await tap(tester, byKey('contact birthday link'));

      expect(find.text('Mit dem Geburtstag verknüpft.'), findsOneWidget);
      expect(
        server.birthdays.singleWhere((b) => b['id'] == day)['contact_id'],
        grete,
      );
      expect(byKey('contact birthday suggestion'), findsNothing);
    });

    testWidgets('links and adds on when the page is left', (tester) async {
      final grete = contact('Tante Grete', birthday: '1958-07-14');
      server.addBirthday('Grete', '1958-07-14');
      await show(tester, start: '/more/contacts/$grete');
      await leaveDuring(
        tester,
        server,
        'PUT /birthdays',
        () => tester.tap(byKey('contact birthday link')),
      );
      expect(server.birthdays.single['contact_id'], grete);
    });

    testWidgets('a birthday somebody else added meanwhile comes with the '
        'sync, also when the page is left', (tester) async {
      final fritz = contact('Onkel Fritz', birthday: '1960-03-02');
      await show(tester, start: '/more/contacts/$fritz');
      server.addBirthday('Onkel Fritz', '1960-03-02');
      server.birthdays.single['contact_id'] = fritz;
      server.requests.clear();
      await leaveDuring(
        tester,
        server,
        'POST',
        () => tester.tap(byKey('contact birthday add')),
      );
      expect(server.birthdays, hasLength(1));
      // A sync that reads everything anew has begun.
      expect(server.requests, contains('GET /family/members'));
    });

    testWidgets('names one of the same name as such', (tester) async {
      final hilde = contact('Oma Hilde', birthday: '1950-12-24');
      server.addBirthday('Oma Hilde', '1950-12-24');
      await show(tester, start: '/more/contacts/$hilde');
      expect(
        find.text('Ein Geburtstag heißt genauso, ist aber nicht verknüpft.'),
        findsOneWidget,
      );
    });

    testWidgets('offers neither to whoever only reads the calendar', (
      tester,
    ) async {
      final fritz = contact('Onkel Fritz', birthday: '1960-03-02');
      final grete = contact('Tante Grete', birthday: '1958-07-14');
      server.addBirthday('Grete', '1958-07-14');
      await show(tester, start: '/more/contacts/$fritz', calendar: 'read');
      expect(byKey('contact birthday add'), findsNothing);
      expect(server.requests, isNot(contains('GET /contacts/$grete')));
    });

    testWidgets('opened offline it offers neither: whether one is '
        'suggested is not known', (tester) async {
      final hilde = contact('Oma Hilde', birthday: '1950-12-24');
      server.addBirthday('Oma Hilde', '1950-12-24');
      await show(
        tester,
        start: '/more/contacts/$hilde',
        before: () => server.offline = true,
      );
      expect(find.text('Oma Hilde'), findsWidgets);
      expect(byKey('contact birthday add'), findsNothing);
      expect(byKey('contact birthday suggestion'), findsNothing);
    });

    testWidgets('offline it says so and adds nothing', (tester) async {
      final fritz = contact('Onkel Fritz', birthday: '1960-03-02');
      await show(tester, start: '/more/contacts/$fritz');
      server.offline = true;
      await tap(tester, byKey('contact birthday add'));
      expect(server.birthdays, isEmpty);
      expect(find.textContaining('Verbindung'), findsWidgets);
    });
  });

  group('choosing contacts', () {
    Future<void> startChoosing(WidgetTester tester) async {
      await tap(tester, find.byTooltip('Mehr'));
      await tap(tester, find.text('Auswählen'));
    }

    testWidgets('deletes those chosen after asking; a member\'s contact '
        'cannot be chosen', (tester) async {
      final fritz = contact('Onkel Fritz');
      final grete = contact('Tante Grete');
      final kept = contact('Hausarzt');
      final ben = contact('Ben', member: 2);
      await show(tester);
      await startChoosing(tester);
      expect(find.text('0 ausgewählt'), findsOneWidget);
      expect(find.text('Neuer Kontakt'), findsNothing);
      expect(
        tester.widget<Checkbox>(byKey('contact select $ben')).onChanged,
        isNull,
      );
      await tap(tester, byKey('contact select $fritz'));
      await tap(tester, find.text('Tante Grete'));
      expect(find.text('2 ausgewählt'), findsOneWidget);

      await tap(tester, byKey('contacts select delete'));
      expect(find.text('2 Kontakte löschen?'), findsOneWidget);
      await tap(tester, find.text('Löschen').last);

      expect(find.text('2 Kontakte gelöscht'), findsOneWidget);
      expect([for (final c in server.contacts) c['id']], [kept, ben]);
      expect(find.text('Onkel Fritz'), findsNothing);
      expect(find.text('Tante Grete'), findsNothing);
      expect(byKey('contacts select finish'), findsNothing);
      // Both in one request, as the server takes them since v2.97.
      expect(server.requests, contains('DELETE /contacts'));
      expect(server.requests, isNot(contains('DELETE /contacts/$grete')));
    });

    testWidgets('"Alle auswählen" takes those shown, without members; '
        'back ends the choice', (tester) async {
      contact('Onkel Fritz');
      contact('Tante Grete');
      contact('Ben', member: 2);
      await show(tester);
      await startChoosing(tester);
      await tap(tester, byKey('contacts select all'));
      expect(find.text('2 ausgewählt'), findsOneWidget);
      await tap(tester, byKey('contacts select all'));
      expect(find.text('0 ausgewählt'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Fritz');
      await settle(tester);
      await tap(tester, byKey('contacts select all'));
      expect(find.text('1 ausgewählt'), findsOneWidget);

      final dynamic navigator = tester.state(find.byType(Navigator).last);
      await navigator.maybePop();
      await settle(tester);
      expect(byKey('contacts select finish'), findsNothing);
      expect(find.text('Neuer Kontakt'), findsOneWidget);
    });

    testWidgets('one deleted already counts; offline the choice stays', (
      tester,
    ) async {
      final fritz = contact('Onkel Fritz');
      final grete = contact('Tante Grete');
      final hans = contact('Hans');
      await show(tester);
      await startChoosing(tester);
      await tap(tester, byKey('contact select $fritz'));
      await tap(tester, byKey('contact select $grete'));
      server.contacts.removeWhere((c) => c['id'] == fritz);
      await tap(tester, byKey('contacts select delete'));
      await tap(tester, find.text('Löschen').last);
      expect(find.text('2 Kontakte gelöscht'), findsOneWidget);
      expect([for (final c in server.contacts) c['id']], [hans]);

      await startChoosing(tester);
      await tap(tester, byKey('contact select $hans'));
      server.offline = true;
      await tap(tester, byKey('contacts select delete'));
      await tap(tester, find.text('Löschen').last);
      expect(find.text('1 ausgewählt'), findsOneWidget);
      expect(find.textContaining('Verbindung'), findsWidgets);
      expect(server.contacts, hasLength(1));
    });
  });
}
