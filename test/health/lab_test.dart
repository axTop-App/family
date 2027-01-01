import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/health/labs.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/health/lab_form_screen.dart';
import 'package:yuvomi_mobile/features/health/lab_pane.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/l10n/app_localizations_de.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/held_client.dart';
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

Map<String, dynamic> _result(
  int id,
  int report,
  String analyte, {
  num? value,
  String? unit,
  num? low,
  num? high,
}) => {
  'id': id,
  'report_id': report,
  'analyte': analyte,
  'value_num': value,
  'unit': unit,
  'ref_low': low,
  'ref_high': high,
  'flag': labFlag(value, low, high),
};

/// Two reports of Ben's and two of Ada's, as measured on 13.12.2026.
List<Map<String, dynamic>> _reports() => [
  {
    'id': 1,
    'user_id': 2,
    'report_date': '2026-11-20',
    'lab_name': 'Praxis Lind',
    'note': 'nüchtern',
    'visibility': 'private',
    'results': [
      _result(
        1,
        1,
        'Hämoglobin',
        value: 14.2,
        unit: 'g/dl',
        low: 13.5,
        high: 17.5,
      ),
      _result(2, 1, 'LDL', value: 168, unit: 'mg/dl', high: 160),
      _result(3, 1, 'TSH', value: 0.3, unit: 'mU/l', low: 0.4, high: 4),
      _result(4, 1, 'Vitamin D', unit: 'ng/ml'),
    ],
  },
  {
    'id': 2,
    'user_id': 2,
    'report_date': '2026-06-02',
    'lab_name': null,
    'note': null,
    'visibility': 'family',
    'results': [
      _result(
        5,
        2,
        'hämoglobin',
        value: 13.9,
        unit: 'g/dl',
        low: 13.5,
        high: 17.5,
      ),
      _result(6, 2, 'LDL', value: 181, unit: 'mg/dl', high: 160),
    ],
  },
  {
    'id': 3,
    'user_id': 1,
    'report_date': '2026-10-01',
    'lab_name': 'Labor Süd',
    'note': null,
    'visibility': 'family',
    'results': [_result(7, 3, 'CRP', value: 1)],
  },
  {
    'id': 4,
    'user_id': 1,
    'report_date': '2026-09-01',
    'lab_name': null,
    'note': null,
    'visibility': 'private',
    'results': <Map<String, dynamic>>[],
  },
];

final _today = DateTime(2026, 12, 13);

/// Lab reports in the health area, as the web app's tab "Laborwerte" has
/// them.
void main() {
  setUpAll(() => initializeDateFormatting('de'));
  final l = AppLocalizationsDe();

  group('lab reports', () {
    test('a report counts what lies outside and shows that first', () {
      final report = LabReport.of(_reports().first)!;
      expect(report.labName, 'Praxis Lind');
      expect(report.results, hasLength(4));
      expect(report.outsideCount, 2);
      expect(
        [for (final r in labResultsShown(report)) r.analyte],
        ['LDL', 'TSH', 'Hämoglobin', 'Vitamin D'],
      );
      expect(labFlag(168, null, 160), 'high');
      expect(labFlag(0.3, 0.4, 4), 'low');
      expect(labFlag(14.2, 13.5, 17.5), 'normal');
      expect(labFlag(160, null, 160), 'normal');
      expect(labFlag(null, 1, 2), isNull);
      expect(labFlag(5, null, null), isNull);
      expect(labReferenceText(l, 13.5, 17.5), '13,5 – 17,5');
      expect(labReferenceText(l, 0.4, null), '≥ 0,4');
      expect(labReferenceText(l, null, 160), '≤ 160');
      expect(labReferenceText(l, null, null), isNull);
      expect(labDayText('2026-11-20', _today), '20.11.');
      expect(labDayText('2025-01-08', _today), '08.01.2025');
    });

    test('the course of a value runs over all reports, the earliest first', () {
      final reports = [for (final row in _reports()) LabReport.of(row)!];
      final points = labTrend(reports, 'Hämoglobin');
      expect([for (final p in points) p.day], ['2026-06-02', '2026-11-20']);
      expect([for (final p in points) p.value], [13.9, 14.2]);
      expect(labTrend(reports, 'Vitamin D'), isEmpty);
    });

    test('a value stands on its reference, which is in the same place for '
        'all', () {
      expect(labPosition(15.5, 13.5, 17.5), (from: 0.25, to: 0.75, point: 0.5));
      expect(labPosition(13.5, 13.5, 17.5)!.point, 0.25);
      expect(labPosition(99, 13.5, 17.5)!.point, 0.96);
      expect(labPosition(-99, 13.5, 17.5)!.point, 0.04);
      expect(labPosition(80, null, 160), (from: 0.0, to: 0.75, point: 0.375));
      expect(labPosition(40, 20, null), (from: 0.25, to: 1.0, point: 0.5));
      for (final none in [
        labPosition(null, 1, 2),
        labPosition(1, null, null),
        labPosition(1, 2, 2),
        labPosition(1, null, 0),
        labPosition(1, 0, null),
      ]) {
        expect(none, isNull);
      }
    });

    test('a new report takes its values along, a changed one clears', () {
      const draft = LabReportDraft(
        reportDate: '2026-12-13',
        labName: ' ',
        note: ' nüchtern ',
        results: [
          LabResultDraft(
            analyte: ' LDL ',
            value: 168,
            unit: 'mg/dl',
            refHigh: 160,
          ),
          LabResultDraft(analyte: 'Vitamin D'),
        ],
      );
      expect(draft.created(forUser: 1), {
        'report_date': '2026-12-13',
        'note': 'nüchtern',
        'user_id': 1,
        'results': [
          {
            'analyte': 'LDL',
            'value_num': 168,
            'unit': 'mg/dl',
            'ref_high': 160,
          },
          {'analyte': 'Vitamin D'},
        ],
      });
      expect(draft.changed(), {
        'report_date': '2026-12-13',
        'lab_name': null,
        'note': 'nüchtern',
      });
      final before = LabResult.of(_reports().first['results'][1])!;
      expect(LabResultDraft.of(before).changes(before), isEmpty);
      expect(
        const LabResultDraft(
          id: 2,
          analyte: 'LDL',
          value: 170,
          refLow: 0,
        ).changes(before),
        {'value_num': 170, 'unit': null, 'ref_low': 0, 'ref_high': null},
      );
    });

    test('a try after a failure sends only what is left', () async {
      final server = FakeServer()..userId = 2;
      server.labReports.addAll(_reports());
      final client = LabClient(
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
        sessionEnded: () async {},
        refreshRights: () async {},
      );
      var before = LabReport.of(server.labReports.first)!;
      var results = [
        for (final r in before.results)
          if (r.id != 4) LabResultDraft.of(r),
        const LabResultDraft(analyte: 'HbA1c', value: 5.4, unit: '%'),
        const LabResultDraft(analyte: 'CRP', value: 1),
      ];
      results[1] = const LabResultDraft(
        id: 2,
        analyte: 'LDL',
        value: 168,
        unit: 'mg/dl',
        refHigh: 170,
      );
      Future<void> save() => client.change(
        before,
        LabReportDraft(reportDate: before.reportDate, results: results),
        key: 'form',
        removed: (id) => before = before.withResults([
          for (final r in before.results)
            if (r.id != id) r,
        ]),
        created: (index, row) {
          before = before.withResults([...before.results, row]);
          results = [...results]..[index] = results[index].withId(row.id);
        },
        changed: (row) => before = before.withResults([
          for (final r in before.results) r.id == row.id ? row : r,
        ]),
      );
      server.failures.add((
        method: 'POST',
        path: RegExp(r'^/health/labs/1/results$'),
        status: 503,
      ));
      server.labBodies.clear();
      await expectLater(save(), throwsA(isA<LabException>()));
      expect(server.labBodies, [
        startsWith('PATCH labs/1 '),
        'DELETE results/4',
        'PATCH results/2 {"ref_high":170}',
      ]);
      server.labBodies.clear();
      await save();
      expect(server.labBodies, [
        startsWith('PATCH labs/1 '),
        startsWith('POST labs/1/results {"analyte":"HbA1c"'),
        startsWith('POST labs/1/results {"analyte":"CRP"'),
      ]);
      server.labBodies.clear();
      await save();
      expect(server.labBodies, [startsWith('PATCH labs/1 ')]);
      expect(
        [
          for (final r in server.labReports.first['results'] as List)
            r['analyte'],
        ],
        ['CRP', 'HbA1c', 'Hämoglobin', 'LDL', 'TSH'],
      );
      expect(
        (server.labReports.first['results'] as List).firstWhere(
          (r) => r['analyte'] == 'LDL',
        )['flag'],
        'normal',
      );
    });
  });

  group('lab pane', () {
    late FakeServer server;
    late HeldClient held;
    late AppDatabase db;

    setUp(() {
      server = FakeServer()
        ..userId = 2
        ..clock = (() => DateTime.utc(2026, 12, 13, 9));
      server.labReports.addAll(_reports());
      held = HeldClient(server.client);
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
      Set<int> cared = const {},
    }) async {
      tester.view
        ..physicalSize = const Size(800, 3000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              body: ListView(
                children: [
                  LabPane(
                    userId: 2,
                    access: access,
                    today: _today,
                    cared: cared,
                    names: const {1: 'Ada', 2: 'Ben'},
                  ),
                ],
              ),
            ),
          ),
          for (final path in const ['new', 'edit'])
            GoRoute(
              path: '/more/health/labs/$path',
              builder: (context, state) =>
                  LabFormScreen(args: state.extra! as LabFormArgs),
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
            httpClientFactoryProvider.overrideWithValue(() => held),
            reminderNotifierProvider.overrideWithValue(FakeNotifier()),
            backgroundJobsProvider.overrideWithValue(FakeJobs()),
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

    testWidgets('the reports show what lies outside, the latest open', (
      tester,
    ) async {
      await show(tester);
      expect(server.requests, contains('GET /health/labs'));
      expect(find.text('Befunde'), findsOneWidget);
      expect(inside('lab 1', find.text('20.11.')), findsOneWidget);
      expect(inside('lab 1', find.text('2 auffällig')), findsOneWidget);
      expect(
        inside('lab 1', find.text('Praxis Lind\n4 Analyten')),
        findsOneWidget,
      );
      expect(inside('lab 1', find.text('nüchtern')), findsOneWidget);
      expect(inside('lab 2', find.text('02.06.')), findsOneWidget);
      expect(inside('lab 2', find.text('1 auffällig')), findsOneWidget);
      expect(inside('lab 2', find.text('2 Analyten')), findsOneWidget);
      expect(find.byKey(const ValueKey('lab 3')), findsNothing);

      // Outside first, each part in the server's order.
      final ys = [
        for (final id in [2, 3, 1, 4])
          tester.getTopLeft(find.byKey(ValueKey('lab result $id'))).dy,
      ];
      expect(ys, orderedEquals([...ys]..sort()));
      expect(inside('lab result 2', find.text('168 mg/dl')), findsOneWidget);
      expect(
        inside('lab result 2', find.text('Referenz ≤ 160')),
        findsOneWidget,
      );
      expect(inside('lab result 2', find.text('Hoch')), findsOneWidget);
      expect(inside('lab result 3', find.text('Niedrig')), findsOneWidget);
      expect(inside('lab result 1', find.text('Normal')), findsOneWidget);
      expect(
        inside('lab result 1', find.text('Referenz 13,5 – 17,5')),
        findsOneWidget,
      );
      expect(inside('lab result 4', find.text('–')), findsOneWidget);
      // Where a value stands on its reference; none without one.
      LabRangeBar bar(int id) =>
          tester.widget(find.byKey(ValueKey('lab range $id')));
      expect(bar(2).position.point, closeTo(168 / 160 * 0.75, 0.001));
      expect(bar(2).color, isNot(bar(1).color));
      expect(
        tester.getSize(find.byKey(const ValueKey('lab range 2'))).width,
        240,
      );
      expect(find.byKey(const ValueKey('lab range 4')), findsNothing);
      expect(find.byKey(const ValueKey('lab result 6')), findsNothing);

      await tester.tap(find.text('02.06.'));
      await settle(tester);
      expect(find.byKey(const ValueKey('lab result 6')), findsOneWidget);
    });

    testWidgets('a tap on a value shows its course over the reports', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('lab result 2')));
      await settle(tester);
      expect(find.text('Verlauf · LDL'), findsOneWidget);
      expect(find.byKey(const ValueKey('lab trend chart')), findsOneWidget);
      expect(find.text('Einheit: mg/dl'), findsOneWidget);
      final sheet = find.byType(BottomSheet);
      expect(
        find.descendant(of: sheet, matching: find.text('181')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheet, matching: find.text('02.06.')),
        findsOneWidget,
      );
      await tester.tapAt(const Offset(400, 20));
      await settle(tester);

      await tester.tap(find.byKey(const ValueKey('lab result 3')));
      await settle(tester);
      expect(find.text('Verlauf · TSH'), findsOneWidget);
      expect(
        find.text('Mindestens zwei Befunde nötig, um einen Verlauf zu zeigen.'),
        findsOneWidget,
      );
    });

    testWidgets('a new report goes in one call with its values', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('lab add')));
      await settle(tester);
      expect(find.text('Befund hinzufügen'), findsOneWidget);
      expect(find.text('13.12.2026'), findsOneWidget);
      expect(find.text('Noch keine Analyten.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('lab name')),
        'Labor Süd',
      );

      await tester.tap(find.byKey(const ValueKey('lab result add')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('lab result done')));
      await settle(tester);
      expect(find.text('Analyt-Name ist erforderlich.'), findsOneWidget);
      expect(find.text('Bitte einen gültigen Wert eingeben.'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('lab analyte')), 'LDL');
      await tester.enterText(find.byKey(const ValueKey('lab value')), '171,5');
      await tester.enterText(find.byKey(const ValueKey('lab unit')), 'mg/dl');
      await tester.enterText(
        find.byKey(const ValueKey('lab ref high')),
        '1,6,0',
      );
      await tester.tap(find.byKey(const ValueKey('lab result done')));
      await settle(tester);
      expect(find.text('Bitte eine Zahl eingeben.'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('lab ref high')), '160');
      await settle(tester);
      expect(inside('lab flag preview', find.text('Hoch')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('lab result done')));
      await settle(tester);

      await tester.tap(find.byKey(const ValueKey('lab result add')));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('lab analyte')), 'CRP');
      await tester.enterText(find.byKey(const ValueKey('lab value')), '0,4');
      await tester.tap(find.byKey(const ValueKey('lab result done')));
      await settle(tester);
      expect(inside('lab draft 0', find.text('171,5 mg/dl')), findsOneWidget);
      expect(inside('lab draft 0', find.text('Hoch')), findsOneWidget);
      expect(inside('lab draft 1', find.text('0,4')), findsOneWidget);
      expect(server.labBodies, isEmpty);

      await tester.tap(find.byKey(const ValueKey('lab save')));
      await settle(tester);
      expect(server.labBodies, hasLength(1));
      expect(jsonDecode(server.labBodies.single.substring(10)), {
        'report_date': '2026-12-13',
        'lab_name': 'Labor Süd',
        'results': [
          {
            'analyte': 'LDL',
            'value_num': 171.5,
            'unit': 'mg/dl',
            'ref_high': 160,
          },
          {'analyte': 'CRP', 'value_num': 0.4},
        ],
      });
      expect(find.text('Befund gespeichert.'), findsOneWidget);
      expect(inside('lab 5', find.text('13.12.')), findsOneWidget);
      expect(inside('lab 5', find.text('1 auffällig')), findsOneWidget);
    });

    testWidgets('a changed report sends what changed; delete asks', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('lab edit 1')));
      await settle(tester);
      expect(find.text('Bearbeiten'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('lab name')), '');
      await tester.tap(find.byTooltip('Vitamin D entfernen'));
      await settle(tester);
      await tester.tap(find.text('LDL'));
      await settle(tester);
      expect(find.text('Analyt speichern'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('lab value')), '');
      await tester.tap(find.byKey(const ValueKey('lab result done')));
      await settle(tester);
      expect(find.text('Bitte einen gültigen Wert eingeben.'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('lab value')), '168');
      await tester.enterText(find.byKey(const ValueKey('lab ref high')), '170');
      await settle(tester);
      expect(inside('lab flag preview', find.text('Normal')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('lab result done')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('lab save')));
      await settle(tester);
      expect(server.labBodies, [
        'PATCH labs/1 {"report_date":"2026-11-20","lab_name":null,'
            '"note":"nüchtern","visibility":"private"}',
        'DELETE results/4',
        'PATCH results/2 {"ref_high":170}',
      ]);
      expect(find.text('Befund gespeichert.'), findsOneWidget);
      expect(inside('lab 1', find.text('3 Analyten')), findsOneWidget);
      expect(inside('lab 1', find.text('1 auffällig')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('lab edit 1')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('lab delete')));
      await settle(tester);
      expect(
        find.text(
          'Diesen Befund wirklich löschen? Alle Analyten werden mitgelöscht.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Löschen').last);
      await settle(tester);
      expect(server.labBodies.last, 'DELETE labs/1');
      expect(find.text('Befund gelöscht.'), findsOneWidget);
      expect(find.byKey(const ValueKey('lab 1')), findsNothing);
    });

    testWidgets('a report on its way keeps the form', (tester) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('lab add')));
      await settle(tester);
      final gate = held.hold('POST', '/health/labs');
      await tester.tap(find.byKey(const ValueKey('lab save')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const ValueKey('lab save')), findsOneWidget);
      expect(find.text('Eingaben verwerfen?'), findsNothing);
      gate.complete();
      await settle(tester);
      expect(find.byKey(const ValueKey('lab save')), findsNothing);
      expect(server.labReports, hasLength(5));
    });

    testWidgets('an answer that got lost: saved again there is one report and '
        'one value of it', (tester) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('lab add')));
      await settle(tester);
      server.unanswered.add((method: 'POST', path: '/health/labs'));
      await tester.tap(find.byKey(const ValueKey('lab save')));
      await settle(tester);
      expect(find.byKey(const ValueKey('lab save')), findsOneWidget);
      expect(server.labReports, hasLength(5));
      await tester.tap(find.byKey(const ValueKey('lab save')));
      await settle(tester);
      expect(find.byKey(const ValueKey('lab save')), findsNothing);
      expect(server.labReports, hasLength(5));

      await tester.tap(find.byKey(const ValueKey('lab edit 1')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('lab result add')));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('lab analyte')), 'CRP');
      await tester.enterText(find.byKey(const ValueKey('lab value')), '0,4');
      await tester.tap(find.byKey(const ValueKey('lab result done')));
      await settle(tester);
      server.unanswered.add((method: 'POST', path: '/health/labs/1/results'));
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byKey(const ValueKey('lab save')));
        await settle(tester);
      }
      expect(find.byKey(const ValueKey('lab save')), findsNothing);
      final report = server.labReports.firstWhere((r) => r['id'] == 1);
      expect(
        (report['results'] as List).where((r) => r['analyte'] == 'CRP'),
        hasLength(1),
      );
    });

    testWidgets('a report saved in part is shown as the server holds it, also '
        'where the rest is discarded', (tester) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('lab edit 1')));
      await settle(tester);
      await tester.tap(find.byTooltip('Vitamin D entfernen'));
      await settle(tester);
      server.failures.add((
        method: 'DELETE',
        path: RegExp(r'^/health/results/4$'),
        status: 503,
      ));
      await tester.enterText(find.byKey(const ValueKey('lab name')), 'Neu');
      await tester.tap(find.byKey(const ValueKey('lab save')));
      await settle(tester);
      expect(find.byKey(const ValueKey('lab save')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      await tester.tap(find.text('Verwerfen'));
      await settle(tester);
      expect(find.byKey(const ValueKey('lab save')), findsNothing);
      expect(server.labReports.first['lab_name'], 'Neu');
      expect(find.textContaining('Neu'), findsOneWidget);
    });

    testWidgets('another person: only shared reports, only to read', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.text('Ben · Ich'));
      await settle(tester);
      await tester.tap(find.text('Ada').last);
      await settle(tester);
      expect(
        find.text('Du siehst die Daten von Ada und darfst sie nur lesen.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('lab 3')), findsOneWidget);
      expect(find.byKey(const ValueKey('lab 4')), findsNothing);
      expect(find.byKey(const ValueKey('lab add')), findsNothing);
      expect(find.byKey(const ValueKey('lab edit 3')), findsNothing);
    });

    testWidgets('for a person in care the report goes to that person', (
      tester,
    ) async {
      server.healthCared.add(1);
      await show(tester, cared: const {1});
      await tester.tap(find.text('Ben · Ich'));
      await settle(tester);
      await tester.tap(find.text('Ada').last);
      await settle(tester);
      expect(find.text('Du trägst für Ada ein.'), findsOneWidget);
      expect(find.byKey(const ValueKey('lab 4')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('lab add')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('lab save')));
      await settle(tester);
      final body = jsonDecode(server.labBodies.single.substring(10));
      expect(body, containsPair('user_id', 1));
      expect(server.labReports.last['user_id'], 1);
    });

    testWidgets('without a connection the part says so and tries again', (
      tester,
    ) async {
      server.offline = true;
      await show(tester);
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await settle(tester);
      expect(find.text('2 auffällig'), findsOneWidget);
    });

    testWidgets('with no report the part says so', (tester) async {
      server.labReports.clear();
      await show(tester);
      expect(find.text('Noch keine Laborwerte'), findsOneWidget);
      expect(find.byKey(const ValueKey('lab add')), findsOneWidget);
    });

    testWidgets('with the right to read only nothing is offered to write', (
      tester,
    ) async {
      server.areaAccess['health'] = 'read';
      await show(tester, access: 'read');
      expect(find.byKey(const ValueKey('lab add')), findsNothing);
      expect(find.byKey(const ValueKey('lab edit 1')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('lab result 2')));
      await settle(tester);
      expect(find.text('Verlauf · LDL'), findsOneWidget);
    });
  });
}
