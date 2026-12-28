import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';

import '../support/events.dart';
import '../support/zones.dart';

void main() {
  const berlin = 'Europe/Berlin';
  final inBerlin = deviceIn(berlin);
  final inLisbon = deviceIn('Europe/Lisbon');

  EventSpan span(
    String start, {
    String? end,
    bool allDay = false,
    DeviceClock? clock,
  }) => eventSpan(
    start: start,
    end: end,
    allDay: allDay,
    zone: berlin,
    clock: clock ?? inBerlin,
  )!;

  String time(DateTime? clock) =>
      '${clock!.hour.toString().padLeft(2, '0')}:'
      '${clock.minute.toString().padLeft(2, '0')}';

  group('the three ways the server writes a start', () {
    test('a day is a whole day', () {
      final s = span('2026-11-27');
      expect(s.allDay, isTrue);
      expect((s.firstDay, s.lastDay), ('2026-11-27', '2026-11-27'));
      expect((s.start, s.end), (null, null));
    });

    test('a time without a zone is wall-clock time of the household', () {
      for (final start in ['2026-11-25T11:00', '2026-11-25T11:00:00']) {
        final s = span(start);
        expect(s.allDay, isFalse);
        expect(s.start, DateTime.utc(2026, 11, 25, 10), reason: start);
      }
      expect(span('2026-07-10T11:00').start, DateTime.utc(2026, 7, 10, 9));
    });

    test('a time with a zone is that moment', () {
      for (final start in [
        '2026-11-30T14:00:00Z',
        '2026-11-30T15:00:00+01:00',
        '2026-11-30T15:00+0100',
        '2026-11-30T09:00:00-05:00',
      ]) {
        expect(
          span(start).start,
          DateTime.utc(2026, 11, 30, 14),
          reason: start,
        );
      }
    });

    test('a start that cannot be read has no place', () {
      for (final start in [
        '',
        'morgen',
        '2026-02-30',
        '2026-02-30T10:00',
        '2026-11-27T25:00',
        '27.11.2026',
      ]) {
        expect(
          eventSpan(start: start, allDay: false, zone: berlin),
          isNull,
          reason: start,
        );
      }
      expect(eventSpan(start: 'bald', allDay: true, zone: berlin), isNull);
    });

    test('an unknown zone of the household is the zone of the device', () {
      final s = eventSpan(
        start: '2026-11-27T18:00',
        allDay: false,
        zone: 'Mars/Olympus_Mons',
      )!;
      expect(s.start, DateTime(2026, 11, 27, 18).toUtc());
      expect(s.firstDay, '2026-11-27');
      final unknown = eventSpan(start: '2026-11-27T18:00', allDay: false)!;
      expect(unknown.start, s.start);
    });
  });

  group('times on the device', () {
    test('a device at home shows the time as it was entered', () {
      final s = span('2026-11-26T19:00', end: '2026-11-26T20:30');
      expect((time(s.startClock), time(s.endClock)), ('19:00', '20:30'));
      expect(s.firstDay, '2026-11-26');
    });

    test('a device in Lisbon shows it an hour earlier', () {
      final s = span('2026-11-26T19:00', clock: inLisbon);
      expect(time(s.startClock), '18:00');
      expect(s.start, DateTime.utc(2026, 11, 26, 18));
    });

    test('an imported moment in UTC shows in the time of the device', () {
      final s = span('2026-11-30T14:00:00Z', end: '2026-11-30T15:00:00Z');
      expect((time(s.startClock), time(s.endClock)), ('15:00', '16:00'));
    });

    test('a start just after midnight at home is the evening before in '
        'Lisbon', () {
      final s = span('2026-12-01T00:30', clock: inLisbon);
      expect(time(s.startClock), '23:30');
      expect((s.firstDay, s.lastDay), ('2026-11-30', '2026-11-30'));
    });

    test('a whole day stays on its date wherever the device is', () {
      for (final clock in [inLisbon, deviceIn('Pacific/Auckland')]) {
        final s = span('2026-11-27', allDay: true, clock: clock);
        expect((s.firstDay, s.lastDay), ('2026-11-27', '2026-11-27'));
      }
    });
  });

  group('the days of an appointment', () {
    List<String> touched(EventSpan s, List<String> days) => [
      for (final day in days)
        if (s.touches(day)) day,
    ];

    test('whole days run from the first to the last one, both included', () {
      final s = span('2026-11-28', end: '2026-12-02', allDay: true);
      expect(
        touched(s, [
          '2026-11-27',
          '2026-11-28',
          '2026-11-29',
          '2026-11-30',
          '2026-12-01',
          '2026-12-02',
          '2026-12-03',
        ]),
        ['2026-11-28', '2026-11-29', '2026-11-30', '2026-12-01', '2026-12-02'],
      );
      expect(s.severalDays, isTrue);
    });

    test('a whole day marked as such counts by its date alone', () {
      final s = span('2026-11-27T00:00', end: '2026-11-28T00:00', allDay: true);
      expect((s.firstDay, s.lastDay), ('2026-11-27', '2026-11-28'));
      final backwards = span('2026-11-27', end: '2026-11-20', allDay: true);
      expect(
        (backwards.firstDay, backwards.lastDay),
        ('2026-11-27', '2026-11-27'),
      );
    });

    test('across midnight it touches both days', () {
      final s = span('2026-11-25T22:00', end: '2026-11-26T02:00');
      expect((s.firstDay, s.lastDay), ('2026-11-25', '2026-11-26'));
      expect(s.touches('2026-11-27'), isFalse);
    });

    test('ending at midnight it does not touch the next day', () {
      final s = span('2026-11-25T22:00', end: '2026-11-26T00:00');
      expect((s.firstDay, s.lastDay), ('2026-11-25', '2026-11-25'));
    });

    test('without an end it touches the day it starts on and no other', () {
      final s = span('2026-11-25T11:00');
      expect((s.firstDay, s.lastDay), ('2026-11-25', '2026-11-25'));
      expect(s.end, isNull);
      // The server lists such an event with every later month as well.
      expect(
        touched(s, ['2026-11-25', '2026-12-01', '2026-12-15', '2026-12-31']),
        ['2026-11-25'],
      );
    });

    test('an end before the start is no end', () {
      final s = span('2026-11-25T11:00', end: '2026-11-25T09:00');
      expect(s.end, isNull);
      expect(s.lastDay, '2026-11-25');
    });
  });

  group('what the line of an appointment says on a day', () {
    test('whole days say so', () {
      expect(
        timeOnDay(span('2026-11-27', allDay: true), '2026-11-27'),
        isA<WholeDay>(),
      );
    });

    test('start and end on the day', () {
      final t = timeOnDay(
        span('2026-11-26T19:00', end: '2026-11-26T20:30'),
        '2026-11-26',
      );
      expect(t, isA<FromTo>());
      t as FromTo;
      expect((time(t.start), time(t.end)), ('19:00', '20:30'));
    });

    test('only a start', () {
      final t = timeOnDay(span('2026-11-25T11:00'), '2026-11-25');
      expect(t, isA<AtTime>());
      expect(time((t as AtTime).start), '11:00');
      final same = timeOnDay(
        span('2026-11-25T11:00', end: '2026-11-25T11:00'),
        '2026-11-25',
      );
      expect(same, isA<AtTime>());
    });

    test('across midnight: from on the first day, until on the last', () {
      final s = span('2026-11-25T22:00', end: '2026-11-26T02:00');
      final first = timeOnDay(s, '2026-11-25');
      final last = timeOnDay(s, '2026-11-26');
      expect(time((first as FromTime).start), '22:00');
      expect(time((last as UntilTime).end), '02:00');
    });

    test('a day in the middle of a longer one is a whole day', () {
      final s = span('2026-11-25T22:00', end: '2026-11-27T08:00');
      expect(timeOnDay(s, '2026-11-26'), isA<WholeDay>());
    });
  });

  group('the order of a day', () {
    List<String> titles(String day, List<PlacedEvent> all) => [
      for (final e in eventsOn(day, all)) e.event.title,
    ];

    List<PlacedEvent> place(List<dynamic> rows) =>
        placeEvents(rows.cast(), zone: berlin, clock: inBerlin);

    test('whole days first, then by start', () {
      final all = place([
        event('Elternabend', '2026-11-26T19:00'),
        event('Geheim', '2026-11-26T08:00'),
        event('Oma Hilde', '2026-11-26', allDay: true),
        event('Morgen', '2026-11-27T08:00'),
      ]);
      expect(titles('2026-11-26', all), ['Oma Hilde', 'Geheim', 'Elternabend']);
    });

    test('by title where two start together', () {
      final all = place([
        event('Zumba', '2026-11-26T19:00'),
        event('abendessen', '2026-11-26T19:00'),
        event('Chor', '2026-11-26T19:00'),
      ]);
      expect(titles('2026-11-26', all), ['abendessen', 'Chor', 'Zumba']);
    });

    test('what runs over from the day before stands before the timed '
        'ones', () {
      final all = place([
        event('Frühstück', '2026-11-26T07:00'),
        event('Feier', '2026-11-25T22:00', end: '2026-11-26T02:00'),
        event('Urlaub', '2026-11-24', end: '2026-11-30', allDay: true),
      ]);
      expect(titles('2026-11-26', all), ['Urlaub', 'Feier', 'Frühstück']);
      expect(titles('2026-11-25', all), ['Urlaub', 'Feier']);
    });

    test('a row whose start cannot be read stands on no day', () {
      final all = place([
        event('Kaputt', 'irgendwann'),
        event('Zahnarzt', '2026-11-25T11:00'),
      ]);
      expect(all, hasLength(1));
      expect(titles('2026-11-25', all), ['Zahnarzt']);
    });
  });

  group('whether an appointment is over', () {
    final now = DateTime.utc(2026, 11, 25, 12);

    test('with an end, once the end has passed', () {
      // 11:00 to 12:30 in Berlin is 10:00 to 11:30 UTC.
      expect(
        isOver(span('2026-11-25T11:00', end: '2026-11-25T12:30'), now),
        isTrue,
      );
      expect(
        isOver(span('2026-11-25T11:00', end: '2026-11-25T13:30'), now),
        isFalse,
      );
    });

    test('without an end, once it has started', () {
      expect(isOver(span('2026-11-25T11:00'), now), isTrue);
      expect(isOver(span('2026-11-25T14:00'), now), isFalse);
    });

    test('a whole day never is', () {
      expect(isOver(span('2026-11-25', allDay: true), now), isFalse);
      expect(isOver(span('2026-11-20', allDay: true), now), isFalse);
    });
  });
}
