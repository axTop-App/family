import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/today/day_notes.dart';
import 'package:yuvomi_mobile/features/today/today_sheet.dart';

import '../support/events.dart';
import '../support/zones.dart';

var _nextTaskId = 1;

TaskRow task(
  String title, {
  String? due,
  String? time,
  String priority = 'none',
  String status = 'open',
  List<int> assignees = const [],
  int? parent,
  bool pendingDelete = false,
}) => TaskRow(
  id: _nextTaskId++,
  parentId: parent,
  title: title,
  category: 'misc',
  priority: priority,
  status: status,
  dueDate: due,
  dueTime: time,
  assigneeIds: jsonEncode(assignees),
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
  pendingDelete: pendingDelete,
);

void main() {
  const berlin = 'Europe/Berlin';
  const today = '2026-11-25';
  const ada = (id: 1, name: 'Ada', color: '#FF2D55');
  const ben = (id: 2, name: 'Ben', color: '#0A84FF');
  final inBerlin = deviceIn(berlin);

  TodaySheet sheet({
    List<CalendarEventRow> events = const [],
    List<TaskRow> tasks = const [],
    List<int> openPerList = const [],
    DayNotes notes = const DayNotes(),
    bool onlyMine = false,
    int? me = 1,
    bool calendar = true,
    bool tasksReadable = true,
    bool shopping = true,
    String day = today,
  }) => composeToday(
    today: day,
    events: placeEvents(events, zone: berlin, clock: inBerlin),
    tasks: tasks,
    openPerList: openPerList,
    notes: notes,
    onlyMine: onlyMine,
    me: me,
    canReadCalendar: calendar,
    canReadTasks: tasksReadable,
    canReadShopping: shopping,
  );

  List<String> titles(List<PlacedEvent> events) => [
    for (final e in events) e.event.title,
  ];
  List<String> names(List<TaskRow> tasks) => [for (final t in tasks) t.title];

  group('the parts of the day', () {
    test('are all there on a day with everything', () {
      final s = sheet(
        events: [
          event('Zahnarzt', '2026-11-25T11:00'),
          event('Elternabend', '2026-11-26T19:00'),
        ],
        tasks: [task('Müll rausbringen', due: today)],
        openPerList: [3],
        notes: const DayNotes(
          pickups: [WastePickup(day: today, name: 'Gelbe Tonne')],
        ),
      );
      expect(titles(s.events), ['Zahnarzt']);
      expect(names(s.tasks), ['Müll rausbringen']);
      expect(s.hasNotes, isTrue);
      expect(titles(s.tomorrowEvents), ['Elternabend']);
      expect(s.isEmpty, isFalse);
      expect((s.today, s.tomorrow), (today, '2026-11-26'));
    });

    test('are only the tasks on a day with nothing else', () {
      final s = sheet(tasks: [task('Müll rausbringen', due: today)]);
      expect(s.events, isEmpty);
      expect(s.hasNotes, isFalse);
      expect(s.tomorrowEvents, isEmpty);
      expect(names(s.tasks), ['Müll rausbringen']);
      expect(s.isEmpty, isFalse);
    });

    test('are none on a day without anything', () {
      expect(sheet().isEmpty, isTrue);
      expect(
        sheet(
          events: [event('Übermorgen', '2026-11-27T10:00')],
          tasks: [
            task('Später', due: '2026-11-26'),
            task('Irgendwann'),
          ],
          openPerList: [0, 0],
        ).isEmpty,
        isTrue,
      );
    });
  });

  group("today's appointments", () {
    test('are the ones that take place today, in the order of the day', () {
      final s = sheet(
        events: [
          event('Abends', '2026-11-25T19:00'),
          event('Gestern', '2026-11-24T19:00'),
          event('Morgens', '2026-11-25T08:00'),
          event(
            'Geburtstag: Oma Hilde',
            '2026-11-25',
            allDay: true,
            birthdayName: 'Oma Hilde',
            birthdayDate: '1950-11-25',
            birthdayKind: 'birthday',
          ),
        ],
      );
      expect(titles(s.events), ['Geburtstag: Oma Hilde', 'Morgens', 'Abends']);
    });

    test('include a holiday that began yesterday and ends tomorrow', () {
      final s = sheet(
        events: [
          event('Urlaub', '2026-11-24', end: '2026-11-26', allDay: true),
        ],
      );
      expect(titles(s.events), ['Urlaub']);
      expect(timeOnDay(s.events.single.span, today), isA<WholeDay>());
    });

    test('include what runs over from last night, until its end', () {
      final s = sheet(
        events: [event('Feier', '2026-11-24T22:00', end: '2026-11-25T02:00')],
      );
      final time = timeOnDay(s.events.single.span, today);
      expect(time, isA<UntilTime>());
      expect((time as UntilTime).end.hour, 2);
    });

    test('leave out what was called off', () {
      final s = sheet(
        events: [
          event('Training', '2026-11-25T18:00', providerStatus: 'CANCELLED'),
          event(
            'Morgen abgesagt',
            '2026-11-26T18:00',
            providerStatus: 'CANCELLED',
          ),
          event('Zahnarzt', '2026-11-25T11:00'),
        ],
      );
      expect(titles(s.events), ['Zahnarzt']);
      expect(s.tomorrowEvents, isEmpty);
    });

    test('keep one that is over, to step back', () {
      final s = sheet(
        events: [
          event('Zahnarzt', '2026-11-25T11:00', end: '2026-11-25T12:00'),
        ],
      );
      expect(titles(s.events), ['Zahnarzt']);
      // 12:30 in Berlin.
      final afterwards = DateTime.utc(2026, 11, 25, 11, 30);
      expect(isOver(s.events.single.span, afterwards), isTrue);
      expect(
        isOver(s.events.single.span, DateTime.utc(2026, 11, 25, 10, 30)),
        isFalse,
      );
    });
  });

  group("today's tasks", () {
    test('are the open ones due today or overdue, the overdue ones '
        'first, then by time and priority', () {
      final s = sheet(
        tasks: [
          task('Heute ohne Zeit', due: today),
          task('Heute dringend', due: today, priority: 'urgent'),
          task('Heute um acht', due: today, time: '08:00'),
          task('Seit vorgestern', due: '2026-11-23'),
          task('Seit gestern', due: '2026-11-24', time: '18:00'),
        ],
      );
      expect(names(s.tasks), [
        'Seit vorgestern',
        'Seit gestern',
        'Heute um acht',
        'Heute dringend',
        'Heute ohne Zeit',
      ]);
    });

    test('leave out what is due later, has no date, is done, is a '
        'subtask or is being deleted', () {
      final s = sheet(
        tasks: [
          task('Morgen', due: '2026-11-26'),
          task('Ohne Datum'),
          task('Erledigt', due: today, status: 'done'),
          task('Unteraufgabe', due: today, parent: 99),
          task('Wird gelöscht', due: today, pendingDelete: true),
          task('In Arbeit', due: today, status: 'in_progress'),
        ],
      );
      expect(names(s.tasks), ['In Arbeit']);
    });
  });

  group('collections', () {
    test('of today and of tomorrow stand apart', () {
      final s = sheet(
        notes: const DayNotes(
          pickups: [
            WastePickup(day: today, name: 'Gelbe Tonne'),
            WastePickup(day: '2026-11-26', name: 'Papier'),
          ],
        ),
      );
      expect([for (final p in s.pickupsToday) p.name], ['Gelbe Tonne']);
      expect([for (final p in s.pickupsTomorrow) p.name], ['Papier']);
      expect(s.hasNotes, isTrue);
    });

    test('are none when nothing is collected or the account may not read '
        'the module, for which the server sends none', () {
      expect(sheet().pickupsToday, isEmpty);
      expect(sheet().pickupsTomorrow, isEmpty);
    });

    test('learned yesterday for the next day stand under today', () {
      // Read on the 24th: "tomorrow, the 25th". Opened on the 25th without
      // a connection.
      const kept = DayNotes(
        pickups: [
          WastePickup(day: '2026-11-24', name: 'Restmüll'),
          WastePickup(day: '2026-11-25', name: 'Gelbe Tonne'),
        ],
      );
      final s = sheet(notes: kept);
      expect([for (final p in s.pickupsToday) p.name], ['Gelbe Tonne']);
      expect(s.pickupsTomorrow, isEmpty);
    });

    test('and shifts read for an earlier day are not shown days later', () {
      const kept = DayNotes(
        pickups: [
          WastePickup(day: '2026-11-22', name: 'Restmüll'),
          WastePickup(day: '2026-11-23', name: 'Gelbe Tonne'),
        ],
        shifts: [Shift(day: '2026-11-22', name: 'Frühschicht')],
      );
      final s = sheet(notes: kept);
      expect(s.pickupsToday, isEmpty);
      expect(s.pickupsTomorrow, isEmpty);
      expect(s.shifts, isEmpty);
      expect(s.isEmpty, isTrue);
    });
  });

  group('the own shift', () {
    test('of today is named with its times', () {
      final s = sheet(
        notes: const DayNotes(
          shifts: [
            Shift(
              day: today,
              name: 'Frühschicht',
              start: '06:00',
              end: '14:00',
            ),
            Shift(day: '2026-11-24', name: 'Spätschicht'),
          ],
        ),
      );
      final shift = s.shifts.single;
      expect(
        (shift.name, shift.start, shift.end),
        ('Frühschicht', '06:00', '14:00'),
      );
    });

    test('keeps that it ends tomorrow', () {
      final s = sheet(
        notes: const DayNotes(
          shifts: [
            Shift(
              day: today,
              name: 'Nachtschicht',
              start: '22:00',
              end: '06:00',
              crossesMidnight: true,
            ),
          ],
        ),
      );
      expect(s.shifts.single.crossesMidnight, isTrue);
    });

    test('is none without one today', () {
      expect(sheet().shifts, isEmpty);
    });
  });

  group('open shopping', () {
    test('counts the items and the lists that have any', () {
      expect(sheet(openPerList: [3]).shopping, (items: 3, lists: 1));
      expect(sheet(openPerList: [3, 0, 2]).shopping, (items: 5, lists: 2));
    });

    test('is nothing when all is ticked off, there are no lists or the '
        'account may not read them', () {
      expect(sheet(openPerList: [0, 0]).shopping, isNull);
      expect(sheet().shopping, isNull);
      expect(sheet(openPerList: [3], shopping: false).shopping, isNull);
    });
  });

  group("tomorrow's appointments", () {
    test('follow the same rules as today\'s', () {
      final s = sheet(
        events: [
          event('Abends', '2026-11-26T19:00'),
          event('Morgens', '2026-11-26T08:00'),
          event('Wandertag', '2026-11-26', allDay: true),
          event('Übermorgen', '2026-11-27T08:00'),
        ],
      );
      expect(titles(s.tomorrowEvents), ['Wandertag', 'Morgens', 'Abends']);
      expect(s.events, isEmpty);
      expect(s.isEmpty, isFalse);
    });

    test('do not repeat what already stands under today', () {
      final s = sheet(
        events: [
          event('Urlaub', '2026-11-25', end: '2026-11-27', allDay: true),
          event('Feier', '2026-11-25T22:00', end: '2026-11-26T02:00'),
          event('Elternabend', '2026-11-26T19:00'),
        ],
      );
      expect(titles(s.events), ['Urlaub', 'Feier']);
      expect(titles(s.tomorrowEvents), ['Elternabend']);
    });
  });

  group('the filter "Mine"', () {
    final events = [
      event('Elternabend', '2026-11-25T19:00', assignees: [ada, ben]),
      event('Bens Training', '2026-11-25T17:00', assignees: [ben]),
      event('Zahnarzt', '2026-11-25T11:00'),
      event('Adas Kurs', '2026-11-26T10:00', assignees: [ada]),
      event('Bens Kurs', '2026-11-26T10:00', assignees: [ben]),
    ];
    final tasks = [
      task('Adas Aufgabe', due: today, assignees: [1]),
      task('Bens Aufgabe', due: today, assignees: [2]),
      task('Niemandes Aufgabe', due: today),
    ];
    const notes = DayNotes(
      pickups: [WastePickup(day: today, name: 'Gelbe Tonne')],
      shifts: [Shift(day: today, name: 'Frühschicht')],
    );

    test('keeps the appointments and tasks assigned to the person', () {
      final s = sheet(
        events: events,
        tasks: tasks,
        notes: notes,
        openPerList: [3],
        onlyMine: true,
      );
      expect(titles(s.events), ['Elternabend']);
      expect(titles(s.tomorrowEvents), ['Adas Kurs']);
      expect(names(s.tasks), ['Adas Aufgabe']);
    });

    test('leaves collections, shift and shopping as they are', () {
      final s = sheet(
        events: events,
        tasks: tasks,
        notes: notes,
        openPerList: [3],
        onlyMine: true,
      );
      expect(s.pickupsToday, hasLength(1));
      expect(s.shifts, hasLength(1));
      expect(s.shopping, (items: 3, lists: 1));
    });

    test('can leave nothing over', () {
      final s = sheet(
        events: [
          event('Bens Training', '2026-11-25T17:00', assignees: [ben]),
        ],
        tasks: [
          task('Bens Aufgabe', due: today, assignees: [2]),
        ],
        onlyMine: true,
      );
      expect(s.isEmpty, isTrue);
    });
  });

  group('areas the account may not read', () {
    final events = [
      event('Zahnarzt', '2026-11-25T11:00'),
      event('Elternabend', '2026-11-26T19:00'),
    ];
    final tasks = [task('Müll rausbringen', due: today)];
    const notes = DayNotes(
      pickups: [WastePickup(day: today, name: 'Gelbe Tonne')],
    );

    test('without the calendar the appointments of both days are gone', () {
      final s = sheet(
        events: events,
        tasks: tasks,
        notes: notes,
        openPerList: [3],
        calendar: false,
      );
      expect(s.events, isEmpty);
      expect(s.tomorrowEvents, isEmpty);
      expect(names(s.tasks), ['Müll rausbringen']);
      expect(s.pickupsToday, hasLength(1));
      expect(s.shopping, isNotNull);
    });

    test('without the tasks their part is gone', () {
      final s = sheet(events: events, tasks: tasks, tasksReadable: false);
      expect(s.tasks, isEmpty);
      expect(titles(s.events), ['Zahnarzt']);
    });

    test('without any area the day is empty', () {
      final s = sheet(
        events: events,
        tasks: tasks,
        openPerList: [3],
        calendar: false,
        tasksReadable: false,
        shopping: false,
      );
      expect(s.isEmpty, isTrue);
    });
  });
}
