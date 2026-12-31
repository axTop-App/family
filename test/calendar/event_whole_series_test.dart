import 'package:drift/drift.dart' show OrderingTerm;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/calendar/event_rights.dart';
import 'package:yuvomi_mobile/core/calendar/event_scope.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/sync/sync_lock.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/calendar/event_form_screen.dart';
import 'package:yuvomi_mobile/features/calendar/event_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = () {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, 12);
}();

/// The day [ahead] days after today, `YYYY-MM-DD`.
String _day(int ahead) => dayOfClock(_now.add(Duration(days: ahead)));

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

void main() {
  setUpAll(initializeDateFormatting);
  final l = lookupAppLocalizations(const Locale('de'));

  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;

  setUp(() {
    server = FakeServer()..clock = () => _now.toUtc();
    db = AppDatabase(NativeDatabase.memory());
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
  });

  tearDown(() => db.close());

  /// A series from a CalDAV calendar, weekly from tomorrow.
  int connected() => server.addConnectedSeries(
    'Chorprobe',
    '${_day(1)}T19:00',
    end: '${_day(1)}T20:30',
  );

  /// An own series of which the server lets no occurrence be changed.
  int ownWholeOnly() {
    const fields = {
      'can_override_occurrence': false,
      'can_detach_occurrence': true,
    };
    final id = server.addOccurrence('Yoga', '${_day(1)}T18:00', fields: fields);
    server
      ..addOccurrence('Yoga', '${_day(8)}T18:00', series: id, fields: fields)
      ..wholeOnlySeries.add(id);
    return id;
  }

  /// The first occurrence of [series] the device holds after a sync.
  Future<CalendarEventRow> held(WidgetTester tester, int series) async {
    final row = await tester.runAsync(() async {
      final engine = SyncEngine(
        db: db,
        queue: OutboxQueue(db, clock: () => _now.toUtc()),
        api: api,
        lock: SyncLock(db, clock: () => _now.toUtc()),
        clock: () => _now,
      )..readableModules = const {'calendar'};
      await engine.run(fresh: true);
      return (db.select(db.calendarEvents)
            ..where((e) => e.eventId.equals(series))
            ..orderBy([(e) => OrderingTerm.asc(e.startsAt)])
            ..limit(1))
          .getSingle();
    });
    return row!;
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  /// The page of [row]; with [form] the edit route opens the real form,
  /// without it a line that names the route.
  Future<void> pump(
    WidgetTester tester,
    CalendarEventRow row, {
    bool form = false,
    String? location,
  }) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: location ?? eventRoute(row),
      routes: [
        GoRoute(
          path: '/calendar',
          builder: (context, state) => const Text('Kalenderseite'),
          routes: [
            GoRoute(
              path: 'event/:eventId',
              builder: (context, state) => EventScreen(
                eventId: int.parse(state.pathParameters['eventId']!),
                occurrence: state.uri.queryParameters['occ'] ?? '',
              ),
              routes: [
                GoRoute(
                  path: 'edit',
                  builder: (context, state) => form
                      ? EventFormScreen(
                          eventId: int.parse(state.pathParameters['eventId']!),
                          occurrence: state.uri.queryParameters['occ'] ?? '',
                          scope: EventScope.values.byName(
                            state.uri.queryParameters['scope']!,
                          ),
                        )
                      : Scaffold(
                          body: Text(
                            'Formular ${state.uri.queryParameters['scope']}',
                          ),
                        ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    final session = Session(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      account: Account(
        user: SessionUser(
          id: server.userId,
          username: 'ada',
          displayName: 'Ada',
          avatarColor: '#FF2D55',
        ),
        modules: const {'calendar': 'write'},
        capabilities: const {'calendar_edit_others': 'allow'},
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
          apiClientProvider.overrideWithValue(api),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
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

  List<String> writes() => [
    for (final request in server.requests)
      if (!request.startsWith('GET ')) request,
  ];

  group('Details einer Serie, die nur als Ganzes geht', () {
    testWidgets('a series of a connected calendar says so and opens the '
        'form of the whole series without a question', (tester) async {
      final row = await held(tester, connected());
      expect(wholeSeriesOnly(row), SeriesOrigin.connected);
      await pump(tester, row);

      expect(find.text('Chorprobe'), findsOneWidget);
      expect(find.byKey(const ValueKey('event whole series')), findsOneWidget);
      expect(find.text(l.eventWholeSeriesOnly), findsOneWidget);
      // The web app changes it as a whole too: nothing to lead there for.
      expect(find.text(l.eventEditInWeb), findsNothing);

      await tester.tap(find.byTooltip(l.eventEditAction));
      await settle(tester);
      expect(find.text(l.eventScopeEditTitle), findsNothing);
      expect(find.text('Formular all'), findsOneWidget);
    });

    testWidgets('deleting it asks for the whole series, names the '
        'connected calendar and removes every occurrence', (tester) async {
      final id = connected();
      final row = await held(tester, id);
      await pump(tester, row);

      await tester.tap(find.byTooltip(l.delete));
      await settle(tester);
      expect(find.text(l.eventScopeDeleteTitle), findsNothing);
      expect(find.text(l.eventConnectedSeriesDeleteTitle), findsOneWidget);
      expect(
        find.text(l.eventConnectedSeriesDeleteDetail('Chorprobe')),
        findsOneWidget,
      );

      await tester.tap(find.text(l.cancel));
      await settle(tester);
      expect(writes(), isEmpty);

      await tester.tap(find.byTooltip(l.delete));
      await settle(tester);
      await tester.tap(find.text(l.eventConnectedSeriesDeleteConfirm));
      await settle(tester);
      expect(writes(), ['DELETE /calendar/$id']);
      expect(server.events.where((e) => e['series_id'] == id), isEmpty);
      expect(find.text('Kalenderseite'), findsOneWidget);
    });

    testWidgets('an occurrence that was changed there cannot go alone: the '
        'whole series is offered and goes with it', (tester) async {
      final id = connected();
      final changed = server.addForeignOccurrence(
        id,
        'Chorprobe später',
        '${_day(8)}T20:00',
      );
      final row = await held(tester, changed);
      await pump(tester, row);

      Future<void> ask() async {
        await tester.tap(find.byTooltip(l.delete));
        await settle(tester);
        await tester.tap(find.text(l.delete).last);
        await settle(tester);
      }

      await ask();
      expect(find.text(l.eventConnectedSeriesDeleteTitle), findsOneWidget);
      // The series by its own name, not by that of the occurrence.
      expect(
        find.text(l.eventConnectedSeriesDeleteDetail('Chorprobe')),
        findsOneWidget,
      );
      await tester.tap(find.text(l.cancel));
      await settle(tester);
      expect(writes(), ['DELETE /calendar/$changed']);
      expect(find.text('Chorprobe später'), findsOneWidget);

      await ask();
      await tester.tap(find.text(l.eventConnectedSeriesDeleteConfirm));
      await settle(tester);
      expect(writes().last, 'DELETE /calendar/$id');
      expect(server.events, isEmpty);
      expect(find.text('Kalenderseite'), findsOneWidget);
      final left = await tester.runAsync(
        () => db.select(db.calendarEvents).get(),
      );
      expect(left, isEmpty);
    });

    testWidgets('where the series is not theirs to delete, it says where the '
        'occurrence can go', (tester) async {
      final id = connected();
      final changed = server.addForeignOccurrence(
        id,
        'Chorprobe später',
        '${_day(8)}T20:00',
      );
      server.foreignSeriesHidden = true;
      final row = await held(tester, changed);
      await pump(tester, row);
      await tester.tap(find.byTooltip(l.delete));
      await settle(tester);
      await tester.tap(find.text(l.delete).last);
      await settle(tester);
      expect(find.text(l.eventConnectedSeriesDeleteTitle), findsNothing);
      expect(
        find.text(l.eventDeleteFailure('foreignOccurrence')),
        findsOneWidget,
      );
      expect(server.events, isNotEmpty);
    });

    testWidgets('an own one says so, still leads to the web app and asks '
        'in its own words', (tester) async {
      final id = ownWholeOnly();
      final row = await held(tester, id);
      expect(wholeSeriesOnly(row), SeriesOrigin.own);
      await pump(tester, row);

      expect(find.text(l.eventWholeSeriesOnly), findsOneWidget);
      expect(find.text(l.eventEditInWeb), findsOneWidget);

      await tester.tap(find.byTooltip(l.delete));
      await settle(tester);
      expect(find.text(l.eventWholeSeriesDeleteTitle), findsOneWidget);
      expect(find.text(l.eventWholeSeriesDeleteDetail('Yoga')), findsOneWidget);
      await tester.tap(find.text(l.eventWholeSeriesDeleteConfirm));
      await settle(tester);
      expect(writes(), ['DELETE /calendar/$id']);
    });

    testWidgets('a series with occurrences of their own asks how far as '
        'before', (tester) async {
      final id = server.addOccurrence('Schwimmen', '${_day(1)}T16:00');
      server.addOccurrence('Schwimmen', '${_day(8)}T16:00', series: id);
      final row = await held(tester, id);
      expect(wholeSeriesOnly(row), isNull);
      await pump(tester, row);

      expect(find.text(l.eventWholeSeriesOnly), findsNothing);
      expect(find.text(l.eventEditInWeb), findsNothing);
      await tester.tap(find.byTooltip(l.eventEditAction));
      await settle(tester);
      expect(find.text(l.eventScopeEditTitle), findsOneWidget);
    });
  });

  group('Formular einer Serie, die nur als Ganzes geht', () {
    Future<void> openForm(WidgetTester tester, CalendarEventRow row) async {
      await pump(tester, row, form: true);
      await tester.tap(find.byTooltip(l.eventEditAction));
      await settle(tester);
    }

    Future<void> retitle(WidgetTester tester, String from, String to) async {
      await tester.enterText(find.widgetWithText(TextField, from), to);
      await tester.pump();
      await tester.tap(find.text(l.save));
      await settle(tester);
    }

    testWidgets('one of a connected calendar shows its rule, says that '
        'every occurrence is meant and saves without a question', (
      tester,
    ) async {
      final id = connected();
      final row = await held(tester, id);
      expect(row.recurrenceRule, 'RRULE:FREQ=WEEKLY');
      await openForm(tester, row);

      expect(find.text(l.eventWholeSeriesOnly), findsOneWidget);
      // The rule is one of the form's own: the day can be changed.
      expect(find.text(l.eventDayFixed), findsNothing);
      expect(find.byKey(const ValueKey('event repeat')), findsOneWidget);

      await retitle(tester, 'Chorprobe', 'Chorprobe neu');
      expect(find.text(l.eventWholeSeriesEditTitle), findsNothing);
      expect(writes(), ['PUT /calendar/$id']);
      expect(server.bodies['PUT /calendar/$id'], {'title': 'Chorprobe neu'});
      final titles = {
        for (final e in server.events)
          if (e['series_id'] == id) e['title'],
      };
      expect(titles, {'Chorprobe neu'});
    });

    testWidgets('an own one asks before it saves', (tester) async {
      final id = ownWholeOnly();
      await openForm(tester, await held(tester, id));
      expect(find.text(l.eventWholeSeriesOnly), findsOneWidget);

      await retitle(tester, 'Yoga', 'Yoga neu');
      expect(find.text(l.eventWholeSeriesEditTitle), findsOneWidget);
      expect(find.text(l.eventWholeSeriesEditDetail('Yoga')), findsOneWidget);
      await tester.tap(find.text(l.cancel));
      await settle(tester);
      expect(writes(), isEmpty);

      await tester.tap(find.text(l.save));
      await settle(tester);
      await tester.tap(find.text(l.eventWholeSeriesEditConfirm));
      await settle(tester);
      expect(writes(), ['PUT /calendar/$id']);
      expect(server.bodies['PUT /calendar/$id'], {'title': 'Yoga neu'});
    });
  });
}
