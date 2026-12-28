import 'dart:io';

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
import 'package:yuvomi_mobile/core/calendar/calendar_import.dart';
import 'package:yuvomi_mobile/core/calendar/calendar_subscriptions.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/document_source.dart';
import 'package:yuvomi_mobile/core/documents/folder_upload.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/share/shared_content.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_import_screen.dart';
import 'package:yuvomi_mobile/features/documents/documents_providers.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/l10n/app_localizations_de.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

class _FakeSource implements DocumentSource {
  SourcedDocuments answer = const SourcedDocuments();
  final asked = <List<String>>[];

  @override
  Future<SourcedDocuments> pick(List<String> types, {int max = 25}) async {
    asked.add(types);
    return answer;
  }

  @override
  Future<SourcedDocuments> photo() => throw UnimplementedError();

  @override
  Future<SourcedTree?> tree() => throw UnimplementedError();

  @override
  Future<FetchedFile> fetch(TreeFile file) => throw UnimplementedError();
}

const _muell = 'https://feeds.example/muell.ics';

const _verein = '''
BEGIN:VCALENDAR
VERSION:2.0
BEGIN:VEVENT
UID:sommerfest@verein
DTSTART;TZID=Europe/Berlin:20261219T150000
SUMMARY:Sommerfest
END:VEVENT
BEGIN:VEVENT
UID:jhv@verein
DTSTART;TZID=Europe/Berlin:20270114T190000
SUMMARY:Jahresversammlung
END:VEVENT
END:VCALENDAR
''';

/// Reading a calendar once into an own one, as in the web app.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late ApiClient api;

  setUp(() {
    server = FakeServer()..clock = () => _now.toUtc();
    server.icsFeeds[_muell] = [
      {'title': 'Restmüll', 'start': '2026-12-18T00:00'},
    ];
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
  });

  group('the importer', () {
    late int refreshed;
    late int rightsRead;
    late CalendarImporter importer;

    setUp(() {
      refreshed = 0;
      rightsRead = 0;
      importer = CalendarImporter(
        api: api,
        refresh: () async => refreshed++,
        refreshRights: () async => rightsRead++,
        sessionEnded: () async {},
      );
    });

    test('reads a feed in; a second run skips what is there and gives it '
        'the people', () async {
      final first = await importer.run(url: _muell, color: '#D97706');
      expect(first.count?.imported, 1);
      expect(server.bodies['POST /calendar/import'], {
        'url': _muell,
        'color': '#D97706',
      });
      expect(server.events.single['color'], '#D97706');
      expect(refreshed, 1);

      final again = await importer.run(url: _muell, color: '#D97706');
      expect((again.count?.imported, again.count?.skipped), (0, 1));

      final people = await importer.run(
        url: _muell,
        color: '#D97706',
        assignees: [2],
      );
      expect(people.count?.assigned, 1);
      expect(server.bodies['POST /calendar/import']?['assignee_user_ids'], [2]);
    });

    test('files a new calendar first and reads the text into it; the colour '
        'of the calendar is no colour of the events', () async {
      final outcome = await importer.run(
        ics: _verein,
        color: '#16A34A',
        newCalendar: ' Verein ',
      );
      expect(outcome.count?.imported, 2);
      final verein = server.localCalendars.last;
      expect(verein['name'], 'Verein');
      expect(server.events.map((e) => e['local_calendar_id']).toSet(), {
        verein['id'],
      });
      expect(server.events.map((e) => e['color']).toSet(), {null});
    });

    test('takes a new calendar away again when the import fails, and names '
        'the case', () async {
      final outcome = await importer.run(
        url: 'https://feeds.example/fehlt.ics',
        color: '#16A34A',
        newCalendar: 'Weg',
      );
      expect(
        outcome.problem,
        const SubscriptionProblem(SubscriptionFailure.httpStatus, 404),
      );
      expect(server.localCalendars, hasLength(1));
      expect(refreshed, 0);

      expect(
        (await importer.run(
          url: _muell,
          color: '#D97706',
          calendarId: 99,
        )).problem,
        const SubscriptionProblem(SubscriptionFailure.calendarGone),
      );

      server.calendar = 'read';
      expect(
        (await importer.run(url: _muell, color: '#D97706')).problem,
        const SubscriptionProblem(SubscriptionFailure.notAllowed),
      );
      expect(rightsRead, 1);

      server
        ..calendar = 'write'
        ..offline = true;
      expect(
        (await importer.run(url: _muell, color: '#D97706')).problem,
        const SubscriptionProblem(SubscriptionFailure.offline),
      );
    });

    test('says what came of it in the words of the web app', () {
      final l = AppLocalizationsDe();
      expect(
        importCountText(l, const ImportCount(imported: 3)),
        '3 Termine importiert.',
      );
      expect(
        importCountText(l, const ImportCount(imported: 1, skipped: 2)),
        '1 Termin importiert, 2 bereits vorhanden.',
      );
      expect(
        importCountText(l, const ImportCount(skipped: 2)),
        'Keine neuen Termine - alle waren bereits vorhanden.',
      );
      expect(
        importCountText(l, const ImportCount(skipped: 2, assigned: 2)),
        'Importiert: 0, bereits vorhanden: 2, davon jetzt zugewiesen: 2.',
      );
    });
  });

  group('the page', () {
    late AppDatabase db;
    late _FakeSource source;
    late Directory dir;
    late File file;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      source = _FakeSource();
      dir = Directory.systemTemp.createTempSync('import');
      file = File('${dir.path}/verein.ics')..writeAsStringSync(_verein);
    });

    tearDown(() async {
      await db.close();
      dir.deleteSync(recursive: true);
    });

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.runAsync(
        () => db.batch((b) {
          b.insertAll(db.members, [
            MembersCompanion.insert(
              id: const Value(2),
              displayName: 'Ben',
              avatarColor: '#0A84FF',
            ),
          ]);
        }),
      );
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => context.push('/calendar/import'),
                  child: const Text('öffnen'),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/calendar/import',
            builder: (context, state) => const CalendarImportScreen(),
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
          modules: const {'calendar': 'write'},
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
            documentSourceProvider.overrideWithValue(source),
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
      await tester.tap(find.text('öffnen'));
      await settle(tester);
    }

    testWidgets('reads a chosen file into a new calendar and says how many '
        'came', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Importieren'));
      await tester.pumpAndSettle();
      expect(
        find.text('Bitte eine Datei auswählen oder eine URL eingeben.'),
        findsOneWidget,
      );

      source.answer = SourcedDocuments(
        files: [SharedFile(path: file.path, name: 'verein.ics', size: 300)],
      );
      await tester.tap(find.text('Tippen, um eine ICS-Datei auszuwählen'));
      await settle(tester);
      expect(source.asked.single, icsMimeTypes);
      expect(find.text('verein.ics'), findsOneWidget);
      final url = tester.widget<TextField>(find.byKey(const Key('import url')));
      expect(url.enabled, isFalse);

      await tester.tap(find.byKey(const Key('import target')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Neuen Kalender erstellen').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Importieren'));
      await tester.pumpAndSettle();
      expect(
        find.text('Gib einen Namen für den neuen Kalender ein.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('import new calendar')),
        'Verein',
      );
      await tester.tap(find.text('Zuweisen an'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ben'));
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Importieren'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await settle(tester);
      expect(find.text('2 Termine importiert.'), findsOneWidget);
      expect(find.text('öffnen'), findsOneWidget);
      expect(server.localCalendars.last['name'], 'Verein');
      expect(server.bodies['POST /calendar/import']?['assignee_user_ids'], [2]);
    });

    testWidgets('a feed that fails names the case and keeps the page', (
      tester,
    ) async {
      await pump(tester);
      await tester.enterText(
        find.byKey(const Key('import url')),
        'https://feeds.example/fehlt.ics',
      );
      await tester.tap(find.text('Importieren'));
      await settle(tester);
      expect(
        find.textContaining('Die Adresse hat keinen Kalender geliefert'),
        findsOneWidget,
      );
      expect(find.text('Kalender importieren'), findsOneWidget);
    });

    testWidgets('a calendar with too many events says so', (tester) async {
      const url = 'https://feeds.example/viele.ics';
      server.icsFeeds[url] = List.filled(25001, {
        'title': 'Schicht',
        'start': '2026-12-18T00:00',
      });
      await pump(tester);
      await tester.enterText(find.byKey(const Key('import url')), url);
      await tester.tap(find.text('Importieren'));
      await settle(tester);
      expect(
        find.text(
          'Der Kalender enthält zu viele Termine oder Wiederholungen und '
          'wird nicht übernommen.',
        ),
        findsOneWidget,
      );
      expect(server.events, isEmpty);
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
