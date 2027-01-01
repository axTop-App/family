import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_providers.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/birthdays/birthdays.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/clock.dart';
import 'package:yuvomi_mobile/core/notes/notes.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/core/today/day_notes.dart';
import 'package:yuvomi_mobile/core/today/quick_links.dart';
import 'package:yuvomi_mobile/core/widgets/area_scaffold.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_providers.dart';
import 'package:yuvomi_mobile/features/more/quick_link_form_screen.dart';
import 'package:yuvomi_mobile/features/more/quick_links_screen.dart';
import 'package:yuvomi_mobile/features/today/today_links.dart';
import 'package:yuvomi_mobile/features/today/today_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/l10n/app_localizations_de.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

class _Morning extends ClockNotifier {
  @override
  DateTime build() => DateTime(2026, 12, 13, 9);
}

Map<String, dynamic> _link(
  int id,
  String name,
  String url, {
  int by = 2,
  String visibility = 'all',
  String? color,
  String? icon,
}) => <String, dynamic>{
  'id': id,
  'name': name,
  'url': url,
  'icon_data': null,
  'icon_name': icon,
  'color': color,
  'visibility': visibility,
  'created_by': by,
  'position': id,
};

Map<String, dynamic> _birthday(
  int id,
  String name,
  String born, {
  bool yearUnknown = false,
  String? nameDay,
}) => <String, dynamic>{
  'id': id,
  'name': name,
  'birth_date': born,
  'year_unknown': yearUnknown ? 1 : 0,
  'name_day': nameDay,
};

Map<String, dynamic> _note(
  int id,
  String content, {
  String? title,
  bool pinned = false,
  String updated = '2026-12-01T10:00:00Z',
}) => <String, dynamic>{
  'id': id,
  'title': title,
  'content': content,
  'color': '#FFCC00',
  'pinned': pinned ? 1 : 0,
  'updated_at': updated,
};

/// The household's links, its next birthdays and its notes on "Today", and
/// the links to manage, as the web app's overview has them.
void main() {
  setUpAll(() => initializeDateFormatting('de'));
  final l = AppLocalizationsDe();

  group('links', () {
    test('an address is taken as the web app takes it', () {
      expect(
        normalizeQuickLinkUrl(' example.org/verein ').url,
        'https://example.org/verein',
      );
      expect(
        normalizeQuickLinkUrl('192.168.1.5:8096').url,
        'https://192.168.1.5:8096',
      );
      expect(
        normalizeQuickLinkUrl('http://nas.local/').url,
        'http://nas.local/',
      );
      expect(normalizeQuickLinkUrl('  ').problem, QuickLinkUrlProblem.empty);
      expect(
        normalizeQuickLinkUrl('ftp://files.example.org').problem,
        QuickLinkUrlProblem.protocol,
      );
      expect(
        normalizeQuickLinkUrl('mailto:ada@example.org').problem,
        QuickLinkUrlProblem.protocol,
      );
      expect(
        normalizeQuickLinkUrl('http:///pfad').problem,
        QuickLinkUrlProblem.malformed,
      );
      expect(
        normalizeQuickLinkUrl('example.org/${'a' * 2000}').problem,
        QuickLinkUrlProblem.tooLong,
      );
    });

    test('a link reads its face and keeps through the device', () {
      final link = QuickLink.of({
        ..._link(1, 'Mein Verein', 'https://verein.example.org/start'),
        'visibility': 'private',
        'can_edit': true,
      })!;
      expect(link.monogram, 'M');
      expect(link.host, 'verein.example.org');
      expect(link.private, isTrue);
      expect(link.canEdit, isTrue);
      expect(
        QuickLink.of(_link(2, '  1Live', 'https://1live.de'))!.monogram,
        '1',
      );
      expect(QuickLink.of(_link(3, '!!', 'https://x.de'))!.monogram, '?');

      final notes = DayNotes.fromOverview({
        'quicklinks': [
          {..._link(1, 'Schule', 'https://schule.example.org'), 'can_edit': 0},
          {..._link(2, 'Mein Verein', 'https://v.example.org'), 'can_edit': 1},
        ],
      });
      final kept = DayNotes.decode(notes.encode()).quickLinks;
      expect([for (final k in kept) k.name], ['Schule', 'Mein Verein']);
      expect([for (final k in kept) k.canEdit], [false, true]);
    });

    test('the writer adds, changes, orders and deletes as the server '
        'allows', () async {
      final server = FakeServer()
        ..userId = 2
        ..quickLinks = [
          _link(1, 'Schule', 'https://schule.example.org', by: 1),
          _link(2, 'Mein Verein', 'https://v.example.org'),
        ];
      var refreshed = 0;
      final writer = QuickLinkWriter(
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
        refresh: () async => refreshed++,
        sessionEnded: () async {},
      );
      final read = await writer.read();
      expect([for (final r in read) r.canEdit], [false, true]);

      await writer.save(
        QuickLinkDraft(
          name: ' Kita ',
          url: normalizeQuickLinkUrl('kita.example.org').url!,
          iconName: 'school',
          private: true,
        ),
      );
      expect(server.quickLinkBodies.last, {
        'name': 'Kita',
        'url': 'https://kita.example.org',
        'icon_data': null,
        'icon_name': 'school',
        'color': quickLinkDefaultColor,
        'visibility': 'private',
      });
      expect(refreshed, 1);

      await expectLater(
        writer.save(
          const QuickLinkDraft(name: 'X', url: 'https://x.de'),
          id: 1,
        ),
        throwsA(
          isA<QuickLinkException>().having(
            (e) => e.failure,
            'failure',
            QuickLinkFailure.refused,
          ),
        ),
      );

      final ordered = await writer.order([100, 2, 1]);
      expect(
        [for (final o in ordered) o.name],
        ['Kita', 'Mein Verein', 'Schule'],
      );

      // One that is gone already counts as deleted.
      await writer.delete(100);
      await writer.delete(100);
      expect(server.quickLinks.map((q) => q['id']), [2, 1]);

      server.quickLinkLimit = 2;
      await expectLater(
        writer.save(const QuickLinkDraft(name: 'Y', url: 'https://y.de')),
        throwsA(
          isA<QuickLinkException>()
              .having((e) => e.failure, 'failure', QuickLinkFailure.limit)
              .having((e) => e.limit, 'limit', 2),
        ),
      );
      expect(
        quickLinkFailureText(
          l,
          const QuickLinkException(QuickLinkFailure.limit, limit: 24),
        ),
        'Mehr als 24 Schnellzugriffe passen nicht auf die Übersicht.',
      );
    });
  });

  group('birthdays', () {
    final today = DateTime(2026, 12, 13);

    test('birthdays and name days come by how near they are', () {
      final occasions = birthdayOccasions(
        birthdaysOf([
          _birthday(1, 'Oma Grete', '1941-12-20'),
          _birthday(2, 'Onkel Udo', '1960-01-05'),
          _birthday(3, 'Tante Ilse', '1970-06-01', nameDay: '12-14'),
          _birthday(4, 'Bert', '2000-12-13', yearUnknown: true),
        ], today),
        today,
      );
      expect(
        [
          for (final o in occasions)
            '${o.birthday.name} ${o.nameDay ? 'N' : 'G'} ${o.days}',
        ],
        [
          'Bert G 0',
          'Tante Ilse N 1',
          'Oma Grete G 7',
          'Onkel Udo G 23',
          'Tante Ilse G 170',
        ],
      );
      String when(int index) =>
          occasionWhen(l, occasions[index], today, householdFormats);
      expect(when(0), 'Heute');
      expect(when(1), 'Morgen');
      expect(when(2), '20.12. · in 7 Tagen');
      expect(when(3), '05.01.2027 · in 23 Tagen');
      final soon = birthdayOccasions(
        birthdaysOf([_birthday(5, 'Mia', '2010-12-16')], today),
        today,
      );
      expect(
        occasionWhen(l, soon.single, today, householdFormats),
        'Mi · in 3 Tagen',
      );
    });
  });

  group('the pages', () {
    late FakeServer server;
    late AppDatabase db;
    late List<String> opened;
    late List<Uri> web;

    setUp(() {
      server = FakeServer()
        ..userId = 2
        ..quickLinks = [
          _link(1, 'Schule', 'https://schule.example.org/plan', by: 1),
          _link(
            2,
            'Mein Verein',
            'https://verein.example.org',
            visibility: 'private',
            color: '#34C759',
          ),
        ];
      db = AppDatabase(NativeDatabase.memory());
      opened = [];
      web = [];
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pumpAndSettle();
    }

    Future<void> show(
      WidgetTester tester,
      Widget home, {
      DayNotes notes = const DayNotes(),
      List<Map<String, dynamic>> birthdays = const [],
      List<Map<String, dynamic>> noteRows = const [],
      Map<String, String> modules = const {'calendar': 'read', 'notes': 'read'},
    }) async {
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Widget record(GoRouterState state) {
        opened.add(state.uri.toString());
        return Scaffold(appBar: AppBar(), body: const Text('geöffnet'));
      }

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(
                Session(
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
                ),
              ),
            ),
            databaseProvider.overrideWithValue(db),
            httpClientFactoryProvider.overrideWithValue(() => server.client),
            reminderNotifierProvider.overrideWithValue(FakeNotifier()),
            backgroundJobsProvider.overrideWithValue(FakeJobs()),
            clockProvider.overrideWith(_Morning.new),
            placedEventsProvider.overrideWithValue(const []),
            webOpenerProvider.overrideWithValue((page) async => web.add(page)),
            dayNotesProvider.overrideWith((ref) => Stream.value(notes)),
            areaRowsProvider(birthdaysArea)
                .overrideWith((ref) => Stream.value(birthdays)),
            areaRowsProvider(notesArea)
                .overrideWith((ref) => Stream.value(noteRows)),
          ],
          child: MaterialApp.router(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: GoRouter(
              routes: [
                GoRoute(path: '/', builder: (_, _) => home),
                GoRoute(
                  path: '/more/quick-links',
                  builder: (_, _) => const QuickLinksScreen(),
                ),
                GoRoute(
                  path: '/more/quick-links/new',
                  builder: (_, _) => const QuickLinkFormScreen(),
                ),
                GoRoute(
                  path: '/more/quick-links/edit',
                  builder: (_, state) =>
                      QuickLinkFormScreen(link: state.extra as QuickLink?),
                ),
                for (final path in ['/more/birthdays/:id', '/more/notes/:id'])
                  GoRoute(path: path, builder: (_, state) => record(state)),
              ],
            ),
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        // The database lets go of what the page watched on the next turn.
        await tester.pump(const Duration(seconds: 1));
        await db.close();
      });
      await settle(tester);
    }

    testWidgets('"Today" shows the links, the next birthdays and the notes, '
        'and each opens', (tester) async {
      await show(
        tester,
        const TodayScreen(),
        notes: DayNotes.fromOverview({
          'quicklinks': [
            {...server.quickLinks[0], 'icon_name': 'school', 'can_edit': false},
            {...server.quickLinks[1], 'can_edit': true},
          ],
        }),
        birthdays: [
          _birthday(1, 'Oma Grete', '1941-12-20'),
          _birthday(2, 'Onkel Udo', '1960-01-05'),
          _birthday(3, 'Tante Ilse', '1970-06-01'),
          _birthday(4, 'Mia', '2010-12-16'),
        ],
        noteRows: [
          _note(
            1,
            'Passwort steht auf dem Router',
            title: 'WLAN',
            pinned: true,
          ),
          _note(2, 'Milch, Brot', updated: '2026-12-12T10:00:00Z'),
          _note(3, 'Altes', updated: '2026-11-01T10:00:00Z'),
          _note(4, 'Ganz altes', updated: '2026-10-01T10:00:00Z'),
        ],
      );

      expect(find.byKey(const Key('today quick links')), findsOneWidget);
      expect(find.text('Schule'), findsOneWidget);
      expect(find.text('schule.example.org'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('today quick links')),
          matching: find.text('M'),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('Nur für mich sichtbar'), findsOneWidget);
      expect(find.text('Verwalten'), findsOneWidget);

      expect(find.text('Geburtstage'), findsOneWidget);
      expect(find.text('Mi · in 3 Tagen'), findsOneWidget);
      expect(find.text('wird 16'), findsOneWidget);
      expect(find.text('20.12. · in 7 Tagen'), findsOneWidget);
      expect(find.text('wird 85'), findsOneWidget);
      expect(find.text('Onkel Udo'), findsOneWidget);
      expect(find.text('Tante Ilse'), findsNothing);
      // One birthday and one note more than the three shown.
      expect(find.text('+1 weiterer'), findsNWidgets(2));

      expect(find.text('Notizen'), findsOneWidget);
      expect(find.text('WLAN'), findsOneWidget);
      expect(find.text('Milch, Brot'), findsOneWidget);
      expect(find.text('Altes'), findsOneWidget);
      expect(find.text('Ganz altes'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Geburtstage')).dy,
        lessThan(tester.getTopLeft(find.text('Notizen')).dy),
      );

      await tester.tap(find.text('Schule'));
      await settle(tester);
      expect(web, [Uri.parse('https://schule.example.org/plan')]);

      await tester.tap(find.text('Oma Grete'));
      await settle(tester);
      expect(opened.last, '/more/birthdays/1');
      await tester.tap(find.byTooltip('Zurück'));
      await settle(tester);
      await tester.tap(find.text('WLAN'));
      await settle(tester);
      expect(opened.last, '/more/notes/1');
    });

    testWidgets('without the rights "Today" leaves birthdays and notes out', (
      tester,
    ) async {
      await show(
        tester,
        const TodayScreen(),
        modules: const {'tasks': 'write'},
        birthdays: [_birthday(1, 'Oma Grete', '1941-12-20')],
        noteRows: [_note(1, 'Passwort', title: 'WLAN', pinned: true)],
      );
      expect(find.text('Oma Grete'), findsNothing);
      expect(find.text('WLAN'), findsNothing);
      expect(find.byKey(const Key('today quick links')), findsNothing);
    });

    testWidgets('the own links are changed, the others only ordered', (
      tester,
    ) async {
      await show(tester, const QuickLinksScreen());
      expect(find.text('Schule'), findsOneWidget);
      expect(find.textContaining('Von jemand anderem'), findsOneWidget);
      expect(find.byIcon(Icons.drag_handle), findsNWidgets(2));

      // Somebody else's link opens no form.
      await tester.tap(find.text('Schule'));
      await settle(tester);
      expect(find.text('Schnellzugriff bearbeiten'), findsNothing);

      // A new one: the address gets its scheme, the server its fields.
      await tester.tap(find.text('Schnellzugriff hinzufügen'));
      await settle(tester);
      expect(find.text('Neuer Schnellzugriff'), findsOneWidget);
      await tester.tap(find.byKey(const Key('quick link save')));
      await settle(tester);
      expect(find.text('Bitte einen Namen eingeben.'), findsOneWidget);
      expect(find.text('Bitte eine Adresse eingeben.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('quick link url')),
        'ftp://x',
      );
      await tester.pump();
      expect(
        find.text('Die Adresse muss mit http:// oder https:// beginnen.'),
        findsOneWidget,
      );
      await tester.enterText(find.byKey(const Key('quick link name')), 'Kita');
      await tester.enterText(
        find.byKey(const Key('quick link url')),
        'kita.example.org',
      );
      // Back from the icons the keyboard does not cover the form.
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.tap(find.text('Symbol wählen'));
      await settle(tester);
      await tester.tap(find.text('Abbrechen'));
      await settle(tester);
      expect(tester.testTextInput.isVisible, isFalse);
      await tester.tap(find.text('Nur für mich'));
      await tester.tap(find.byKey(const Key('quick link save')));
      await settle(tester);
      expect(server.quickLinkBodies.last, {
        'name': 'Kita',
        'url': 'https://kita.example.org',
        'icon_data': null,
        'icon_name': null,
        'color': quickLinkDefaultColor,
        'visibility': 'private',
      });
      expect(find.text('Schnellzugriff angelegt'), findsOneWidget);
      expect(find.text('Kita'), findsOneWidget);

      // The own one changes and goes.
      await tester.tap(find.text('Mein Verein'));
      await settle(tester);
      expect(find.text('Schnellzugriff bearbeiten'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('quick link name')),
        'Turnverein',
      );
      await tester.tap(find.byKey(const Key('quick link save')));
      await settle(tester);
      expect(server.quickLinkBodies.last['name'], 'Turnverein');
      expect(server.quickLinkBodies.last['color'], '#34C759');
      expect(server.quickLinkBodies.last['visibility'], 'private');
      expect(find.text('Turnverein'), findsOneWidget);

      await tester.tap(find.text('Turnverein'));
      await settle(tester);
      await tester.tap(find.byTooltip('Löschen'));
      await settle(tester);
      expect(find.text('„Turnverein“ wirklich löschen?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Löschen'));
      await settle(tester);
      expect(find.text('Schnellzugriff gelöscht'), findsOneWidget);
      expect(server.quickLinks.map((q) => q['name']), ['Schule', 'Kita']);
    });

    testWidgets('a full household and a failed order say so', (tester) async {
      server.quickLinkLimit = 2;
      await show(tester, const QuickLinksScreen());
      await tester.tap(find.text('Schnellzugriff hinzufügen'));
      await settle(tester);
      await tester.enterText(find.byKey(const Key('quick link name')), 'Kita');
      await tester.enterText(
        find.byKey(const Key('quick link url')),
        'kita.example.org',
      );
      await tester.tap(find.byKey(const Key('quick link save')));
      await settle(tester);
      expect(
        find.text('Mehr als 2 Schnellzugriffe passen nicht auf die Übersicht.'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Zurück'));
      await settle(tester);
      // What was typed is not saved.
      expect(find.text('Eingaben verwerfen?'), findsOneWidget);
      await tester.tap(find.text('Verwerfen'));
      await settle(tester);

      server.quickLinkOrderBroken = true;
      final handle = find.byIcon(Icons.drag_handle).first;
      final drag = await tester.startGesture(tester.getCenter(handle));
      await tester.pump(const Duration(milliseconds: 100));
      await drag.moveBy(const Offset(0, 200));
      await tester.pump(const Duration(milliseconds: 100));
      await drag.up();
      await settle(tester);
      expect(
        find.text('Die Reihenfolge konnte nicht gespeichert werden.'),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.text('Schule')).dy,
        lessThan(tester.getTopLeft(find.text('Mein Verein')).dy),
      );

      server.quickLinkOrderBroken = false;
      final again = await tester.startGesture(
        tester.getCenter(find.byIcon(Icons.drag_handle).first),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await again.moveBy(const Offset(0, 200));
      await tester.pump(const Duration(milliseconds: 100));
      await again.up();
      await settle(tester);
      expect(server.quickLinks.map((q) => q['name']), [
        'Mein Verein',
        'Schule',
      ]);
    });

    testWidgets('without a connection the management says so', (tester) async {
      server.offline = true;
      await show(tester, const QuickLinksScreen());
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(find.text('Erneut versuchen'), findsOneWidget);
    });
  });
}
