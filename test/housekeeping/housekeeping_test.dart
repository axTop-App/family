import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/areas/day_keys.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/housekeeping/housekeeping.dart';
import 'package:yuvomi_mobile/core/look/clock.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/widgets/square_photo_flow.dart';
import 'package:yuvomi_mobile/features/housekeeping/housekeeping_chores.dart';
import 'package:yuvomi_mobile/features/housekeeping/housekeeping_screen.dart';
import 'package:yuvomi_mobile/features/more/more_screen.dart';
import 'package:yuvomi_mobile/features/today/today_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

Session _session(
  FakeServer server,
  String access, {
  String shopping = 'write',
  Map<String, String> more = const {},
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
    modules: {'housekeeping': access, 'shopping': shopping, ...more},
  ),
);

/// The household help: who is here, the visits of the month, coming and
/// going, as the web app's tab "Besuche" has them.
void main() {
  setUpAll(() => initializeDateFormatting('de'));

  final now = DateTime.now();
  final eight = DateTime(now.year, now.month, now.day, 8, 15);
  final noon = DateTime(now.year, now.month, now.day, 12, 30);
  String clock(DateTime time) => clockText(time, 'de');

  group('the rows', () {
    test('without the right to amounts nothing is 0', () {
      final state = housekeepingOf(
        housekeepingRows(
          {
            'data': [
              {
                'id': 2,
                'display_name': 'Maria',
                'daily_rate': null,
                'hourly_rate': null,
                'rate_type': 'daily',
                'current_session': {
                  'id': 7,
                  'worker_id': 2,
                  'check_in': '2026-12-14T07:15:00.000Z',
                  'check_out': null,
                },
              },
              {'id': 1, 'display_name': 'jonas', 'rate_type': 'hourly'},
            ],
            'can_manage': false,
          },
          {
            'data': {
              'month': '2026-12',
              'visits': [
                {
                  'id': 3,
                  'worker_id': 2,
                  'check_in': '2026-12-01T07:00:00Z',
                  'check_out': '2026-12-01T11:00:00Z',
                  'total_amount': null,
                },
                {
                  'id': 7,
                  'worker_id': 2,
                  'check_in': '2026-12-14T07:15:00.000Z',
                  'total_amount': null,
                },
              ],
              'totals': null,
            },
          },
        ),
      );
      expect([for (final w in state.workers) w.name], ['jonas', 'Maria']);
      final maria = state.workers.last;
      expect(maria.dailyRate, isNull);
      expect(maria.present, isTrue);
      expect(maria.current!.checkIn, DateTime.utc(2026, 12, 14, 7, 15));
      expect([for (final v in state.visits) v.id], [7, 3]);
      expect(state.visits.first.total, isNull);
      expect(state.totals, isNull);
      expect(state.month, '2026-12');
    });

    test('what the server says when coming or going fails', () {
      HousekeepingFailure of(int status, String? reason) =>
          housekeepingFailureOf(
            ApiException(
              switch (status) {
                403 => ApiErrorKind.forbidden,
                404 => ApiErrorKind.notFound,
                _ => ApiErrorKind.rejected,
              },
              statusCode: status,
              reason: reason,
            ),
          );
      expect(
        of(409, 'housekeeping_already_checked_in'),
        HousekeepingFailure.alreadyIn,
      );
      expect(
        of(404, 'housekeeping_open_session_not_found'),
        HousekeepingFailure.notIn,
      );
      expect(
        of(409, 'housekeeping_reopen_expired'),
        HousekeepingFailure.tooLate,
      );
      expect(of(403, 'module_read_only'), HousekeepingFailure.readOnly);
      expect(
        of(404, 'housekeeping_worker_not_found'),
        HousekeepingFailure.gone,
      );
    });
  });

  test('when a task is due, by the days of the household', () {
    const zone = 'Europe/Berlin';
    HousekeepingTask task(String? done, [int every = 1]) => HousekeepingTask(
      id: 1,
      name: 'Küche',
      area: 'Küche',
      frequencyDays: every,
      lastCompleted: done,
    );
    final at = DateTime.utc(2026, 12, 14, 10);
    expect(task(null).due(zone, at), TaskDue.overdue);
    expect(task('2026-12-13T08:00:00.000Z').due(zone, at), TaskDue.today);
    // The next day, without a sync.
    expect(
      task('2026-12-13T08:00:00.000Z').due(zone, DateTime.utc(2026, 12, 15, 9)),
      TaskDue.overdue,
    );
    expect(
      task('2026-12-13T08:00:00.000Z')
          .due(zone, DateTime.utc(2026, 12, 13, 20)),
      TaskDue.ok,
    );
    // Half past midnight in Berlin is the 14th there, not the 13th.
    expect(task('2026-12-13T23:30:00.000Z').due(zone, at), TaskDue.ok);
    // Without a zone the server means the household's wall clock.
    expect(task('2026-12-13 23:30:00').due(zone, at), TaskDue.today);

    final sorted = tasksByDue(
      [
        HousekeepingTask(
          id: 1,
          name: 'gut',
          area: '',
          frequencyDays: 30,
          lastCompleted: '2026-12-10T08:00:00Z',
        ),
        HousekeepingTask(
          id: 2,
          name: 'spät',
          area: '',
          frequencyDays: 2,
          lastCompleted: '2026-12-10T08:00:00Z',
        ),
        HousekeepingTask(
          id: 3,
          name: 'später',
          area: '',
          frequencyDays: 1,
          lastCompleted: '2026-12-10T08:00:00Z',
        ),
        const HousekeepingTask(id: 4, name: 'nie', area: '', frequencyDays: 7),
        HousekeepingTask(
          id: 5,
          name: 'heute',
          area: '',
          frequencyDays: 1,
          lastCompleted: '2026-12-13T08:00:00Z',
        ),
      ],
      zone,
      at,
    );
    expect([for (final t in sorted) t.id], [4, 3, 2, 5, 1]);
  });

  test('tasks and the maintenance log are kept as rows', () {
    final state = housekeepingOf(
      housekeepingRows(
        null,
        null,
        null,
        {
          'data': [
            {
              'id': 3,
              'name': 'Bad',
              'area': 'Bad',
              'frequency_days': 7,
              'last_completed': null,
            },
          ],
        },
        {
          'data': [
            {
              'id': 1,
              'description': 'alt',
              'created_at': '2026-12-01T08:00:00Z',
            },
            {
              'id': 2,
              'description': 'neu',
              'photo_url': null,
              'created_at': '2026-12-13T08:00:00Z',
            },
          ],
        },
      ),
    );
    expect(state.tasks.single.frequencyDays, 7);
    expect([for (final n in state.notes) n.description], ['neu', 'alt']);
    expect(housekeepingRowId({'row': 'task', 'id': 3}), 'task:3');
  });

  test('a sync reads the area and forgets it without the right', () async {
    final server = FakeServer()..userId = 2;
    final maria = server.addHousekeeper('Maria');
    server.addHousekeepingVisit(maria, eight, checkOut: noon);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final engine = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
    )..readableModules = const {'housekeeping'};
    await engine.run(fresh: true);
    final state = housekeepingOf(await AreaStore(db).read(housekeepingArea));
    expect(state.workers.single.name, 'Maria');
    expect(state.visits.single.checkOut, noon.toUtc());
    expect(state.totals?.pending, 80);

    engine.readableModules = const {};
    await engine.run(fresh: true);
    expect(await AreaStore(db).read(housekeepingArea), isEmpty);
  });

  group('the page', () {
    late FakeServer server;
    late AppDatabase db;

    setUp(() {
      server = FakeServer()..userId = 2;
      db = AppDatabase(NativeDatabase.memory());
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pumpAndSettle();
    }

    Future<void> show(
      WidgetTester tester, {
      String access = 'write',
      String shopping = 'write',
      Widget page = const HousekeepingScreen(),
      List overrides = const [],
      Map<String, String> more = const {},
    }) async {
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // What the last sync read.
      await tester.runAsync(() async {
        final api = ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        );
        await AreaStore(db).replace(
          housekeepingArea,
          await readHousekeepingRows(api),
          idOf: housekeepingRowId,
        );
        await db.writeMeta(
          AreaStore.readAtKey(housekeepingArea),
          DateTime.now().toUtc().toIso8601String(),
        );
      });
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (context, state) => page),
          GoRoute(
            path: '/more/housekeeping',
            builder: (context, state) => const HousekeepingScreen(),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(
                _session(server, access, shopping: shopping, more: more),
              ),
            ),
            databaseProvider.overrideWithValue(db),
            httpClientFactoryProvider.overrideWithValue(() => server.client),
            reminderNotifierProvider.overrideWithValue(FakeNotifier()),
            backgroundJobsProvider.overrideWithValue(FakeJobs()),
            ...overrides,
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

    Finder inside(String key, Finder matching) =>
        find.descendant(of: find.byKey(ValueKey(key)), matching: matching);

    testWidgets('coming, going and taking the going back', (tester) async {
      final maria = server.addHousekeeper('Maria', phone: '0221 123');
      final jonas = server.addHousekeeper(
        'Jonas',
        rateType: 'hourly',
        hourlyRate: 15,
        schedule: 'daily',
      );
      // Of another help: on the first of a month this visit is today's.
      final petra = server.addHousekeeper('Petra');
      final earlier = DateTime(now.year, now.month, 1, 9);
      server.addHousekeepingVisit(
        petra,
        earlier,
        checkOut: earlier.add(const Duration(hours: 4)),
        paidAt: earlier.add(const Duration(hours: 5)),
      );
      await show(tester);

      // Not here today: the rate, as the account may see it.
      expect(
        inside('housekeeper $maria', find.text('80,00 € · Monatlich')),
        findsOneWidget,
      );
      expect(
        inside('housekeeper $jonas', find.text('15,00 € pro Stunde')),
        findsOneWidget,
      );
      final month = DateFormat.yMMMM('de').format(now);
      expect(find.text('Besuche im $month'), findsOneWidget);
      expect(
        inside('housekeeping visit 1', find.text('Bezahlt')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(ValueKey('housekeeping toggle $maria')));
      await settle(tester);
      expect(find.text('Maria eingecheckt.'), findsOneWidget);
      final body = server.housekeepingCheckIns.single;
      expect(body['worker_id'], maria);
      expect(body['daily_rate'], 80);
      expect(body['event_title'], 'Haushaltshilfe: Maria');
      expect(body['payment_title'], 'Maria für Haushaltshilfe bezahlen');
      expect(body['payment_description'], contains('80,00 €'));
      expect(
        server
            .headers['POST /housekeeping/work-sessions/check-in']?['Idempotency-Key'],
        isNotEmpty,
      );
      expect(
        inside('housekeeper $maria', find.textContaining('Eingecheckt um')),
        findsOneWidget,
      );
      expect(
        inside('housekeeper $maria', find.text('Auschecken')),
        findsOneWidget,
      );
      // The new visit stands first, still open.
      expect(
        inside('housekeeping visit 2', find.textContaining('seit')),
        findsOneWidget,
      );
      expect(
        inside('housekeeping visit 2', find.text('Ausstehend')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(ValueKey('housekeeping toggle $maria')));
      await settle(tester);
      expect(find.text('Maria ausgecheckt.'), findsOneWidget);
      expect(
        inside('housekeeper $maria', find.textContaining('Heute da:')),
        findsOneWidget,
      );
      expect(
        inside('housekeeper $maria', find.text('Erneut einchecken')),
        findsOneWidget,
      );

      await tester.tap(find.text('Rückgängig'));
      await settle(tester);
      expect(server.housekeepingVisits.last['check_out'], isNull);
      expect(
        inside('housekeeper $maria', find.text('Auschecken')),
        findsOneWidget,
      );
    });

    testWidgets('somebody else was quicker: the page shows how it stands', (
      tester,
    ) async {
      final maria = server.addHousekeeper('Maria');
      await show(tester);
      // Another member checks Maria in meanwhile.
      server.addHousekeepingVisit(maria, eight);
      await tester.tap(find.byKey(ValueKey('housekeeping toggle $maria')));
      await settle(tester);
      expect(
        find.text('Diese Haushaltshilfe ist schon eingecheckt.'),
        findsOneWidget,
      );
      expect(server.housekeepingCheckIns, isEmpty);
      expect(
        inside(
          'housekeeper $maria',
          find.text('Eingecheckt um ${clock(eight)}'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('without a connection nothing changes', (tester) async {
      final maria = server.addHousekeeper('Maria');
      await show(tester);
      server.offline = true;
      await tester.tap(find.byKey(ValueKey('housekeeping toggle $maria')));
      await settle(tester);
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(server.housekeepingVisits, isEmpty);
      expect(
        inside('housekeeper $maria', find.text('Einchecken')),
        findsOneWidget,
      );
    });

    testWidgets('without the right to amounts no amount shows', (tester) async {
      server.housekeepingAmounts = false;
      final maria = server.addHousekeeper('Maria');
      server.addHousekeepingVisit(maria, eight, checkOut: noon);
      await show(tester);
      expect(
        inside(
          'housekeeper $maria',
          find.text('Heute da: ${clock(eight)} – ${clock(noon)}'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('€'), findsNothing);
      expect(find.text('Ausstehend'), findsNothing);
      expect(find.text('Bezahlt'), findsNothing);
      expect(
        inside(
          'housekeeping visit 1',
          find.text('Maria · ${clock(eight)} – ${clock(noon)}'),
        ),
        findsOneWidget,
      );

      // Checking in sends no rate the account cannot see; the server
      // takes the profile's.
      await tester.tap(find.byKey(ValueKey('housekeeping toggle $maria')));
      await settle(tester);
      expect(server.housekeepingCheckIns.single['daily_rate'], 0);
      expect(server.housekeepingVisits.last['daily_rate'], 80);
    });

    testWidgets('with the right to read only the page says who is here', (
      tester,
    ) async {
      final maria = server.addHousekeeper('Maria');
      final jonas = server.addHousekeeper('Jonas');
      server.addHousekeepingVisit(maria, eight);
      await show(tester, access: 'read');
      expect(find.byKey(ValueKey('housekeeping toggle $maria')), findsNothing);
      expect(find.byKey(ValueKey('housekeeping toggle $jonas')), findsNothing);
      expect(
        inside('housekeeper $maria', find.text('Gerade im Haus')),
        findsOneWidget,
      );
      expect(
        inside('housekeeper $jonas', find.text('Gerade im Haus')),
        findsNothing,
      );
    });

    testWidgets('the profile reads, and a help without visits is empty', (
      tester,
    ) async {
      final maria = server.addHousekeeper(
        'Maria',
        phone: '0221 123',
        email: 'maria@example.org',
        notes: 'Schlüssel im Kasten',
      );
      await show(tester);
      expect(find.text('Noch keine Besuche'), findsOneWidget);
      await tester.tap(find.text('Maria'));
      await settle(tester);
      final profile = find.byKey(const ValueKey('housekeeper profile'));
      for (final text in [
        'Profil der Haushaltshilfe',
        '0221 123',
        'maria@example.org',
        '80,00 €',
        'Abrechnungsart: Tagessatz',
        'Monatlich',
        'Schlüssel im Kasten',
      ]) {
        expect(
          find.descendant(of: profile, matching: find.text(text)),
          findsOneWidget,
          reason: text,
        );
      }
      expect(maria, 1);
    });

    testWidgets('without helps the page says who sets them up', (tester) async {
      await show(tester);
      expect(find.text('Noch keine Haushaltshilfe'), findsOneWidget);
      expect(
        find.text(
          'Ein Admin legt das Profil an, mit Kontakten, Tagessatz und '
          'Zahlungsrhythmus.',
        ),
        findsOneWidget,
      );
    });
    testWidgets('"Today" says who is here and leads to the page', (
      tester,
    ) async {
      final maria = server.addHousekeeper('Maria');
      server.addHousekeepingVisit(maria, eight);
      await show(tester, page: const TodayScreen());
      expect(find.text('Außerdem heute'), findsOneWidget);
      expect(find.text('Im Haus seit ${clock(eight)}'), findsOneWidget);
      await tester.tap(find.text('Maria'));
      await settle(tester);
      expect(find.byKey(ValueKey('housekeeper $maria')), findsOneWidget);
    });

    testWidgets('"More" has the area of the app, not the link', (tester) async {
      final maria = server.addHousekeeper('Maria');
      server.addHousekeepingVisit(maria, eight);
      // With calendar and tasks in the bar, the help stands on "More".
      await show(
        tester,
        page: const MoreScreen(),
        more: {'calendar': 'read', 'tasks': 'read'},
      );
      expect(find.text('Haushaltshilfe'), findsOneWidget);
      expect(find.text('Gerade im Haus: Maria'), findsOneWidget);
      await tester.tap(find.text('Haushaltshilfe'));
      await settle(tester);
      expect(find.byKey(ValueKey('housekeeper $maria')), findsOneWidget);
    });
    group('payments and corrections', () {
      String money(num amount) =>
          '${NumberFormat.decimalPatternDigits(locale: 'de', decimalDigits: 2).format(amount)} €';
      String date(DateTime day) => numericDate(day);

      testWidgets('a visit is paid and then only an admin changes it', (
        tester,
      ) async {
        final maria = server.addHousekeeper('Maria');
        server.addHousekeepingVisit(maria, eight, checkOut: noon);
        await show(tester);
        expect(
          find.text('1 Besuch · offen ${money(80)} · bezahlt ${money(0)}'),
          findsOneWidget,
        );
        final month = DateFormat.yMMMM('de').format(now);
        expect(
          inside(
            'housekeeping payments',
            find.text('$month: ${money(80)}, davon ${money(80)} offen'),
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('housekeeping visit 1')));
        await settle(tester);
        expect(find.text('Besuchsbericht'), findsOneWidget);
        expect(
          inside('housekeeping report 1', find.text(money(80))),
          findsNWidgets(2),
        );
        await tester.tap(find.byKey(const ValueKey('housekeeping pay')));
        await settle(tester);
        expect(find.text('Besuch als bezahlt markieren?'), findsOneWidget);
        expect(
          find.text('Zurücknehmen kann das danach nur ein Admin.'),
          findsOneWidget,
        );
        await tester.tap(find.text('Als bezahlt markieren'));
        await settle(tester);
        expect(find.text('Besuch vom ${date(eight)} bezahlt.'), findsOneWidget);
        expect(server.housekeepingVisits.single['paid_at'], isNotNull);
        expect(
          inside('housekeeping visit 1', find.text('Bezahlt')),
          findsOneWidget,
        );
        expect(
          find.text('1 Besuch · offen ${money(0)} · bezahlt ${money(80)}'),
          findsOneWidget,
        );
        expect(
          inside(
            'housekeeping payments',
            find.text('$month: ${money(80)}, alles bezahlt'),
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('housekeeping visit 1')));
        await settle(tester);
        expect(
          find.text('Ändern oder löschen nur durch einen Admin'),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('housekeeping pay')), findsNothing);
        expect(find.byKey(const ValueKey('housekeeping edit')), findsNothing);
        expect(find.byKey(const ValueKey('housekeeping delete')), findsNothing);
      });

      testWidgets('a correction sends the day the form showed', (tester) async {
        final maria = server.addHousekeeper('Maria');
        final jonas = server.addHousekeeper(
          'Jonas',
          rateType: 'hourly',
          hourlyRate: 15,
        );
        server.addHousekeepingVisit(maria, eight, checkOut: noon);
        server.addHousekeepingVisit(jonas, eight);
        await show(tester);

        // An open visit is not changed: the server would end it.
        await tester.tap(find.byKey(const ValueKey('housekeeping visit 2')));
        await settle(tester);
        expect(find.byKey(const ValueKey('housekeeping edit')), findsNothing);
        await tester.tapAt(const Offset(400, 20));
        await settle(tester);

        await tester.tap(find.byKey(const ValueKey('housekeeping visit 1')));
        await settle(tester);
        await tester.tap(find.byKey(const ValueKey('housekeeping edit')));
        await settle(tester);
        await tester.enterText(
          find.byKey(const ValueKey('housekeeping visit amount')),
          'x',
        );
        await tester.tap(find.byKey(const ValueKey('housekeeping visit save')));
        await settle(tester);
        expect(
          find.text('Bitte einen Betrag von 0 oder mehr eingeben.'),
          findsOneWidget,
        );
        await tester.enterText(
          find.byKey(const ValueKey('housekeeping visit amount')),
          '90',
        );
        await tester.enterText(
          find.byKey(const ValueKey('housekeeping visit extras')),
          '5,50',
        );
        await tester.tap(find.byKey(const ValueKey('housekeeping visit save')));
        await settle(tester);
        expect(find.text('Besuch aktualisiert.'), findsOneWidget);
        final sent = server.housekeepingEdits.single;
        final day = dayKey(eight);
        expect(sent['date'], day);
        expect(sent['original_date'], day);
        expect(sent['daily_rate'], 90);
        expect(sent['extras'], 5.5);
        expect(sent['event_title'], 'Haushaltshilfe: Maria');
        expect(sent['payment_description'], contains(money(95.5)));
        // The server set going to the time of coming: only that shows,
        // in the list and on the card.
        expect(
          inside(
            'housekeeper $maria',
            find.text('Besuch erfasst um ${clock(eight)}'),
          ),
          findsOneWidget,
        );
        expect(
          inside(
            'housekeeping visit 1',
            find.text('Maria · ${clock(eight)} · ${money(95.5)}'),
          ),
          findsOneWidget,
        );
      });

      testWidgets('a visit paid by the hour is corrected by its minutes', (
        tester,
      ) async {
        final jonas = server.addHousekeeper(
          'Jonas',
          rateType: 'hourly',
          hourlyRate: 15,
        );
        server.addHousekeepingVisit(jonas, eight, checkOut: noon);
        await show(tester);
        await tester.tap(find.byKey(const ValueKey('housekeeping visit 1')));
        await settle(tester);
        expect(find.text('Arbeitszeit (Min.)'), findsOneWidget);
        expect(find.text('255'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('housekeeping edit')));
        await settle(tester);
        await tester.enterText(
          find.byKey(const ValueKey('housekeeping visit amount')),
          '90',
        );
        await tester.tap(find.byKey(const ValueKey('housekeeping visit save')));
        await settle(tester);
        final sent = server.housekeepingEdits.single;
        expect(sent['minutes_worked'], 90);
        expect(sent.containsKey('daily_rate'), isFalse);
        expect(server.housekeepingVisits.single['daily_rate'], 22.5);
      });

      testWidgets('deleting waits for "Rückgängig"', (tester) async {
        final maria = server.addHousekeeper('Maria');
        server.addHousekeepingVisit(maria, eight, checkOut: noon);
        await show(tester);
        await tester.tap(find.byKey(const ValueKey('housekeeping visit 1')));
        await settle(tester);
        await tester.tap(find.byKey(const ValueKey('housekeeping delete')));
        await settle(tester);
        expect(
          find.text('Besuch vom ${date(eight)} gelöscht.'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('housekeeping visit 1')),
          findsNothing,
        );
        await tester.tap(find.text('Rückgängig'));
        await settle(tester);
        expect(
          find.byKey(const ValueKey('housekeeping visit 1')),
          findsOneWidget,
        );
        expect(server.housekeepingVisits, hasLength(1));

        await tester.tap(find.byKey(const ValueKey('housekeeping visit 1')));
        await settle(tester);
        await tester.tap(find.byKey(const ValueKey('housekeeping delete')));
        await settle(tester);
        await tester.pump(housekeepingUndoTime);
        await settle(tester);
        expect(server.housekeepingVisits, isEmpty);
        expect(
          find.byKey(const ValueKey('housekeeping visit 1')),
          findsNothing,
        );
        expect(find.text('Noch keine Besuche'), findsOneWidget);
      });

      testWidgets('an earlier month is read when asked for', (tester) async {
        final maria = server.addHousekeeper('Maria');
        final before = DateTime(now.year, now.month - 1, 10, 9);
        server.addHousekeepingVisit(
          maria,
          before,
          checkOut: before.add(const Duration(hours: 3)),
        );
        await show(tester);
        expect(find.text('Noch keine Besuche'), findsOneWidget);
        // An empty month has no sums.
        expect(
          find.byKey(const ValueKey('housekeeping month line')),
          findsNothing,
        );
        expect(
          tester
              .widget<IconButton>(
                find.byKey(const ValueKey('housekeeping month next')),
              )
              .onPressed,
          isNull,
        );

        server.offline = true;
        await tester.tap(
          find.byKey(const ValueKey('housekeeping month previous')),
        );
        await settle(tester);
        final earlier = DateFormat.yMMMM('de').format(before);
        expect(find.text('Besuche im $earlier'), findsOneWidget);
        expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);

        server.offline = false;
        await tester.tap(find.text('Erneut versuchen'));
        await settle(tester);
        expect(
          find.byKey(const ValueKey('housekeeping visit 1')),
          findsOneWidget,
        );
        expect(
          find.text('1 Besuch · offen ${money(80)} · bezahlt ${money(0)}'),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('housekeeping month previous')),
        );
        await settle(tester);
        expect(
          find.text(
            'Im ${DateFormat.MMMM('de').format(DateTime(now.year, now.month - 2))} '
            'wurden keine Besuche erfasst.',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Aktuell'));
        await settle(tester);
        expect(find.text('Noch keine Besuche'), findsOneWidget);
      });

      testWidgets('without the right to amounts only the day changes', (
        tester,
      ) async {
        server.housekeepingAmounts = false;
        final maria = server.addHousekeeper('Maria');
        server.addHousekeepingVisit(maria, eight, checkOut: noon);
        await show(tester);
        expect(find.text('1 Besuch'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('housekeeping payments')),
          findsNothing,
        );
        await tester.tap(find.byKey(const ValueKey('housekeeping visit 1')));
        await settle(tester);
        expect(find.byKey(const ValueKey('housekeeping pay')), findsNothing);
        await tester.tap(find.byKey(const ValueKey('housekeeping edit')));
        await settle(tester);
        expect(
          find.byKey(const ValueKey('housekeeping visit amount')),
          findsNothing,
        );
        await tester.tap(find.byKey(const ValueKey('housekeeping visit save')));
        await settle(tester);
        final sent = server.housekeepingEdits.single;
        expect(sent.containsKey('daily_rate'), isFalse);
        expect(sent.containsKey('extras'), isFalse);
        expect(server.housekeepingVisits.single['daily_rate'], 80);
      });
    });
    group('chores', () {
      const png =
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJ'
          'AAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

      Future<void> chores(WidgetTester tester) async {
        await tester.tap(find.text('Arbeiten'));
        await settle(tester);
      }

      testWidgets('a task is done, and taken back to how it was', (
        tester,
      ) async {
        server.addHousekeepingTask('Bad putzen');
        server.addHousekeepingTask(
          'Fenster',
          area: 'Wohnzimmer',
          every: 30,
          lastCompleted: now.toUtc().toIso8601String(),
        );
        await show(tester);
        await chores(tester);
        expect(
          inside(
            'housekeeping task 1',
            find.text('Überfällig · Bad · Alle 7 Tage'),
          ),
          findsOneWidget,
        );
        expect(
          inside('housekeeping task 2', find.text('Wohnzimmer · Alle 30 Tage')),
          findsOneWidget,
        );
        // Late ones first.
        expect(
          tester
              .getTopLeft(find.byKey(const ValueKey('housekeeping task 1')))
              .dy,
          lessThan(
            tester
                .getTopLeft(find.byKey(const ValueKey('housekeeping task 2')))
                .dy,
          ),
        );

        await tester.tap(
          find.byKey(const ValueKey('housekeeping task done 1')),
        );
        await settle(tester);
        expect(find.text('„Bad putzen“ erledigt.'), findsOneWidget);
        expect(server.housekeepingTasks.first['last_completed'], isNotNull);
        expect(
          inside('housekeeping task 1', find.text('Bad · Alle 7 Tage')),
          findsOneWidget,
        );

        await tester.tap(find.text('Rückgängig'));
        await settle(tester);
        expect(find.text('Erledigung zurückgesetzt'), findsOneWidget);
        final change = server.housekeepingTaskChanges.single;
        expect(change.containsKey('last_completed'), isTrue);
        expect(change['last_completed'], isNull);
        expect(
          inside(
            'housekeeping task 1',
            find.text('Überfällig · Bad · Alle 7 Tage'),
          ),
          findsOneWidget,
        );
      });

      testWidgets('a task from a suggestion and one by hand', (tester) async {
        server.housekeepingTemplates.add({
          'key': 'polishSilver',
          'name': 'Polish silver',
          'area': 'Dining room',
          'frequency_days': 90,
        });
        await show(tester);
        await chores(tester);
        expect(
          find.text('Noch keine Aufgaben für die Haushaltshilfe.'),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('housekeeping add task')));
        await settle(tester);
        expect(find.text('Vorgeschlagene Aufgaben'), findsOneWidget);
        // A key the app does not know keeps the server's name.
        expect(find.text('Polish silver'), findsOneWidget);
        await tester.tap(find.text('Bäder reinigen'));
        await settle(tester);
        expect(
          find.text('Aufgabe für die Haushaltshilfe erstellt.'),
          findsOneWidget,
        );
        expect(server.housekeepingTasks.single, containsPair('area', 'Bäder'));
        expect(server.housekeepingTasks.single['frequency_days'], 7);
        expect(
          inside(
            'housekeeping task 1',
            find.text('Überfällig · Bäder · Alle 7 Tage'),
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('housekeeping add task')));
        await settle(tester);
        await tester.enterText(
          find.byKey(const ValueKey('housekeeping task frequency')),
          '0',
        );
        await tester.tap(find.byKey(const ValueKey('housekeeping task save')));
        await settle(tester);
        expect(find.text('Bitte ausfüllen.'), findsNWidgets(2));
        expect(
          find.text('Bitte eine ganze Zahl ab 1 eingeben.'),
          findsOneWidget,
        );
        await tester.enterText(
          find.byKey(const ValueKey('housekeeping task name')),
          'Küche wischen',
        );
        await tester.enterText(
          find.byKey(const ValueKey('housekeeping task area')),
          'Küche',
        );
        await tester.enterText(
          find.byKey(const ValueKey('housekeeping task frequency')),
          '1',
        );
        await tester.tap(find.byKey(const ValueKey('housekeeping task save')));
        await settle(tester);
        expect(server.housekeepingTasks.last['name'], 'Küche wischen');
        expect(
          inside(
            'housekeeping task 2',
            find.text('Überfällig · Küche · Jeden Tag'),
          ),
          findsOneWidget,
        );
      });

      testWidgets('a task is changed, and deleted after "Rückgängig"', (
        tester,
      ) async {
        server.addHousekeepingTask('Bad putzen');
        await show(tester);
        await chores(tester);
        await tester.tap(find.byKey(const ValueKey('housekeeping task 1')));
        await settle(tester);
        expect(find.text('Aufgabe bearbeiten'), findsOneWidget);
        expect(find.text('Vorgeschlagene Aufgaben'), findsNothing);
        await tester.enterText(
          find.byKey(const ValueKey('housekeeping task frequency')),
          '14',
        );
        await tester.tap(find.byKey(const ValueKey('housekeeping task save')));
        await settle(tester);
        expect(find.text('Aufgabe aktualisiert'), findsOneWidget);
        expect(server.housekeepingTaskChanges.single, {
          'name': 'Bad putzen',
          'area': 'Bad',
          'frequency_days': 14,
          'id': 1,
        });
        expect(
          inside(
            'housekeeping task 1',
            find.text('Überfällig · Bad · Alle 14 Tage'),
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('housekeeping task 1')));
        await settle(tester);
        await tester.tap(
          find.byKey(const ValueKey('housekeeping task delete')),
        );
        await settle(tester);
        expect(find.text('„Bad putzen“ gelöscht.'), findsOneWidget);
        expect(find.byKey(const ValueKey('housekeeping task 1')), findsNothing);
        await tester.tap(find.text('Rückgängig'));
        await settle(tester);
        expect(
          find.byKey(const ValueKey('housekeeping task 1')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('housekeeping task 1')));
        await settle(tester);
        await tester.tap(
          find.byKey(const ValueKey('housekeeping task delete')),
        );
        await settle(tester);
        await tester.pump(housekeepingUndoTime);
        await settle(tester);
        expect(server.housekeepingTasks, isEmpty);
        expect(
          find.text('Noch keine Aufgaben für die Haushaltshilfe.'),
          findsOneWidget,
        );
      });

      testWidgets('what is missing goes on the shopping list', (tester) async {
        await show(tester);
        await chores(tester);
        await tester.tap(find.byKey(const ValueKey('housekeeping supply')));
        await settle(tester);
        await tester.tap(
          find.byKey(const ValueKey('housekeeping supply send')),
        );
        await settle(tester);
        expect(find.text('Bitte ausfüllen.'), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey('housekeeping supply name')),
          'Glasreiniger',
        );
        await tester.enterText(
          find.byKey(const ValueKey('housekeeping supply quantity')),
          '1 Flasche',
        );
        await tester.tap(
          find.byKey(const ValueKey('housekeeping supply send')),
        );
        await settle(tester);
        expect(find.text('Zur Einkaufsliste hinzugefügt.'), findsOneWidget);
        expect(server.supplyRequests.single, {
          'name': 'Glasreiniger',
          'quantity': '1 Flasche',
        });

        // The device thought it may, the server says no.
        server.areaAccess['shopping'] = 'read';
        await tester.tap(find.byKey(const ValueKey('housekeeping supply')));
        await settle(tester);
        await tester.enterText(
          find.byKey(const ValueKey('housekeeping supply name')),
          'Schwamm',
        );
        await tester.tap(
          find.byKey(const ValueKey('housekeeping supply send')),
        );
        await settle(tester);
        expect(
          find.text('Dafür fehlt dir das Recht, die Einkaufsliste zu ändern.'),
          findsOneWidget,
        );
        expect(server.supplyRequests, hasLength(1));
      });

      testWidgets('without the right to the shopping list nothing is offered', (
        tester,
      ) async {
        await show(tester, shopping: 'read');
        await chores(tester);
        expect(find.byKey(const ValueKey('housekeeping supply')), findsNothing);
        expect(
          find.byKey(const ValueKey('housekeeping add task')),
          findsOneWidget,
        );
      });

      testWidgets('the maintenance log, with a photo', (tester) async {
        server.addHousekeepingNote(
          'Wasserhahn tropft',
          at: DateTime(now.year, now.month, now.day, 7, 5),
        );
        server.addHousekeepingNote(
          'Lampe im Flur kaputt',
          photo: png,
          at: DateTime(now.year, now.month, now.day, 9, 40),
        );
        await show(
          tester,
          overrides: [
            housekeepingPhotoProvider.overrideWithValue(
              (context, from) async => from == PhotoFrom.camera ? png : null,
            ),
          ],
        );
        await chores(tester);
        final morning = DateTime(now.year, now.month, now.day, 7, 5);
        expect(
          inside(
            'housekeeping note 1',
            find.text('${numericDate(morning)}, ${clock(morning)}'),
          ),
          findsOneWidget,
        );
        // The latest first.
        expect(
          tester
              .getTopLeft(find.byKey(const ValueKey('housekeeping note 2')))
              .dy,
          lessThan(
            tester
                .getTopLeft(find.byKey(const ValueKey('housekeeping note 1')))
                .dy,
          ),
        );
        await tester.tap(find.byKey(const ValueKey('housekeeping note 2')));
        await settle(tester);
        expect(
          find.byKey(const ValueKey('housekeeping note photo large')),
          findsOneWidget,
        );
        await tester.tapAt(const Offset(20, 20));
        await settle(tester);

        await tester.tap(find.byKey(const ValueKey('housekeeping add note')));
        await settle(tester);
        await tester.tap(find.byKey(const ValueKey('housekeeping note save')));
        await settle(tester);
        expect(find.text('Bitte ausfüllen.'), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey('housekeeping note text')),
          'Silikonfuge im Bad löst sich',
        );
        await tester.tap(
          find.byKey(const ValueKey('housekeeping note camera')),
        );
        await settle(tester);
        expect(
          find.byKey(const ValueKey('housekeeping note photo')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('housekeeping note save')));
        await settle(tester);
        expect(find.text('Eintrag gespeichert.'), findsOneWidget);
        expect(server.housekeepingNotes.last['photo_url'], png);
        expect(find.text('Silikonfuge im Bad löst sich'), findsOneWidget);
      });

      testWidgets('reading only, nothing is offered', (tester) async {
        server.addHousekeepingTask('Bad putzen');
        server.addHousekeepingNote('Wasserhahn tropft');
        await show(tester, access: 'read');
        await chores(tester);
        expect(
          inside(
            'housekeeping task 1',
            find.text('Überfällig · Bad · Alle 7 Tage'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('housekeeping task done 1')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('housekeeping add task')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('housekeeping add note')),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('housekeeping supply')), findsNothing);
        await tester.tap(find.byKey(const ValueKey('housekeeping task 1')));
        await settle(tester);
        expect(find.text('Aufgabe bearbeiten'), findsNothing);
      });

      testWidgets('offline, a task stays as it was', (tester) async {
        server.addHousekeepingTask('Bad putzen');
        await show(tester);
        await chores(tester);
        server.offline = true;
        await tester.tap(
          find.byKey(const ValueKey('housekeeping task done 1')),
        );
        await settle(tester);
        expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
        expect(server.housekeepingTasks.single['last_completed'], isNull);
        expect(find.text('Rückgängig'), findsNothing);
      });
    });
  });
}
