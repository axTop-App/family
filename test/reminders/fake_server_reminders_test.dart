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

  /// A record of a status and a map does not compare by content, so the two
  /// are checked one after the other.
  Future<void> answers(
    int status,
    Object? body,
    String method,
    String path,
  ) async {
    final (gotStatus, gotBody) = await call(method, path);
    expect(gotStatus, status, reason: '$method $path');
    expect(gotBody, body, reason: '$method $path');
  }

  String window({
    Duration from = Duration.zero,
    Duration to = const Duration(days: 14),
  }) {
    String iso(DateTime t) => t.toIso8601String().substring(0, 19);
    return 'from=${iso(now.add(from))}Z&to=${iso(now.add(to))}Z';
  }

  Future<List<int>> upcoming() async {
    final (status, body) = await call('GET', '/reminders/upcoming?${window()}');
    expect(status, 200);
    return [for (final r in body['data'] as List) r['id'] as int];
  }

  Future<List<int>> pending() async {
    final (status, body) = await call('GET', '/reminders/pending');
    expect(status, 200);
    return [for (final r in body['data'] as List) r['id'] as int];
  }

  group('upcoming', () {
    test('from and to are required', () async {
      for (final query in [
        '',
        '?from=2026-11-25T12:00:00Z',
        '?to=2026-11-26T12:00:00Z',
      ]) {
        final (status, _) = await call('GET', '/reminders/upcoming$query');
        expect(status, 400, reason: query);
      }
    });

    test('the window spans at most 14 days', () async {
      final (ok, _) = await call('GET', '/reminders/upcoming?${window()}');
      expect(ok, 200);
      final (tooWide, _) = await call(
        'GET',
        '/reminders/upcoming?${window(to: const Duration(days: 14, seconds: 1))}',
      );
      expect(tooWide, 400);
      final (backwards, _) = await call(
        'GET',
        '/reminders/upcoming?${window(from: const Duration(days: 2), to: const Duration(days: 1))}',
      );
      expect(backwards, 400);
    });

    test('names when each reminder fires, in UTC, earliest first', () async {
      final task = server.addTask('Müll rausbringen');
      final late = server.addReminder(
        'task',
        task,
        now.add(const Duration(days: 2)),
      );
      final early = server.addReminder(
        'event',
        7,
        now.add(const Duration(hours: 3)),
        {'entity_title': 'Zahnarzt'},
      );
      server.addReminder('task', task, now.add(const Duration(days: 20)));

      final (_, body) = await call('GET', '/reminders/upcoming?${window()}');

      final rows = (body['data'] as List).cast<Map<String, dynamic>>();
      expect(rows.map((r) => r['id']), [early, late]);
      expect(rows.first['fires_at'], '2026-11-25T15:00:00Z');
      expect(rows.first['entity_title'], 'Zahnarzt');
      expect(rows.last['entity_title'], 'Müll rausbringen');
      expect(rows.last['entity_type'], 'task');
      expect(rows.last['entity_id'], task);
    });

    test(
      'a task that is done drops out and comes back when reopened',
      () async {
        final task = server.addTask('Müll rausbringen');
        final id = server.addReminder(
          'task',
          task,
          now.add(const Duration(hours: 3)),
        );
        expect(await upcoming(), [id]);

        server.tasks[task]!['status'] = 'done';
        expect(await upcoming(), isEmpty);

        server.tasks[task]!['status'] = 'open';
        expect(await upcoming(), [id]);
      },
    );

    test('a deleted task takes its reminder along', () async {
      final task = server.addTask('Müll rausbringen');
      server.addReminder('task', task, now.add(const Duration(hours: 3)));

      server.removeTask(task);

      expect(await upcoming(), isEmpty);
      expect(server.reminders, isEmpty);
    });

    test('replacing the reminders of a thing hands out new ids', () async {
      final task = server.addTask('Müll rausbringen');
      final before = server.addReminder(
        'task',
        task,
        now.add(const Duration(hours: 3)),
      );

      final after = server.replaceReminders('task', task, [
        now.add(const Duration(hours: 5)),
      ]);

      expect(after.single, isNot(before));
      expect(await upcoming(), after);
    });
  });

  group('pending', () {
    test(
      'a reminder is listed from the moment it is due, and only here',
      () async {
        final task = server.addTask('Müll rausbringen');
        final id = server.addReminder(
          'task',
          task,
          now.add(const Duration(minutes: 1)),
        );
        expect(await upcoming(), [id]);
        expect(await pending(), isEmpty);

        server.clock = () => now.add(const Duration(minutes: 1));

        expect(await upcoming(), isEmpty);
        expect(await pending(), [id]);
        final (_, body) = await call('GET', '/reminders/pending');
        final row = (body['data'] as List).single as Map<String, dynamic>;
        // No fires_at here: the stored time, UTC without a zone.
        expect(row.containsKey('fires_at'), isFalse);
        expect(row['remind_at'], '2026-11-25T12:01:00');
      },
    );

    test(
      'a due reminder stays after its task is done, until dismissed',
      () async {
        final task = server.addTask('Müll rausbringen');
        final id = server.addReminder(
          'task',
          task,
          now.subtract(const Duration(hours: 1)),
        );

        server.tasks[task]!['status'] = 'done';
        expect(await pending(), [id]);

        await call('PATCH', '/reminders/$id/dismiss');
        expect(await pending(), isEmpty);
      },
    );
  });

  group('dismiss', () {
    test('can be repeated', () async {
      final id = server.addReminder(
        'event',
        7,
        now.subtract(const Duration(hours: 1)),
      );

      final (first, body) = await call('PATCH', '/reminders/$id/dismiss');
      final (second, _) = await call('PATCH', '/reminders/$id/dismiss');

      expect((first, second), (200, 200));
      expect(body['data'], {'id': id});
      expect(await pending(), isEmpty);
    });

    test('answers 404 for a reminder the server does not know', () async {
      final (status, _) = await call('PATCH', '/reminders/999/dismiss');
      expect(status, 404);
    });
  });

  group('the reminder of one task', () {
    String of(int task) => '/reminders?entity_type=task&entity_id=$task';

    Future<(int, dynamic)> set(int task, String at) => call(
      'POST',
      '/reminders',
      {'entity_type': 'task', 'entity_id': task, 'remind_at': at},
    );

    test(
      'reading answers null without one, also for an unknown task',
      () async {
        final task = server.addTask('Müll rausbringen');
        await answers(200, {'data': null}, 'GET', of(task));
        await answers(200, {'data': null}, 'GET', of(999));
      },
    );

    test('setting stores the instant as UTC without a zone', () async {
      final task = server.addTask('Müll rausbringen');
      final (status, body) = await set(task, '2026-11-26T18:00:00+02:00');
      expect(status, 201);
      expect(body['data']['remind_at'], '2026-11-26T16:00:00');
      final (_, read) = await call('GET', of(task));
      expect(read['data']['id'], body['data']['id']);
      expect(read['data'].containsKey('fires_at'), isFalse);
    });

    test(
      'setting replaces and hands out a new id, also for the same time',
      () async {
        final task = server.addTask('Müll rausbringen');
        final (_, first) = await set(task, '2026-11-26T16:00:00Z');
        final (_, second) = await set(task, '2026-11-26T16:00');
        expect(second['data']['id'], isNot(first['data']['id']));
        expect(second['data']['remind_at'], '2026-11-26T16:00:00');
        expect(server.reminders, hasLength(1));
        expect(await upcoming(), [second['data']['id']]);
      },
    );

    test('setting accepts a past time, which is due at once', () async {
      final task = server.addTask('Müll rausbringen');
      final (status, body) = await set(task, '2026-01-01T10:00:00Z');
      expect(status, 201);
      expect(await pending(), [body['data']['id']]);
    });

    test(
      'setting answers 404 for an unknown task and 400 for no time',
      () async {
        final task = server.addTask('Müll rausbringen');
        final (unknown, _) = await set(999, '2026-11-26T16:00:00Z');
        expect(unknown, 404);
        final (unreadable, body) = await set(task, 'morgen');
        expect(unreadable, 400);
        expect(body['reason'], 'validation');
      },
    );

    test('removing can be repeated and needs no reminder', () async {
      final task = server.addTask('Müll rausbringen');
      await set(task, '2026-11-26T16:00:00Z');
      await answers(204, null, 'DELETE', of(task));
      await answers(204, null, 'DELETE', of(task));
      await answers(204, null, 'DELETE', of(999));
      await answers(200, {'data': null}, 'GET', of(task));
    });

    test('somebody else\'s reminder stays out of sight and in place', () async {
      final task = server.addTask('Müll rausbringen');
      final theirs = server.addReminder(
        'task',
        task,
        now.add(const Duration(hours: 2)),
        {'created_by': 2},
      );
      await answers(200, {'data': null}, 'GET', of(task));
      expect(await upcoming(), isEmpty);
      await set(task, '2026-11-26T16:00:00Z');
      await call('DELETE', of(task));
      expect(server.reminders.keys, [theirs]);
    });

    test('a deleted task has no reminder and takes none', () async {
      final task = server.addTask('Müll rausbringen');
      await set(task, '2026-11-26T16:00:00Z');
      await answers(200, {'ok': true}, 'DELETE', '/tasks/$task');
      expect(server.reminders, isEmpty);
      await answers(200, {'data': null}, 'GET', of(task));
      final (status, _) = await set(task, '2026-11-26T16:00:00Z');
      expect(status, 404);
    });

    test('a done task keeps its reminder', () async {
      final task = server.addTask('Müll rausbringen', status: 'done');
      final (status, body) = await set(task, '2026-11-26T16:00:00Z');
      expect(status, 201);
      final (_, read) = await call('GET', of(task));
      expect(read['data']['id'], body['data']['id']);
      expect(await upcoming(), isEmpty);
    });

    test('without the calendar every route answers 403', () async {
      final task = server.addTask('Müll rausbringen');
      server.calendar = 'none';
      for (final (method, path, body) in [
        ('GET', of(task), null),
        ('POST', '/reminders', <String, dynamic>{}),
        ('DELETE', of(task), null),
        ('GET', '/reminders/pending', null),
        ('GET', '/reminders/upcoming?${window()}', null),
      ]) {
        final (status, answer) = await call(method, path, body);
        expect(status, 403, reason: '$method $path');
        expect(answer['reason'], 'module_access_denied');
      }
    });

    test('a read-only calendar reads and refuses to write', () async {
      final task = server.addTask('Müll rausbringen');
      final own = server.addReminder(
        'task',
        task,
        now.add(const Duration(hours: 2)),
      );
      server.calendar = 'read';
      final (_, read) = await call('GET', of(task));
      expect(read['data']['id'], own);
      expect(await upcoming(), [own]);
      for (final (method, path, body) in [
        ('POST', '/reminders', <String, dynamic>{}),
        ('DELETE', of(task), null),
        ('PATCH', '/reminders/$own/dismiss', null),
      ]) {
        final (status, answer) = await call(method, path, body);
        expect(status, 403, reason: '$method $path');
        expect(answer['reason'], 'module_read_only');
      }
      expect(server.reminders.keys, [own]);
    });
  });

  group('the reminders of an event', () {
    late int event;
    String all(int id) => '/reminders/all?entity_type=event&entity_id=$id';
    String set(int id) => '/reminders?entity_type=event&entity_id=$id';

    Future<List<String>> stored(int id) async {
      final (status, body) = await call('GET', all(id));
      expect(status, 200);
      return [for (final r in body['data'] as List) '${r['remind_at']}'];
    }

    setUp(() {
      // Ten in the morning in Berlin is nine in UTC.
      event = server.addEvent('Zahnarzt', '2026-12-10T10:00');
    });

    test('are a list, empty without one and for an event the server does '
        'not know', () async {
      await answers(200, {'data': <Object>[]}, 'GET', all(event));
      await answers(200, {'data': <Object>[]}, 'GET', all(9999));
      await answers(200, {'data': null}, 'GET', set(event));
    });

    test('are replaced as a whole; a moment that stays keeps its id', () async {
      final (status, first) = await call('PUT', set(event), {
        'remind_ats': ['2026-12-10T08:45:00Z', '2026-12-09T09:00:00Z'],
      });
      expect(status, 200);
      expect(
        [for (final r in first['data'] as List) r['remind_at']],
        ['2026-12-09T09:00:00', '2026-12-10T08:45:00'],
      );
      final kept = {
        for (final r in first['data'] as List) r['remind_at']: r['id'],
      };

      final (_, second) = await call('PUT', set(event), {
        'remind_ats': ['2026-12-10T08:45:00Z', '2026-12-10T08:00:00Z'],
      });
      final after = {
        for (final r in second['data'] as List) r['remind_at']: r['id'],
      };
      expect(after.keys, ['2026-12-10T08:00:00', '2026-12-10T08:45:00']);
      expect(after['2026-12-10T08:45:00'], kept['2026-12-10T08:45:00']);
      expect(kept.values, isNot(contains(after['2026-12-10T08:00:00'])));
      // The single read knows only one of them.
      final (_, single) = await call('GET', set(event));
      expect(single['data']['remind_at'], '2026-12-10T08:45:00');
    });

    test('are all removed by an empty list', () async {
      await call('PUT', set(event), {
        'remind_ats': ['2026-12-10T08:45:00Z'],
      });
      final (status, body) = await call('PUT', set(event), {
        'remind_ats': <String>[],
      });
      expect(status, 200);
      expect(body['data'], isEmpty);
      expect(await stored(event), isEmpty);
    });

    test('are at most five, and belong to an event the server knows', () async {
      final (tooMany, a) = await call('PUT', set(event), {
        'remind_ats': [
          for (var hour = 3; hour <= 8; hour++) '2026-12-10T0$hour:00:00Z',
        ],
      });
      expect(tooMany, 400);
      expect(a['error'], 'At most 5 reminders per entity.');
      expect(await stored(event), isEmpty);

      final (unknown, _) = await call('PUT', set(9999), {
        'remind_ats': ['2026-12-10T08:45:00Z'],
      });
      expect(unknown, 404);
    });

    test('stay where they are when the event moves', () async {
      await call('PUT', set(event), {
        'remind_ats': ['2026-12-10T08:00:00Z'],
      });
      await call('PUT', '/calendar/$event', {
        'start_datetime': '2026-12-11T10:00',
      });
      expect(await stored(event), ['2026-12-10T08:00:00']);
    });

    test('are listed as upcoming with the title of the event, and go with '
        'the event', () async {
      await call('PUT', set(event), {
        'remind_ats': ['2026-12-03T08:00:00Z'],
      });
      final (_, body) = await call('GET', '/reminders/upcoming?${window()}');
      expect(body['data'], hasLength(1));
      expect(body['data'][0]['entity_type'], 'event');
      expect(body['data'][0]['entity_id'], event);
      expect(body['data'][0]['entity_title'], 'Zahnarzt');
      expect(body['data'][0]['fires_at'], '2026-12-03T08:00:00Z');

      await call('DELETE', '/calendar/$event');
      final (_, after) = await call('GET', '/reminders/upcoming?${window()}');
      expect(after['data'], isEmpty);
    });

    test('of somebody else are not the caller\'s to see', () async {
      server.addReminder('event', event, DateTime.utc(2026, 12, 10, 8), {
        'created_by': 2,
      });
      expect(await stored(event), isEmpty);
    });

    test('can be read with read-only access, not written', () async {
      await call('PUT', set(event), {
        'remind_ats': ['2026-12-10T08:00:00Z'],
      });
      server.calendar = 'read';
      expect(await stored(event), ['2026-12-10T08:00:00']);
      final (status, body) = await call('PUT', set(event), {
        'remind_ats': <String>[],
      });
      expect(status, 403);
      expect(body['reason'], 'module_read_only');
    });

    group('in a series', () {
      late int series;
      String occurrence(String slot, [String tail = '']) =>
          '/calendar/$series/occurrences/${Uri.encodeComponent(slot)}$tail';

      setUp(() async {
        // Noon in Berlin is eleven in UTC.
        final (_, body) = await call('POST', '/calendar', {
          'title': 'Kurs',
          'start_datetime': '2026-12-07T12:00',
          'end_datetime': '2026-12-07T13:00',
          'recurrence_rule': 'FREQ=DAILY;UNTIL=20261213',
        });
        series = body['data']['id'] as int;
        await call('PUT', set(series), {
          'remind_ats': ['2026-12-07T10:45:00Z'],
        });
      });

      test('belong to its first start, once', () async {
        final (_, body) = await call(
          'GET',
          '/reminders/upcoming?from=2026-12-01T00:00:00Z&to=2026-12-14T00:00:00Z',
        );
        expect(
          [for (final r in body['data'] as List) r['fires_at']],
          ['2026-12-07T10:45:00Z'],
        );
      });

      test('an occurrence gets its own from lead times in minutes', () async {
        final (status, body) = await call(
          'PUT',
          occurrence('2026-12-10T12:00:00'),
          {
            'reminder_offsets': [60],
          },
        );
        expect(status, 200);
        final own = body['data']['id'] as int;
        expect(own, isNot(series));
        expect(body['data']['reminder_owner_id'], own);
        expect(body['data']['reminder_anchor_start'], '2026-12-10T12:00');
        expect(await stored(own), ['2026-12-10T10:00:00']);
        expect(await stored(series), ['2026-12-07T10:45:00']);
      });

      test('the lead times of the series are no difference: no occurrence '
          'of its own comes of them and nothing reminds of it', () async {
        final (status, body) = await call(
          'PUT',
          occurrence('2026-12-09T12:00:00'),
          {
            'reminder_offsets': [15],
          },
        );
        expect(status, 200);
        expect(body['data']['id'], series);
        expect(body['data']['is_occurrence_override'], isFalse);
        expect(body['data']['reminder_owner_id'], series);
        expect(server.reminders, hasLength(1));
      });

      test('an empty list makes an occurrence that owns none', () async {
        final (_, body) = await call('PUT', occurrence('2026-12-11T12:00:00'), {
          'reminder_offsets': <int>[],
        });
        final own = body['data']['id'] as int;
        expect(own, isNot(series));
        expect(body['data']['reminder_owner_id'], own);
        expect(await stored(own), isEmpty);
      });

      test(
        'for whole days lead times count from nine in the household',
        () async {
          final (_, created) = await call('POST', '/calendar', {
            'title': 'Ferien',
            'start_datetime': '2026-12-15',
            'all_day': true,
            'recurrence_rule': 'FREQ=DAILY;UNTIL=20261219',
          });
          final days = created['data']['id'] as int;
          final (_, body) = await call(
            'PUT',
            '/calendar/$days/occurrences/2026-12-16',
            {
              'reminder_offsets': [60],
            },
          );
          expect(await stored(body['data']['id'] as int), [
            '2026-12-16T07:00:00',
          ]);
        },
      );

      test(
        'this and all following take the lead times they are given',
        () async {
          final (status, body) = await call(
            'PUT',
            occurrence('2026-12-12T12:00:00', '/following'),
            {
              'reminder_offsets': [30],
            },
          );
          expect(status, 201);
          expect(await stored(body['data']['id'] as int), [
            '2026-12-12T10:30:00',
          ]);
        },
      );

      test('this and all following inherit the lead times of the series '
          'when none are given', () async {
        final (_, body) = await call(
          'PUT',
          occurrence('2026-12-10T12:00:00', '/following'),
          {'title': 'Kurs, zweiter Teil'},
        );
        final successor = body['data']['id'] as int;
        expect(body['data']['reminder_owner_id'], successor);
        expect(await stored(successor), ['2026-12-10T10:45:00']);
        expect(await stored(series), ['2026-12-07T10:45:00']);
      });
    });
  });

  group('preferences', () {
    test('name the zone the household keeps its times in', () async {
      server.timezone = 'Europe/Lisbon';
      final (status, body) = await call('GET', '/preferences');
      expect(status, 200);
      expect(body['data']['timezone_effective'], 'Europe/Lisbon');
    });
  });
}
