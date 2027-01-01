import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_links.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_views.dart';

import '../support/events.dart';
import '../support/zones.dart';

void main() {
  const berlin = 'Europe/Berlin';
  final inBerlin = deviceIn(berlin);
  const ada = (id: 1, name: 'Ada', color: '#FF2D55');
  const ben = (id: 2, name: 'Ben', color: '#0A84FF');

  List<PlacedEvent> place(List<CalendarEventRow> rows) =>
      placeEvents(rows, zone: berlin, clock: inBerlin);

  group('the filter "Mine"', () {
    final all = place([
      event('Elternabend', '2026-11-26T19:00', assignees: [ben, ada]),
      event('Bens Training', '2026-11-26T17:00', assignees: [ben]),
      event('Zahnarzt', '2026-11-25T11:00'),
      event(
        'Geburtstag: Oma Hilde',
        '2026-11-26',
        allDay: true,
        birthdayName: 'Oma Hilde',
        birthdayKind: 'birthday',
      ),
    ]);
    List<String> titles(bool onlyMine, int? me) => [
      for (final e in filterEvents(all, onlyMine: onlyMine, me: me))
        e.event.title,
    ];

    test('keeps what the person is assigned to, wherever in the list', () {
      expect(titles(true, 1), ['Elternabend']);
      expect(titles(true, 2), ['Elternabend', 'Bens Training']);
    });

    test('drops what nobody is assigned to, birthdays too', () {
      expect(titles(true, 1), isNot(contains('Zahnarzt')));
      expect(titles(true, 1), isNot(contains('Geburtstag: Oma Hilde')));
      expect(titles(true, null), isEmpty);
    });

    test('shows everything when it is off', () {
      expect(titles(false, 1), hasLength(4));
    });
  });

  group('the grid of a month', () {
    MonthGrid grid(
      int year,
      int month, {
      int firstWeekday = DateTime.monday,
      List<CalendarEventRow> events = const [],
    }) => buildMonthGrid(
      year: year,
      month: month,
      firstWeekday: firstWeekday,
      events: place(events),
    );
    MonthCell cellOf(MonthGrid g, String day) =>
        g.weeks.expand((w) => w).singleWhere((c) => c.day == day);

    test('is six weeks of seven days, filled up from the neighbours', () {
      // August 2026 starts on a Saturday and needs all six weeks.
      final august = grid(2026, 8);
      expect(august.weeks, hasLength(6));
      expect(august.weeks.every((w) => w.length == 7), isTrue);
      expect(august.weeks.first.first.day, '2026-07-27');
      expect(august.weeks.last.last.day, '2026-09-06');
      expect(cellOf(august, '2026-07-31').inMonth, isFalse);
      expect(cellOf(august, '2026-08-01').inMonth, isTrue);
      expect(cellOf(august, '2026-08-31').inMonth, isTrue);
      expect(cellOf(august, '2026-09-01').inMonth, isFalse);

      // February 2027 is exactly four weeks from a Monday.
      final february = grid(2027, 2);
      expect(february.weeks, hasLength(6));
      expect(february.weeks.first.first.day, '2027-02-01');
      expect(february.weeks.last.last.day, '2027-03-14');
    });

    test('starts the week on Monday or on Sunday', () {
      // 1 November 2026 is a Sunday.
      final monday = grid(2026, 11);
      expect(monday.weekdays, [1, 2, 3, 4, 5, 6, 7]);
      expect(monday.weeks.first.first.day, '2026-10-26');
      expect(monday.weeks.first.last.day, '2026-11-01');

      final sunday = grid(2026, 11, firstWeekday: DateTime.sunday);
      expect(sunday.weekdays, [7, 1, 2, 3, 4, 5, 6]);
      expect(sunday.weeks.first.first.day, '2026-11-01');
      expect(sunday.weeks.first.last.day, '2026-11-07');
    });

    test('marks every day an appointment touches, across the end of the '
        'month', () {
      final holiday = [
        event('Urlaub', '2026-11-28', end: '2026-12-02', allDay: true),
      ];
      final november = grid(2026, 11, events: holiday);
      expect(
        [
          for (final c in november.weeks.expand((w) => w))
            if (c.count > 0) c.day,
        ],
        ['2026-11-28', '2026-11-29', '2026-11-30'],
      );
      // The first days of December show in the grid of November, unmarked.
      expect(cellOf(november, '2026-12-01').count, 0);

      final december = grid(2026, 12, events: holiday);
      expect(
        [
          for (final c in december.weeks.expand((w) => w))
            if (c.count > 0) c.day,
        ],
        ['2026-12-01', '2026-12-02'],
      );
    });

    test('holds three marks in the order of the day and counts the rest', () {
      final busy = grid(
        2026,
        11,
        events: [
          event('E', '2026-11-26T20:00', color: '#000005'),
          event('B', '2026-11-26T08:00', color: '#000002'),
          event('A', '2026-11-26', allDay: true, color: '#000001'),
          event('D', '2026-11-26T19:00'),
          event('C', '2026-11-26T12:00', assignees: [ada]),
          event('Allein', '2026-11-27T12:00', color: '#00000A'),
        ],
      );
      final full = cellOf(busy, '2026-11-26');
      expect(full.marks, ['#000001', '#000002', '#FF2D55']);
      expect(full.more, 2);
      expect(full.count, 5);
      final one = cellOf(busy, '2026-11-27');
      expect(one.marks, ['#00000A']);
      expect(one.more, 0);
      expect(cellOf(busy, '2026-11-25').count, 0);
    });

    test('has thin bands beside the entries, each at one height through its '
        'week', () {
      final cells = grid(
        2026,
        11,
        events: [
          event(
            'Früh',
            '2026-11-23',
            end: '2026-11-24',
            allDay: true,
            marker: true,
            id: 1,
          ),
          event(
            'Lang',
            '2026-11-24',
            end: '2026-12-01',
            allDay: true,
            marker: true,
            id: 2,
          ),
          event(
            'Spät',
            '2026-11-26',
            end: '2026-11-27',
            allDay: true,
            marker: true,
            id: 3,
          ),
          event('Zahnarzt', '2026-11-26T09:00', color: '#000001'),
        ],
      );
      List<int?> lanes(String day) => [
        for (final band in cellOf(cells, day).bands) band?.event.eventId,
      ];
      expect(lanes('2026-11-23'), [1, null]);
      expect(lanes('2026-11-24'), [1, 2]);
      expect(lanes('2026-11-25'), [null, 2]);
      expect(lanes('2026-11-26'), [3, 2]);
      expect(lanes('2026-11-28'), [null, 2]);
      // The next week is laid out anew.
      expect(lanes('2026-11-30'), [2]);
      // A day of the next month shows nothing, as with the entries.
      expect(lanes('2026-12-01'), isEmpty);

      final day = cellOf(cells, '2026-11-26');
      expect(day.marks, ['#000001']);
      expect(day.more, 0);
      expect(day.count, 3);
    });
  });

  group('the list from today', () {
    /// One line per day: the day and the titles under it.
    List<String> agenda(
      List<CalendarEventRow> rows, {
      String today = '2026-11-30',
      String until = '2027-11-30',
    }) => [
      for (final day in buildAgenda(
        today: today,
        until: until,
        events: place(rows),
      ))
        '${day.day}: ${[for (final e in day.events) e.event.title].join(', ')}',
    ];

    test('has the days with their appointments, the next ones first, and '
        'no day without any', () {
      expect(
        agenda([
          event('Später', '2027-03-01T10:00'),
          event('Abends', '2026-11-30T19:00'),
          event('Morgens', '2026-11-30T08:00'),
          event('Übermorgen', '2026-12-02T09:00'),
        ]),
        [
          '2026-11-30: Morgens, Abends',
          '2026-12-02: Übermorgen',
          '2027-03-01: Später',
        ],
      );
    });

    test('has an appointment of several days once: under today when it has '
        'begun, on its first day otherwise', () {
      final rows = [
        event('Urlaub', '2026-11-28', end: '2026-12-02', allDay: true),
        event('Skifahren', '2027-01-02', end: '2027-01-09', allDay: true),
        event('Feier', '2026-11-29T22:00', end: '2026-11-30T02:00'),
      ];
      expect(agenda(rows), [
        '2026-11-30: Urlaub, Feier',
        '2027-01-02: Skifahren',
      ]);
      // The holiday keeps its own first and last day for the line.
      final running = buildAgenda(
        today: '2026-11-30',
        until: '2027-11-30',
        events: place(rows),
      ).first.events.first;
      expect(
        (running.span.firstDay, running.span.lastDay),
        ('2026-11-28', '2026-12-02'),
      );
    });

    test('leaves out what is over and what lies beyond its end', () {
      expect(
        agenda([
          event('Gestern', '2026-11-29T10:00'),
          event('Vorbei', '2026-11-20', end: '2026-11-29', allDay: true),
          event('Zu weit', '2027-12-01T10:00'),
          event('Letzter Tag', '2027-11-30T10:00'),
        ]),
        ['2027-11-30: Letzter Tag'],
      );
    });

    test('is empty without anything ahead', () {
      expect(agenda([event('Gestern', '2026-11-29T10:00')]), isEmpty);
      expect(agenda([]), isEmpty);
    });
  });

  group('handing over to the web app', () {
    final server = Uri.parse('http://10.0.2.2:3055');

    test('opens a single appointment by its id and day', () {
      final single = place([event('Elternabend', '2026-11-26T19:00', id: 2)])
          .single;
      expect(
        '${webCalendarEvent(server, single)}',
        'http://10.0.2.2:3055/calendar?open=2&date=2026-11-26',
      );
    });

    test('opens an occurrence of a series by the id of its row and its '
        'own day', () {
      final [regular, moved] = place([
        event(
          'Schwimmen',
          '2026-12-15T16:00',
          id: 5,
          seriesId: 5,
          occurrence: '2026-12-15T16:00:00',
        ),
        event(
          'Schwimmen (Halle B)',
          '2026-12-01T17:30',
          id: 8,
          seriesId: 5,
          occurrence: '2026-12-01T16:00:00',
        ),
      ]);
      expect(
        '${webCalendarEvent(server, regular)}',
        'http://10.0.2.2:3055/calendar?open=5&date=2026-12-15',
      );
      expect(
        '${webCalendarEvent(server, moved)}',
        'http://10.0.2.2:3055/calendar?open=8&date=2026-12-01',
      );
    });
  });
}
