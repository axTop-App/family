import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/calendar/event_draft.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';

import '../support/events.dart';
import '../support/zones.dart';

void main() {
  const berlin = 'Europe/Berlin';
  DateTime wall(String text) => DateTime.parse('${text}Z');

  test('a whole series lands where the web app puts it, also over a change of '
      'the clocks and counted in another zone', () {
    final cases = jsonDecode(
      File('test/calendar/series_reference.json').readAsStringSync(),
    ) as List;
    expect(cases.length, greaterThan(150));
    for (final c in cases.cast<Map<String, dynamic>>()) {
      final series = c['series'] as Map<String, dynamic>;
      final [String from, String to] = (c['shown'] as List).cast<String>();
      final [String start, String end] = (c['edited'] as List).cast<String>();
      final was = EventDraft(title: 'x', start: wall(from), end: wall(to));
      final moved = shiftedSeries(
        series: (
          start: series['start'] as String,
          end: series['end'] as String,
          zone: series['zone'] as String?,
        ),
        before: was,
        after: was.copyWith(start: wall(start)).withEnd(wall(end)),
        zone: berlin,
        device: deviceAt(berlin),
      );
      expect([moved.start, moved.end], c['result'], reason: jsonEncode(c));
    }
  });

  test('a series without a zone keeps its length on the clock over a change '
      'of the clocks', () {
    final was = EventDraft(
      title: 'x',
      start: wall('2026-10-31T22:00'),
      end: wall('2026-11-01T04:00'),
    );
    expect(
      shiftedSeries(
        series: (
          start: '2026-10-24T22:00',
          end: '2026-10-25T04:00',
          zone: null,
        ),
        before: was,
        after: withStart(was, wall('2026-10-31T23:00')),
        zone: berlin,
        device: deviceAt(berlin),
      ),
      (start: '2026-10-24T23:00', end: '2026-10-25T05:00'),
    );
  });

  group('an end that is a day without a time', () {
    final row = event('Messe', '2027-01-05T18:00', end: '2027-01-07');
    final span = eventSpan(
      start: row.startsAt,
      end: row.endsAt,
      allDay: false,
      zone: berlin,
      clock: deviceAt(berlin).clock,
    )!;
    EventDraft draft() => draftOf(row, zone: berlin, device: deviceAt(berlin))!;

    test('lasts to the close of that day', () {
      expect(span.firstDay, '2027-01-05');
      expect(span.lastDay, '2027-01-07');
      expect(span.endDay, '2027-01-07');
      expect(span.end, DateTime.utc(2027, 1, 7, 23));
    });

    test('on the day it starts it only has a start', () {
      final same = eventSpan(
        start: '2027-01-05T18:00',
        end: '2027-01-05',
        allDay: false,
        zone: berlin,
        clock: deviceAt(berlin).clock,
      )!;
      expect(same.lastDay, '2027-01-05');
      expect(same.end, isNull);
      expect(same.endDay, '2027-01-05');
    });

    test('goes back as a day and moves with the start', () {
      expect(draft().endDayOnly, isTrue);
      expect(problemsOf(draft()), isEmpty);
      expect(
        wireTimes(
          withStart(draft(), wall('2027-01-06T19:30')),
          zone: berlin,
          device: deviceAt(berlin),
        ),
        (start: '2027-01-06T19:30', end: '2027-01-08'),
      );
      expect(
        problemsOf(draft().withEndDay(wall('2027-01-04T00:00'))),
        contains(DraftProblem.endBeforeStart),
      );
      expect(problemsOf(draft().withEndDay(wall('2027-01-05T00:00'))), isEmpty);
      expect(draft().withEnd(wall('2027-01-07T20:00')).endDayOnly, isFalse);
      expect(draft(), isNot(draft().withEnd(wall('2027-01-07T00:00'))));
    });

    test('stays one for the whole series', () {
      final moved = shiftedSeries(
        series: (start: '2026-12-01T18:00', end: '2026-12-03', zone: null),
        before: draft(),
        after: withStart(draft(), wall('2027-01-06T18:00')),
        zone: berlin,
        device: deviceAt(berlin),
      );
      expect(moved, (start: '2026-12-02T18:00', end: '2026-12-04'));
    });
  });
}
