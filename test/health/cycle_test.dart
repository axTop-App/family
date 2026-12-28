import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/health/cycle.dart';
import 'package:yuvomi_mobile/core/health/cycle_forecast.dart';
import 'package:yuvomi_mobile/core/health/cycle_trends.dart';
import 'package:yuvomi_mobile/core/documents/document_source.dart';
import 'package:yuvomi_mobile/core/documents/folder_upload.dart' show TreeFile;
import 'package:yuvomi_mobile/core/health/health_failure.dart';
import 'package:yuvomi_mobile/core/share/file_out.dart';
import 'package:yuvomi_mobile/core/share/page_out.dart';
import 'package:yuvomi_mobile/core/share/shared_content.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/documents/documents_providers.dart';
import 'package:yuvomi_mobile/features/health/cycle_day_form.dart';
import 'package:yuvomi_mobile/features/health/cycle_hero.dart';
import 'package:yuvomi_mobile/features/health/cycle_import_screen.dart';
import 'package:yuvomi_mobile/features/health/cycle_pane.dart';
import 'package:yuvomi_mobile/features/health/cycle_period_form.dart';
import 'package:yuvomi_mobile/features/health/cycle_settings_form.dart';
import 'package:yuvomi_mobile/features/health/cycle_trends_view.dart';
import 'package:yuvomi_mobile/features/health/health_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

Session _session(FakeServer server, String access) => Session(
  server: Uri.parse('https://yuvomi.test'),
  credential: server.credential,
  account: Account(
    user: const SessionUser(
      id: 2,
      username: 'ben',
      displayName: 'Ben',
      avatarColor: '#34C759',
    ),
    modules: {'health': access},
  ),
);

CyclePeriod _period(int id, String start, [String? end]) =>
    CyclePeriod(id: id, userId: 2, start: start, end: end);

Map<String, dynamic> _periodRow(
  int id,
  String start,
  String? end, {
  int user = 2,
  String visibility = 'private',
  String? note,
}) => {
  'id': id,
  'user_id': user,
  'start_date': start,
  'end_date': end,
  'note': note,
  'visibility': visibility,
};

Map<String, dynamic> _dayRow(
  int id,
  String date, {
  int user = 2,
  String? flow,
  List<Map<String, dynamic>> symptoms = const [],
  List<String> feelings = const [],
  String visibility = 'private',
  double? temp,
  String? mucus,
  String? lh,
  String? intimacy,
}) => {
  'id': id,
  'user_id': user,
  'log_date': date,
  'flow': flow,
  'note': null,
  'visibility': visibility,
  'symptoms': symptoms,
  'feelings': feelings,
  'basal_temp': temp,
  'basal_temp_unit': temp == null ? null : 'c',
  'cervix_mucus': mucus,
  'lh_test': lh,
  'pregnancy_test': null,
  'intimacy': intimacy,
};

/// Five cycles of 28 days from 4 August: cramps and heavy bleeding at the
/// start, tiredness on day 20, headache two days before the next period,
/// temperatures in December.
({List<Map<String, dynamic>> periods, List<Map<String, dynamic>> days})
_pattern() {
  const starts = [
    '2026-08-04',
    '2026-09-01',
    '2026-09-29',
    '2026-10-27',
    '2026-11-24',
  ];
  String add(String key, int n) =>
      cycleKey(cycleDay(key)!.add(Duration(days: n)));
  final days = <String, Map<String, dynamic>>{};
  Map<String, dynamic> at(String date) => days[date] ??= _dayRow(
    100 + days.length,
    date,
    symptoms: [],
    feelings: [],
  );
  for (final start in starts) {
    for (final (i, flow, n) in [
      (0, 'heavy', 3),
      (1, 'medium', 2),
      (2, 'light', null),
    ]) {
      final day = at(add(start, i))..['flow'] = flow;
      if (n != null) {
        (day['symptoms'] as List).add({'key': 'cramps', 'intensity': n});
      }
    }
    final tired = add(start, 19);
    if (tired.compareTo('2026-12-12') <= 0) {
      (at(tired)['symptoms'] as List).add({'key': 'fatigue', 'intensity': 1});
      (at(tired)['feelings'] as List).add('good');
    }
  }
  for (final next in starts.skip(1)) {
    final day = at(add(next, -2));
    (day['symptoms'] as List).add({'key': 'headache', 'intensity': 2});
    (day['feelings'] as List).add('irritable');
  }
  const temps = [36.3, 36.25, 36.35, 36.3, 36.2, 36.3, 36.3, 36.4, 36.6];
  for (var i = 0; i < temps.length; i++) {
    at(add('2026-12-01', i))
      ..['basal_temp'] = temps[i]
      ..['basal_temp_unit'] = 'c';
  }
  return (
    periods: [
      for (var i = 0; i < starts.length; i++)
        _periodRow(10 + i, starts[i], add(starts[i], 4)),
    ],
    days: [
      for (final day in days.values)
        {
          ...day,
          'symptoms': [...day['symptoms'] as List],
          'feelings': [...day['feelings'] as List],
        },
    ],
  );
}

/// The household's today in these tests.
final _today = DateTime(2026, 12, 13);

class _Out implements FileOut {
  final shared = <String>[];

  @override
  Future<OutOutcome> shareFile(
    String fileName,
    List<int> bytes,
    String mime,
  ) async {
    shared.add(fileName);
    return OutOutcome.done;
  }
}

class _Source implements DocumentSource {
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

/// The cycle in the health area, as the web app's tab "Zyklus" has it,
/// without the forecast.
void main() {
  setUpAll(() => initializeDateFormatting('de'));

  group('cycle', () {
    test('the usual length of a period: the setting, else the mean of '
        'the last six finished ones from three on, else five days', () {
      final two = [
        _period(1, '2026-10-01', '2026-10-04'),
        _period(2, '2026-11-01', '2026-11-04'),
      ];
      int avg(List<CyclePeriod> periods, [int? setting]) => cycleStats(
        periods,
        CycleSettings(periodLength: setting),
        '2026-12-31',
      ).avgPeriod;
      expect(avg(two), 5);
      expect(avg(two, 7), 7);
      expect(avg(two, 40), 15);
      final three = [
        ...two,
        _period(3, '2026-12-01', '2026-12-07'),
        _period(4, '2026-12-20'),
      ];
      // 4, 4 and 7 days.
      expect(avg(three), 5);
      expect(avg([...three, _period(5, '2026-09-01', '2026-09-07')]), 6);
      // A finished one over fifteen days does not count.
      expect(avg([...two, _period(6, '2026-08-01', '2026-08-30')]), 5);
    });

    test('a running period covers its usual length; the open one is the '
        'latest without an end that has begun', () {
      final open = _period(3, '2026-12-10');
      expect(cyclePeriodRange(open, 5), ('2026-12-10', '2026-12-14'));
      expect(cycleInPeriod('2026-12-14', [open], 5), isTrue);
      expect(cycleInPeriod('2026-12-15', [open], 5), isFalse);
      final periods = [
        _period(1, '2026-11-20', '2026-11-24'),
        _period(2, '2026-11-01'),
        open,
        _period(4, '2026-12-20'),
      ];
      expect(cycleOpenPeriod(periods, '2026-12-13')?.id, 3);
      expect(cycleOpenPeriod(periods, '2026-12-05')?.id, 2);
      expect(cycleOpenPeriod([periods.first], '2026-12-13'), isNull);
    });

    test('overlaps: an open period runs on, the period itself does not '
        'count', () {
      final periods = [
        _period(1, '2026-11-20', '2026-11-24'),
        _period(3, '2026-12-10'),
      ];
      expect(cycleOverlaps('2026-11-24', '2026-11-26', periods), isTrue);
      expect(cycleOverlaps('2026-11-25', '2026-12-09', periods), isFalse);
      expect(cycleOverlaps('2027-03-01', null, periods), isTrue);
      expect(cycleOverlaps('2026-11-25', null, periods), isTrue);
      expect(cycleOverlaps('2026-12-10', null, periods, except: 3), isFalse);
    });

    test('the history: days, cycle to the next and the strongest '
        'bleeding', () {
      final periods = [
        _period(1, '2026-11-20', '2026-11-24'),
        _period(2, '2026-10-23', '2026-10-27'),
        _period(3, '2026-12-10'),
      ];
      expect(periods.first.length, 5);
      expect(periods.last.length, isNull);
      expect(cycleLengthAfter(periods[1], periods), 28);
      expect(cycleLengthAfter(periods[0], periods), 20);
      expect(cycleLengthAfter(periods[2], periods), isNull);
      final days = [
        CycleDay.of(_dayRow(1, '2026-12-11', flow: 'medium'))!,
        CycleDay.of(_dayRow(2, '2026-12-12', flow: 'light'))!,
        CycleDay.of(_dayRow(3, '2026-12-20', flow: 'heavy'))!,
      ];
      expect(cycleHeaviestFlow(periods[2], days, 5), 'medium');
      expect(cycleHeaviestFlow(periods[0], days, 5), isNull);
    });

    test('the month starts on a Monday and shows six weeks', () {
      final days = cycleMonthDays(DateTime(2026, 12, 13));
      expect(days, hasLength(42));
      expect(days.first, '2026-11-30');
      expect(days.last, '2027-01-10');
      expect(cycleMonthDays(DateTime(2027, 3)).first, '2027-03-01');
      expect(cycleMonthDays(DateTime(2027, 4)).first, '2027-03-29');
    });

    test('a day is read as the server gives it and sent whole', () {
      final day = CycleDay.of(
        _dayRow(
          1,
          '2026-12-11',
          flow: 'medium',
          symptoms: [
            {'key': 'cramps', 'intensity': 2},
            {'key': 'fatigue', 'intensity': null},
          ],
          feelings: ['sensitive', 'good'],
          temp: 36.6,
          mucus: 'creamy',
          intimacy: 'protected',
        ),
      )!;
      expect(day.symptoms, {'cramps': 2, 'fatigue': null});
      expect(day.feelings, ['sensitive', 'good']);
      expect(day.basalTempUnit, 'c');
      expect(day.hasEntry, isTrue);
      expect(
        CycleDay.of(_dayRow(2, '2026-12-12', intimacy: 'solo'))!.hasEntry,
        isFalse,
      );
      final body = const CycleDayDraft(
        date: '2026-12-13',
        flow: 'heavy',
        symptoms: {'cramps': 3},
        feelings: ['great'],
        note: '  ',
        basalTemp: null,
        basalTempUnit: 'f',
      ).body();
      expect(body.keys.toSet(), {
        'log_date',
        'flow',
        'note',
        'visibility',
        'symptoms',
        'basal_temp',
        'basal_temp_unit',
        'cervix_mucus',
        'lh_test',
        'pregnancy_test',
        'intimacy',
        'feelings',
      });
      expect(body['note'], isNull);
      expect(body['basal_temp_unit'], isNull);
      expect(body['symptoms'], [
        {'key': 'cramps', 'intensity': 3},
      ]);
    });
  });

  group('cycle pane', () {
    late FakeServer server;
    late AppDatabase db;
    late _Source source;
    late _Out out;

    setUp(() {
      source = _Source();
      out = _Out();
      server = FakeServer()..userId = 2;
      server.cyclePeriods.addAll([
        _periodRow(
          1,
          '2026-11-20',
          '2026-11-24',
          visibility: 'family',
          note: 'normal',
        ),
        _periodRow(2, '2026-10-23', '2026-10-27'),
        _periodRow(3, '2026-12-10', null),
        _periodRow(
          4,
          '2026-12-01',
          '2026-12-05',
          user: 1,
          visibility: 'family',
        ),
        _periodRow(5, '2026-11-01', '2026-11-04', user: 1),
      ]);
      server.cycleDays.addAll([
        _dayRow(
          1,
          '2026-12-11',
          flow: 'medium',
          symptoms: [
            {'key': 'cramps', 'intensity': 2},
          ],
          feelings: ['sensitive'],
          temp: 36.6,
          mucus: 'creamy',
          intimacy: 'protected',
        ),
        _dayRow(2, '2026-12-12', flow: 'light'),
        _dayRow(
          3,
          '2026-12-02',
          user: 1,
          flow: 'heavy',
          visibility: 'family',
          intimacy: 'solo',
        ),
      ]);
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
      Widget? body,
    }) async {
      tester.view
        ..physicalSize = const Size(800, 4000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              body:
                  body ??
                  ListView(
                    children: [
                      CyclePane(
                        userId: 2,
                        access: access,
                        today: _today,
                        names: const {1: 'Ada', 2: 'Ben'},
                      ),
                    ],
                  ),
            ),
          ),
          GoRoute(
            path: '/more/health/cycle/period',
            builder: (context, state) =>
                CyclePeriodForm(args: state.extra! as CyclePeriodArgs),
          ),
          GoRoute(
            path: '/more/health/cycle/day',
            builder: (context, state) =>
                CycleDayForm(args: state.extra! as CycleDayArgs),
          ),
          GoRoute(
            path: '/more/health/cycle/import',
            builder: (context, state) => const CycleImportScreen(),
          ),
          GoRoute(
            path: '/more/settings/feeds',
            builder: (context, state) => Scaffold(
              body: Text('Feeds ${state.uri.queryParameters['section']}'),
            ),
          ),
          GoRoute(
            path: '/more/health/cycle/settings',
            builder: (context, state) =>
                CycleSettingsForm(args: state.extra! as CycleSettingsArgs),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(_session(server, access)),
            ),
            databaseProvider.overrideWithValue(db),
            httpClientFactoryProvider.overrideWithValue(() => server.client),
            reminderNotifierProvider.overrideWithValue(FakeNotifier()),
            backgroundJobsProvider.overrideWithValue(FakeJobs()),
            documentSourceProvider.overrideWithValue(source),
            fileOutProvider.overrideWithValue(out),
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

    String labelOf(WidgetTester tester, String day) =>
        tester.getSemantics(find.byKey(ValueKey('cycle day $day'))).label;

    Map<String, dynamic> lastBody(String start) => jsonDecode(
      server.cycleBodies
          .lastWhere((b) => b.startsWith(start))
          .split(' ')
          .skip(2)
          .join(' '),
    ) as Map<String, dynamic>;

    testWidgets('the month, the periods with their days and the history', (
      tester,
    ) async {
      await show(tester);
      expect(find.byKey(const ValueKey('cycle today')), findsOneWidget);
      expect(find.byKey(const ValueKey('cycle end')), findsOneWidget);
      expect(find.byKey(const ValueKey('cycle start')), findsNothing);
      expect(find.text('Dezember 2026'), findsOneWidget);
      // The running period covers five days from the 10th.
      expect(labelOf(tester, '2026-12-10'), contains('Periode'));
      expect(labelOf(tester, '2026-12-14'), contains('Periode'));
      expect(labelOf(tester, '2026-12-15'), isNot(contains('Periode')));
      expect(labelOf(tester, '2026-12-11'), contains('Mittel'));
      expect(labelOf(tester, '2026-12-11'), contains('Eintrag'));
      expect(labelOf(tester, '2026-12-11'), contains('Intimität'));
      expect(labelOf(tester, '2026-12-13'), contains('Heute'));
      expect(find.byKey(const ValueKey('cycle legend')), findsOneWidget);
      expect(find.text('laufend · Max. Mittel'), findsOneWidget);
      expect(find.text('5 Tage · Zyklus 20 Tage\nnormal'), findsOneWidget);
      expect(find.text('5 Tage · Zyklus 28 Tage'), findsOneWidget);
      expect(find.text('20.11. – 24.11.'), findsOneWidget);
      // The forecast: three periods, the newest from the 10th.
      final hero = find.byKey(const ValueKey('cycle hero'));
      String? inHero(String key) =>
          tester.widget<Text>(find.byKey(ValueKey(key))).data;
      expect(inHero('cycle ring day'), 'Tag 4');
      expect(inHero('cycle ring phase'), 'Menstruation');
      expect(inHero('cycle ring next'), 'Nächste Periode: in 25 Tagen');
      for (final text in [
        '19.12. – 24.12.',
        'Eisprung: 24.12.',
        '8 Tage',
        'Unregelmäßig',
        '28 Tage',
        'Vorerst ein Standardwert - noch 1 weitere Periode für eine '
            'persönliche Vorhersage',
      ]) {
        expect(
          find.descendant(of: hero, matching: find.text(text)),
          findsOneWidget,
          reason: text,
        );
      }
      // Too few cycles: no word on whether the length is typical.
      expect(
        find.descendant(of: hero, matching: find.text('Typisch')),
        findsNothing,
      );
      expect(
        find.descendant(of: hero, matching: find.text('Untypisch')),
        findsNothing,
      );
      expect(labelOf(tester, '2026-12-18'), isNot(contains('Fruchtbar')));
      expect(
        labelOf(tester, '2026-12-19'),
        contains('Fruchtbar, Vorhergesagt'),
      );
      expect(labelOf(tester, '2026-12-24'), contains('Eisprung, Vorhergesagt'));
      expect(labelOf(tester, '2027-01-07'), contains('Periode, Vorhergesagt'));
      expect(labelOf(tester, '2026-12-11'), isNot(contains('Vorhergesagt')));
      // The forecast period is in January: the legend tells it there.
      Finder legendSays(String text) => find.descendant(
        of: find.byKey(const ValueKey('cycle legend')),
        matching: find.text(text),
      );
      expect(legendSays('Vorhergesagt'), findsNothing);
      expect(legendSays('Fruchtbar'), findsOneWidget);
      expect(legendSays('Eisprung'), findsOneWidget);
      // Not yet due: no hint in the card.
      expect(find.byKey(const ValueKey('cycle today hint')), findsNothing);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('cycle disclaimer')))
            .data,
        startsWith(
          'Die Angaben zu fruchtbarem Fenster und Eisprung beruhen '
          'auf der Kalendermethode.',
        ),
      );

      await tester.tap(find.byKey(const ValueKey('cycle month next')));
      await settle(tester);
      expect(find.text('Januar 2027'), findsOneWidget);
      expect(legendSays('Vorhergesagt'), findsOneWidget);
      expect(labelOf(tester, '2027-01-11'), contains('Periode, Vorhergesagt'));
      expect(labelOf(tester, '2027-01-12'), isNot(contains('Periode')));

      await tester.tap(find.byKey(const ValueKey('cycle month back')));
      await tester.tap(find.byKey(const ValueKey('cycle month back')));
      await settle(tester);
      expect(find.text('November 2026'), findsOneWidget);
      expect(labelOf(tester, '2026-11-22'), contains('Periode'));
      expect(labelOf(tester, '2026-11-25'), isNot(contains('Periode')));
      // Logged periods are not forecast.
      expect(labelOf(tester, '2026-11-22'), isNot(contains('Vorhergesagt')));
    });

    testWidgets('the periods of the person shown go out as CSV', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('cycle export')));
      await settle(tester);
      expect(server.healthExports.single, 'cycle {"user_id":"2"}');
      expect(out.shared.single, 'health-cycle.csv');

      await tester.tap(find.text('Ben · Ich'));
      await settle(tester);
      await tester.tap(find.text('Ada').last);
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('cycle export')));
      await settle(tester);
      expect(server.healthExports.last, 'cycle {"user_id":"1"}');
    });

    testWidgets('a period ends today, and one starts today with the usual '
        'visibility', (tester) async {
      server.cycleSettings['default_visibility'] = 'family';
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('cycle end')));
      await settle(tester);
      expect(find.text('Periode beendet.'), findsOneWidget);
      expect(
        server.cycleBodies.last,
        'PATCH cycle/periods/3 '
        '{"end_date":"2026-12-13"}',
      );
      expect(find.byKey(const ValueKey('cycle start')), findsOneWidget);
      expect(find.text('4 Tage · Max. Mittel'), findsOneWidget);
      expect(find.text('10.12. – 13.12.'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('cycle start')));
      await settle(tester);
      expect(find.text('Periode für heute erfasst.'), findsOneWidget);
      // A period of one day shows one date.
      await tester.tap(find.byKey(const ValueKey('cycle end')));
      await settle(tester);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('cycle period 6')),
          matching: find.text('13.12.'),
        ),
        findsOneWidget,
      );
      expect(find.text('1 Tag · Zyklus 3 Tage'), findsNothing);
      expect(find.text('1 Tag'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cycle start')));
      await settle(tester);
      expect(lastBody('POST cycle/periods'), {
        'start_date': '2026-12-13',
        'end_date': null,
        'visibility': 'family',
        'note': null,
      });
      expect(find.byKey(const ValueKey('cycle end')), findsOneWidget);
    });

    testWidgets('a day is logged whole; a wrong temperature is not sent', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('cycle log today')));
      await settle(tester);
      expect(find.text('Tag protokollieren · 13.12.2026'), findsOneWidget);
      expect(find.byKey(const ValueKey('cycle day delete')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('cycle flow heavy')));
      await tester.tap(find.byKey(const ValueKey('cycle symptom cramps')));
      await tester.pump();
      expect(find.text('Krämpfe · Leicht'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cycle symptom cramps')));
      await tester.tap(find.byKey(const ValueKey('cycle symptom headache')));
      await tester.tap(find.byKey(const ValueKey('cycle feeling great')));
      await tester.pump();
      expect(find.text('Krämpfe · Mäßig'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cycle more')));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('cycle temp')), '50');
      await tester.tap(
        find.byKey(const ValueKey('cycle intimacy unprotected')),
      );
      await tester.ensureVisible(find.byKey(const ValueKey('cycle day save')));
      await tester.tap(find.byKey(const ValueKey('cycle day save')));
      await settle(tester);
      expect(
        find.text('Die Basaltemperatur liegt zwischen 34 und 42 °C.'),
        findsOneWidget,
      );
      expect(server.cycleBodies, isEmpty);

      await tester.enterText(find.byKey(const ValueKey('cycle temp')), '36,45');
      await tester.tap(find.byKey(const ValueKey('cycle day save')));
      await settle(tester);
      expect(find.text('Gespeichert.'), findsOneWidget);
      expect(lastBody('POST cycle/logs'), {
        'log_date': '2026-12-13',
        'flow': 'heavy',
        'note': null,
        'visibility': 'private',
        'symptoms': [
          {'key': 'cramps', 'intensity': 2},
          {'key': 'headache', 'intensity': 1},
        ],
        'basal_temp': 36.45,
        'basal_temp_unit': 'c',
        'cervix_mucus': null,
        'lh_test': null,
        'pregnancy_test': null,
        'intimacy': 'unprotected',
        'feelings': ['great'],
      });
      expect(labelOf(tester, '2026-12-13'), contains('Stark'));
      expect(labelOf(tester, '2026-12-13'), contains('Eintrag'));
    });

    testWidgets('a logged day opens as it was; deleting it can be undone', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('cycle day 2026-12-11')));
      await settle(tester);
      expect(find.text('Krämpfe · Mäßig'), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const ValueKey('cycle flow medium')))
            .selected,
        isTrue,
      );
      // "Weitere Angaben" is open where something is in it.
      expect(find.text('36,60'), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const ValueKey('cycle mucus creamy')),
            )
            .selected,
        isTrue,
      );
      await tester.tap(find.byKey(const ValueKey('cycle day delete')));
      await settle(tester);
      expect(find.text('Tageseintrag gelöscht.'), findsOneWidget);
      expect(labelOf(tester, '2026-12-11'), isNot(contains('Eintrag')));
      await tester.tap(find.text('Rückgängig'));
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(server.cycleBodies, isEmpty);
      expect(labelOf(tester, '2026-12-11'), contains('Eintrag'));

      await tester.tap(find.byKey(const ValueKey('cycle day 2026-12-11')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('cycle day delete')));
      await settle(tester);
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(server.cycleBodies, ['DELETE cycle/logs/1 {}']);
      expect(server.cycleDays.where((d) => d['id'] == 1), isEmpty);
      expect(labelOf(tester, '2026-12-11'), isNot(contains('Eintrag')));
    });

    testWidgets('a period: an end before the start stops the save, an '
        'overlap only warns; the end taken away is sent', (tester) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('cycle period 1')));
      await settle(tester);
      expect(find.text('Periode bearbeiten'), findsOneWidget);
      expect(find.byKey(const ValueKey('cycle period warning')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('cycle period end')));
      await settle(tester);
      await tester.tap(find.text('15'));
      await tester.tap(find.text('OK'));
      await settle(tester);
      expect(
        find.text('Das Ende darf nicht vor dem Beginn liegen.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('cycle period save')),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const ValueKey('cycle period end clear')));
      await settle(tester);
      expect(
        find.text('Überschneidet sich mit einer bereits erfassten Periode.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('cycle period save')));
      await settle(tester);
      expect(lastBody('PATCH cycle/periods/1'), {
        'start_date': '2026-11-20',
        'end_date': null,
        'note': 'normal',
        'visibility': 'family',
      });
      expect(find.text('Gespeichert.'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('cycle add')));
      await settle(tester);
      expect(find.text('Periode nachtragen'), findsWidgets);
      expect(find.text('13.12.2026'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('cycle period note')),
        ' kurz ',
      );
      await tester.tap(find.byKey(const ValueKey('cycle period save')));
      await settle(tester);
      expect(lastBody('POST cycle/periods'), {
        'start_date': '2026-12-13',
        'end_date': null,
        'visibility': 'private',
        'note': 'kurz',
      });
    });

    testWidgets('a period is deleted after the time to undo', (tester) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('cycle period 2')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('cycle period delete')));
      await settle(tester);
      expect(find.text('Periode gelöscht.'), findsOneWidget);
      expect(find.byKey(const ValueKey('cycle period 2')), findsNothing);
      expect(server.cycleBodies, isEmpty);
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(server.cycleBodies, ['DELETE cycle/periods/2 {}']);
      expect(find.byKey(const ValueKey('cycle period 2')), findsNothing);
    });

    void usePattern() {
      final pattern = _pattern();
      server.cyclePeriods
        ..removeWhere((p) => p['user_id'] == 2)
        ..addAll(pattern.periods);
      server.cycleDays
        ..removeWhere((d) => d['user_id'] == 2)
        ..addAll(pattern.days);
    }

    testWidgets('the trends, the pattern in the month, the PMS window and '
        'the hint of the own cycle', (tester) async {
      usePattern();
      await show(tester);
      // Tiredness came on cycle day 20 in each cycle; today is day 20.
      expect(find.text('Heute wahrscheinlich: Müdigkeit'), findsOneWidget);
      // Headache two and tiredness nine days before the period: the
      // window runs from 13 to 20 December, where no phase is.
      expect(labelOf(tester, '2026-12-15'), contains('PMS-Fenster (Muster)'));
      expect(labelOf(tester, '2026-12-20'), contains('PMS-Fenster (Muster)'));
      expect(labelOf(tester, '2026-12-21'), isNot(contains('PMS')));
      expect(labelOf(tester, '2026-12-22'), isNot(contains('PMS')));
      expect(find.text('PMS-Fenster (Muster)'), findsOneWidget);

      // The pattern: only symptoms with three cycles and a hit.
      for (final symptom in ['cramps', 'fatigue', 'headache']) {
        expect(find.byKey(ValueKey('cycle pattern $symptom')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('cycle pattern nausea')), findsNothing);
      expect(find.text('Eingetragen'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('cycle pattern headache')));
      await settle(tester);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('cycle pattern sentence')))
            .data,
        'Kopfschmerz tritt häufig 2 Tage vor deiner Periode auf.',
      );
      expect(
        find.byKey(const ValueKey('cycle symptom likely 2026-12-20')),
        findsOneWidget,
      );
      expect(labelOf(tester, '2026-12-20'), contains('Tritt hier häufig auf'));
      expect(find.text('Eingetragen'), findsOneWidget);
      // A month back: the logged day.
      await tester.tap(find.byKey(const ValueKey('cycle month back')));
      await settle(tester);
      expect(
        find.byKey(const ValueKey('cycle symptom logged 2026-11-22')),
        findsOneWidget,
      );
      expect(labelOf(tester, '2026-11-22'), contains('Eingetragen'));
      await tester.tap(find.byKey(const ValueKey('cycle pattern headache')));
      await settle(tester);
      expect(
        find.byKey(const ValueKey('cycle pattern sentence')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('cycle symptom logged 2026-11-22')),
        findsNothing,
      );

      // Trends.
      Finder inside(String section, Finder what) => find.descendant(
        of: find.byKey(ValueKey('cycle trends $section')),
        matching: what,
      );
      String chartLabel(String section) => tester
          .getSemantics(find.byKey(ValueKey('cycle chart $section')))
          .label;
      // Two pain days so far (the 24th and 25th), three in each cycle
      // before, strength (3 + 2 + 2) / 3 ... over all: 2,4.
      expect(inside('pain', find.text('2')), findsOneWidget);
      expect(inside('pain', find.text('3')), findsOneWidget);
      expect(inside('pain', find.text('2,4')), findsOneWidget);
      expect(
        inside('length', find.text('Allgemein üblicher Bereich: 24-38 Tage')),
        findsOneWidget,
      );
      expect(chartLabel('length'), contains('01.09.: 28 Tage (Typisch)'));
      expect(chartLabel('flow'), contains('04.08.: 9 (3 Tage protokolliert)'));
      expect(
        find.byKey(const ValueKey('cycle trends bleeding')),
        findsOneWidget,
      );
      expect(find.textContaining('mehrfach als „stark“'), findsOneWidget);
      expect(chartLabel('temperature'), contains('09.12.: 36,6 °C'));
      expect(
        find.byKey(const ValueKey('cycle feeling irritable')),
        findsOneWidget,
      );
      expect(
        tester
            .getSemantics(find.byKey(const ValueKey('cycle feeling good')))
            .label,
        'Gut: 4, Lutealphase: 4',
      );
      // Cramps: ten times while bleeding, moderate on average.
      expect(
        tester
            .getSemantics(
              find
                  .descendant(
                    of: find.byKey(const ValueKey('cycle symptom row cramps')),
                    matching: find.byType(Semantics),
                  )
                  .first,
            )
            .label,
        startsWith('Krämpfe: 10, Stark, Menstruation: 10'),
      );
      // The bar is split by bucket and as wide as the row.
      final bar = find.descendant(
        of: find.byKey(const ValueKey('cycle feeling good')),
        matching: find.byKey(const ValueKey('cycle frequency bar')),
      );
      expect(tester.getSize(bar).height, 8);
      final part = find.descendant(of: bar, matching: find.byType(ColoredBox));
      expect(part, findsOneWidget);
      expect(tester.getSize(part).height, 8);
      expect(tester.getSize(part).width, tester.getSize(bar).width);
      await tester.tap(
        find.byKey(const ValueKey('cycle symptom details headache')),
      );
      await settle(tester);
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('cycle symptom sentence headache')),
            )
            .data,
        'Kopfschmerz tritt häufig 2 Tage vor deiner Periode auf.',
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('cycle symptom row headache')),
          matching: find.text('Schweregrad-Verlauf'),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .getSemantics(
              find.byKey(const ValueKey('cycle chart severity headache')),
            )
            .label,
        contains('22.11.: Mäßig'),
      );
    });

    testWidgets('another member: the trends of what is shared, but no PMS '
        'window and no hint', (tester) async {
      usePattern();
      server.cycleDays.addAll([
        _dayRow(
          40,
          '2026-12-03',
          user: 1,
          visibility: 'family',
          symptoms: [
            {'key': 'cramps', 'intensity': 3},
          ],
        ),
        _dayRow(
          41,
          '2026-12-12',
          user: 1,
          visibility: 'family',
          symptoms: [
            {'key': 'headache', 'intensity': 2},
          ],
        ),
      ]);
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('health person 2')));
      await settle(tester);
      await tester.tap(find.text('Ada').last);
      await settle(tester);
      expect(find.byKey(const ValueKey('cycle today')), findsNothing);
      expect(
        find.byKey(const ValueKey('cycle trends symptoms')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('cycle symptom row cramps')),
        findsOneWidget,
      );
      expect(find.textContaining('PMS'), findsNothing);
      // Two cycles only: nothing to pick in the month.
      expect(find.byKey(const ValueKey('cycle pattern cramps')), findsNothing);
    });

    test('the hint of the today card follows the web app\'s order', () async {
      final l = await AppLocalizations.delegate.load(const Locale('de'));
      final pattern = _pattern();
      List<CyclePeriod> periods([
        List<Map<String, dynamic>> more = const [],
      ]) => [
        for (final row in [...pattern.periods, ...more]) CyclePeriod.of(row)!,
      ];
      final days = [for (final row in pattern.days) CycleDay.of(row)!];
      const settings = CycleSettings();
      String? hint(String today, [List<Map<String, dynamic>> more = const []]) {
        final all = periods(more);
        return cycleTodayHint(
          l,
          cycleForecast(all, settings, today, days),
          running: false,
          signs: CycleSigns.of(days, all, settings, today),
        );
      }

      // Day 20: tiredness, though the PMS window starts today.
      expect(hint('2026-12-13'), 'Heute wahrscheinlich: Müdigkeit');
      // Day 25: in the PMS window, nothing likely today.
      expect(hint('2026-12-18'), 'PMS-Fenster wahrscheinlich ab So');
      // Day 16: the window four days off, tiredness on Sunday.
      expect(hint('2026-12-09'), 'Ab So wahrscheinlich: Müdigkeit');
      // Day 1 of a new period: the strongest pain day comes first.
      expect(
        hint('2026-12-22', [_periodRow(20, '2026-12-22', '2026-12-26')]),
        'Heute ist laut deinem Muster oft der stärkste Schmerztag (Krämpfe).',
      );
      // Overdue stays first.
      expect(hint('2026-12-23'), startsWith('Periode ist seit 1 Tag'));
      // Without the window switched on, the next likely symptom.
      final off = CycleSettings.of({'show_pms': 0});
      expect(
        cycleTodayHint(
          l,
          cycleForecast(periods(), off, '2026-12-18', days),
          running: false,
          signs: CycleSigns.of(days, periods(), off, '2026-12-18'),
        ),
        'Ab So wahrscheinlich: Kopfschmerz',
      );
    });

    test('the axis rounds as the web app\'s niceDomain', () {
      ({double min, double max, int steps}) web(num a, num b, int s) =>
          (min: a.toDouble(), max: b.toDouble(), steps: s);
      expect(cycleNiceDomain(0, 38), web(0, 40, 4));
      expect(cycleNiceDomain(0, 9), web(0, 10, 4));
      expect(cycleNiceDomain(36.2, 36.7), web(36.2, 36.7, 5));
      expect(cycleNiceDomain(0, 41), web(0, 50, 5));
      expect(cycleNiceDomain(0, 12), web(0, 12, 6));
      expect(cycleNiceDomain(0, 1), web(0, 1, 4));
      expect(cycleNiceDomain(5, 5), web(4.5, 5.5, 4));
      expect(cycleNiceDomain(36.25, 36.7), web(36.2, 36.7, 5));
    });

    testWidgets('another member: only what is shared, without intimacy, '
        'and nothing to write', (tester) async {
      server.cycleSettings['cycle_length_avg'] = 20;
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('health person 2')));
      await settle(tester);
      await tester.tap(find.text('Ada').last);
      await settle(tester);
      expect(
        find.byKey(const ValueKey('health person banner')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('cycle today')), findsNothing);
      expect(find.byKey(const ValueKey('cycle add')), findsNothing);
      expect(find.byKey(const ValueKey('cycle period 4')), findsOneWidget);
      expect(find.byKey(const ValueKey('cycle period 5')), findsNothing);
      expect(labelOf(tester, '2026-12-02'), contains('Stark'));
      expect(labelOf(tester, '2026-12-02'), isNot(contains('Intimität')));
      // Reckoned with the usual 28 days, not with Ben's own 20.
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('cycle ring next'))).data,
        'Nächste Periode: in 16 Tagen',
      );
      expect(find.byKey(const ValueKey('cycle settings')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('cycle day 2026-12-02')));
      await settle(tester);
      expect(find.byType(CycleDayForm), findsNothing);
      expect(
        server.requests.where(
          (r) => r.startsWith('GET /health/cycle/settings'),
        ),
        hasLength(1),
      );
    });

    String? textOf(WidgetTester tester, String key) =>
        tester.widget<Text>(find.byKey(ValueKey(key))).data;

    testWidgets('overdue: the card says so and offers the start; a period '
        'still open is offered the end', (tester) async {
      server.cycleSettings['cycle_length_avg'] = 20;
      server.cyclePeriods.removeWhere((row) => row['id'] == 3);
      await show(tester);
      expect(
        textOf(tester, 'cycle ring next'),
        'Nächste Periode: 3 Tage überfällig',
      );
      expect(
        textOf(tester, 'cycle today hint'),
        'Periode ist seit 3 Tagen überfällig - jetzt starten?',
      );
      expect(find.byKey(const ValueKey('cycle start')), findsOneWidget);
      // A length from the settings is judged: 20 days is not typical.
      expect(find.text('Untypisch'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      server.cycleSettings['cycle_length_avg'] = null;
      server.cyclePeriods
        ..removeWhere((row) => row['id'] == 1)
        ..add(_periodRow(3, '2026-11-14', null));
      await show(tester);
      expect(
        textOf(tester, 'cycle ring next'),
        'Nächste Periode: 1 Tag überfällig',
      );
      expect(
        textOf(tester, 'cycle today hint'),
        'Deine Periode läuft laut Eintrag noch - jetzt beenden?',
      );
      expect(find.byKey(const ValueKey('cycle end')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      // Read only: the hint, but no buttons.
      await show(tester, access: 'read');
      expect(find.byKey(const ValueKey('cycle today hint')), findsOneWidget);
      expect(find.byKey(const ValueKey('cycle end')), findsNothing);
      expect(find.byKey(const ValueKey('cycle log today')), findsNothing);
      expect(find.byKey(const ValueKey('cycle settings')), findsNothing);
    });

    testWidgets('hormonal contraception: no fertile window; perimenopause: '
        'the next period as a range', (tester) async {
      server.cycleSettings
        ..['contraception'] = 'pill'
        ..['perimenopause_mode'] = 1;
      // The range needs three gaps.
      server.cyclePeriods.add(_periodRow(9, '2026-09-25', '2026-09-29'));
      await show(tester);
      expect(find.byKey(const ValueKey('cycle tile fertile')), findsNothing);
      expect(
        find.text('Fruchtbares Fenster pausiert: hormonelle Verhütung.'),
        findsOneWidget,
      );
      expect(labelOf(tester, '2026-12-24'), isNot(contains('Eisprung')));
      expect(labelOf(tester, '2026-12-20'), isNot(contains('Fruchtbar')));
      expect(find.text('Fruchtbar'), findsNothing);
      final range = find.byKey(const ValueKey('cycle tile range'));
      expect(range, findsOneWidget);
      expect(
        find.descendant(of: range, matching: find.textContaining('Mittel: ')),
        findsOneWidget,
      );
      // Irregular is to be expected: no word on it.
      expect(find.text('Unregelmäßig'), findsNothing);
      expect(find.text('Regelmäßig'), findsNothing);
      expect(textOf(tester, 'cycle disclaimer'), startsWith('Nur zur'));
    });

    testWidgets('pregnancy: week, trimester and the days left instead of the '
        'forecast', (tester) async {
      server.cycleSettings
        ..['pregnancy_mode'] = 1
        ..['pregnancy_due_date'] = '2027-03-01';
      await show(tester);
      final card = find.byKey(const ValueKey('cycle pregnancy'));
      for (final text in [
        'SSW 28 + 6',
        '3. Trimester',
        'noch 78 Tage',
        'Entbindungstermin: 01.03.2027',
        'Zyklusvorhersagen sind pausiert.',
      ]) {
        expect(
          find.descendant(of: card, matching: find.text(text)),
          findsOneWidget,
          reason: text,
        );
      }
      expect(find.byKey(const ValueKey('cycle hero')), findsNothing);
      expect(find.byKey(const ValueKey('cycle today')), findsNothing);
      expect(find.byKey(const ValueKey('cycle settings')), findsNothing);
      expect(
        find.byKey(const ValueKey('cycle pregnancy settings')),
        findsOneWidget,
      );
      // The calendar keeps what is logged, without a forecast.
      expect(labelOf(tester, '2026-12-11'), contains('Periode'));
      expect(labelOf(tester, '2026-12-24'), isNot(contains('Eisprung')));
      expect(textOf(tester, 'cycle disclaimer'), startsWith('Nur zur'));
      await tester.pumpWidget(const SizedBox());

      server.cycleSettings['pregnancy_due_date'] = '2026-12-10';
      await show(tester);
      expect(find.text('3 Tage über Termin'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      server.cycleSettings['pregnancy_due_date'] = null;
      await show(tester);
      expect(find.text('SSW 28 + 6'), findsNothing);
      expect(
        find.textContaining('Lege einen Entbindungstermin fest'),
        findsOneWidget,
      );
    });

    testWidgets('the settings: a length out of range is not sent; saved '
        'whole, then the forecast takes them', (tester) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('cycle settings')));
      await settle(tester);
      expect(find.byType(CycleSettingsForm), findsOneWidget);
      // The lengths the forecast takes now, as placeholders.
      final cycle = find.byKey(const ValueKey('cycle settings cycle'));
      expect(tester.widget<TextField>(cycle).decoration?.hintText, '28');
      await tester.enterText(cycle, '70');
      await tester.tap(find.byKey(const ValueKey('cycle settings save')));
      await settle(tester);
      expect(find.text('Ganze Tage von 15 bis 60.'), findsOneWidget);
      expect(server.cycleBodies.where((b) => b.startsWith('PUT')), isEmpty);

      await tester.enterText(cycle, '30');
      await settle(tester);
      expect(find.text('Ganze Tage von 15 bis 60.'), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('cycle settings luteal')),
        '',
      );
      await tester.tap(find.byKey(const ValueKey('cycle settings pms')));
      await tester.tap(find.byKey(const ValueKey('cycle settings partner')));
      await settle(tester);
      await tester.tap(find.text('Ada').last);
      await settle(tester);
      await tester.tap(
        find.byKey(const ValueKey('cycle settings partner days')),
      );
      await settle(tester);
      await tester.tap(find.text('2 Tage').last);
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('cycle settings remind')));
      await settle(tester);
      await tester.tap(find.text('Am Tag selbst').last);
      await settle(tester);
      // Ada may no longer be told: the server refuses.
      server.cyclePartners = {};
      await tester.tap(find.byKey(const ValueKey('cycle settings save')));
      await settle(tester);
      expect(
        textOf(tester, 'cycle settings error'),
        'Konnte nicht gespeichert werden.',
      );
      server.cyclePartners = {1: 'Ada'};
      await tester.tap(find.byKey(const ValueKey('cycle settings save')));
      await settle(tester);
      expect(lastBody('PUT cycle/settings'), {
        'cycle_length_avg': 30,
        'period_length_avg': null,
        'luteal_length': 14,
        'track_fertility': true,
        'pregnancy_mode': false,
        'pregnancy_due_date': null,
        'default_visibility': 'private',
        'remind_period_days_before': 0,
        'remind_log_daily': false,
        'contraception': null,
        'perimenopause_mode': false,
        'show_pms': false,
        'notify_partner_user_id': 1,
        'notify_partner_days_before': 2,
      });
      expect(find.byType(CycleSettingsForm), findsNothing);
      expect(find.text('Einstellungen gespeichert.'), findsOneWidget);
      // Read again: 30 days from the settings, typical.
      expect(
        server.requests.where(
          (r) => r.startsWith('GET /health/cycle/settings'),
        ),
        hasLength(2),
      );
      expect(textOf(tester, 'cycle ring next'), 'Nächste Periode: in 27 Tagen');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('cycle hero')),
          matching: find.text('Typisch'),
        ),
        findsOneWidget,
      );
      expect(find.text('30 Tage'), findsOneWidget);
    });

    testWidgets('the settings open as saved; pregnancy needs its due date '
        'picked', (tester) async {
      server.cycleSettings
        ..['cycle_length_avg'] = 26
        ..['track_fertility'] = 0
        ..['contraception'] = 'condom'
        ..['notify_partner_user_id'] = 1
        ..['notify_partner_days_before'] = 3
        ..['remind_log_daily'] = 1
        ..['default_visibility'] = 'family';
      await show(tester);
      // Without the fertile window: neither tile nor note.
      expect(find.byKey(const ValueKey('cycle tile fertile')), findsNothing);
      expect(find.byKey(const ValueKey('cycle tile suppressed')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('cycle settings')));
      await settle(tester);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('cycle settings cycle')),
            )
            .controller
            ?.text,
        '26',
      );
      expect(find.text('Kondom'), findsOneWidget);
      expect(find.text('Ada'), findsOneWidget);
      expect(find.text('3 Tage'), findsOneWidget);
      expect(find.text('Familie'), findsOneWidget);
      expect(find.byKey(const ValueKey('cycle settings due')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('cycle settings pregnancy')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('cycle settings due')));
      await settle(tester);
      await tester.tap(find.text('20'));
      await tester.tap(find.text('OK'));
      await settle(tester);
      expect(find.text('20.12.2026'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cycle settings save')));
      await settle(tester);
      final body = lastBody('PUT cycle/settings');
      expect(body['pregnancy_mode'], true);
      expect(body['pregnancy_due_date'], '2026-12-20');
      expect(body['track_fertility'], false);
      expect(body['remind_log_daily'], true);
      expect(body['notify_partner_days_before'], 3);
      expect(server.cycleSettings['pregnancy_mode'], 1);
      expect(find.text('noch 7 Tage'), findsOneWidget);
    });

    testWidgets('all entries to one visibility: asked first, sent apart '
        'from saving; the part reads again', (tester) async {
      await show(tester);
      final reads = server.requests
          .where((r) => r.startsWith('GET /health/cycle/periods'))
          .length;
      await tester.tap(find.byKey(const ValueKey('cycle settings')));
      await settle(tester);
      final apply = find.byKey(const ValueKey('cycle settings apply'));
      expect(
        find.descendant(
          of: apply,
          matching: find.text('Alle Einträge auf Privat setzen'),
        ),
        findsOneWidget,
      );
      // The button follows the choice above.
      await tester.tap(find.byKey(const ValueKey('cycle visibility')));
      await settle(tester);
      await tester.tap(find.text('Familie').last);
      await settle(tester);
      expect(find.text('Alle Einträge auf Familie setzen'), findsOneWidget);
      await tester.tap(apply);
      await settle(tester);
      expect(
        find.text('Alle bestehenden Zyklus-Einträge auf Familie setzen?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Abbrechen'));
      await settle(tester);
      expect(
        server.cycleBodies.where((b) => b.startsWith('PATCH cycle/vis')),
        isEmpty,
      );

      server.offline = true;
      await tester.tap(apply);
      await settle(tester);
      await tester.tap(
        find.byKey(const ValueKey('cycle settings apply confirm')),
      );
      await settle(tester);
      expect(
        find.byKey(const ValueKey('cycle settings apply error')),
        findsOneWidget,
      );
      server.offline = false;

      await tester.tap(apply);
      await settle(tester);
      await tester.tap(
        find.byKey(const ValueKey('cycle settings apply confirm')),
      );
      await settle(tester);
      expect(lastBody('PATCH cycle/visibility'), {'visibility': 'family'});
      // Ben's three periods and two days; Ada's stay as they are.
      expect(
        find.text('Sichtbarkeit aktualisiert (5 Einträge).'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('cycle settings apply error')),
        findsNothing,
      );
      expect([
        for (final row in [...server.cyclePeriods, ...server.cycleDays])
          if (row['user_id'] == 2) row['visibility'],
      ], everyElement('family'));
      expect(server.cyclePeriods.last['visibility'], 'private');

      // Back without saving: nothing put, but read again.
      GoRouter.of(tester.element(find.byType(CycleSettingsForm))).pop();
      await settle(tester);
      expect(server.cycleBodies.where((b) => b.startsWith('PUT')), isEmpty);
      expect(find.text('Einstellungen gespeichert.'), findsNothing);
      expect(
        server.requests
            .where((r) => r.startsWith('GET /health/cycle/periods'))
            .length,
        reads + 1,
      );
    });

    testWidgets('import: nothing to send, rows refused with their reasons, '
        'a file fills the text; imported and skipped are said', (tester) async {
      final dir = Directory.systemTemp.createTempSync('cycle');
      addTearDown(() => dir.deleteSync(recursive: true));
      // As the web app exports it: with a byte order mark.
      final file = File('${dir.path}/perioden.csv')
        ..writeAsStringSync(
          '\uFEFFstart_date,end_date,period_length_days\n'
          '2026-10-23,2026-10-27,5\n'
          '2026-09-25,2026-09-29,5\n'
          '2026-08-28,,\n',
        );
      await show(tester);
      expect(find.byKey(const ValueKey('cycle feed')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cycle import')));
      await settle(tester);
      expect(find.text('Perioden-Historie importieren'), findsOneWidget);
      final run = find.byKey(const ValueKey('cycle import run'));
      await tester.tap(run);
      await settle(tester);
      expect(
        find.text('Bitte eine CSV-Datei auswählen oder Text einfügen.'),
        findsOneWidget,
      );
      expect(server.cycleBodies.where((b) => b.contains('import')), isEmpty);

      final text = find.byKey(const ValueKey('cycle import text'));
      await tester.enterText(
        text,
        'start_date,end_date\nfoo,\n2026-09-10,2026-09-05',
      );
      await tester.tap(run);
      await settle(tester);
      expect(
        find.text('Diese Zeilen konnten nicht importiert werden:'),
        findsOneWidget,
      );
      // The server's English sentences, said in the app's language.
      expect(
        find.textContaining('Zeile 1: Beginn „foo“ ist kein gültiges Datum'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Zeile 2: Das Ende liegt vor dem Beginn.'),
        findsOneWidget,
      );
      expect(server.cyclePeriods, hasLength(5));

      await tester.enterText(text, 'start_date;end_date');
      await tester.tap(run);
      await settle(tester);
      expect(
        find.text('Die Datei enthält nur eine Kopfzeile und keine Perioden.'),
        findsOneWidget,
      );
      expect(
        find.text('Diese Zeilen konnten nicht importiert werden:'),
        findsNothing,
      );

      source.answer = SourcedDocuments(
        files: [SharedFile(path: file.path, name: 'perioden.csv', size: 90)],
      );
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('cycle import file')));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await settle(tester);
      expect(source.asked.single, cycleCsvTypes);
      expect(
        tester.widget<TextField>(text).controller?.text,
        startsWith('start_date,end_date'),
      );
      await tester.tap(run);
      await settle(tester);
      expect(find.byType(CycleImportScreen), findsNothing);
      expect(find.text('2 importiert, 1 übersprungen.'), findsOneWidget);
      expect(find.byKey(const ValueKey('cycle period 6')), findsOneWidget);
      expect(server.cyclePeriods.last['start_date'], '2026-08-28');
      expect(server.cyclePeriods.last['end_date'], isNull);
      expect(server.cyclePeriods.last['visibility'], 'private');

      await tester.tap(find.byKey(const ValueKey('cycle feed')));
      await settle(tester);
      expect(find.text('Feeds cycle'), findsOneWidget);
    });

    test('a picked file: UTF-8 without the byte order mark, stray bytes '
        'replaced; refusals in own words', () {
      expect(
        cycleCsvText([0xEF, 0xBB, 0xBF, ...'start_date'.codeUnits]),
        'start_date',
      );
      expect(cycleCsvText([0x41, 0xFF, 0x42]), 'A�B');
      final l = lookupAppLocalizations(const Locale('de'));
      expect(
        cycleImportFailureText(
          l,
          const CycleException(
            HealthFailure.invalid,
            'health_cycle_import_too_large',
            {'limit_kb': 100},
          ),
        ),
        'Der Text ist größer als 100\u00a0KB. Importiere die Perioden in kleineren '
        'Teilen.',
      );
      expect(
        cycleImportFailureText(
          l,
          const CycleException(
            HealthFailure.invalid,
            'health_cycle_import_too_many_rows',
            {'limit': 500},
          ),
        ),
        'Ein Import darf höchstens 500 Perioden enthalten. Teile die Datei auf.',
      );
      expect(
        cycleImportFailureText(l, const CycleException(HealthFailure.invalid)),
        'Import fehlgeschlagen.',
      );
    });

    testWidgets('read only: nothing to write', (tester) async {
      await show(tester, access: 'read');
      expect(find.byKey(const ValueKey('cycle today')), findsNothing);
      expect(find.byKey(const ValueKey('cycle add')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('cycle period 1')));
      await tester.tap(find.byKey(const ValueKey('cycle day 2026-12-11')));
      await settle(tester);
      expect(find.byType(CyclePeriodForm), findsNothing);
      expect(find.byType(CycleDayForm), findsNothing);
      expect(find.byKey(const ValueKey('cycle import')), findsNothing);
      expect(find.byKey(const ValueKey('cycle feed')), findsNothing);
    });

    testWidgets('without data: the empty state; offline: try again', (
      tester,
    ) async {
      server.cyclePeriods.clear();
      server.cycleDays.clear();
      server.offline = true;
      await show(tester);
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await settle(tester);
      expect(find.text('Noch keine Zyklusdaten'), findsOneWidget);
      expect(find.byKey(const ValueKey('cycle add empty')), findsOneWidget);
      expect(find.byKey(const ValueKey('cycle start')), findsOneWidget);
      expect(find.text('Dezember 2026'), findsNothing);
    });

    testWidgets('the chip shows only where the cycle is on', (tester) async {
      final given = ValueNotifier(true);
      addTearDown(given.dispose);
      await show(
        tester,
        body: ValueListenableBuilder(
          valueListenable: given,
          builder: (context, cycle, _) => HealthView(
            medications: const [],
            vitals: const [],
            now: _today,
            userId: 2,
            access: 'write',
            cycle: cycle ? const Text('Kalender des Zyklus') : null,
          ),
        ),
      );
      expect(find.text('Zyklus'), findsOneWidget);
      await tester.tap(find.text('Zyklus'));
      await settle(tester);
      expect(find.text('Kalender des Zyklus'), findsOneWidget);
      given.value = false;
      await settle(tester);
      expect(find.text('Zyklus'), findsNothing);
      expect(find.text('Keine Medikamente'), findsOneWidget);
    });
  });
}
