import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/calendar/event_draft.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/clock.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/reminders_controller.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_providers.dart';
import 'package:yuvomi_mobile/features/calendar/event_form_screen.dart';
import 'package:yuvomi_mobile/features/quick_add/quick_title.dart';
import 'package:yuvomi_mobile/features/tasks/task_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

String _day(int ahead) => dayOfClock(DateTime.now().add(Duration(days: ahead)));

const _taken = 'Felder vorausgefüllt – bitte vor dem Speichern prüfen.';

/// The title of a new appointment or task that says day and time.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;

  setUp(() {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
  });

  tearDown(() {
    householdFormats = const HouseholdFormats();
    return db.close();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// Opens [page] over a page that names where the form came from.
  Future<void> open(
    WidgetTester tester,
    Widget page, {
    String locale = 'de',
  }) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          // As in the app: session and zone are read before a form opens.
          builder: (context, state) => Consumer(
            builder: (context, ref, _) {
              ref
                ..watch(eventWriterProvider)
                ..watch(householdZoneProvider);
              return const Scaffold(body: Text('Davor'));
            },
          ),
        ),
        GoRoute(path: '/form', builder: (context, state) => page),
      ],
    );
    addTearDown(router.dispose);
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
                    id: 1,
                    username: 'ada',
                    displayName: 'Ada',
                    avatarColor: '#FF2D55',
                  ),
                  modules: {'tasks': 'write', 'calendar': 'write'},
                ),
              ),
            ),
          ),
          databaseProvider.overrideWithValue(db),
          apiClientProvider.overrideWithValue(api),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
          householdZoneProvider.overrideWith((ref) => Stream.value(null)),
          reminderStatusProvider.overrideWith(
            (ref) async => ReminderStatus.off,
          ),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          locale: Locale(locale),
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
    unawaited(router.push('/form'));
    await settle(tester);
  }

  final title = find.byType(TextField).first;
  String shown(WidgetTester tester) =>
      tester.widget<TextField>(title).controller!.text;
  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await settle(tester);
  }

  test('only what is typed proposes, not a title that was there', () {
    final title = TextEditingController(text: 'Steuer morgen');
    addTearDown(title.dispose);
    final quick = QuickTitle(
      title: title,
      read: (_) => (title: 'Steuer', date: '2026-12-17', time: null),
      fill: (_) {},
    );
    expect(quick.proposal, isNull);

    quick.typed();
    expect(quick.proposal?.title, 'Steuer');

    // Set from outside, as by a template.
    title.text = 'Müll morgen';
    expect(quick.proposal, isNull);
  });

  group('a task', () {
    Future<TaskRow> made() => db.select(db.tasks).getSingle();

    testWidgets('proposes what the title says and fills it in on a tap', (
      tester,
    ) async {
      await open(tester, const TaskScreen());
      expect(find.textContaining('„Steuer morgen 9 Uhr“'), findsOne);

      await tester.enterText(title, 'Steuer');
      await tester.pump();
      expect(find.text('Übernehmen'), findsNothing);

      await tester.enterText(title, 'Steuer morgen 9 Uhr');
      await tester.pump();
      expect(find.textContaining(RegExp(r'^Steuer · .* · 09:00$')), findsOne);
      // The start below has none either.
      expect(
        find.text('Kein Datum'),
        findsNWidgets(2),
        reason: 'only proposed',
      );

      await tap(tester, 'Übernehmen');
      expect(shown(tester), 'Steuer');
      expect(find.text(_taken), findsOne);
      expect(find.text('Kein Datum'), findsOne);

      await tap(tester, 'Speichern');
      final task = await made();
      expect(
        (task.title, task.dueDate, task.dueTime),
        ('Steuer', _day(1), '09:00'),
      );
    });

    testWidgets('saved without an answer it fills the fields first, and the '
        'same text typed again stays', (tester) async {
      await open(tester, const TaskScreen());
      await tester.enterText(title, 'Steuer morgen 9 Uhr');
      await tester.pump();
      await tap(tester, 'Speichern');
      expect(find.text(_taken), findsOne);
      expect(await db.select(db.tasks).get(), isEmpty);

      await tester.enterText(title, 'Steuer morgen 9 Uhr');
      await tester.pump();
      expect(find.text(_taken), findsNothing);
      await tap(tester, 'Speichern');
      expect((await made()).title, 'Steuer morgen 9 Uhr');
    });

    testWidgets('a day set by hand is not written over by saving', (
      tester,
    ) async {
      await open(tester, const TaskScreen());
      await tester.tap(find.text('Kein Datum').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.enterText(title, 'Steuer morgen');
      await tester.pump();
      expect(find.text('Übernehmen'), findsOne);
      await tap(tester, 'Speichern');
      final task = await made();
      expect((task.title, task.dueDate), ('Steuer morgen', _day(0)));
    });

    testWidgets('a time set by hand is not written over either', (
      tester,
    ) async {
      await open(tester, const TaskScreen());
      await tester.enterText(title, 'Steuer heute');
      await tester.pump();
      await tap(tester, 'Übernehmen');
      await tester.tap(find.text('Keine Uhrzeit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.enterText(title, 'Steuer 17 Uhr');
      await tester.pump();
      await tap(tester, 'Speichern');
      final task = await made();
      expect((task.title, task.dueTime), ('Steuer 17 Uhr', '09:00'));
    });

    testWidgets('a time alone leaves the day there is', (tester) async {
      await open(tester, const TaskScreen());
      await tester.enterText(title, 'Steuer 17 Uhr');
      await tester.pump();
      await tap(tester, 'Übernehmen');
      await tester.enterText(title, 'Steuer übermorgen');
      await tester.pump();
      await tap(tester, 'Übernehmen');
      await tester.enterText(title, 'Steuer 18 Uhr');
      await tester.pump();
      await tap(tester, 'Übernehmen');
      await tap(tester, 'Speichern');
      final task = await made();
      expect((task.dueDate, task.dueTime), (_day(2), '18:00'));
    });

    testWidgets('a day alone leaves the time there is', (tester) async {
      await open(tester, const TaskScreen());
      await tester.enterText(title, 'Steuer 17 Uhr');
      await tester.pump();
      await tap(tester, 'Übernehmen');
      await tester.enterText(title, 'Steuer übermorgen');
      await tester.pump();
      await tap(tester, 'Übernehmen');
      await tap(tester, 'Speichern');
      final task = await made();
      expect((task.dueDate, task.dueTime), (_day(2), '17:00'));
    });

    testWidgets('one there already has neither example nor proposal', (
      tester,
    ) async {
      final id = await db
          .into(db.tasks)
          .insert(TasksCompanion.insert(title: 'Steuer'));
      await open(tester, TaskScreen(taskId: id));
      expect(title, findsOne);
      expect(find.byType(QuickTitleLine), findsNothing);
    });

    testWidgets('only a time: today', (tester) async {
      await open(tester, const TaskScreen());
      await tester.enterText(title, 'Steuer 17 Uhr');
      await tester.pump();
      await tap(tester, 'Übernehmen');
      await tap(tester, 'Speichern');
      expect((await made()).dueDate, _day(0));
    });

    testWidgets('a title of nothing else proposes nothing', (tester) async {
      await open(tester, const TaskScreen());
      await tester.enterText(title, 'morgen 9 Uhr');
      await tester.pump();
      expect(find.text('Übernehmen'), findsNothing);
      await tap(tester, 'Speichern');
      expect((await made()).title, 'morgen 9 Uhr');
    });

    testWidgets('in English, "5/6" as the household writes dates', (
      tester,
    ) async {
      await open(tester, const TaskScreen(), locale: 'en');
      await tester.enterText(title, 'Party 5/6');
      await tester.pump();
      await tap(tester, 'Apply');
      await tap(tester, 'Save');
      expect((await made()).dueDate, endsWith('-06-05'));
    });

    testWidgets('and the other way round', (tester) async {
      await db.writeMeta(dateFormatKey, 'mdy');
      await loadHouseholdFormats(db);
      await open(tester, const TaskScreen(), locale: 'en');
      await tester.enterText(title, 'Party 5/6');
      await tester.pump();
      await tap(tester, 'Apply');
      await tap(tester, 'Save');
      expect((await made()).dueDate, endsWith('-05-06'));
    });
  });

  group('an appointment', () {
    Map<String, dynamic>? sent() => server.bodies['POST /calendar'];

    testWidgets('fills day and time, the end an hour later', (tester) async {
      await open(tester, EventFormScreen(day: _day(0)));
      expect(find.textContaining('„Zahnarzt Dienstag 16 Uhr“'), findsOne);
      await tester.enterText(title, 'Zahnarzt morgen 16 Uhr');
      await tester.pump();
      await tap(tester, 'Speichern');
      expect(sent(), isNull, reason: 'shown first');
      expect(shown(tester), 'Zahnarzt');
      await tap(tester, 'Speichern');
      expect(sent()!['title'], 'Zahnarzt');
      expect('${sent()!['start_datetime']}', startsWith('${_day(1)}T16:00'));
      expect('${sent()!['end_datetime']}', startsWith('${_day(1)}T17:00'));
    });

    testWidgets('reads a date as the household writes it', (tester) async {
      await db.writeMeta(dateFormatKey, 'dmy');
      await loadHouseholdFormats(db);
      await open(tester, EventFormScreen(day: _day(0)), locale: 'en');
      await tester.enterText(title, 'Party 5/6');
      await tester.pump();
      await tap(tester, 'Apply');
      await tap(tester, 'Save');
      expect('${sent()!['start_datetime']}', contains('-06-05'));
    });

    testWidgets('what was set by hand stays', (tester) async {
      await open(tester, EventFormScreen(day: _day(0)));
      await tester.tap(find.text('Ganztägig'));
      await tester.pump();
      await tester.enterText(title, 'Zahnarzt morgen');
      await tester.pump();
      await tap(tester, 'Speichern');
      expect(sent()!['title'], 'Zahnarzt morgen');
      expect('${sent()!['start_datetime']}', startsWith(_day(0)));
    });

    testWidgets('one there already is saved as its title says', (tester) async {
      final id = server.addEvent('Zahnarzt', '${_day(1)}T09:00');
      await tester.runAsync(() async {
        final engine = SyncEngine(db: db, queue: OutboxQueue(db), api: api)
          ..readableModules = const {'calendar'};
        await engine.run(fresh: true);
      });
      await open(tester, EventFormScreen(eventId: id));
      expect(find.byType(QuickTitleLine), findsNothing);
      await tester.enterText(title, 'Zahnarzt Montag');
      await tester.pump();
      expect(find.text('Übernehmen'), findsNothing);
      await tap(tester, 'Speichern');
      expect(
        server.events.singleWhere((e) => e['id'] == id)['title'],
        'Zahnarzt Montag',
      );
    });

    test('a time makes whole days times again, a day keeps the time', () {
      final whole = EventDraft(
        title: 'x',
        allDay: true,
        start: DateTime.utc(2027, 1, 4),
      );
      final timed = withQuickTitle(whole, (
        title: 'Kino',
        date: '2027-01-08',
        time: '20:15',
      ));
      expect(
        (timed.title, timed.allDay, timed.start, timed.end),
        (
          'Kino',
          false,
          DateTime.utc(2027, 1, 8, 20, 15),
          DateTime.utc(2027, 1, 8, 21, 15),
        ),
      );
      final moved = withQuickTitle(timed, (
        title: 'Kino',
        date: '2027-01-09',
        time: null,
      ));
      expect(moved.start, DateTime.utc(2027, 1, 9, 20, 15));
      expect(moved.end, DateTime.utc(2027, 1, 9, 21, 15));
      final day = withQuickTitle(whole, (
        title: 'Kino',
        date: '2027-01-09',
        time: null,
      ));
      expect((day.allDay, day.start), (true, DateTime.utc(2027, 1, 9)));
    });
  });
}
