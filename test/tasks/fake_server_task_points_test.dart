import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/fake_server.dart';

/// Points at tasks on the stand-in server, as measured against Yuvomi
/// 2.95.0: how a point value is taken, what a new task gets without one, and
/// what finishing and reopening book.
void main() {
  late FakeServer server;
  late http.Client client;
  late DateTime now;

  const ada = 1;
  const ben = 2;

  setUp(() {
    now = DateTime.utc(2026, 11, 26, 12);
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

  Future<int> create(Map<String, dynamic> fields) async {
    final (status, body) = await call('POST', '/tasks', {
      'title': 'Müll rausbringen',
      ...fields,
    });
    expect(status, 201);
    return body['data']['id'] as int;
  }

  Future<void> setStatus(int id, String status) async {
    final (code, _) = await call('PATCH', '/tasks/$id/status', {
      'status': status,
    });
    expect(code, 200);
  }

  List<(int, int, String)> booked() => [
    for (final l in server.ledger)
      (l['user_id'] as int, l['delta'] as int, l['type'] as String),
  ];

  group('the point value of a task', () {
    test('is kept as a whole number from 0 to 10000, cut rather than '
        'refused', () async {
      for (final (sent, kept) in [
        (5, 5),
        (0, 0),
        (-3, 0),
        (2.7, 2),
        (1000000, 10000),
        (10000, 10000),
        (null, 0),
      ]) {
        final id = await create({'points': sent});
        expect(server.tasks[id]!['points'], kept, reason: '$sent');
        final (status, body) = await call('PUT', '/tasks/$id', {
          'points': sent,
        });
        expect(status, 200);
        expect(body['data']['points'], kept, reason: '$sent');
      }
    });

    test('a text is refused with 400 `validation`, on a new task and on a '
        'change', () async {
      final (created, body) = await call('POST', '/tasks', {
        'title': 'Müll rausbringen',
        'points': 'viele',
      });
      expect(created, 400);
      expect(body['reason'], 'validation');
      expect(server.tasks, isEmpty);

      final id = await create({'points': 5});
      final (changed, answer) = await call('PUT', '/tasks/$id', {
        'points': '7',
      });
      expect(changed, 400);
      expect(answer['reason'], 'validation');
      expect(server.tasks[id]!['points'], 5);
    });

    test('a change of other fields leaves it alone', () async {
      final id = await create({'points': 5});

      await call('PUT', '/tasks/$id', {'title': 'Altpapier'});

      expect(server.tasks[id]!['points'], 5);
      expect(server.tasks[id]!['title'], 'Altpapier');
    });

    test('a new task that names none takes the household\'s default, one '
        'that names 0 has none, and a subtask never has any', () async {
      server.defaultPoints = 5;

      final plain = await create({});
      final zero = await create({'points': 0});
      final own = await create({'points': 9});
      final sub = await create({'parent_task_id': plain});

      expect(server.tasks[plain]!['points'], 5);
      expect(server.tasks[zero]!['points'], 0);
      expect(server.tasks[own]!['points'], 9);
      expect(server.tasks[sub]!['points'], 0);
    });

    test('the options name the default, and the preferences do', () async {
      server.defaultPoints = 5;

      final (_, options) = await call('GET', '/tasks/meta/options');
      final (_, preferences) = await call('GET', '/preferences');

      expect(options['default_points'], 5);
      expect(preferences['data']['tasks_default_points'], 5);
      expect(options['users'], isNotEmpty);
    });
  });

  group('finishing and reopening', () {
    test('finishing books the points for the assigned people who take '
        'part', () async {
      server
        ..setParticipant(ada, true)
        ..setParticipant(ben, true);
      final id = await create({
        'points': 7,
        'assigned_to': [ben],
      });

      await setStatus(id, 'done');

      expect(booked(), [(ben, 7, 'earn')]);
      expect(server.ledger.single['reason'], 'Müll rausbringen');
      expect(server.ledger.single['task_id'], id);
      expect(server.balanceOf(ben), 7);
      expect(server.balanceOf(ada), 0);
    });

    test('every assigned person gets the full value', () async {
      server
        ..setParticipant(ada, true)
        ..setParticipant(ben, true);
      final id = await create({
        'points': 7,
        'assigned_to': [ada, ben],
      });

      await setStatus(id, 'done');

      expect(booked(), unorderedEquals([(ada, 7, 'earn'), (ben, 7, 'earn')]));
    });

    test('without anybody assigned the person who ticks it off gets '
        'them', () async {
      server.setParticipant(ada, true);
      final id = await create({'points': 7});

      await setStatus(id, 'done');

      expect(booked(), [(ada, 7, 'earn')]);
    });

    test('assigned only to somebody who does not take part, they go to '
        'whoever ticks it off', () async {
      server.setParticipant(ada, true);
      final id = await create({
        'points': 7,
        'assigned_to': [ben],
      });

      await setStatus(id, 'done');

      expect(booked(), [(ada, 7, 'earn')]);
    });

    test('who does not take part gets none', () async {
      final unassigned = await create({'points': 7});
      final assigned = await create({
        'points': 7,
        'assigned_to': [ada],
      });

      await setStatus(unassigned, 'done');
      await setStatus(assigned, 'done');

      expect(server.ledger, isEmpty);
    });

    test('a task without points books nothing', () async {
      server.setParticipant(ada, true);
      final id = await create({});

      await setStatus(id, 'done');

      expect(server.ledger, isEmpty);
    });

    test('reopening books the points back, and finishing again books them '
        'anew', () async {
      server.setParticipant(ada, true);
      final id = await create({'points': 7});

      await setStatus(id, 'done');
      await setStatus(id, 'open');

      expect(booked(), [(ada, 7, 'earn'), (ada, -7, 'reversal')]);
      expect(server.ledger.last['reason'], 'Müll rausbringen');
      expect(server.ledger.last['task_id'], id);
      expect(server.ledger.last['redemption_id'], isNull);
      expect(server.balanceOf(ada), 0);

      await setStatus(id, 'done');
      expect(server.balanceOf(ada), 7);
      expect(server.ledger, hasLength(3));
    });

    test('a status that arrives twice books once', () async {
      server.setParticipant(ada, true);
      final id = await create({'points': 7});

      await setStatus(id, 'done');
      await setStatus(id, 'done');
      await setStatus(id, 'in_progress');
      await setStatus(id, 'open');

      expect(booked(), [(ada, 7, 'earn'), (ada, -7, 'reversal')]);
    });

    test('a point value changed after finishing changes no booking, and '
        'reopening takes back what was booked', () async {
      server.setParticipant(ada, true);
      final id = await create({'points': 7});
      await setStatus(id, 'done');

      await call('PUT', '/tasks/$id', {'points': 50});

      expect(booked(), [(ada, 7, 'earn')]);
      expect(server.balanceOf(ada), 7);

      await setStatus(id, 'open');
      expect(booked().last, (ada, -7, 'reversal'));
      expect(server.balanceOf(ada), 0);
    });

    test('with late decay a task finished two days late earns two points '
        'less and says so', () async {
      server
        ..setParticipant(ada, true)
        ..lateDecay = true;
      final late = await create({'points': 5, 'due_date': '2026-11-24'});
      final onTime = await create({'points': 5, 'due_date': '2026-11-26'});
      final veryLate = await create({'points': 3, 'due_date': '2026-11-01'});

      await setStatus(late, 'done');
      await setStatus(onTime, 'done');
      await setStatus(veryLate, 'done');

      final rows = {for (final l in server.ledger) l['task_id']: l};
      expect(
        (
          rows[late]!['delta'],
          rows[late]!['decay_days'],
          rows[late]!['base_points'],
        ),
        (3, 2, 5),
      );
      expect(
        (
          rows[onTime]!['delta'],
          rows[onTime]!['decay_days'],
          rows[onTime]!['base_points'],
        ),
        (5, null, null),
      );
      // Never below one point.
      expect(
        (rows[veryLate]!['delta'], rows[veryLate]!['base_points']),
        (1, 3),
      );
    });

    test('without late decay a late task earns its full value', () async {
      server.setParticipant(ada, true);
      final id = await create({'points': 5, 'due_date': '2026-11-24'});

      await setStatus(id, 'done');

      expect(booked(), [(ada, 5, 'earn')]);
      expect(server.ledger.single['decay_days'], isNull);
    });
  });
}
