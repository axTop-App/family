import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_answers.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_notifier.dart';

import '../support/events.dart';
import '../support/zones.dart';

/// Which appointment a tapped reminder leads to. The server names the event
/// and the moment of the reminder, not the occurrence.
void main() {
  const berlin = 'Europe/Berlin';
  final inBerlin = deviceIn(berlin);

  List<PlacedEvent> place(List<CalendarEventRow> rows) =>
      placeEvents(rows, zone: berlin, clock: inBerlin);

  CalendarEventRow swim(
    String day, {
    int id = 5,
    String? start,
    String? title,
  }) => event(
    title ?? 'Schwimmen',
    start ?? '${day}T16:00',
    end: '${day}T18:00',
    id: id,
    seriesId: 5,
    occurrence: '${day}T16:00:00',
  );

  String? chosen(
    List<CalendarEventRow> rows,
    DateTime firedAt, {
    int entity = 5,
  }) {
    final hit = occurrenceReminded(
      place(rows),
      entityId: entity,
      firedAt: firedAt,
      clock: inBerlin,
    );
    return hit == null ? null : '${hit.event.eventId} ${hit.span.firstDay}';
  }

  group('the appointment a reminder was about', () {
    final series = [swim('2026-11-24'), swim('2026-12-01'), swim('2026-12-15')];

    test('is the single appointment with that id', () {
      final rows = [
        event('Elternabend', '2026-11-26T19:00', id: 2),
        event('Zahnarzt', '2026-11-25T11:00', id: 1),
      ];
      expect(
        chosen(rows, DateTime.utc(2026, 11, 26, 17, 45), entity: 2),
        '2 2026-11-26',
      );
    });

    test('is the first occurrence of a series that was not over when the '
        'reminder was due', () {
      // An hour before the first of December's start, 15:00 UTC.
      expect(chosen(series, DateTime.utc(2026, 12, 1, 14)), '5 2026-12-01');
      // Right at its start, and while it runs.
      expect(chosen(series, DateTime.utc(2026, 12, 1, 15)), '5 2026-12-01');
      expect(chosen(series, DateTime.utc(2026, 12, 1, 16, 30)), '5 2026-12-01');
      // Once it is over, the next one.
      expect(chosen(series, DateTime.utc(2026, 12, 1, 17, 1)), '5 2026-12-15');
      // A day before.
      expect(chosen(series, DateTime.utc(2026, 11, 30, 15)), '5 2026-12-01');
    });

    test('is an occurrence somebody moved, found by its series', () {
      final rows = [
        swim('2026-11-24'),
        swim('2026-12-01', id: 8, start: '2026-12-01T17:30', title: 'Halle B'),
        swim('2026-12-15'),
      ];
      expect(chosen(rows, DateTime.utc(2026, 12, 1, 14)), '8 2026-12-01');
    });

    test('is a whole day on the day of the reminder', () {
      final rows = [
        for (final year in [2026, 2027])
          event(
            'Geburtstag: Oma Hilde',
            '$year-11-26',
            allDay: true,
            id: 9,
            seriesId: 9,
            occurrence: '$year-11-26',
          ),
      ];
      // The server reminds at noon of the day itself.
      expect(
        chosen(rows, DateTime.utc(2026, 11, 26, 11), entity: 9),
        '9 2026-11-26',
      );
      expect(
        chosen(rows, DateTime.utc(2026, 11, 27, 11), entity: 9),
        '9 2027-11-26',
      );
    });

    test('is none when the device has no such appointment, or only ones '
        'that are over', () {
      expect(chosen(series, DateTime.utc(2026, 12, 1, 14), entity: 77), isNull);
      expect(chosen(series, DateTime.utc(2027, 1, 1)), isNull);
      expect(chosen([], DateTime.utc(2026, 12, 1, 14)), isNull);
    });
  });

  group('where a tapped reminder leads', () {
    ReminderPayload payload(String kind, {String target = ''}) =>
        ReminderPayload(
          id: 9,
          entityType: kind,
          entityId: 5,
          entityTitle: 'x',
          // Half past midnight in Berlin on the first of December.
          firesAt: DateTime.utc(2026, 11, 30, 23, 30),
          title: 't',
          body: 'b',
          locale: 'de',
          channel: 'calendar',
          target: target,
        );

    test('an appointment opens in the app, by row and occurrence', () {
      expect(
        reminderDestination(
          payload('event', target: '/calendar'),
          event: swim('2026-12-01'),
        ),
        '/calendar/event/5?occ=2026-12-01T16%3A00%3A00',
      );
      expect(
        reminderDestination(
          payload('event'),
          event: event('Elternabend', '2026-11-26T19:00', id: 2),
        ),
        '/calendar/event/2',
      );
    });

    test('an appointment the device does not have opens the calendar at '
        'the day of the reminder on this device', () {
      expect(
        reminderDestination(payload('event'), clock: inBerlin),
        '/calendar?day=2026-12-01',
      );
      expect(
        reminderDestination(payload('event'), clock: deviceIn('Europe/Lisbon')),
        '/calendar?day=2026-11-30',
      );
    });

    test('the route of an appointment reads back as its row', () {
      final route = Uri.parse(eventRoute(swim('2026-12-01')));
      expect(route.path, '/calendar/event/5');
      expect(route.queryParameters['occ'], '2026-12-01T16:00:00');
      expect(
        Uri.parse(eventRoute(event('Zahnarzt', '2026-11-25T11:00', id: 1)))
            .queryParameters,
        isEmpty,
      );
    });

    test('other kinds open their area in the app', () {
      expect(
        reminderDestination(payload('waste_pickup', target: '/waste')),
        '/more/waste',
      );
      expect(reminderDestination(payload('task')), '/tasks');
    });
  });
}
