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
import 'package:yuvomi_mobile/core/calendar/event_scope.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/document_source.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/share/shared_content.dart';
import 'package:yuvomi_mobile/features/documents/documents_providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/sync/sync_lock.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/calendar/event_form_screen.dart';
import 'package:yuvomi_mobile/features/calendar/event_screen.dart';
import 'package:yuvomi_mobile/features/comments/comments_section.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/clipboard.dart';
import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = () {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, 12);
}();

/// A file chooser that answers [file] to whatever is asked.
class _Source implements DocumentSource {
  _Source(this.file);

  final SharedFile file;
  List<String> types = const [];

  @override
  Future<SourcedDocuments> pick(List<String> types, {int max = 25}) async {
    this.types = types;
    return SourcedDocuments(files: [file]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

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
    String right = 'write',
    bool documents = false,
    DocumentSource? source,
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
              path: 'new',
              builder: (context, state) => EventFormScreen(
                copyId: int.tryParse(state.uri.queryParameters['copy'] ?? ''),
                occurrence: state.uri.queryParameters['occ'] ?? '',
              ),
            ),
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
        modules: {'calendar': right, if (documents) 'documents': 'write'},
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
          if (source != null) documentSourceProvider.overrideWithValue(source),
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

  Finder comments() => find.byType(CommentsSection);

  testWidgets('the place opens in a maps app and is copied in one line', (
    tester,
  ) async {
    final id = server.addEvent(
      'Zahnarzt',
      '${_day(1)}T09:00',
      fields: {'location': r'Parkstraße 12\n50667 Köln'},
    );
    final copied = copiedIn(tester);
    await pump(tester, await held(tester, id));

    expect(find.text('Parkstraße 12, 50667 Köln'), findsOneWidget);
    expect(find.byIcon(Icons.open_in_new), findsOneWidget);
    await tester.tap(find.byTooltip(l.copyAddress));
    await settle(tester);
    expect(copied, ['Parkstraße 12, 50667 Köln']);
    expect(find.text('Adresse kopiert'), findsOneWidget);
  });

  testWidgets('an appointment of a subscription says where it comes from, on '
      'its page and in the form', (tester) async {
    final id = server.addEvent(
      'Spiel',
      '${_day(1)}T09:00',
      fields: {'external_source': 'ics', 'user_modified': 1},
    );
    final row = await held(tester, id);
    await pump(tester, row, form: true);
    final hint = '${l.eventIcsSource} ${l.eventIcsEdited}';
    expect(find.text(hint), findsOneWidget);

    await pump(
      tester,
      row,
      form: true,
      location: '/calendar/event/$id/edit?scope=single',
    );
    await tester.scrollUntilVisible(
      find.text(hint),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(hint), findsOneWidget);
  });

  testWidgets('an end without a time stays a day until it is given one', (
    tester,
  ) async {
    final id = server.addEvent('Messe', '${_day(1)}T09:00', end: _day(3));
    await pump(
      tester,
      await held(tester, id),
      form: true,
      location: '/calendar/event/$id/edit?scope=single',
    );
    await settle(tester);
    expect(find.text(l.eventEndWithoutTime), findsOneWidget);
    expect(find.text(l.eventEndBeforeStart), findsNothing);

    // Another day for the end is still a day without a time.
    final end = find.ancestor(
      of: find.text(l.eventEndWithoutTime),
      matching: find.byType(Wrap),
    );
    await tester.tap(
      find.descendant(of: end.first, matching: find.byType(TextButton)).first,
    );
    await settle(tester);
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(find.text(l.eventEndWithoutTime), findsOneWidget);

    await tester.tap(find.text('09:00'));
    await settle(tester);
    await tester.tap(find.text('OK'));
    await settle(tester);
    await tester.tap(find.text(l.eventEndWithoutTime));
    await settle(tester);
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(find.text(l.eventEndWithoutTime), findsNothing);
    expect(find.text('00:00'), findsOneWidget);
  });

  testWidgets('a room on the web is copied, but not handed to a maps app', (
    tester,
  ) async {
    final id = server.addEvent(
      'Besprechung',
      '${_day(1)}T09:00',
      fields: {'location': 'https://meet.example/a;b'},
    );
    final copied = copiedIn(tester);
    await pump(tester, await held(tester, id));

    expect(find.byIcon(Icons.open_in_new), findsNothing);
    await tester.tap(find.byTooltip(l.copyAddress));
    await settle(tester);
    expect(copied, ['https://meet.example/a;b']);
  });

  for (final version in ['2.104.0', '2.95.0']) {
    final takes = version == '2.104.0';
    testWidgets('v$version ${takes ? 'takes' : 'does not take'} OpenDocument '
        'as an attachment', (tester) async {
      server.version = version;
      final source = _Source(
        const SharedFile(path: '/x/plan.odt', name: 'plan.odt', size: 3),
      );
      final id = server.addEvent('Fest', '${_day(1)}T09:00');
      await pump(
        tester,
        await held(tester, id),
        documents: true,
        source: source,
      );
      await tester.tap(find.byTooltip(l.eventMoreActions));
      await settle(tester);
      await tester.tap(find.text(l.eventDuplicate));
      await settle(tester);
      await tester.scrollUntilVisible(
        find.text(l.eventAttachmentAdd),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text(l.eventAttachmentAdd));
      await settle(tester);
      await tester.tap(find.text(l.inventoryReceiptUploadFile));
      await settle(tester);
      await settle(tester);

      expect(
        source.types.contains('application/vnd.oasis.opendocument.text'),
        takes,
      );
      expect(source.types, contains('application/pdf'));
      expect(find.text('plan.odt'), takes ? findsOneWidget : findsNothing);
      expect(
        find.text(l.eventAttachmentWrongType),
        takes ? findsNothing : findsOneWidget,
      );
    });
  }

  testWidgets('comments on an appointment: read, written, and the thread of '
      'a series is one', (tester) async {
    final id = server.addEvent('Zahnarzt', '${_day(1)}T09:00');
    server.addEventComment(id, 'Karte mitnehmen', by: 2);
    await pump(tester, await held(tester, id));

    expect(comments(), findsOneWidget);
    expect(find.text('Karte mitnehmen'), findsOneWidget);
    await tester.enterText(
      find.descendant(of: comments(), matching: find.byType(TextField)),
      'Liegt im Flur',
    );
    await tester.pump();
    await tester.tap(find.byTooltip(l.taskCommentSubmit));
    await settle(tester);
    expect(server.bodies['POST /calendar/$id/comments'], {
      'comment': 'Liegt im Flur',
    });
    expect(find.text('Liegt im Flur'), findsOneWidget);
  });

  testWidgets('an older server has neither comments nor the thin band', (
    tester,
  ) async {
    server.version = '2.95.0';
    final id = server.addEvent('Zahnarzt', '${_day(1)}T09:00');
    await pump(tester, await held(tester, id));
    expect(find.text('Zahnarzt'), findsOneWidget);
    expect(comments(), findsNothing);
    expect(server.requests.where((r) => r.contains('comments')), isEmpty);

    // A copy works there too.
    await tester.tap(find.byTooltip(l.eventMoreActions));
    await settle(tester);
    await tester.tap(find.text(l.eventDuplicate));
    await settle(tester);
    expect(find.byKey(const ValueKey('event marker')), findsNothing);
    expect(find.widgetWithText(TextField, 'Zahnarzt'), findsOneWidget);
  });

  testWidgets('a copy is filed by saving, then its page opens', (tester) async {
    final id = server.addEvent(
      'Ferienwoche',
      _day(1),
      allDay: true,
      fields: {'is_marker': 1},
    );
    await pump(tester, await held(tester, id));
    expect(find.text(l.eventMarkerDetail), findsOneWidget);

    await tester.tap(find.byTooltip(l.eventMoreActions));
    await settle(tester);
    await tester.tap(find.text(l.eventDuplicate));
    await settle(tester);
    expect(server.requests.where((r) => r == 'POST /calendar'), isEmpty);
    await tester.enterText(
      find.widgetWithText(TextField, 'Ferienwoche'),
      'Ferien zwei',
    );
    await tester.tap(find.text(l.save));
    await settle(tester);
    expect(server.requests.where((r) => r == 'POST /calendar'), hasLength(1));
    expect((server.bodies['POST /calendar'] as Map)['is_marker'], isTrue);
    // The page of the original makes way for that of the copy.
    await settle(tester);
    expect(find.byType(EventScreen), findsOneWidget);
    expect(find.text('Ferien zwei'), findsOneWidget);
  });

  testWidgets('who may only read the calendar reads the comments and copies '
      'nothing', (tester) async {
    server.calendar = 'read';
    final id = server.addEvent('Zahnarzt', '${_day(1)}T09:00');
    server.addEventComment(id, 'Karte mitnehmen', by: 2);
    await pump(tester, await held(tester, id), right: 'read');
    expect(find.text('Karte mitnehmen'), findsOneWidget);
    expect(
      find.descendant(of: comments(), matching: find.byType(TextField)),
      findsNothing,
    );
    expect(find.byTooltip(l.eventMoreActions), findsNothing);
  });
}
