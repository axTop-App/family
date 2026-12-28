import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/fake_server.dart';

/// The stand-in server has to behave like the real one where the app relies
/// on it. Each test names what was measured against Yuvomi 2.95.0.
void main() {
  late FakeServer server;
  late http.Client client;
  final now = DateTime.utc(2026, 11, 25, 12);

  setUp(() {
    server = FakeServer()
      ..clock = (() => now)
      ..wrongOnPurpose = true;
    client = server.client;
  });

  Future<(int, dynamic)> call(String method, String path) async {
    final request = http.Request(
      method,
      Uri.parse('https://yuvomi.test/api/v1$path'),
    )..headers['Authorization'] = 'Bearer ${server.credential}';
    final response = await http.Response.fromStream(await client.send(request));
    return (
      response.statusCode,
      response.body.isEmpty ? null : jsonDecode(response.body),
    );
  }

  Future<List<String>> titles(String from, String to) async {
    final (status, body) = await call('GET', '/calendar?from=$from&to=$to');
    expect(status, 200);
    return [for (final e in body['data'] as List) e['title'] as String];
  }

  group('calendar', () {
    test('answers the rows of the window with the window itself', () async {
      server.addEvent('Zahnarzt', '2026-11-25T11:00');
      final (status, body) = await call(
        'GET',
        '/calendar?from=2026-11-23&to=2026-11-29',
      );
      expect(status, 200);
      expect(body['from'], '2026-11-23');
      expect(body['to'], '2026-11-29');
      expect(body['data'], hasLength(1));
      expect(body['data'][0]['start_datetime'], '2026-11-25T11:00');
      expect(body['data'][0]['all_day'], 0);
    });

    test(
      'a series is one row per occurrence under the id of the series',
      () async {
        final series = server.addOccurrence(
          'Schwimmen',
          '2026-11-24T16:00',
          end: '2026-11-24T17:00',
        );
        server.addOccurrence(
          'Schwimmen',
          '2026-12-15T16:00',
          series: series,
          end: '2026-12-15T17:00',
        );
        final moved = server.addOccurrence(
          'Schwimmen (Halle B)',
          '2026-12-01T17:30',
          series: series,
          end: '2026-12-01T18:30',
          recurrenceId: '2026-12-01T16:00:00',
          moved: true,
        );

        final (_, body) = await call(
          'GET',
          '/calendar?from=2026-11-01&to=2026-12-31',
        );
        final rows = (body['data'] as List).cast<Map<String, dynamic>>();
        expect([for (final r in rows) r['id']], [series, moved, series]);
        expect(
          [for (final r in rows) r['series_id']],
          [series, series, series],
        );
        expect(
          [for (final r in rows) r['recurrence_id']],
          ['2026-11-24T16:00:00', '2026-12-01T16:00:00', '2026-12-15T16:00:00'],
        );
        expect(
          [for (final r in rows) r['is_occurrence_override']],
          [false, true, false],
        );
        expect(moved, isNot(series));
      },
    );

    test('an occurrence outside the window is not listed', () async {
      final series = server.addOccurrence('Schwimmen', '2026-11-24T16:00');
      server.addOccurrence('Schwimmen', '2026-12-01T16:00', series: series);
      expect(await titles('2026-12-01', '2026-12-07'), ['Schwimmen']);
    });

    test('an event with an end is listed when it touches the window', () async {
      server.addEvent('Urlaub', '2026-11-28', end: '2026-12-02', allDay: true);
      server.addEvent('Feier', '2026-11-25T22:00', end: '2026-11-26T02:00');
      expect(await titles('2026-12-01', '2026-12-01'), ['Urlaub']);
      expect(await titles('2026-11-26', '2026-11-26'), ['Feier']);
      expect(await titles('2026-12-03', '2026-12-31'), isEmpty);
    });

    test('a single event without an end is listed whenever it starts '
        'before the end of the window', () async {
      server.addEvent('Zahnarzt', '2026-11-25T11:00');
      server.addEvent('Wandertag', '2026-11-27', allDay: true);
      server.addEvent('Später', '2026-12-20T09:00');
      expect(await titles('2026-12-01', '2026-12-01'), [
        'Zahnarzt',
        'Wandertag',
      ]);
    });

    test('rows come by start, all-day ones first on the same start', () async {
      server.addEvent('B', '2026-11-26T19:00');
      server.addEvent('A', '2026-11-26T08:00');
      server.addEvent('Ganztags', '2026-11-26', allDay: true);
      expect(await titles('2026-11-26', '2026-11-26'), ['Ganztags', 'A', 'B']);
    });

    test('from after to answers an empty list', () async {
      server.addEvent('Zahnarzt', '2026-11-25T11:00', end: '2026-11-25T12:00');
      final (status, body) = await call(
        'GET',
        '/calendar?from=2026-11-29&to=2026-11-23',
      );
      expect(status, 200);
      expect(body['data'], isEmpty);
    });

    test('a day there is not answers 400', () async {
      final (status, body) = await call(
        'GET',
        '/calendar?from=2026-13-45&to=2026-11-29',
      );
      expect(status, 400);
      expect(body['reason'], 'validation');
      expect(body['fields'], [
        {'path': 'query/from', 'rule': 'format'},
      ]);
    });

    test('without the calendar the list answers 403', () async {
      server.calendar = 'none';
      final (status, body) = await call(
        'GET',
        '/calendar?from=2026-11-23&to=2026-11-29',
      );
      expect(status, 403);
      expect(body['reason'], 'module_access_denied');
    });

    test('read-only access reads the same list', () async {
      server
        ..addEvent('Zahnarzt', '2026-11-25T11:00')
        ..calendar = 'read';
      expect(await titles('2026-11-23', '2026-11-29'), ['Zahnarzt']);
    });
  });

  group('overview', () {
    test('lists the collections of today and tomorrow and the shifts of '
        'today', () async {
      server
        ..addWastePickup('2026-11-25', 'Gelbe Tonne')
        ..addWastePickup('2026-11-26', 'Papier')
        ..addWastePickup('2026-11-27', 'Restmüll')
        ..addShift('2026-11-25', 'Frühschicht', start: '06:00', end: '14:00')
        ..addShift('2026-11-26', 'Spätschicht');

      final (status, body) = await call('GET', '/dashboard');
      expect(status, 200);
      final pickups = (body['wastePickups'] as List).cast<Map>();
      expect(
        [for (final p in pickups) p['type_name']],
        ['Gelbe Tonne', 'Papier'],
      );
      expect(pickups.first['date_key'], '2026-11-25');
      expect(pickups.first['deep_link'], startsWith('?type='));
      final shifts = (body['myShiftsToday'] as List).cast<Map>();
      expect(shifts.single['shift_type']['name'], 'Frühschicht');
      expect(shifts.single['shift_type']['start_time'], '06:00');
      expect(shifts.single['crosses_midnight'], false);
    });

    test('keeps the fields of a module the account may not read, '
        'empty', () async {
      server
        ..addWastePickup('2026-11-25', 'Gelbe Tonne')
        ..addShift('2026-11-25', 'Frühschicht')
        ..wasteReadable = false
        ..scheduleReadable = false;
      final (status, body) = await call('GET', '/dashboard');
      expect(status, 200);
      expect(body['wastePickups'], isEmpty);
      expect(body['myShiftsToday'], isEmpty);
    });

    test('answers an account without the calendar too', () async {
      server
        ..calendar = 'none'
        ..addWastePickup('2026-11-25', 'Gelbe Tonne');
      final (status, body) = await call('GET', '/dashboard');
      expect(status, 200);
      expect(body['upcomingEvents'], isEmpty);
      expect(body['wastePickups'], hasLength(1));
    });

    test('can be made to fail', () async {
      server.failures.add((method: 'GET', path: '/dashboard', status: 500));
      final (failed, _) = await call('GET', '/dashboard');
      expect(failed, 500);
      final (again, _) = await call('GET', '/dashboard');
      expect(again, 200);
    });
  });
}
