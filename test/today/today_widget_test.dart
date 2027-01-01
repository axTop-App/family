import 'dart:convert';
import 'dart:ui';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart'
    show dayNotesKey, householdTimezoneKey;
import 'package:yuvomi_mobile/core/today/day_notes.dart';
import 'package:yuvomi_mobile/features/today/today_sheet.dart';
import 'package:yuvomi_mobile/features/today/today_widget.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/events.dart';
import '../support/zones.dart';

class RecordingSink implements TodayWidgetSink {
  final shown = <TodayWidgetData?>[];
  bool broken = false;

  @override
  Future<void> show(TodayWidgetData? data) async {
    if (broken) throw StateError('no widget');
    shown.add(data);
  }
}

/// The widget "Today": the lines of a day, and what the app puts down for
/// today and tomorrow.
void main() {
  setUpAll(initializeDateFormatting);

  const berlin = 'Europe/Berlin';
  const today = '2026-11-25';
  const tomorrow = '2026-11-26';
  final inBerlin = deviceIn(berlin);
  final german = lookupAppLocalizations(const Locale('de'));
  final english = lookupAppLocalizations(const Locale('en'));
  // Noon in Berlin on the 25th.
  final noon = DateTime(2026, 11, 25, 12);

  var nextTask = 1;
  TaskRow task(String title, {String? due, String status = 'open'}) => TaskRow(
    id: nextTask++,
    title: title,
    category: 'misc',
    priority: 'none',
    status: status,
    dueDate: due,
    assigneeIds: jsonEncode(const <int>[]),
    isRecurring: false,
    recurrenceFromCompletion: false,
    rotationPool: '[]',
    points: 0,
    visibility: 'all',
    locked: false,
    countdown: false,
    isRoutine: false,
    tags: '[]',
    externalSource: 'local',
    pendingDelete: false,
  );

  TodaySheet sheet({
    List<CalendarEventRow> events = const [],
    List<TaskRow> tasks = const [],
    List<int> openPerList = const [],
    DayNotes notes = const DayNotes(),
    String day = today,
  }) => composeToday(
    today: day,
    events: placeEvents(events, zone: berlin, clock: inBerlin),
    tasks: tasks,
    openPerList: openPerList,
    notes: notes,
    onlyMine: false,
    me: 1,
    canReadCalendar: true,
    canReadTasks: true,
    canReadShopping: true,
  );

  group('the lines of a day', () {
    test('a full day: shift, collections, appointments with their time, '
        'tasks, shopping', () {
      final lines = todayWidgetLines(
        sheet(
          events: [
            event('Zahnarzt', '2026-11-25T09:00', end: '2026-11-25T09:45'),
            event('Wandertag', '2026-11-25', allDay: true),
          ],
          tasks: [task('Müll rausbringen', due: today)],
          openPerList: [3, 2],
          notes: const DayNotes(
            pickups: [
              WastePickup(day: today, name: 'Gelbe Tonne'),
              WastePickup(day: tomorrow, name: 'Papier'),
              WastePickup(day: tomorrow, name: 'Bio'),
            ],
            shifts: [
              Shift(
                day: today,
                name: 'Frühschicht',
                start: '06:00',
                end: '14:00',
              ),
            ],
          ),
        ),
        german,
      );
      expect(lines, [
        'Schicht: Frühschicht · 06:00 – 14:00',
        'Abholung heute: Gelbe Tonne',
        'Abholung morgen: Papier, Bio',
        'Ganztägig  Wandertag',
        '09:00 – 09:45  Zahnarzt',
        '• Müll rausbringen',
        'Einkauf: 5 Artikel offen',
      ]);
    });

    test('an overdue task comes before the one of today, a done one is '
        'left out', () {
      final lines = todayWidgetLines(
        sheet(
          tasks: [
            task('Heute fällig', due: today),
            task('Seit gestern', due: '2026-11-24'),
            task('Erledigt', due: today, status: 'done'),
            task('Erst morgen', due: tomorrow),
          ],
        ),
        german,
      );
      expect(lines, ['• Seit gestern', '• Heute fällig']);
    });

    test('a day without anything says so', () {
      expect(todayWidgetLines(sheet(), german), ['Heute steht nichts an']);
    });

    test('more than eight lines end in a count of the rest', () {
      final lines = todayWidgetLines(
        sheet(
          tasks: [for (var i = 1; i <= 12; i++) task('Aufgabe $i', due: today)],
        ),
        german,
      );
      expect(lines, hasLength(8));
      expect(lines.take(7), [for (var i = 1; i <= 7; i++) '• Aufgabe $i']);
      expect(lines.last, '+ 5 weitere');
    });

    test('exactly eight lines stand as they are', () {
      final lines = todayWidgetLines(
        sheet(
          tasks: [for (var i = 1; i <= 8; i++) task('Aufgabe $i', due: today)],
        ),
        german,
      );
      expect(lines, hasLength(8));
      expect(lines.last, '• Aufgabe 8');
    });

    test('in English', () {
      final lines = todayWidgetLines(
        sheet(
          events: [event('Dentist', '2026-11-25', allDay: true)],
          openPerList: [1],
          notes: const DayNotes(
            pickups: [WastePickup(day: today, name: 'Paper')],
            shifts: [Shift(day: today, name: 'Early')],
          ),
        ),
        english,
      );
      expect(lines, [
        'Shift: Early',
        'Collection today: Paper',
        'All day  Dentist',
        'Shopping: 1 item to buy',
      ]);
    });
  });

  group('what the app puts down', () {
    late AppDatabase db;
    late RecordingSink sink;

    Session session({String calendar = 'write'}) => Session(
      server: Uri.parse('https://yuvomi.test'),
      credential: 'secret',
      account: Account(
        user: const SessionUser(
          id: 1,
          username: 'ada',
          displayName: 'Ada',
          avatarColor: '#FF2D55',
        ),
        modules: {'shopping': 'write', 'tasks': 'write', 'calendar': calendar},
      ),
    );

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      sink = RecordingSink();
      await db.writeMeta(householdTimezoneKey, berlin);
      await db
          .into(db.calendarEvents)
          .insert(event('Zahnarzt', '2026-11-25T09:00'));
      await db
          .into(db.calendarEvents)
          .insert(event('Elternabend', '2026-11-26T19:00'));
      await db.into(db.tasks).insert(task('Müll rausbringen', due: today));
      await db.into(db.tasks).insert(task('Erst morgen', due: tomorrow));
      await db.writeMeta(
        dayNotesKey,
        const DayNotes(
          pickups: [WastePickup(day: tomorrow, name: 'Papier')],
          shifts: [Shift(day: today, name: 'Frühschicht')],
        ).encode(),
      );
    });

    tearDown(() => db.close());

    Future<TodayWidgetData> read({Session? as}) => readTodayWidget(
      db,
      as ?? session(),
      noon,
      german,
      deviceClock: inBerlin,
    );

    test('today and tomorrow, each as the device knows it', () async {
      final data = await read();
      expect((data.today.day, data.tomorrow.day), (today, tomorrow));
      expect(data.today.lines, [
        'Schicht: Frühschicht',
        'Abholung morgen: Papier',
        '09:00  Zahnarzt',
        '• Müll rausbringen',
      ]);
      // The open task of the day before is overdue then and stays; the
      // shift of that day is not known.
      expect(data.tomorrow.lines, [
        'Abholung heute: Papier',
        '19:00  Elternabend',
        '• Müll rausbringen',
        '• Erst morgen',
      ]);
    });

    test('what is left to buy is counted over all lists', () async {
      final list = await db
          .into(db.shoppingLists)
          .insert(ShoppingListsCompanion.insert(name: 'Wocheneinkauf'));
      for (final (name, checked) in [('Milch', false), ('Brot', true)]) {
        await db
            .into(db.shoppingItems)
            .insert(
              ShoppingItemsCompanion.insert(
                listId: list,
                name: name,
                category: 'Sonstiges',
                isChecked: Value(checked),
              ),
            );
      }
      expect((await read()).today.lines.last, 'Einkauf: 1 Artikel offen');
    });

    test(
      'without the right to the calendar there are no appointments',
      () async {
        final data = await read(as: session(calendar: 'none'));
        expect(data.today.lines, isNot(contains('09:00  Zahnarzt')));
        expect(data.today.lines, contains('• Müll rausbringen'));
      },
    );

    test('a task ticked on the device is gone from the next lines', () async {
      await (db.update(db.tasks)
            ..where((t) => t.title.equals('Müll rausbringen')))
          .write(const TasksCompanion(status: Value('done')));
      expect((await read()).today.lines, isNot(contains('• Müll rausbringen')));
    });

    test('the widget gets the lines of who is signed in', () async {
      await updateTodayWidget(
        db: db,
        session: session(),
        sink: sink,
        clock: () => noon,
        texts: () => german,
        deviceClock: inBerlin,
      );
      expect(sink.shown.single!.today.lines, contains('09:00  Zahnarzt'));
    });

    test('signed out, the widget gets nothing of the household', () async {
      await updateTodayWidget(db: db, session: null, sink: sink);
      expect(sink.shown, [null]);
    });

    test('a widget that cannot be reached fails nothing', () async {
      sink.broken = true;
      await updateTodayWidget(
        db: db,
        session: session(),
        sink: sink,
        clock: () => noon,
        texts: () => german,
      );
      expect(sink.shown, isEmpty);
    });
  });
}
