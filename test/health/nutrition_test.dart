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
import 'package:yuvomi_mobile/core/health/nutrition.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/health/health_screen.dart';
import 'package:yuvomi_mobile/features/health/nutrition_form_screen.dart';
import 'package:yuvomi_mobile/features/health/nutrition_pane.dart';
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

Map<String, dynamic> _entry(
  int id,
  String title,
  String at, {
  int user = 2,
  String? meal,
  Map<String, num> values = const {},
  String? note,
  String visibility = 'private',
}) => {
  'id': id,
  'user_id': user,
  'consumed_at': at,
  'meal_type': meal,
  'title': title,
  for (final key in nutrients) key: values[key],
  'note': note,
  'visibility': visibility,
};

Map<String, dynamic> _target(Map<String, num> values) => {
  for (final key in nutrients) key: values[key],
};

/// Sunday, 13 December 2026, 09:00 on the household's clock.
final _now = DateTime(2026, 12, 13, 9);

/// Nutrition in the health area, as the web app's tab "Nährwerte" has it.
void main() {
  setUpAll(() => initializeDateFormatting('de'));
  final l = AppLocalizationsDe();

  group('nutrition', () {
    test('progress, faults and what an entry sends', () {
      expect(nutritionProgress(5, null), (
        hasTarget: false,
        ratio: 0.0,
        over: false,
      ));
      expect(nutritionProgress(0, 0), (
        hasTarget: true,
        ratio: 0.0,
        over: false,
      ));
      expect(nutritionProgress(3, 0), (
        hasTarget: true,
        ratio: 1.0,
        over: true,
      ));
      expect(nutritionProgress(500, 2000), (
        hasTarget: true,
        ratio: 0.25,
        over: false,
      ));
      expect(nutritionProgress(70, 70).over, isFalse);
      expect(nutritionProgress(71, 70), (
        hasTarget: true,
        ratio: 1.0,
        over: true,
      ));

      expect(nutrientFault(l, 'energy_kcal', ''), isNull);
      expect(nutrientFault(l, 'energy_kcal', '520'), isNull);
      expect(
        nutrientFault(l, 'energy_kcal', '12,5'),
        'Bitte eine ganze Zahl ab 0 eingeben.',
      );
      expect(nutrientFault(l, 'salt_g', '0,25'), isNull);
      expect(
        nutrientFault(l, 'salt_g', '0,123'),
        'Bitte in Schritten von 0,01 eingeben.',
      );
      expect(
        nutrientFault(l, 'fat_g', '3,25'),
        'Bitte in Schritten von 0,1 eingeben.',
      );
      expect(nutrientFault(l, 'fat_g', '100001'), 'Höchstens 100.000.');
      expect(
        nutrientFault(l, 'fat_g', '1,2,3'),
        'Bitte eine Zahl ab 0 eingeben.',
      );
      expect(nutrientValue('fat_g', '3,2'), 3.2);
      expect(nutrientValue('energy_kcal', '520'), 520);
      expect(nutrientValue('fat_g', ''), isNull);
      expect(nutritionNumber(l, 2000), '2.000');
      expect(nutritionNumber(l, 12.5), '12,5');
      expect(nutritionNumber(l, 1.24), '1,2');

      final draft = NutritionDraft(
        title: ' Pasta ',
        consumedAt: DateTime(2026, 12, 13, 12, 30),
        values: const {'energy_kcal': 640, 'fat_g': 0},
        note: ' ',
      );
      expect(draft.body(existing: false, forUser: 1), {
        'title': 'Pasta',
        'consumed_at': '2026-12-13T12:30',
        'energy_kcal': 640,
        'fat_g': 0,
        'user_id': 1,
      });
      final changed = draft.body(existing: true, forUser: 1);
      expect(changed.keys, [
        'title',
        'consumed_at',
        'meal_type',
        ...nutrients,
        'note',
      ]);
      expect(changed['sugar_g'], isNull);
      expect(changed['fat_g'], 0);
    });
  });

  group('nutrition pane', () {
    late FakeServer server;
    late AppDatabase db;

    setUp(() {
      server = FakeServer()
        ..userId = 2
        ..clock = (() => DateTime.utc(2026, 12, 13, 9));
      server.nutritionEntries.addAll([
        _entry(
          1,
          'Müsli',
          '2026-12-13T08:15',
          meal: 'breakfast',
          values: {'energy_kcal': 350, 'protein_g': 12.5},
        ),
        _entry(
          2,
          'Pasta',
          '2026-12-13T12:30',
          meal: 'lunch',
          values: {'energy_kcal': 640, 'fat_g': 12, 'salt_g': 1.2},
          note: 'Mensa',
          visibility: 'all',
        ),
        _entry(3, 'Brot', '2026-12-12T19:00', values: {'energy_kcal': 400}),
        _entry(8, 'Apfel', '2026-12-13T09:00', user: 1, meal: 'snack'),
        _entry(
          9,
          'Joghurt',
          '2026-12-13T10:00',
          user: 1,
          values: {'energy_kcal': 150},
          visibility: 'all',
        ),
      ]);
      server.nutritionTargets[2] = _target({
        'energy_kcal': 2000,
        'fat_g': 70,
        'sugar_g': 50,
        'protein_g': 10,
      });
      server.nutritionTargets[1] = _target({'energy_kcal': 1800});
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
              body: HealthView(
                medications: const [],
                vitals: const [],
                now: _now,
                userId: 2,
                access: access,
                nutrition: NutritionPane(
                  userId: 2,
                  access: access,
                  now: _now,
                  cared: cared,
                  names: const {1: 'Ada', 2: 'Ben'},
                ),
              ),
            ),
          ),
          for (final path in const ['new', 'edit'])
            GoRoute(
              path: '/more/health/nutrition/$path',
              builder: (context, state) =>
                  NutritionFormScreen(args: state.extra! as NutritionFormArgs),
            ),
          GoRoute(
            path: '/more/health/nutrition/target',
            builder: (context, state) => NutritionTargetScreen(
              args: state.extra! as NutritionTargetArgs,
            ),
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
      await tester.tap(find.text('Nährwerte'));
      await settle(tester);
    }

    Finder inside(String key, Finder matching) =>
        find.descendant(of: find.byKey(ValueKey(key)), matching: matching);

    Map<String, dynamic> sent(int index) {
      final line = server.nutritionBodies[index];
      return jsonDecode(line.substring(line.indexOf('{')))
          as Map<String, dynamic>;
    }

    testWidgets('today against the target, then every entry', (tester) async {
      await show(tester);
      expect(find.text('Heute'), findsOneWidget);
      expect(find.text('Ziel bearbeiten'), findsOneWidget);
      expect(
        inside(
          'nutrition total energy_kcal',
          find.text('990 von 2.000\u00a0kcal'),
        ),
        findsOneWidget,
      );
      expect(
        inside('nutrition total fat_g', find.text('12 von 70\u00a0g')),
        findsOneWidget,
      );
      expect(
        inside('nutrition total sugar_g', find.text('0 von 50\u00a0g')),
        findsOneWidget,
      );
      // No target for it: the sum without a bar.
      expect(
        inside('nutrition total salt_g', find.text('1,2\u00a0g')),
        findsOneWidget,
      );
      expect(
        inside(
          'nutrition total salt_g',
          find.byKey(const ValueKey('nutrition bar')),
        ),
        findsNothing,
      );
      LinearProgressIndicator bar(String key) => tester.widget(
        inside(
          'nutrition total $key',
          find.byKey(const ValueKey('nutrition bar')),
        ),
      );
      expect(bar('energy_kcal').value, closeTo(990 / 2000, 1e-9));
      expect(bar('protein_g').value, 1);
      expect(bar('protein_g').color, isNot(bar('energy_kcal').color));
      expect(bar('fat_g').color, bar('energy_kcal').color);
      expect(
        tester.getSemantics(
          find.byKey(const ValueKey('nutrition total fat_g')),
        ),
        matchesSemantics(label: 'Fett: 12 von 70\u00a0g'),
      );

      expect(find.text('Einträge'), findsOneWidget);
      expect(
        inside(
          'nutrition 2',
          find.text(
            '13.12. · 12:30\nMittagessen · Energie 640\u00a0kcal · Fett 12\u00a0g · '
            'Salz 1,2\u00a0g\nMensa',
          ),
        ),
        findsOneWidget,
      );
      expect(inside('nutrition 2', find.text('Pasta')), findsOneWidget);
      expect(
        inside(
          'nutrition 3',
          find.text('12.12. · 19:00\nEnergie 400\u00a0kcal'),
        ),
        findsOneWidget,
      );
      // The latest first.
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('nutrition 2'))).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const ValueKey('nutrition 1'))).dy,
        ),
      );
      expect(find.byKey(const ValueKey('nutrition 8')), findsNothing);
    });

    testWidgets('a new entry is checked like the web app and filed', (
      tester,
    ) async {
      server.nutritionEntries.clear();
      server.nutritionTargets.clear();
      await show(tester);
      expect(find.text('Noch kein Tagesziel gesetzt.'), findsOneWidget);
      expect(find.text('Ziel setzen'), findsOneWidget);
      expect(find.text('Noch keine Nährwerte erfasst'), findsOneWidget);
      expect(
        inside('nutrition total energy_kcal', find.text('0\u00a0kcal')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('nutrition add')));
      await settle(tester);
      expect(find.text('Nährwerte erfassen'), findsWidgets);
      expect(find.text('13.12.2026 · 09:00'), findsOneWidget);
      expect(find.byKey(const ValueKey('nutrition field fat_g')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('nutrition save')));
      await settle(tester);
      expect(find.text('Dieses Feld ist erforderlich.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('nutrition title')),
        ' Linsensuppe ',
      );
      await tester.enterText(
        find.byKey(const ValueKey('nutrition field energy_kcal')),
        '520',
      );
      await tester.tap(find.byKey(const ValueKey('nutrition more')));
      await settle(tester);
      await tester.enterText(
        find.byKey(const ValueKey('nutrition field fat_g')),
        '3,25',
      );
      await tester.enterText(
        find.byKey(const ValueKey('nutrition field salt_g')),
        '0,75',
      );
      await tester.tap(find.byKey(const ValueKey('nutrition save')));
      await settle(tester);
      expect(find.text('Bitte in Schritten von 0,1 eingeben.'), findsOneWidget);
      expect(server.nutritionBodies, isEmpty);

      await tester.enterText(
        find.byKey(const ValueKey('nutrition field fat_g')),
        '3,2',
      );
      await tester.tap(find.byKey(const ValueKey('nutrition meal')));
      await settle(tester);
      await tester.tap(find.text('Mittagessen').last);
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('nutrition save')));
      await settle(tester);
      expect(server.nutritionBodies.single, startsWith('POST '));
      expect(sent(0), {
        'title': 'Linsensuppe',
        'consumed_at': '2026-12-13T09:00',
        'meal_type': 'lunch',
        'energy_kcal': 520,
        'fat_g': 3.2,
        'salt_g': 0.75,
      });
      expect(find.text('Eintrag gespeichert.'), findsOneWidget);
      expect(
        inside('nutrition total energy_kcal', find.text('520\u00a0kcal')),
        findsOneWidget,
      );
      expect(inside('nutrition 1', find.text('Linsensuppe')), findsOneWidget);
    });

    testWidgets('a hidden fault opens "Weitere Angaben"', (tester) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('nutrition 3')));
      await settle(tester);
      expect(find.text('Eintrag bearbeiten'), findsOneWidget);
      // Nothing behind it yet: closed.
      expect(find.byKey(const ValueKey('nutrition note')), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('nutrition field energy_kcal')),
        '',
      );
      await tester.tap(find.byKey(const ValueKey('nutrition more')));
      await settle(tester);
      await tester.enterText(
        find.byKey(const ValueKey('nutrition field salt_g')),
        '0,123',
      );
      await tester.tap(find.byKey(const ValueKey('nutrition more')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('nutrition save')));
      await settle(tester);
      expect(
        find.text('Bitte in Schritten von 0,01 eingeben.'),
        findsOneWidget,
      );
      expect(server.nutritionBodies, isEmpty);
    });

    testWidgets('a changed entry clears what was emptied; delete asks', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('nutrition 2')));
      await settle(tester);
      // Something behind "Weitere Angaben": open.
      expect(find.byKey(const ValueKey('nutrition note')), findsOneWidget);
      expect(find.text('Mensa'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('nutrition field fat_g')),
        '',
      );
      await tester.tap(find.byKey(const ValueKey('nutrition meal')));
      await settle(tester);
      await tester.tap(find.text('Abendessen').last);
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('nutrition save')));
      await settle(tester);
      expect(
        server.nutritionBodies.single,
        startsWith('PATCH nutrition/entries/2 '),
      );
      final body = sent(0);
      expect(body.containsKey('fat_g'), isTrue);
      expect(body['fat_g'], isNull);
      expect(body['meal_type'], 'dinner');
      expect(body['salt_g'], 1.2);
      expect(body['visibility'], 'all');
      expect(body['consumed_at'], '2026-12-13T12:30');
      expect(body.containsKey('user_id'), isFalse);
      expect(
        inside('nutrition total fat_g', find.text('0 von 70\u00a0g')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('nutrition 2')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('nutrition delete')));
      await settle(tester);
      expect(find.text('Eintrag löschen?'), findsOneWidget);
      expect(find.text('Pasta, 13.12. · 12:30'), findsOneWidget);
      await tester.tap(find.text('Löschen').last);
      await settle(tester);
      expect(server.nutritionBodies.last, 'DELETE nutrition/entries/2');
      expect(find.text('Eintrag gelöscht.'), findsOneWidget);
      expect(find.byKey(const ValueKey('nutrition 2')), findsNothing);
      expect(
        inside(
          'nutrition total energy_kcal',
          find.text('350 von 2.000\u00a0kcal'),
        ),
        findsOneWidget,
      );

      // Gone meanwhile: said, and the list is read again.
      await tester.tap(find.byKey(const ValueKey('nutrition 1')));
      await settle(tester);
      server.nutritionEntries.removeWhere((row) => row['id'] == 1);
      await tester.tap(find.byKey(const ValueKey('nutrition save')));
      await settle(tester);
      expect(find.text('Diesen Eintrag gibt es nicht mehr.'), findsOneWidget);
      expect(find.byKey(const ValueKey('nutrition 1')), findsNothing);
    });

    testWidgets('the target is sent with all eight; all empty deletes it', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.text('Ziel bearbeiten'));
      await settle(tester);
      expect(find.text('Tagesziel'), findsOneWidget);
      expect(
        find.text(
          'Leer lassen, was du nicht verfolgen willst. Eine 0 ist ein Ziel, '
          'ein leeres Feld ist keines.',
        ),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('nutrition field sugar_g')),
        '',
      );
      await tester.enterText(
        find.byKey(const ValueKey('nutrition field protein_g')),
        '60',
      );
      await tester.enterText(
        find.byKey(const ValueKey('nutrition field fiber_g')),
        '0',
      );
      await tester.tap(find.byKey(const ValueKey('nutrition target save')));
      await settle(tester);
      expect(server.nutritionBodies.single, startsWith('PUT '));
      expect(sent(0), {
        'energy_kcal': 2000,
        'fat_g': 70,
        'saturated_fat_g': null,
        'carbs_g': null,
        'sugar_g': null,
        'protein_g': 60,
        'salt_g': null,
        'fiber_g': 0,
      });
      expect(find.text('Tagesziel gespeichert.'), findsOneWidget);
      expect(
        inside('nutrition total protein_g', find.text('12,5 von 60\u00a0g')),
        findsOneWidget,
      );
      expect(
        inside('nutrition total sugar_g', find.text('0\u00a0g')),
        findsOneWidget,
      );
      expect(
        inside('nutrition total fiber_g', find.text('0 von 0\u00a0g')),
        findsOneWidget,
      );

      await tester.tap(find.text('Ziel bearbeiten'));
      await settle(tester);
      for (final key in nutrients) {
        await tester.enterText(
          find.byKey(ValueKey('nutrition field $key')),
          '',
        );
      }
      await tester.tap(find.byKey(const ValueKey('nutrition target save')));
      await settle(tester);
      expect(sent(1).values.every((value) => value == null), isTrue);
      expect(server.nutritionTargets.containsKey(2), isFalse);
      expect(find.text('Noch kein Tagesziel gesetzt.'), findsOneWidget);
      expect(find.text('Ziel setzen'), findsOneWidget);
      expect(
        inside('nutrition total energy_kcal', find.text('990\u00a0kcal')),
        findsOneWidget,
      );
    });

    testWidgets('another member: what is shared, no target, nothing to write', (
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
      expect(find.byKey(const ValueKey('nutrition 9')), findsOneWidget);
      expect(find.byKey(const ValueKey('nutrition 8')), findsNothing);
      // The choice of person is a button of its own, not the whole part.
      final picker = tester.getSemantics(
        find.byKey(const ValueKey('health person 1')),
      );
      expect(picker.label, isNot(contains('nur lesen')));
      expect(picker.label, isNot(contains('Joghurt')));
      expect(
        inside('nutrition total energy_kcal', find.text('150\u00a0kcal')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('nutrition bar')), findsNothing);
      expect(find.text('Noch kein Tagesziel gesetzt.'), findsNothing);
      expect(find.byKey(const ValueKey('nutrition target')), findsNothing);
      expect(find.byKey(const ValueKey('nutrition add')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('nutrition 9')));
      await settle(tester);
      expect(find.text('Eintrag bearbeiten'), findsNothing);
    });

    testWidgets('for a person in care entry and target go to that person', (
      tester,
    ) async {
      server.healthCared.add(1);
      await show(tester, cared: const {1});
      await tester.tap(find.text('Ben · Ich'));
      await settle(tester);
      await tester.tap(find.text('Ada').last);
      await settle(tester);
      expect(find.text('Du trägst für Ada ein.'), findsOneWidget);
      expect(find.byKey(const ValueKey('nutrition 8')), findsOneWidget);
      expect(
        inside(
          'nutrition total energy_kcal',
          find.text('150 von 1.800\u00a0kcal'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('nutrition add')));
      await settle(tester);
      await tester.enterText(
        find.byKey(const ValueKey('nutrition title')),
        'Banane',
      );
      await tester.tap(find.byKey(const ValueKey('nutrition save')));
      await settle(tester);
      expect(sent(0), containsPair('user_id', 1));
      expect(server.nutritionEntries.last['user_id'], 1);

      await tester.tap(find.text('Ziel bearbeiten'));
      await settle(tester);
      await tester.enterText(
        find.byKey(const ValueKey('nutrition field energy_kcal')),
        '1900',
      );
      await tester.tap(find.byKey(const ValueKey('nutrition target save')));
      await settle(tester);
      expect(sent(1), containsPair('user_id', 1));
      expect(server.nutritionTargets[1]?['energy_kcal'], 1900);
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
      expect(
        inside(
          'nutrition total energy_kcal',
          find.text('990 von 2.000\u00a0kcal'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('with the right to read only nothing is offered to write', (
      tester,
    ) async {
      server.areaAccess['health'] = 'read';
      await show(tester, access: 'read');
      expect(find.byKey(const ValueKey('nutrition add')), findsNothing);
      expect(find.byKey(const ValueKey('nutrition target')), findsNothing);
      expect(
        inside(
          'nutrition total energy_kcal',
          find.text('990 von 2.000\u00a0kcal'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('nutrition 1')));
      await settle(tester);
      expect(find.text('Eintrag bearbeiten'), findsNothing);
    });
  });
}
