import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/fake_server.dart';

/// The stand-in server has to behave like the real one where the app relies
/// on it. Each test names what was measured against Yuvomi 2.95.0 when
/// events are written.
void main() {
  late FakeServer server;
  late http.Client client;
  final now = DateTime.utc(2026, 11, 25, 12);

  setUp(() {
    server = FakeServer()..clock = () => now;
    client = server.client;
  });

  Future<(int, dynamic)> call(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    final request = http.Request(
      method,
      Uri.parse('https://yuvomi.test/api/v1$path'),
    )..headers['Authorization'] = 'Bearer ${server.credential}';
    if (body != null) request.body = jsonEncode(body);
    final response = await http.Response.fromStream(await client.send(request));
    return (
      response.statusCode,
      response.body.isEmpty ? null : jsonDecode(response.body),
    );
  }

  /// Start and title of every row between two days, in the order listed.
  Future<List<String>> listed(String from, String to) async {
    final (status, body) = await call('GET', '/calendar?from=$from&to=$to');
    expect(status, 200);
    return [
      for (final e in body['data'] as List)
        '${e['start_datetime']} ${e['title']}',
    ];
  }

  Future<int> weekly({String start = '2026-12-07T18:00'}) async {
    final (status, body) = await call('POST', '/calendar', {
      'title': 'Chor',
      'start_datetime': start,
      'end_datetime': '${start.substring(0, 11)}19:00',
      'recurrence_rule': 'FREQ=WEEKLY',
    });
    expect(status, 201);
    return body['data']['id'] as int;
  }

  String path(int series, String slot, [String tail = '']) =>
      '/calendar/$series/occurrences/${Uri.encodeComponent(slot)}$tail';

  group('creating an event', () {
    test('needs only a title and a start, and files it in the default '
        'calendar, visible to all, assigned to nobody', () async {
      final (status, body) = await call('POST', '/calendar', {
        'title': 'Zahnarzt',
        'start_datetime': '2026-12-10T10:00',
      });
      expect(status, 201);
      final event = body['data'];
      expect(event['start_datetime'], '2026-12-10T10:00');
      expect(event['end_datetime'], isNull);
      expect(event['all_day'], 0);
      expect(event['visibility'], 'all');
      expect(event['assigned_to'], isNull);
      expect(event['local_calendar_id'], 1);
      expect(event['created_by'], server.userId);
      expect(event.containsKey('series_id'), isFalse);
    });

    test(
      'without a title or a start answers 400 and names the field',
      () async {
        final (noTitle, a) = await call('POST', '/calendar', {
          'start_datetime': '2026-12-10T10:00',
        });
        expect(noTitle, 400);
        expect(a['reason'], 'validation');
        expect(a['fields'][0], {'path': 'body/title', 'rule': 'required'});

        final (blank, b) = await call('POST', '/calendar', {
          'title': '  ',
          'start_datetime': '2026-12-10T10:00',
        });
        expect(blank, 400);
        expect(b['error'], 'title must not be empty.');

        final (noStart, c) = await call('POST', '/calendar', {'title': 'x'});
        expect(noStart, 400);
        expect(c['fields'][0]['path'], 'body/start_datetime');

        final (long, d) = await call('POST', '/calendar', {
          'title': 'a' * 201,
          'start_datetime': '2026-12-10T10:00',
        });
        expect(long, 400);
        expect(d['fields'][0]['rule'], 'maxLength');
        expect(server.events, isEmpty);
      },
    );

    test('refuses an end before the start and takes whole days with a time '
        'as they come', () async {
      final (status, body) = await call('POST', '/calendar', {
        'title': 'Verkehrt',
        'start_datetime': '2026-12-10T10:00',
        'end_datetime': '2026-12-10T09:00',
      });
      expect(status, 400);
      expect(body['reason'], 'calendar_end_before_start');
      expect(server.events, isEmpty);

      final (_, whole) = await call('POST', '/calendar', {
        'title': 'Ganztag mit Zeit',
        'start_datetime': '2026-12-11T08:00',
        'all_day': true,
      });
      expect(whole['data']['start_datetime'], '2026-12-11T08:00');
      expect(whole['data']['all_day'], 1);
    });

    test('turns an instant into wall-clock time of the household', () async {
      final (_, body) = await call('POST', '/calendar', {
        'title': 'Aus der Ferne',
        'start_datetime': '2026-12-10T16:00:00Z',
        'end_datetime': '2026-12-10T17:00:00Z',
      });
      expect(body['data']['start_datetime'], '2026-12-10T17:00');
      expect(body['data']['end_datetime'], '2026-12-10T18:00');
    });

    test('names the first person as primary and lists them in the order of '
        'the household', () async {
      final (_, body) = await call('POST', '/calendar', {
        'title': 'Zu zweit',
        'start_datetime': '2026-12-12T10:00',
        'assigned_to': [2, 1],
        'visibility': 'assignees',
      });
      expect(body['data']['assigned_to'], 2);
      expect(
        [for (final p in body['data']['assigned_users'] as List) p['id']],
        [1, 2],
      );
      expect(body['data']['visibility'], 'assignees');
    });

    test('refuses a calendar and a person it does not know, and a '
        'visibility there is not', () async {
      final (calendar, a) = await call('POST', '/calendar', {
        'title': 'x',
        'start_datetime': '2026-12-12T11:00',
        'local_calendar_id': 77,
      });
      expect(calendar, 400);
      expect(a['reason'], 'calendar_selected_calendar_not_found');

      final (person, b) = await call('POST', '/calendar', {
        'title': 'x',
        'start_datetime': '2026-12-12T11:00',
        'assigned_to': [99],
      });
      expect(person, 400);
      expect(b['error'], 'An assigned person no longer exists.');
      expect(b.containsKey('reason'), isFalse);

      final (visibility, c) = await call('POST', '/calendar', {
        'title': 'x',
        'start_datetime': '2026-12-12T11:00',
        'visibility': 'nobody',
      });
      expect(visibility, 400);
      expect(c['fields'][0], {'path': 'body/visibility', 'rule': 'enum'});
      expect(server.events, isEmpty);
    });

    test('files it in another calendar of the household when asked', () async {
      server.localCalendars.add({
        'id': 2,
        'name': 'Schule',
        'color': '#34C759',
        'is_default': false,
        'sort_order': 1,
      });
      final (_, body) = await call('POST', '/calendar', {
        'title': 'Elternabend',
        'start_datetime': '2026-12-12T19:00',
        'local_calendar_id': 2,
      });
      expect(body['data']['local_calendar_id'], 2);
      expect(body['data']['local_calendar_name'], 'Schule');
    });
  });

  group('creating a series', () {
    test(
      'answers the series itself; its occurrences come with the list',
      () async {
        final (status, body) = await call('POST', '/calendar', {
          'title': 'Chor',
          'start_datetime': '2026-12-07T18:00',
          'end_datetime': '2026-12-07T19:00',
          'recurrence_rule': 'FREQ=WEEKLY',
        });
        expect(status, 201);
        final series = body['data'];
        expect(series['series_id'], series['id']);
        expect(series['recurrence_id'], '2026-12-07T18:00:00');
        expect(series['is_local_recurring_series'], isTrue);
        expect(series['can_override_occurrence'], isTrue);
        expect(series['reminder_owner_id'], series['id']);

        expect(await listed('2026-12-01', '2026-12-31'), [
          '2026-12-07T18:00 Chor',
          '2026-12-14T18:00 Chor',
          '2026-12-21T18:00 Chor',
          '2026-12-28T18:00 Chor',
        ]);
        final (_, list) = await call(
          'GET',
          '/calendar?from=2026-12-14&to=2026-12-14',
        );
        final second = list['data'][0];
        expect(second['id'], series['id']);
        expect(second['recurrence_id'], '2026-12-14T18:00:00');
        expect(second['end_datetime'], '2026-12-14T19:00');
        expect(second['reminder_anchor_start'], '2026-12-07T18:00');
      },
    );

    test('takes the rules the app writes', () async {
      Future<List<String>> rows(String rule, String to) async {
        final (status, body) = await call('POST', '/calendar', {
          'title': rule,
          'start_datetime': '2026-12-08T07:00',
          'recurrence_rule': rule,
        });
        expect(status, 201, reason: rule);
        final id = body['data']['id'];
        final (_, list) = await call('GET', '/calendar?from=2026-12-01&to=$to');
        return [
          for (final e in list['data'] as List)
            if (e['id'] == id) (e['start_datetime'] as String).substring(0, 10),
        ];
      }

      expect(await rows('FREQ=DAILY;UNTIL=20261210', '2026-12-31'), [
        '2026-12-08',
        '2026-12-09',
        '2026-12-10',
      ]);
      expect(await rows('FREQ=WEEKLY;INTERVAL=2', '2026-12-31'), [
        '2026-12-08',
        '2026-12-22',
      ]);
      expect(await rows('FREQ=MONTHLY', '2027-02-28'), [
        '2026-12-08',
        '2027-01-08',
        '2027-02-08',
      ]);
      expect(await rows('FREQ=YEARLY', '2027-12-31'), [
        '2026-12-08',
        '2027-12-08',
      ]);
      expect(await rows('FREQ=WEEKLY;BYDAY=MO,WE,FR', '2026-12-14'), [
        '2026-12-09',
        '2026-12-11',
        '2026-12-14',
      ]);
    });

    test('refuses a rule it cannot read and one that ends before it '
        'starts', () async {
      for (final rule in ['FREQ=HOURLY', 'RRULE:FREQ=DAILY']) {
        final (status, body) = await call('POST', '/calendar', {
          'title': 'x',
          'start_datetime': '2026-12-08T07:00',
          'recurrence_rule': rule,
        });
        expect(status, 400, reason: rule);
        expect(body['error'], 'recurrence_rule: invalid recurrence rule.');
      }
      final (status, body) = await call('POST', '/calendar', {
        'title': 'x',
        'start_datetime': '2026-12-08T07:00',
        'recurrence_rule': 'FREQ=DAILY;UNTIL=20261201',
      });
      expect(status, 400);
      expect(body['reason'], 'calendar_series_ends_before_start');
      expect(server.events, isEmpty);
    });

    test('reads a series back with its first start', () async {
      final series = await weekly();
      final (status, body) = await call('GET', '/calendar/$series');
      expect(status, 200);
      expect(body['data']['start_datetime'], '2026-12-07T18:00');
      expect(body['data']['end_datetime'], '2026-12-07T19:00');
      expect(body['data']['recurrence_rule'], 'FREQ=WEEKLY');
    });
  });

  group('changing and deleting one event', () {
    test('takes single fields and leaves the rest', () async {
      final id = server.addEvent(
        'Zahnarzt',
        '2026-12-10T10:00',
        end: '2026-12-10T11:00',
        fields: {'location': 'Praxis', 'color': '#34C759'},
      );
      final (status, body) = await call('PUT', '/calendar/$id', {
        'title': 'Zahnärztin',
      });
      expect(status, 200);
      expect(body['data']['title'], 'Zahnärztin');
      expect(body['data']['start_datetime'], '2026-12-10T10:00');
      expect(body['data']['location'], 'Praxis');
      expect(body['data']['color'], '#34C759');
    });

    test('clears what is sent as null', () async {
      final id = server.addEvent(
        'Zahnarzt',
        '2026-12-10T10:00',
        end: '2026-12-10T11:00',
        fields: {'location': 'Praxis'},
      );
      final (_, body) = await call('PUT', '/calendar/$id', {
        'end_datetime': null,
        'location': null,
      });
      expect(body['data']['end_datetime'], isNull);
      expect(body['data']['location'], isNull);
    });

    test('deletes once and then no longer knows the event', () async {
      final id = server.addEvent('Zahnarzt', '2026-12-10T10:00');
      server.addReminder('event', id, DateTime.utc(2026, 12, 10, 8));
      expect((await call('DELETE', '/calendar/$id')).$1, 204);
      expect(server.reminders, isEmpty);

      final (again, body) = await call('DELETE', '/calendar/$id');
      expect(again, 404);
      expect(body['reason'], 'calendar_event_not_found');
      final (change, _) = await call('PUT', '/calendar/$id', {'title': 'x'});
      expect(change, 404);
      expect((await call('GET', '/calendar/$id')).$1, 404);
    });
  });

  group('one occurrence of a series', () {
    test(
      'gets a row and an id of its own and keeps where it came from',
      () async {
        final series = await weekly();
        final (status, body) = await call(
          'PUT',
          path(series, '2026-12-14T18:00:00'),
          {
            'title': 'Chor in der Kirche',
            'start_datetime': '2026-12-14T19:30',
            'end_datetime': '2026-12-14T20:30',
          },
        );
        expect(status, 200);
        final moved = body['data'];
        expect(moved['id'], isNot(series));
        expect(moved['series_id'], series);
        expect(moved['recurrence_id'], '2026-12-14T18:00:00');
        expect(moved['is_occurrence_override'], isTrue);

        expect(await listed('2026-12-07', '2026-12-21'), [
          '2026-12-07T18:00 Chor',
          '2026-12-14T19:30 Chor in der Kirche',
          '2026-12-21T18:00 Chor',
        ]);

        // The same path changes it further, by single fields.
        final (_, again) = await call(
          'PUT',
          path(series, '2026-12-14T18:00:00'),
          {'title': 'Chor im Dom'},
        );
        expect(again['data']['id'], moved['id']);
        expect(again['data']['start_datetime'], '2026-12-14T19:30');
      },
    );

    test('cannot be changed or deleted under its own id', () async {
      final series = await weekly();
      final (_, body) = await call('PUT', path(series, '2026-12-14T18:00:00'), {
        'title': 'Einzeln',
      });
      final own = body['data']['id'];
      for (final method in ['PUT', 'DELETE']) {
        final (status, answer) = await call(
          method,
          '/calendar/$own',
          method == 'PUT' ? {'title': 'x'} : null,
        );
        expect(status, 400);
        expect(answer['reason'], 'calendar_occurrence_route_required');
      }
      expect((await call('GET', '/calendar/$own')).$1, 200);
    });

    test('is taken out for good, as often as asked', () async {
      final series = await weekly();
      for (var i = 0; i < 2; i++) {
        final (status, _) = await call(
          'DELETE',
          path(series, '2026-12-21T18:00:00'),
        );
        expect(status, 204);
      }
      expect(await listed('2026-12-07', '2026-12-28'), [
        '2026-12-07T18:00 Chor',
        '2026-12-14T18:00 Chor',
        '2026-12-28T18:00 Chor',
      ]);
    });

    test('that the series never had answers 400, in a series that is gone '
        '404', () async {
      final series = await weekly();
      for (final method in ['PUT', 'DELETE']) {
        final (status, body) = await call(
          method,
          path(series, '2026-12-22T18:00:00'),
          method == 'PUT' ? {'title': 'x'} : null,
        );
        expect(status, 400);
        expect(body['reason'], 'invalid_recurrence_id');
      }
      await call('DELETE', '/calendar/$series');
      final (status, body) = await call(
        'PUT',
        path(series, '2026-12-14T18:00:00'),
        {'title': 'x'},
      );
      expect(status, 404);
      expect(body['reason'], 'calendar_series_not_found');
    });

    test(
      'in the night the clocks change is named as the list names it',
      () async {
        final (_, body) = await call('POST', '/calendar', {
          'title': 'Nacht',
          'start_datetime': '2027-03-26T02:30',
          'recurrence_rule': 'FREQ=DAILY;UNTIL=20270330',
        });
        final series = body['data']['id'] as int;
        final (status, changed) = await call(
          'PUT',
          path(series, '2027-03-28T02:30:00'),
          {'title': 'Nacht einzeln'},
        );
        expect(status, 200);
        expect(changed['data']['recurrence_id'], '2027-03-28T02:30:00');
      },
    );
  });

  group('a whole series', () {
    test('takes single fields for every occurrence nobody changed', () async {
      final series = await weekly();
      await call('PUT', path(series, '2026-12-14T18:00:00'), {
        'title': 'Chor in der Kirche',
      });
      final (status, _) = await call('PUT', '/calendar/$series', {
        'location': 'Gemeindehaus',
      });
      expect(status, 200);
      final (_, list) = await call(
        'GET',
        '/calendar?from=2026-12-07&to=2026-12-21',
      );
      expect(
        [for (final e in list['data'] as List) '${e['title']}'],
        ['Chor', 'Chor in der Kirche', 'Chor'],
      );
      expect(list['data'][0]['location'], 'Gemeindehaus');
      expect(list['data'][2]['location'], 'Gemeindehaus');
    });

    test(
      'with a new time renames every occurrence, a changed one too',
      () async {
        final series = await weekly();
        await call('PUT', path(series, '2026-12-14T18:00:00'), {
          'start_datetime': '2026-12-14T19:30',
          'end_datetime': '2026-12-14T20:30',
        });
        await call('DELETE', path(series, '2026-12-21T18:00:00'));

        final (status, body) = await call('PUT', '/calendar/$series', {
          'start_datetime': '2026-12-07T17:00',
          'end_datetime': '2026-12-07T18:00',
        });
        expect(status, 200);
        expect(body['data']['recurrence_id'], '2026-12-07T17:00:00');

        final (_, list) = await call(
          'GET',
          '/calendar?from=2026-12-07&to=2026-12-28',
        );
        expect(
          [
            for (final e in list['data'] as List)
              '${e['recurrence_id']} ${e['start_datetime']}',
          ],
          [
            '2026-12-07T17:00:00 2026-12-07T17:00',
            '2026-12-14T17:00:00 2026-12-14T19:30',
            '2026-12-28T17:00:00 2026-12-28T17:00',
          ],
        );

        // What a device still holds names no occurrence any more.
        final (stale, answer) = await call(
          'PUT',
          path(series, '2026-12-28T18:00:00'),
          {'title': 'x'},
        );
        expect(stale, 400);
        expect(answer['reason'], 'invalid_recurrence_id');
      },
    );

    test(
      'on another day asks before it cuts a changed occurrence loose',
      () async {
        final series = await weekly();
        await call('PUT', path(series, '2026-12-14T18:00:00'), {
          'title': 'Chor in der Kirche',
          'start_datetime': '2026-12-14T19:30',
          'end_datetime': '2026-12-14T20:30',
        });
        final change = {
          'start_datetime': '2026-12-08T18:00',
          'end_datetime': '2026-12-08T19:00',
        };

        final (first, asked) = await call('PUT', '/calendar/$series', change);
        expect(first, 409);
        expect(asked['conflict'], 'calendar_override_orphans');
        expect(asked['orphaned_override_count'], 1);
        expect(asked.containsKey('reason'), isFalse);

        final (wrong, askedAgain) = await call('PUT', '/calendar/$series', {
          ...change,
          'confirmed_orphan_count': 5,
        });
        expect(wrong, 409);
        expect(askedAgain['orphaned_override_count'], 1);
        expect(await listed('2026-12-07', '2026-12-08'), [
          '2026-12-07T18:00 Chor',
        ]);

        final (confirmed, _) = await call('PUT', '/calendar/$series', {
          ...change,
          'confirmed_orphan_count': 1,
        });
        expect(confirmed, 200);
        expect(await listed('2026-12-07', '2026-12-22'), [
          '2026-12-08T18:00 Chor',
          '2026-12-14T19:30 Chor in der Kirche',
          '2026-12-15T18:00 Chor',
          '2026-12-22T18:00 Chor',
        ]);
        final (_, list) = await call(
          'GET',
          '/calendar?from=2026-12-14&to=2026-12-14',
        );
        expect(list['data'][0].containsKey('series_id'), isFalse);
        expect(list['data'][0]['recurrence_rule'], isNull);
      },
    );

    test('without a rule is one event at its first start', () async {
      final series = await weekly();
      final (status, body) = await call('PUT', '/calendar/$series', {
        'recurrence_rule': null,
      });
      expect(status, 200);
      expect(body['data'].containsKey('series_id'), isFalse);
      expect(await listed('2026-12-01', '2026-12-31'), [
        '2026-12-07T18:00 Chor',
      ]);
    });

    test('goes with its changed occurrences and its reminders', () async {
      final series = await weekly();
      final (_, body) = await call('PUT', path(series, '2026-12-14T18:00:00'), {
        'title': 'Einzeln',
        'reminder_offsets': [60],
      });
      server.addReminder('event', series, DateTime.utc(2026, 12, 7, 16));
      expect(server.remindersOfEvent(body['data']['id'] as int), hasLength(1));

      expect((await call('DELETE', '/calendar/$series')).$1, 204);
      expect(await listed('2026-12-01', '2026-12-31'), isEmpty);
      expect(server.reminders, isEmpty);
      expect((await call('DELETE', '/calendar/$series')).$1, 404);
    });
  });

  group('this and all following occurrences', () {
    test(
      'become a series of their own; the old one ends the day before',
      () async {
        final series = await weekly();
        final (status, body) = await call(
          'PUT',
          path(series, '2027-01-04T18:00:00', '/following'),
          {
            'title': 'Chor spät',
            'start_datetime': '2027-01-04T20:00',
            'end_datetime': '2027-01-04T21:00',
          },
        );
        expect(status, 201);
        final successor = body['data']['id'] as int;
        expect(successor, isNot(series));
        expect(body['data']['series_id'], successor);
        expect(body['data']['recurrence_id'], '2027-01-04T20:00:00');

        expect(await listed('2026-12-21', '2027-01-11'), [
          '2026-12-21T18:00 Chor',
          '2026-12-28T18:00 Chor',
          '2027-01-04T20:00 Chor spät',
          '2027-01-11T20:00 Chor spät',
        ]);
        final (_, old) = await call('GET', '/calendar/$series');
        expect(old['data']['recurrence_rule'], 'FREQ=WEEKLY;UNTIL=20270103');
      },
    );

    test('without a start begin at the chosen occurrence and keep length '
        'and rule', () async {
      final (_, created) = await call('POST', '/calendar', {
        'title': 'Kurs',
        'start_datetime': '2026-12-09T08:00',
        'end_datetime': '2026-12-09T09:00',
        'recurrence_rule': 'FREQ=DAILY;UNTIL=20261213',
      });
      final series = created['data']['id'] as int;
      final (status, body) = await call(
        'PUT',
        path(series, '2026-12-11T08:00:00', '/following'),
        {'title': 'Kurs, zweiter Teil'},
      );
      expect(status, 201);
      expect(body['data']['start_datetime'], '2026-12-11T08:00');
      expect(body['data']['end_datetime'], '2026-12-11T09:00');
      expect(body['data']['recurrence_rule'], 'FREQ=DAILY;UNTIL=20261213');
      expect(await listed('2026-12-09', '2026-12-14'), [
        '2026-12-09T08:00 Kurs',
        '2026-12-10T08:00 Kurs',
        '2026-12-11T08:00 Kurs, zweiter Teil',
        '2026-12-12T08:00 Kurs, zweiter Teil',
        '2026-12-13T08:00 Kurs, zweiter Teil',
      ]);
    });

    test('from the first occurrence on are the whole series', () async {
      final series = await weekly();
      final (status, body) = await call(
        'PUT',
        path(series, '2026-12-07T18:00:00', '/following'),
        {'title': 'Chor neu'},
      );
      expect(status, 200);
      expect(body['data']['id'], series);
      expect(await listed('2026-12-07', '2026-12-14'), [
        '2026-12-07T18:00 Chor neu',
        '2026-12-14T18:00 Chor neu',
      ]);
    });

    test('with a rule that comes to no occurrence are refused', () async {
      final series = await weekly();
      final (status, body) = await call(
        'PUT',
        path(series, '2026-12-14T18:00:00', '/following'),
        {'recurrence_rule': 'FREQ=DAILY;UNTIL=20261201'},
      );
      expect(status, 400);
      expect(body['reason'], 'empty_successor_series');
      expect(await listed('2026-12-07', '2026-12-21'), hasLength(3));
    });

    test(
      'are deleted together; from the first on that is the series',
      () async {
        final series = await weekly();
        final (status, _) = await call(
          'DELETE',
          path(series, '2026-12-21T18:00:00', '/following'),
        );
        expect(status, 204);
        expect(await listed('2026-12-01', '2027-01-31'), [
          '2026-12-07T18:00 Chor',
          '2026-12-14T18:00 Chor',
        ]);

        expect(
          (await call(
            'DELETE',
            path(series, '2026-12-07T18:00:00', '/following'),
          )).$1,
          204,
        );
        expect(await listed('2026-12-01', '2027-01-31'), isEmpty);
        expect((await call('GET', '/calendar/$series')).$1, 404);
      },
    );
  });

  group('what the account may write', () {
    late int single;
    late int series;

    setUp(() async {
      single = server.addEvent('Zahnarzt', '2026-12-10T10:00');
      series = await weekly();
    });

    Future<List<(int, dynamic)>> everyWrite() async => [
      await call('POST', '/calendar', {
        'title': 'x',
        'start_datetime': '2026-12-15T10:00',
      }),
      await call('PUT', '/calendar/$single', {'title': 'x'}),
      await call('DELETE', '/calendar/$single'),
      await call('PUT', path(series, '2026-12-14T18:00:00'), {'title': 'x'}),
      await call('DELETE', path(series, '2026-12-14T18:00:00')),
      await call('PUT', path(series, '2026-12-14T18:00:00', '/following'), {
        'title': 'x',
      }),
      await call('DELETE', path(series, '2026-12-14T18:00:00', '/following')),
    ];

    test('with read-only access every write answers 403 module_read_only, '
        'and reading goes on', () async {
      server.calendar = 'read';
      for (final (status, body) in await everyWrite()) {
        expect(status, 403);
        expect(body['reason'], 'module_read_only');
      }
      expect((await call('GET', '/calendar/$single')).$1, 200);
      expect((await call('GET', '/calendar/calendars')).$1, 200);
    });

    test('without the calendar everything answers 403 '
        'module_access_denied', () async {
      server.calendar = 'none';
      for (final (status, body) in await everyWrite()) {
        expect(status, 403);
        expect(body['reason'], 'module_access_denied');
      }
      expect((await call('GET', '/calendar/calendars')).$1, 403);
    });

    test('an account that may not change events of others gets 403 '
        'not_owner for one it neither created nor is assigned to', () async {
      server
        ..userId = 2
        ..editOthers = false;
      final writes = await everyWrite();
      expect(writes.first.$1, 201, reason: 'creating is always its own');
      for (final (status, body) in writes.skip(1)) {
        expect(status, 403);
        expect(body['reason'], 'not_owner');
      }
      expect(server.eventRow(single)!['title'], 'Zahnarzt');
    });

    test('the same account changes what it created and what it is '
        'assigned to', () async {
      server
        ..userId = 2
        ..editOthers = false;
      final (_, own) = await call('POST', '/calendar', {
        'title': 'Eigener',
        'start_datetime': '2026-12-16T15:00',
      });
      final (ownChange, _) = await call(
        'PUT',
        '/calendar/${own['data']['id']}',
        {'title': 'Eigener neu'},
      );
      expect(ownChange, 200);

      server.eventRow(single)!['assigned_users'] = [
        {'id': 2},
      ];
      final (assigned, _) = await call('PUT', '/calendar/$single', {
        'title': 'Vom Kind',
      });
      expect(assigned, 200);
      expect((await call('DELETE', '/calendar/$single')).$1, 204);
    });

    test('the account says whether it may change events of others', () async {
      final (_, allowed) = await call('GET', '/auth/me');
      expect(
        allowed['permissions']['capabilities']['calendar_edit_others'],
        'allow',
      );
      server
        ..editOthers = false
        ..calendar = 'read';
      final (_, body) = await call('GET', '/auth/me');
      expect(
        body['permissions']['capabilities']['calendar_edit_others'],
        'none',
      );
      expect(body['permissions']['modules']['calendar'], 'read');
    });
  });

  group('what a form offers', () {
    test('the calendars of the household, also to an account that only '
        'reads', () async {
      server.calendar = 'read';
      final (status, body) = await call('GET', '/calendar/calendars');
      expect(status, 200);
      expect(body['data'], hasLength(1));
      expect(body['data'][0]['id'], 1);
      expect(body['data'][0]['name'], 'Yuvomi');
      expect(body['data'][0]['is_default'], isTrue);
    });

    test('the members of the household, to every account', () async {
      server.calendar = 'none';
      final (status, body) = await call('GET', '/family/members');
      expect(status, 200);
      expect(
        [for (final m in body['data'] as List) m['display_name']],
        ['Ada', 'Ben'],
      );
      expect(body['data'][0]['avatar_color'], '#FF2D55');
    });
  });

  test(
    'a request that is carried out but never answered leaves its mark',
    () async {
      server.unanswered.add((method: 'POST', path: '/calendar'));
      await expectLater(
        call('POST', '/calendar', {
          'title': 'Ohne Antwort',
          'start_datetime': '2026-12-10T10:00',
        }),
        throwsA(isA<http.ClientException>()),
      );
      expect(await listed('2026-12-10', '2026-12-10'), [
        '2026-12-10T10:00 Ohne Antwort',
      ]);
    },
  );
}
