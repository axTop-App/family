import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/health/activities.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/health/activity_form_screen.dart';
import 'package:yuvomi_mobile/features/health/activity_pane.dart';
import 'package:yuvomi_mobile/features/health/health_screen.dart';
import 'package:yuvomi_mobile/features/health/prevention_pane.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/l10n/app_localizations_de.dart';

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

Map<String, dynamic> _activity(
  int id,
  String type,
  String at, {
  int user = 2,
  num? minutes,
  num? km,
  num? kcal,
  String? intensity,
  String? note,
  String visibility = 'private',
}) => {
  'id': id,
  'user_id': user,
  'type': type,
  'duration_min': minutes,
  'distance_km': km,
  'intensity': intensity,
  'calories': kcal,
  'performed_at': at,
  'note': note,
  'visibility': visibility,
};

/// Sunday, 13 December 2026, 09:00 on the household's clock.
final _now = DateTime(2026, 12, 13, 9);

/// Activities in the health area, as the web app's tab "Aktivität" has
/// them.
void main() {
  setUpAll(() => initializeDateFormatting('de'));
  final l = AppLocalizationsDe();

  group('activities', () {
    test('a week adds up its days, Monday first', () {
      final rows = [
        for (final row in [
          _activity(1, 'running', '2026-12-12T07:30', minutes: 35, km: 6.4),
          _activity(2, 'yoga', '2026-12-10T19:00', minutes: 60, kcal: 200),
          _activity(4, 'cycling', '2026-12-13'),
          _activity(3, 'Klettern', '2026-12-03T18:00', minutes: 90),
        ])
          Activity.of(row)!,
      ];
      expect(weekStart(_now), DateTime(2026, 12, 7));
      final week = activityWeek(rows, DateTime(2026, 12, 7));
      expect(week.count, 3);
      expect(week.minutes, [0, 0, 0, 60, 0, 35, 0]);
      expect(week.totalMinutes, 95);
      expect(week.distanceKm, 6.4);
      expect(week.calories, 200);
      expect(rows[2].hasTime, isFalse);
      expect(activityWhen(l, rows[0], _now), '12.12. · 07:30');
      expect(activityWhen(l, rows[2], _now), '13.12.');
      expect(activityTypeLabel(l, 'Klettern'), 'Klettern');
      expect(
        activityDetails(
          l,
          Activity.of(
            _activity(
              5,
              'running',
              '2026-12-12T07:30',
              minutes: 35,
              km: 6.4,
              kcal: 420,
              intensity: 'Moderate',
            ),
          )!,
        ),
        '35\u00a0Min · 6,4\u00a0km · 420\u00a0kcal · Mittel',
      );
    });

    test('a new activity leaves out what is empty, a changed one clears', () {
      final draft = ActivityDraft(
        type: ' Klettern ',
        performedAt: DateTime(2026, 12, 13, 9, 5),
        durationMin: 45,
        note: ' ',
      );
      expect(draft.body(existing: false, forUser: 1), {
        'type': 'Klettern',
        'performed_at': '2026-12-13T09:05',
        'duration_min': 45,
        'user_id': 1,
      });
      expect(draft.body(existing: true, forUser: 1), {
        'type': 'Klettern',
        'performed_at': '2026-12-13T09:05',
        'duration_min': 45,
        'distance_km': null,
        'intensity': null,
        'calories': null,
        'note': null,
      });
    });
  });

  group('activity pane', () {
    late FakeServer server;
    late AppDatabase db;

    setUp(() {
      server = FakeServer()
        ..userId = 2
        ..clock = (() => DateTime.utc(2026, 12, 13, 9));
      server.healthActivities.addAll([
        _activity(
          1,
          'running',
          '2026-12-12T07:30',
          minutes: 35,
          km: 6.4,
          kcal: 420,
          intensity: 'moderate',
          note: 'Rhein',
        ),
        _activity(2, 'yoga', '2026-12-10T19:00', minutes: 60),
        _activity(4, 'cycling', '2026-12-13'),
        _activity(3, 'Klettern', '2026-12-03T18:00', minutes: 90),
        _activity(8, 'swimming', '2026-12-09T08:00', user: 1, minutes: 30),
        _activity(
          9,
          'walking',
          '2026-12-11T12:00',
          user: 1,
          minutes: 20,
          visibility: 'family',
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
      Set<int> cared = const {},
      bool withPrevention = false,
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
              body: withPrevention
                  ? HealthView(
                      medications: const [],
                      vitals: const [],
                      now: _now,
                      userId: 2,
                      access: access,
                      prevention: PreventionPane(
                        userId: 2,
                        access: access,
                        today: _now,
                        cared: cared,
                        names: const {1: 'Ada', 2: 'Ben'},
                      ),
                      activity: ActivityPane(
                        userId: 2,
                        access: access,
                        now: _now,
                        cared: cared,
                        names: const {1: 'Ada', 2: 'Ben'},
                      ),
                    )
                  : ListView(
                      children: [
                        ActivityPane(
                          userId: 2,
                          access: access,
                          now: _now,
                          cared: cared,
                          names: const {1: 'Ada', 2: 'Ben'},
                        ),
                      ],
                    ),
            ),
          ),
          for (final path in const ['new', 'edit'])
            GoRoute(
              path: '/more/health/activities/$path',
              builder: (context, state) =>
                  ActivityFormScreen(args: state.extra! as ActivityFormArgs),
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

    testWidgets('the week shows its sums, the days and what was done', (
      tester,
    ) async {
      await show(tester);
      expect(server.activityQueries.single, {
        'user_id': '2',
        'from': '2026-12-07',
        'to': '2026-12-13T23:59:59',
      });
      expect(find.text('07.12. – 13.12.'), findsOneWidget);
      expect(find.text('Einheiten'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('95\u00a0Min'), findsOneWidget);
      expect(find.text('6,4\u00a0km'), findsOneWidget);
      expect(find.text('420\u00a0kcal'), findsOneWidget);
      expect(
        inside(
          'activity 1',
          find.text(
            '12.12. · 07:30\n35\u00a0Min · 6,4\u00a0km · 420\u00a0'
            'kcal · Mittel\nRhein',
          ),
        ),
        findsOneWidget,
      );
      expect(inside('activity 1', find.text('Laufen')), findsOneWidget);
      expect(inside('activity 4', find.text('13.12.')), findsOneWidget);
      expect(find.byKey(const ValueKey('activity 3')), findsNothing);
      // Bars only where there are minutes; today has none.
      final bar = tester.getSize(find.byKey(const ValueKey('activity bar 3')));
      final shorter = tester.getSize(
        find.byKey(const ValueKey('activity bar 5')),
      );
      expect(bar.height, greaterThan(shorter.height));

      await tester.tap(find.byKey(const ValueKey('activity previous week')));
      await settle(tester);
      expect(find.text('30.11. – 06.12.'), findsOneWidget);
      expect(find.byKey(const ValueKey('activity 3')), findsOneWidget);
      expect(inside('activity 3', find.text('Klettern')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('activity next week')));
      await tester.tap(find.byKey(const ValueKey('activity next week')));
      await settle(tester);
      expect(find.text('14.12. – 20.12.'), findsOneWidget);
      expect(find.text('Keine Einheiten in dieser Woche.'), findsOneWidget);
    });

    testWidgets('a kind of one\'s own is filed with what was given', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('activity add')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('activity save')));
      await settle(tester);
      expect(find.text('Dieses Feld ist erforderlich.'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('activity type')));
      await settle(tester);
      await tester.tap(find.text('Eigene…').last);
      await settle(tester);
      await tester.enterText(
        find.byKey(const ValueKey('activity custom type')),
        'Klettern',
      );
      await tester.enterText(
        find.byKey(const ValueKey('activity duration')),
        '45',
      );
      await tester.enterText(
        find.byKey(const ValueKey('activity distance')),
        '1,2,3',
      );
      await tester.tap(find.byKey(const ValueKey('activity save')));
      await settle(tester);
      expect(find.text('Bitte eine Zahl ab 0 eingeben.'), findsOneWidget);
      expect(server.activityBodies, isEmpty);

      await tester.enterText(
        find.byKey(const ValueKey('activity distance')),
        '2,5',
      );
      await tester.tap(find.byKey(const ValueKey('activity save')));
      await settle(tester);
      expect(jsonDecode(server.activityBodies.single.substring(5)), {
        'type': 'Klettern',
        'performed_at': '2026-12-13T09:00',
        'duration_min': 45,
        'distance_km': 2.5,
      });
      expect(find.text('Einheit gespeichert.'), findsOneWidget);
      expect(find.text('Klettern'), findsOneWidget);
      expect(find.text('140\u00a0Min'), findsOneWidget);
    });

    testWidgets('a changed activity clears what was emptied; delete asks', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('activity 1')));
      await settle(tester);
      expect(find.text('Bearbeiten'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('activity calories')),
        '',
      );
      await tester.tap(find.byKey(const ValueKey('activity intensity')));
      await settle(tester);
      await tester.tap(find.text('Hoch').last);
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('activity save')));
      await settle(tester);
      final sent = server.activityBodies.single;
      expect(sent, startsWith('PATCH 1 '));
      final body = jsonDecode(sent.substring(8)) as Map;
      expect(body.containsKey('calories'), isTrue);
      expect(body['calories'], isNull);
      expect(body['intensity'], 'high');
      expect(body['distance_km'], 6.4);
      expect(body['performed_at'], '2026-12-12T07:30');
      expect(body.containsKey('user_id'), isFalse);

      await tester.tap(find.byKey(const ValueKey('activity 1')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('activity delete')));
      await settle(tester);
      expect(find.text('Einheit löschen?'), findsOneWidget);
      expect(find.text('Laufen, 12.12. · 07:30'), findsOneWidget);
      await tester.tap(find.text('Löschen').last);
      await settle(tester);
      expect(server.activityBodies.last, 'DELETE 1');
      expect(find.text('Einheit gelöscht.'), findsOneWidget);
      expect(find.byKey(const ValueKey('activity 1')), findsNothing);
    });

    testWidgets('one choice of person for the whole health page', (
      tester,
    ) async {
      await show(tester, withPrevention: true);
      await tester.tap(find.text('Aktivität'));
      await settle(tester);
      await tester.tap(find.text('Ben · Ich'));
      await settle(tester);
      await tester.tap(find.text('Ada').last);
      await settle(tester);
      expect(
        find.text('Du siehst die Daten von Ada und darfst sie nur lesen.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('activity 9')), findsOneWidget);
      expect(find.byKey(const ValueKey('activity 8')), findsNothing);
      expect(find.byKey(const ValueKey('activity add')), findsNothing);

      await tester.tap(find.text('Vorsorge'));
      await settle(tester);
      expect(find.text('Ada'), findsOneWidget);
      expect(
        find.text('Du siehst die Daten von Ada und darfst sie nur lesen.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('prevention add')), findsNothing);
    });

    testWidgets('for a person in care the activity goes to that person', (
      tester,
    ) async {
      server.healthCared.add(1);
      await show(tester, cared: const {1});
      await tester.tap(find.text('Ben · Ich'));
      await settle(tester);
      await tester.tap(find.text('Ada').last);
      await settle(tester);
      expect(find.text('Du trägst für Ada ein.'), findsOneWidget);
      expect(find.byKey(const ValueKey('activity 8')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('activity add')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('activity type')));
      await settle(tester);
      await tester.tap(find.text('Schwimmen').last);
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('activity save')));
      await settle(tester);
      final body = jsonDecode(server.activityBodies.single.substring(5));
      expect(body, containsPair('user_id', 1));
      expect(body, containsPair('type', 'swimming'));
      expect(server.healthActivities.last['user_id'], 1);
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
      expect(find.text('95\u00a0Min'), findsOneWidget);
    });

    testWidgets('with the right to read only nothing is offered to write', (
      tester,
    ) async {
      server.areaAccess['health'] = 'read';
      await show(tester, access: 'read');
      expect(find.byKey(const ValueKey('activity add')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('activity 1')));
      await settle(tester);
      expect(find.text('Bearbeiten'), findsNothing);
    });
  });
}
