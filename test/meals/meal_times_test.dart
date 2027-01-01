import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/areas/day_keys.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/meals/meal_reminder.dart';
import 'package:yuvomi_mobile/core/meals/meal_time.dart';
import 'package:yuvomi_mobile/core/meals/meals.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/time/household_time.dart';
import 'package:yuvomi_mobile/features/meals/meal_form_screen.dart';
import 'package:yuvomi_mobile/features/meals/meals_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

const _zone = 'Europe/Berlin';

Meal _meal(int id, String type, {String? start, int? minutes}) => Meal(
  id: id,
  date: '2026-06-10',
  type: type,
  title: '$id',
  startTime: start,
  durationMinutes: minutes,
);

/// Times of meals and the reminder of one (since v2.104.0).
void main() {
  setUpAll(() => initializeDateFormatting('de'));

  group('the rules', () {
    test('a meal without a time of its own is when its kind usually is', () {
      expect(
        [for (final type in mealTypes) _meal(1, type).start],
        ['08:00', '12:30', '18:30', '15:30'],
      );
      final plain = _meal(1, 'dinner');
      expect((plain.end, plain.ownTime), ('19:00', false));
      final late = _meal(1, 'dinner', start: '23:30', minutes: 90);
      expect((late.end, late.ownTime), ('01:00', true));
      expect(_meal(1, 'lunch', minutes: 45).end, '13:15');
    });

    test('the meals of a day go by their beginning once one has a time', () {
      MealWeek week(List<Meal> meals) =>
          MealWeek(start: '2026-06-08', end: '2026-06-14', meals: meals);
      List<int> on(List<Meal> meals) => [
        for (final meal in week(meals).on('2026-06-10', mealTypes)) meal.id,
      ];
      // Kind by kind, as before, where nobody planned a time.
      expect(on([_meal(1, 'snack'), _meal(2, 'dinner')]), [2, 1]);
      expect(on([_meal(1, 'snack'), _meal(2, 'dinner', start: '18:00')]), [
        1,
        2,
      ]);
      expect(
        [
          for (final meal in week([
            _meal(1, 'dinner', start: '20:00'),
            _meal(2, 'dinner'),
            _meal(3, 'dinner'),
          ]).at('2026-06-10', 'dinner'))
            meal.id,
        ],
        [2, 3, 1],
      );
    });

    test('a new reminder begins with the meal, at nine without a time, and '
        'never in the past', () {
      DateTime usual(String? start, DateTime now) =>
          usualMealReminder('2026-06-10', start, now: now, zone: _zone);
      final before = DateTime.utc(2026, 6, 9, 12);
      expect(usual('18:30', before), DateTime.utc(2026, 6, 10, 18, 30));
      expect(usual(null, before), DateTime.utc(2026, 6, 10, 9));
      // 10:07 in Berlin: the next quarter of an hour.
      expect(
        usual(null, DateTime.utc(2026, 6, 10, 8, 7)),
        DateTime.utc(2026, 6, 10, 10, 15),
      );
    });

    test('moved with its meal a reminder keeps its time on the clock', () {
      // Across the end of summer time on 25.10.2026.
      final before = MealReminder(DateTime.utc(2026, 10, 24, 15), note: ' ');
      expect(before.note, isNull);
      final moved = before.movedBy(2, _zone);
      expect(moved.at, DateTime.utc(2026, 10, 26, 16));
      expect(mealDaysMoved('2026-10-24', '2026-10-26'), 2);
    });
  });

  group('the pages', () {
    late FakeServer server;
    late AppDatabase db;
    final today = householdToday(_zone);
    String day(int offset) => dayKey(today.add(Duration(days: offset)));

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

    Finder byKey(String key) => find.byKey(ValueKey(key));

    /// Reads the week with [read] in it and opens the page [page] makes of
    /// the meals in it.
    Future<void> show(
      WidgetTester tester,
      Widget Function(MealWeek week) page, {
      String? read,
      String calendar = 'write',
    }) async {
      server.calendar = calendar;
      tester.view
        ..physicalSize = const Size(800, 3200)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late MealWeek week;
      await tester.runAsync(() async {
        final api = ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        );
        final rows = await readMealRows(api, read);
        week = mealWeekOf(rows)!;
        await AreaStore(db).replace(mealsArea, rows, idOf: mealRowId);
        await db.writeMeta(
          AreaStore.readAtKey(mealsArea),
          DateTime.now().toUtc().toIso8601String(),
        );
        await db.writeMeta(mealTypesShownKey, jsonEncode(mealTypes));
        await db.batch((b) {
          b.insertAll(db.members, [
            for (final m in server.members)
              MembersCompanion.insert(
                id: Value(m['id'] as int),
                displayName: m['display_name'] as String,
                avatarColor: m['avatar_color'] as String,
              ),
          ]);
        });
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(
                Session(
                  server: Uri.parse('https://yuvomi.test'),
                  credential: server.credential,
                  account: Account(
                    user: const SessionUser(
                      id: 2,
                      username: 'ben',
                      displayName: 'Ben',
                      avatarColor: '#34C759',
                    ),
                    modules: {'meals': 'write', 'calendar': calendar},
                  ),
                ),
              ),
            ),
            databaseProvider.overrideWithValue(db),
            httpClientFactoryProvider.overrideWithValue(() => server.client),
            householdZoneProvider.overrideWith((ref) => Stream.value(_zone)),
            reminderNotifierProvider.overrideWithValue(FakeNotifier()),
            backgroundJobsProvider.overrideWithValue(FakeJobs()),
          ],
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: Text('Dahinter')),
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
        await db.close();
      });
      await settle(tester);
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .push(MaterialPageRoute<void>(builder: (_) => page(week)))
          .ignore();
      await settle(tester);
    }

    Widget newMeal(String day) => MealFormScreen(date: day, type: 'dinner');
    Widget Function(MealWeek) formOf(int id) => (week) {
      final meal = week.meals.firstWhere((m) => m.id == id);
      return MealFormScreen(meal: meal, date: meal.date, type: meal.type);
    };

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder.first);
      await tester.tap(finder.first);
      await settle(tester);
    }

    Future<void> type(WidgetTester tester, String key, String text) async {
      await tester.ensureVisible(byKey(key));
      await tester.enterText(byKey(key), text);
      await settle(tester);
    }

    /// Answers the time picker, which is open, with [hour] and [minute].
    Future<void> pickTime(
      WidgetTester tester,
      String hour,
      String minute,
    ) async {
      await tap(tester, find.byIcon(Icons.keyboard_outlined));
      final fields = find.descendant(
        of: find.byType(TimePickerDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.at(0), hour);
      await tester.enterText(fields.at(1), minute);
      await tap(tester, find.text('OK'));
    }

    /// Puts the meal on the day [offset] days from today.
    Future<void> moveTo(WidgetTester tester, int offset) async {
      await tap(tester, byKey('meal date'));
      await tap(tester, find.byIcon(Icons.edit_outlined));
      final to = today.add(Duration(days: offset));
      await tester.enterText(
        find.descendant(
          of: find.byType(DatePickerDialog),
          matching: find.byType(TextField),
        ),
        '${'${to.day}'.padLeft(2, '0')}.${'${to.month}'.padLeft(2, '0')}.'
        '${to.year}',
      );
      await tap(tester, find.text('OK'));
    }

    String subtitle(WidgetTester tester, String key) =>
        (tester.widget<ListTile>(byKey(key)).subtitle! as Text).data!;
    Map<String, dynamic> meal(int id) =>
        server.meals.firstWhere((m) => m['id'] == id);
    List<Map<String, dynamic>> remindersOf(int id) => [
      for (final r in server.reminders.values)
        if (r['entity_type'] == 'meal' && r['entity_id'] == id) r,
    ];

    testWidgets('a meal is planned with a time, a duration and a reminder', (
      tester,
    ) async {
      await show(tester, (_) => newMeal(day(2)));
      expect(subtitle(tester, 'meal start'), 'wie üblich (18:30)');
      await tap(tester, byKey('meal type lunch'));
      expect(subtitle(tester, 'meal start'), 'wie üblich (12:30)');
      await type(tester, 'meal title', 'Braten');
      await tap(tester, byKey('meal start'));
      await pickTime(tester, '19', '15');
      expect(subtitle(tester, 'meal start'), '19:15');

      await type(tester, 'meal minutes', '0');
      await tap(tester, byKey('meal save'));
      expect(
        find.text('Gib eine Dauer von 1 bis 1440 Minuten ein.'),
        findsOneWidget,
      );
      await type(tester, 'meal minutes', '1441');
      await tap(tester, byKey('meal save'));
      expect(server.meals, isEmpty);
      await type(tester, 'meal minutes', '90');

      await tap(tester, byKey('meal remind'));
      // It begins with the meal.
      expect(subtitle(tester, 'meal remind time'), '19:15');
      await tap(tester, byKey('meal remind time'));
      await pickTime(tester, '08', '30');
      await type(tester, 'meal remind note', 'Fleisch auftauen');
      await tap(tester, byKey('meal save'));

      expect(find.text('Mahlzeit gespeichert.'), findsOneWidget);
      final saved = server.meals.single;
      expect((saved['start_time'], saved['duration_minutes']), ('19:15', 90));
      final reminder = remindersOf(saved['id'] as int).single;
      expect(reminder['note'], 'Fleisch auftauen');
      final at = DateTime.parse('${reminder['remind_at']}Z');
      expect(
        wallClockAt(at, zone: _zone),
        DateTime.parse('${day(2)}T08:30:00Z'),
      );
    });

    testWidgets('untouched, the usual time and no reminder are written', (
      tester,
    ) async {
      await show(tester, (_) => newMeal(day(2)));
      await type(tester, 'meal title', 'Brot');
      await tap(tester, byKey('meal save'));
      final saved = server.meals.single;
      expect((saved['start_time'], saved['duration_minutes']), (null, null));
      expect(server.requests.where((r) => r.contains('/reminders')), [
        for (final r in server.requests)
          if (r.startsWith('GET /reminders')) r,
      ]);
    });

    testWidgets('a time of its own goes back to the usual one', (tester) async {
      final id = server.addMeal(day(2), 'dinner', 'Brot');
      meal(id).addAll({'start_time': '20:00', 'duration_minutes': 45});
      await show(tester, formOf(id), read: day(2));
      expect(subtitle(tester, 'meal start'), '20:00');
      await tap(tester, byKey('meal start clear'));
      await type(tester, 'meal minutes', '');
      await tap(tester, byKey('meal save'));
      expect(
        (meal(id)['start_time'], meal(id)['duration_minutes']),
        (null, null),
      );
    });

    testWidgets('for a series only a time changed goes to every week', (
      tester,
    ) async {
      final first = server.addMeal(
        day(2),
        'lunch',
        'Suppe',
        recurring: true,
        series: 7,
      );
      final next = server.addMeal(
        day(9),
        'lunch',
        'Suppe',
        recurring: true,
        series: 7,
      );
      meal(first).addAll({'start_time': '12:00', 'duration_minutes': 20});
      meal(next).addAll({'start_time': '13:00', 'duration_minutes': 25});
      await show(tester, formOf(first), read: day(2));
      expect(subtitle(tester, 'meal start'), '12:00');
      await tap(tester, byKey('meal scope series'));
      // What the series has, which knows no time of its own.
      expect(subtitle(tester, 'meal start'), 'wie üblich (12:30)');
      await type(tester, 'meal minutes', '40');
      await tap(tester, byKey('meal save'));
      expect(
        [
          for (final id in [first, next])
            (meal(id)['start_time'], meal(id)['duration_minutes']),
        ],
        [('12:00', 40), ('13:00', 40)],
      );
    });

    testWidgets('an untouched reminder is not written again', (tester) async {
      final id = server.addMeal(day(2), 'dinner', 'Braten');
      final at = momentOfClock(DateTime.parse('${day(1)}T17:00:00Z'), _zone);
      server.addReminder('meal', id, at, {'created_by': 2, 'note': 'Auftauen'});
      await show(tester, formOf(id), read: day(2));
      expect(subtitle(tester, 'meal remind time'), '17:00');
      expect(find.text('Auftauen'), findsOneWidget);
      // Untouched it is not written again, or it would go out twice.
      await type(tester, 'meal title', 'Sauerbraten');
      await tap(tester, byKey('meal save'));
      expect(find.text('Mahlzeit aktualisiert.'), findsOneWidget);
      expect(server.requests, isNot(contains('POST /reminders')));
      expect(remindersOf(id), hasLength(1));
    });

    testWidgets('a reminder moves with its meal, and the server does it', (
      tester,
    ) async {
      final id = server.addMeal(day(2), 'dinner', 'Braten');
      final at = momentOfClock(DateTime.parse('${day(1)}T17:00:00Z'), _zone);
      server.addReminder('meal', id, at, {'created_by': 2});
      await show(tester, formOf(id), read: day(2));
      final before = subtitle(tester, 'meal remind day');
      await moveTo(tester, 5);
      expect(subtitle(tester, 'meal remind day'), isNot(before));
      expect(subtitle(tester, 'meal remind time'), '17:00');
      await tap(tester, byKey('meal save'));
      expect(server.requests, isNot(contains('POST /reminders')));
      final moved = DateTime.parse('${remindersOf(id).single['remind_at']}Z');
      expect(
        wallClockAt(moved, zone: _zone),
        DateTime.parse('${day(4)}T17:00:00Z'),
      );
    });

    testWidgets('a reminder that is over does not keep a meal from being '
        'saved', (tester) async {
      final id = server.addMeal(day(2), 'dinner', 'Braten');
      final over = DateTime.now().subtract(const Duration(days: 1));
      server.addReminder('meal', id, over, {'created_by': 2});
      await show(tester, formOf(id), read: day(2));
      await type(tester, 'meal title', 'Sauerbraten');
      await tap(tester, byKey('meal save'));
      expect(meal(id)['title'], 'Sauerbraten');
      expect(server.requests, isNot(contains('POST /reminders')));
    });

    testWidgets('switched off, the reminder goes', (tester) async {
      final id = server.addMeal(day(2), 'dinner', 'Braten');
      server.addReminder(
        'meal',
        id,
        DateTime.now().add(const Duration(days: 1)),
        {'created_by': 2},
      );
      await show(tester, formOf(id), read: day(2));
      await tap(tester, byKey('meal remind'));
      await tap(tester, byKey('meal save'));
      expect(remindersOf(id), isEmpty);
    });

    testWidgets('a meal is saved also where its reminder is not', (
      tester,
    ) async {
      await show(tester, (_) => newMeal(day(2)));
      await type(tester, 'meal title', 'Braten');
      await tap(tester, byKey('meal remind'));
      server.calendar = 'read';
      await tap(tester, byKey('meal save'));
      expect(
        find.text('Die Mahlzeit ist gespeichert, die Erinnerung nicht.'),
        findsOneWidget,
      );
      expect(server.meals, hasLength(1));
      expect(find.byType(MealFormScreen), findsNothing);
    });

    testWidgets('reading the calendar only, a reminder shows and stays', (
      tester,
    ) async {
      final id = server.addMeal(day(2), 'dinner', 'Braten');
      server.addReminder(
        'meal',
        id,
        DateTime.now().add(const Duration(days: 1)),
        {'created_by': 2},
      );
      await show(tester, formOf(id), read: day(2), calendar: 'read');
      expect(
        tester.widget<SwitchListTile>(byKey('meal remind')).onChanged,
        isNull,
      );
      expect(
        find.textContaining('Erinnerungen gehören zum Kalender'),
        findsOneWidget,
      );
    });

    testWidgets('without the calendar there is no reminder', (tester) async {
      await show(tester, (_) => newMeal(day(2)), calendar: 'none');
      expect(byKey('meal start'), findsOneWidget);
      expect(byKey('meal remind'), findsNothing);
    });

    testWidgets('an older server is asked for neither', (tester) async {
      server.version = '2.95.0';
      await show(tester, (_) => newMeal(day(2)));
      expect(byKey('meal start'), findsNothing);
      expect(byKey('meal remind'), findsNothing);
      await type(tester, 'meal title', 'Brot');
      await tap(tester, byKey('meal save'));
      expect(server.meals, hasLength(1));
    });

    testWidgets('the series has a meal on that day already', (tester) async {
      final id = server.addMeal(
        day(2),
        'lunch',
        'Suppe',
        recurring: true,
        series: 7,
      );
      server.addMeal(day(3), 'lunch', 'Suppe', recurring: true, series: 7);
      await show(tester, formOf(id), read: day(2));
      await moveTo(tester, 3);
      await tap(tester, byKey('meal save'));
      expect(
        find.textContaining('steht schon eine Mahlzeit dieser Serie'),
        findsOneWidget,
      );
    });

    testWidgets('card and reading view show time, duration and reminder', (
      tester,
    ) async {
      final id = server.addMeal(day(2), 'dinner', 'Braten');
      meal(id).addAll({'start_time': '19:15', 'duration_minutes': 90});
      final at = momentOfClock(DateTime.parse('${day(1)}T17:00:00Z'), _zone);
      server.addReminder('meal', id, at, {'created_by': 2, 'note': 'Auftauen'});
      await show(
        tester,
        (week) => Scaffold(body: MealCard(meal: week.meals.single)),
        read: day(2),
      );
      expect(find.text('19:15–20:45'), findsOneWidget);
      expect(find.byIcon(Icons.notifications_outlined), findsOneWidget);
      await tap(tester, byKey('meal $id'));
      expect(find.text('90 Min.'), findsOneWidget);
      expect(find.textContaining('17:00 · Auftauen'), findsOneWidget);
    });
  });
}
