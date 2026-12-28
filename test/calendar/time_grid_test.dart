import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/calendar/time_grid.dart';

/// Placed on a device in UTC, so the clock shows what is written.
EventSpan _span(String start, [String? end]) => eventSpan(
  start: '${start}Z',
  end: end == null ? null : '${end}Z',
  allDay: false,
  clock: (instant) => instant,
)!;

void main() {
  group('the slot of a day', () {
    test('from start to end', () {
      expect(
        gridSlot(_span('2026-12-21T17:00', '2026-12-21T20:00'), '2026-12-21'),
        (start: 17 * 60, end: 20 * 60),
      );
    });

    test('an hour without an end, half an hour at least', () {
      expect(gridSlot(_span('2026-12-21T09:15'), '2026-12-21'), (
        start: 555,
        end: 615,
      ));
      expect(
        gridSlot(_span('2026-12-21T09:00', '2026-12-21T09:10'), '2026-12-21'),
        (start: 540, end: 570),
      );
    });

    test(
      'over midnight: to the edge of the first day, from it on the next',
      () {
        final night = _span('2026-12-21T22:00', '2026-12-22T02:00');
        expect(gridSlot(night, '2026-12-21'), (start: 1320, end: 1440));
        expect(gridSlot(night, '2026-12-22'), (start: 0, end: 120));
        // Ending at midnight touches only its own day, to the end of it.
        final late = _span('2026-12-21T22:00', '2026-12-22T00:00');
        expect(late.lastDay, '2026-12-21');
        expect(gridSlot(late, '2026-12-21'), (start: 1320, end: 1440));
      },
    );

    test('whole days and 24 hours or more stand in the row of whole days', () {
      expect(
        wholeDayLike(eventSpan(start: '2026-12-24', allDay: true)!),
        isTrue,
      );
      expect(
        wholeDayLike(_span('2026-12-21T08:00', '2026-12-22T08:00')),
        isTrue,
      );
      expect(
        wholeDayLike(_span('2026-12-21T08:00', '2026-12-22T07:59')),
        isFalse,
      );
      expect(wholeDayLike(_span('2026-12-21T08:00')), isFalse);
    });
  });

  group('lanes', () {
    test('alone: the whole width', () {
      expect(gridLanes([(start: 540, end: 600)]), [(lane: 0, lanes: 1)]);
    });

    test('two at once side by side, a later one alone again', () {
      expect(
        gridLanes([
          (start: 1140, end: 1260), // 19–21
          (start: 1110, end: 1170), // 18:30–19:30
          (start: 1320, end: 1380), // 22–23
        ]),
        [(lane: 1, lanes: 2), (lane: 0, lanes: 2), (lane: 0, lanes: 1)],
      );
    });

    test('a column freed is taken again; the group is as wide as the most '
        'at once', () {
      expect(
        gridLanes([
          (start: 540, end: 600), // A 9–10
          (start: 570, end: 660), // B 9:30–11
          (start: 630, end: 720), // C 10:30–12, where A was
        ]),
        [(lane: 0, lanes: 2), (lane: 1, lanes: 2), (lane: 0, lanes: 2)],
      );
    });

    test('one that ends as the next starts does not overlap it', () {
      expect(gridLanes([(start: 540, end: 600), (start: 600, end: 660)]), [
        (lane: 0, lanes: 1),
        (lane: 0, lanes: 1),
      ]);
    });
  });

  test('the hour the grid opens at', () {
    expect(gridStartHour([]), 7);
    expect(gridStartHour([17 * 60]), 7);
    expect(gridStartHour([5 * 60 + 30]), 5);
    expect(gridStartHour([], nowHour: 14), 13);
    expect(gridStartHour([9 * 60], nowHour: 14), 9);
    expect(gridStartHour([], nowHour: 0), 0);
  });

  test('days and the start of a week', () {
    expect(gridDays('2026-12-30', 3), [
      '2026-12-30',
      '2026-12-31',
      '2027-01-01',
    ]);
    expect(shiftDay('2026-12-30', 3), '2027-01-02');
    expect(shiftDay('2027-01-02', -3), '2026-12-30');
    // 21 December 2026 is a Monday.
    expect(weekStartOf('2026-12-24', DateTime.monday), '2026-12-21');
    expect(weekStartOf('2026-12-21', DateTime.monday), '2026-12-21');
    expect(weekStartOf('2026-12-24', DateTime.sunday), '2026-12-20');
    expect(weekStartOf('2026-12-20', DateTime.sunday), '2026-12-20');
  });
}
