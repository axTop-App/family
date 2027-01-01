import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/area_look.dart';
import 'package:yuvomi_mobile/core/look/clock.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/search/search.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/core/widgets/area_scaffold.dart';
import 'package:yuvomi_mobile/core/widgets/icon_tile.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_providers.dart';
import 'package:yuvomi_mobile/features/search/search_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/l10n/app_localizations_de.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

class _Evening extends ClockNotifier {
  @override
  DateTime build() => DateTime(2026, 12, 13, 18);
}

/// The search over every area, as the web app's search finds and shows.
void main() {
  setUpAll(() => initializeDateFormatting('de'));

  // Measured on the test server for "steuer" and "oma".
  final steuer = <String, List<Map<String, dynamic>>>{
    'tasks': [
      {
        'id': 1,
        'title': 'Steuererklärung',
        'status': 'open',
        'priority': 'none',
        'due_date': '2026-12-20',
        'archived_at': null,
      },
    ],
    'notes': [
      {
        'id': 1,
        'title': 'Steuer Unterlagen',
        'content': 'Belege für die Steuererklärung sammeln',
      },
    ],
    'contacts': [
      {'id': 3, 'title': 'Steuerbüro Krämer'},
    ],
    'items': [
      {'id': 1, 'title': 'Steuermarken', 'list_id': 5},
    ],
    'recipes': [
      {'id': 4, 'title': 'Steuerfreie Suppe', 'excerpt': '… mit Steuer …'},
    ],
  };
  final oma = <String, List<Map<String, dynamic>>>{
    'events': [
      {
        'id': 3,
        'title': 'Birthday: Oma Grete',
        'start_datetime': '2026-12-20',
        'all_day': 1,
        'birthday_name': 'Oma Grete',
        'birthday_date': '1941-12-20',
        'birthday_event_kind': 'birthday',
      },
    ],
    'birthdays': [
      {
        'id': 1,
        'title': 'Oma Grete',
        'birth_date': '1941-12-20',
        'year_unknown': false,
      },
    ],
  };

  group('the answer', () {
    test('is read by kind in the web app\'s order, empty kinds left out', () {
      final found = SearchResults.of({
        for (final kind in SearchKind.values) kind.field: <Object>[],
        ...steuer,
        ...oma,
      });
      expect(found.count, 7);
      expect(found.hits.keys, [
        SearchKind.tasks,
        SearchKind.events,
        SearchKind.notes,
        SearchKind.contacts,
        SearchKind.items,
        SearchKind.recipes,
        SearchKind.birthdays,
      ]);
      final item = found.hits[SearchKind.items]!.single;
      expect((item.id, item.title, item.listId), (1, 'Steuermarken', 5));
      final event = found.hits[SearchKind.events]!.single;
      expect(
        (event.allDay, event.startDay, event.birthdayKind),
        (true, '2026-12-20', 'birthday'),
      );
      expect(found.hits[SearchKind.notes]!.single.excerpt, isNull);
    });

    test('a hit tells its line as the web app does', () {
      final l = AppLocalizationsDe();
      final now = DateTime(2026, 12, 13);
      String line(SearchKind kind, Map<String, dynamic> json) =>
          searchLine(l, SearchHit.of(kind, json)!, now, householdFormats);

      expect(
        line(SearchKind.tasks, {
          'id': 1,
          'title': 'Alt',
          'due_date': '2026-10-24',
          'archived_at': '2026-11-01T10:00:00Z',
          'excerpt': 'mit Steuer',
        }),
        'Archiviert · 24.10. · mit Steuer',
      );
      expect(
        line(SearchKind.events, {
          'id': 1,
          'title': 'Termin',
          'start_datetime': '2027-01-08T09:30:00',
          'all_day': 0,
        }),
        '08.01.2027 · 09:30',
      );
      expect(
        line(SearchKind.inventory, {
          'id': 1,
          'title': 'Bohrer',
          'brand': 'Bosch',
          'model': 'PSB',
        }),
        'Bosch PSB',
      );
      expect(
        line(SearchKind.meds, {'id': 1, 'title': 'Ibu', 'dosage_text': '400'}),
        '400',
      );
      expect(line(SearchKind.contacts, {'id': 1, 'title': 'Krämer'}), '');

      final birthday = SearchHit.of(SearchKind.events, oma['events']!.single)!;
      expect(searchTitle(l, birthday), 'Oma Grete wird 85');
      final nameDay = SearchHit.of(SearchKind.events, {
        ...oma['events']!.single,
        'birthday_event_kind': 'name_day',
        'birthday_date': null,
      })!;
      expect(searchTitle(l, nameDay), 'Namenstag von Oma Grete');
      expect(
        searchTitle(
          l,
          SearchHit.of(SearchKind.activities, {
            'id': 1,
            'title': 'cycling',
            'performed_at': '2026-12-01',
          })!,
        ),
        'Radfahren',
      );
    });
  });

  group('the page', () {
    late FakeServer server;
    late AppDatabase db;
    late List<String> opened;
    late List<Uri> web;

    setUp(() {
      server = FakeServer()
        ..searchHits['steuer'] = steuer
        ..searchHits['oma'] = oma;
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

    Future<void> show(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(800, 2000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Widget record(GoRouterState state) {
        opened.add(state.uri.toString());
        return const Scaffold(body: Text('geöffnet'));
      }

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(
                Session(
                  server: Uri.parse('https://yuvomi.test'),
                  credential: server.credential,
                  account: const Account(
                    user: SessionUser(
                      id: 2,
                      username: 'ben',
                      displayName: 'Ben',
                      avatarColor: '#34C759',
                    ),
                    modules: {'tasks': 'write', 'shopping': 'write'},
                  ),
                ),
              ),
            ),
            databaseProvider.overrideWithValue(db),
            httpClientFactoryProvider.overrideWithValue(() => server.client),
            reminderNotifierProvider.overrideWithValue(FakeNotifier()),
            backgroundJobsProvider.overrideWithValue(FakeJobs()),
            clockProvider.overrideWith(_Evening.new),
            placedEventsProvider.overrideWithValue(const []),
            webOpenerProvider.overrideWithValue((page) async => web.add(page)),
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
                GoRoute(path: '/', builder: (_, _) => const SearchScreen()),
                for (final path in [
                  '/tasks/:id',
                  '/calendar',
                  '/shopping',
                  '/shopping/:id',
                  '/calendar/event/:id',
                  '/more/notes/:id',
                  '/more/birthdays/:id',
                  '/more/recipes/:id',
                ])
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

    Future<void> search(WidgetTester tester, String term) async {
      await tester.enterText(find.byType(TextField), term);
      await tester.pump(const Duration(milliseconds: 300));
      await settle(tester);
    }

    Future<void> open(WidgetTester tester, String title) async {
      await tester.tap(find.text(title));
      await settle(tester);
      if (find.text('geöffnet').evaluate().isNotEmpty) {
        tester.state<NavigatorState>(find.byType(Navigator).last).pop();
        await settle(tester);
      }
    }

    testWidgets('finds in every area under the headings and opens the hits '
        'in the app', (tester) async {
      await db
          .into(db.shoppingLists)
          .insert(
            ShoppingListsCompanion.insert(
              serverId: const Value(5),
              name: 'Wocheneinkauf',
            ),
          );
      await db
          .into(db.tasks)
          .insert(
            TasksCompanion.insert(
              serverId: const Value(1),
              title: 'Steuererklärung',
            ),
          );
      final task = await (db.select(db.tasks)).getSingle();
      await show(tester);
      expect(
        find.text(
          'Ab 2 Zeichen findest du deine Einträge aus allen Bereichen, '
          'sogar über Wortteile.',
        ),
        findsOneWidget,
      );

      await search(tester, 's');
      expect(
        server.requests.where((r) => r.startsWith('GET /search')),
        isEmpty,
      );

      await search(tester, 'Steuer');
      expect(find.text('5 Ergebnisse'), findsOneWidget);
      final headings = [
        for (final heading in ['Aufgaben', 'Notizen', 'Kontakte', 'Einkauf'])
          tester.getTopLeft(find.text(heading)).dy,
        tester.getTopLeft(find.text('Rezepte').last).dy,
      ];
      expect([...headings]..sort(), headings);
      expect(find.text('20.12.'), findsOneWidget);
      expect(find.text('… mit Steuer …'), findsOneWidget);
      // A hit wears the tile of its area, as "More" shows it.
      IconTile tile(String title) => tester.widget<IconTile>(
        find.descendant(
          of: find.ancestor(
            of: find.text(title),
            matching: find.byType(ListTile),
          ),
          matching: find.byType(IconTile),
        ),
      );
      expect(tile('Steuererklärung').color, AreaKind.work.light);
      expect(tile('Steuer Unterlagen').color, AreaKind.records.light);
      expect(tile('Steuermarken').color, AreaKind.kitchen.light);

      await open(tester, 'Steuermarken');
      // Back from a hit the keyboard does not cover the hits; clearing
      // brings it back for the next term.
      expect(tester.testTextInput.isVisible, isFalse);
      await tester.tap(find.byTooltip('Suche leeren'));
      await settle(tester);
      expect(tester.testTextInput.isVisible, isTrue);
      await search(tester, 'Steuer');
      await open(tester, 'Steuererklärung');
      await open(tester, 'Steuer Unterlagen');
      await open(tester, 'Steuerfreie Suppe');
      // Since Nr. 50 a recipe opens in the app.
      expect(opened, [
        '/shopping/1',
        '/tasks/${task.id}',
        '/more/notes/1',
        '/more/recipes/4',
      ]);
      expect(web, isEmpty);

      // A birthday's appointment the device does not hold opens the
      // calendar of the app on its day.
      await search(tester, 'oma');
      expect(find.text('Oma Grete wird 85'), findsOneWidget);
      expect(find.text('Geburtstage'), findsOneWidget);
      await tester.tap(find.text('Oma Grete wird 85'));
      await settle(tester);
      expect(opened.last, '/calendar?day=2026-12-20');
      expect(web, isEmpty);
    });

    testWidgets('says when nothing is found, without a connection and when '
        'the server fails', (tester) async {
      await show(tester);

      await search(tester, 'nichts');
      expect(find.text('Keine Ergebnisse gefunden.'), findsOneWidget);

      server.offline = true;
      await search(tester, 'steuer');
      expect(
        find.text('Die Suche braucht eine Verbindung zum Server.'),
        findsOneWidget,
      );
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await settle(tester);
      expect(find.text('5 Ergebnisse'), findsOneWidget);

      server.searchBroken = true;
      await search(tester, 'oma');
      expect(find.text('Suche gerade nicht verfügbar.'), findsOneWidget);
    });
  });
}
