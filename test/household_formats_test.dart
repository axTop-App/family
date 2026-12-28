import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/format_settings.dart';
import 'package:yuvomi_mobile/core/account/own_account.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/clock.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/area_reminder_settings.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/today/day_notes.dart';
import 'package:yuvomi_mobile/core/widgets/common.dart';
import 'package:yuvomi_mobile/features/admin/admin_screen.dart';
import 'package:yuvomi_mobile/features/more/own_settings_screen.dart';
import 'package:yuvomi_mobile/features/today/today_screen.dart';
import 'package:yuvomi_mobile/features/waste/waste_reminder_sheet.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import 'support/fake_jobs.dart';
import 'support/fake_notifier.dart';
import 'support/fake_server.dart';
import 'support/memory_session_store.dart';

/// How the household writes dates and times, as the web app keeps it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const twelve = HouseholdFormats(time: '12h');
  final afternoon = DateTime(2026, 12, 11, 15, 30);

  setUpAll(initializeDateFormatting);
  tearDown(() => householdFormats = const HouseholdFormats());

  group('the week', () {
    // Thursday, 10 December 2026.
    final thursday = DateTime(2026, 12, 10);

    test('begins with the household\'s first day', () {
      expect(const HouseholdFormats().weekOf(thursday), DateTime(2026, 12, 7));
      expect(
        const HouseholdFormats(weekStart: 'sunday').weekOf(thursday),
        DateTime(2026, 12, 6),
      );
      expect(
        const HouseholdFormats(weekStart: 'saturday').weekOf(thursday),
        DateTime(2026, 12, 5),
      );
      // A first day is its own week's first day.
      expect(
        const HouseholdFormats(weekStart: 'saturday')
            .weekOf(DateTime(2026, 12, 5)),
        DateTime(2026, 12, 5),
      );
      // What the server does not know counts as Monday.
      expect(
        const HouseholdFormats(weekStart: 'tuesday').firstWeekday,
        DateTime.monday,
      );
    });

    test('names its days in order', () {
      expect(const HouseholdFormats().weekdays, [1, 2, 3, 4, 5, 6, 7]);
      expect(const HouseholdFormats(weekStart: 'sunday').weekdays, [
        7,
        1,
        2,
        3,
        4,
        5,
        6,
      ]);
      expect(const HouseholdFormats(weekStart: 'saturday').weekdays, [
        6,
        7,
        1,
        2,
        3,
        4,
        5,
      ]);
    });

    Future<int> firstIndex(
      WidgetTester tester,
      String locale,
      String weekStart,
    ) async {
      late int index;
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: [
            AppLocalizations.delegate,
            HouseholdMaterialLocalizations(weekStart: weekStart),
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              index = MaterialLocalizations.of(context).firstDayOfWeekIndex;
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pump();
      return index;
    }

    testWidgets('date pickers and the month begin with it, in German and '
        'in English, and follow a change', (tester) async {
      expect(await firstIndex(tester, 'de', 'monday'), 1);
      expect(await firstIndex(tester, 'de', 'sunday'), 0);
      expect(await firstIndex(tester, 'en', 'monday'), 1);
      expect(await firstIndex(tester, 'en', 'saturday'), 6);
    });
  });

  group('writing', () {
    test('times of day in 24 hours as the language writes them', () {
      expect(clockText(afternoon, 'de'), '15:30');
      expect(clockText(afternoon, 'en'), '15:30');
      expect(clockText(DateTime(2026, 1, 1, 8, 5), 'de'), '08:05');
    });

    test('times of day in 12 hours as the web app writes them', () {
      expect(clockText(afternoon, 'de', twelve), '3:30 PM');
      expect(clockText(DateTime(2026, 1, 1, 0, 5), 'de', twelve), '12:05 AM');
      expect(clockText(DateTime(2026, 1, 1, 12), 'de', twelve), '12:00 PM');
      expect(clockText(DateTime(2026, 1, 1, 9, 7), 'en', twelve), '9:07 AM');
    });

    test('times the server writes, and what is no time', () {
      expect(clockOfText('15:30', 'de', twelve), '3:30 PM');
      expect(clockOfText('07:00:00', 'de', twelve), '7:00 AM');
      expect(clockOfText('7:00', 'de'), '07:00');
      expect(clockOfText('25:00', 'de', twelve), '25:00');
      expect(clockOfText('morgens', 'de', twelve), 'morgens');
    });

    test('dates in digits in every way the server knows', () {
      final day = DateTime(2026, 3, 7);
      String date(String format) =>
          numericDate(day, HouseholdFormats(date: format));
      String dayMonth(String format) =>
          numericDayMonth(day, HouseholdFormats(date: format));

      expect(date('dmy'), '07.03.2026');
      expect(date('dmy_dot'), '07.03.2026');
      expect(date('mdy'), '03/07/2026');
      expect(date('mdy_dot'), '03.07.2026');
      expect(date('dmy_slash'), '07/03/2026');
      expect(date('dmy_dash'), '07-03-2026');
      expect(date('ymd'), '2026-03-07');
      expect(date('ymd_dot'), '2026.03.07');
      expect(date('ymd_slash'), '2026/03/07');
      // An unknown one is written as the web app writes it.
      expect(date('later'), '03/07/2026');

      expect(dayMonth('dmy'), '07.03.');
      expect(dayMonth('mdy'), '03/07');
      expect(dayMonth('dmy_dash'), '07-03');
      expect(dayMonth('ymd'), '03-07');
      expect(dayMonth('ymd_slash'), '03/07');
    });

    test('the app writes in the household way the last read', () {
      householdFormats = const HouseholdFormats(date: 'ymd', time: '12h');
      final l = lookupAppLocalizations(const Locale('de'));

      expect(adminOpenUntil(l, afternoon), contains('3:30 PM'));
      expect(
        shiftTimes(
          l,
          const Shift(
            day: '2026-12-11',
            name: 'Nacht',
            start: '22:00',
            end: '06:00',
            crossesMidnight: true,
          ),
        ),
        allOf(contains('10:00 PM'), contains('6:00 AM')),
      );
      expect(
        wasteReminderText(
          l,
          const WasteReminderSetting(
            typeId: 1,
            name: 'Papier',
            enabled: true,
            offsetDays: 1,
            time: '18:00',
          ),
        ),
        contains('6:00 PM'),
      );
      expect(numericDate(DateTime(2026, 12, 11)), '2026-12-11');
    });
  });

  group('with the server', () {
    late FakeServer server;
    late AppDatabase db;
    late MemorySessionStore store;

    setUp(() {
      server = FakeServer();
      db = AppDatabase(NativeDatabase.memory());
      store = MemorySessionStore(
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
            modules: {'tasks': 'write'},
          ),
        ),
      );
    });

    tearDown(() => db.close());

    List<Override> overrides() => [
      sessionStoreProvider.overrideWithValue(store),
      databaseProvider.overrideWithValue(db),
      httpClientFactoryProvider.overrideWithValue(() => server.client),
      reminderNotifierProvider.overrideWithValue(FakeNotifier()),
      backgroundJobsProvider.overrideWithValue(FakeJobs()),
    ];

    test('the sync keeps what the household chose', () async {
      server
        ..dateFormat = 'ymd_slash'
        ..timeFormat = '12h'
        ..weekStart = 'sunday';
      final engine = SyncEngine(
        db: db,
        queue: OutboxQueue(db),
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
      )..readableModules = const {'tasks'};

      await engine.run();

      expect(
        await loadHouseholdFormats(db),
        const HouseholdFormats(
          date: 'ymd_slash',
          time: '12h',
          weekStart: 'sunday',
        ),
      );
      expect(householdFormats.twelveHours, isTrue);
      expect(householdFormats.firstWeekday, DateTime.sunday);
    });

    test('the sync keeps the region of the household, and numbers follow '
        'it; without one they follow what the values say', () async {
      addTearDown(() => householdFormats = const HouseholdFormats());
      server
        ..householdRegion = 'de-CH'
        ..currency = 'CHF';
      final engine = SyncEngine(
        db: db,
        queue: OutboxQueue(db),
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
      )..readableModules = const {'tasks'};

      await engine.run();

      expect(await db.readMeta(householdRegionKey), 'de-CH');
      expect((await loadHouseholdFormats(db)).numberLocale, 'de_CH');
      expect(numberLocale('en'), 'de_CH');

      // The region is taken away again, and nothing matches the values.
      server
        ..householdRegion = null
        ..dateFormat = 'mdy';
      await engine.run(fresh: true);

      expect(await db.readMeta(householdRegionKey), '');
      expect((await loadHouseholdFormats(db)).numberLocale, isNull);
      expect(numberLocale('en'), 'en');

      // Germany's values without a kept region: the first that sets them.
      server
        ..currency = 'EUR'
        ..dateFormat = 'dmy';
      await engine.run(fresh: true);

      expect((await loadHouseholdFormats(db)).numberLocale, 'de');
    });

    test('saves the first day of the week for the household', () async {
      final c = ProviderContainer(overrides: overrides());
      addTearDown(c.dispose);
      await c.read(authProvider.future);

      await c.read(formatSettingsProvider).save(weekStart: 'saturday');

      expect(server.bodies['PUT /preferences'], {'week_start': 'saturday'});
      expect(server.weekStart, 'saturday');
      expect(await db.readMeta(weekStartKey), 'saturday');
    });

    test('saves a format for the household and keeps it', () async {
      final c = ProviderContainer(overrides: overrides());
      addTearDown(c.dispose);
      await c.read(authProvider.future);

      await c.read(formatSettingsProvider).save(time: '12h');

      expect(server.bodies['PUT /preferences'], {'time_format': '12h'});
      expect(server.timeFormat, '12h');
      expect(await db.readMeta(timeFormatKey), '12h');
      expect(await db.readMeta(dateFormatKey), 'dmy');
    });

    test('without a connection nothing changes', () async {
      final c = ProviderContainer(overrides: overrides());
      addTearDown(c.dispose);
      await c.read(authProvider.future);
      server.offline = true;

      await expectLater(
        c.read(formatSettingsProvider).save(date: 'ymd'),
        throwsA(
          isA<AccountException>().having(
            (e) => e.failure,
            'failure',
            AccountFailure.offline,
          ),
        ),
      );
      expect(await db.readMeta(dateFormatKey), isNull);
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pumpAndSettle();
    }

    Future<void> showApp(WidgetTester tester, Widget home) async {
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(),
          child: Consumer(
            builder: (context, ref, _) {
              final formats =
                  ref.watch(householdFormatsProvider).value ?? householdFormats;
              return MaterialApp(
                locale: const Locale('de'),
                localizationsDelegates: const [
                  AppLocalizations.delegate,
                  ...GlobalMaterialLocalizations.delegates,
                ],
                supportedLocales: AppLocalizations.supportedLocales,
                builder: (context, child) =>
                    withHouseholdFormats(context, formats, child),
                home: home,
              );
            },
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        // The database lets go of what the page watched on the next turn.
        await tester.pump(const Duration(seconds: 1));
      });
      await settle(tester);
    }

    testWidgets('a page writes anew when the household changes its way', (
      tester,
    ) async {
      await showApp(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                Text(clockText(afternoon, context.l10n.localeName)),
                Text(numericDate(afternoon)),
                Text(
                  '${MediaQuery.alwaysUse24HourFormatOf(context)}',
                  key: const Key('24'),
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.text('15:30'), findsOneWidget);
      expect(find.text('11.12.2026'), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('24'))).data, 'true');

      await db.writeMeta(timeFormatKey, '12h');
      await db.writeMeta(dateFormatKey, 'mdy');
      await settle(tester);

      expect(find.text('3:30 PM'), findsOneWidget);
      expect(find.text('12/11/2026'), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('24'))).data, 'false');
    });

    testWidgets('the time picker follows the household also in German', (
      tester,
    ) async {
      String? shown;
      Future<void> pumpWith(bool twentyFour) => tester.pumpWidget(
        MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            HouseholdMaterialLocalizations(),
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => withHouseholdFormats(
            context,
            HouseholdFormats(time: twentyFour ? '24h' : '12h'),
            child,
          ),
          home: Builder(
            builder: (context) {
              shown = const TimeOfDay(hour: 15, minute: 30).format(context);
              return Text(MaterialLocalizations.of(context).cancelButtonLabel);
            },
          ),
        ),
      );

      await pumpWith(false);
      expect(shown, '3:30 PM');
      // Everything else stays German.
      expect(
        find
            .byType(Text)
            .evaluate()
            .map((e) => (e.widget as Text).data)
            .toList(),
        ['Abbrechen'],
      );
      await pumpWith(true);
      expect(shown, '15:30');
    });

    testWidgets('the page offers both formats and saves at once', (
      tester,
    ) async {
      await showApp(tester, const OwnSettingsScreen());

      expect(find.text('Datum und Uhrzeit'), findsOneWidget);
      expect(find.text('24 Stunden (15:30)'), findsOneWidget);
      expect(find.text('AM/PM (3:30 PM)'), findsOneWidget);

      await tester.tap(find.text('AM/PM (3:30 PM)'));
      await settle(tester);
      expect(server.timeFormat, '12h');
      expect(
        tester
            .widget<SegmentedButton<String>>(
              find.byType(SegmentedButton<String>).first,
            )
            .selected,
        {'12h'},
      );

      tester
          .widget<DropdownMenu<String>>(find.byType(DropdownMenu<String>))
          .onSelected!('ymd');
      await settle(tester);
      expect(server.dateFormat, 'ymd');
      expect(await db.readMeta(dateFormatKey), 'ymd');
      expect(find.textContaining('(YYYY-MM-DD)'), findsWidgets);
    });

    testWidgets('the page offers the first day of the week and saves it '
        'at once', (tester) async {
      await showApp(tester, const OwnSettingsScreen());
      SegmentedButton<String> week() => tester.widget<SegmentedButton<String>>(
        find.byType(SegmentedButton<String>).last,
      );

      expect(find.text('Wochenstart'), findsOneWidget);
      expect(week().selected, {'monday'});
      for (final day in ['Montag', 'Sonntag', 'Samstag']) {
        expect(find.text(day), findsOneWidget);
      }

      await tester.ensureVisible(find.text('Sonntag'));
      await tester.tap(find.text('Sonntag'));
      await settle(tester);
      expect(server.weekStart, 'sunday');
      expect(await db.readMeta(weekStartKey), 'sunday');
      expect(week().selected, {'sunday'});
    });

    testWidgets('without a connection the format stays and says why', (
      tester,
    ) async {
      await showApp(tester, const OwnSettingsScreen());
      server.offline = true;

      await tester.tap(find.text('AM/PM (3:30 PM)'));
      await settle(tester);

      expect(server.timeFormat, '24h');
      expect(
        tester
            .widget<SegmentedButton<String>>(
              find.byType(SegmentedButton<String>).first,
            )
            .selected,
        {'24h'},
      );
      expect(
        find.text('Das geht nur mit Verbindung zum Server.'),
        findsOneWidget,
      );
    });
  });
}
