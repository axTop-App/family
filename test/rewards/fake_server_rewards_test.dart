import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/fake_server.dart';

/// The stand-in server has to behave like the real one where the app relies
/// on it. Each test names what was measured against Yuvomi 2.95.0, with a
/// device credential of an admin, of a child and of a member who does not
/// take part.
void main() {
  late FakeServer server;
  late http.Client client;
  late DateTime now;

  // Ada is the account behind the device, Ben somebody else.
  const ada = 1;
  const ben = 2;

  setUp(() {
    now = DateTime.utc(2026, 11, 26, 12);
    server = FakeServer()
      ..clock = (() => now)
      ..wrongOnPurpose = true;
    client = server.client;
  });

  /// A minute passes on the server, so that what follows is newer.
  void later() => now = now.add(const Duration(minutes: 1));

  Future<(int, dynamic, Map<String, String>)> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? key,
  }) async {
    final request = http.Request(
      method,
      Uri.parse('https://yuvomi.test/api/v1$path'),
    )..headers['Authorization'] = 'Bearer ${server.credential}';
    if (body != null) request.body = jsonEncode(body);
    if (key != null) request.headers['Idempotency-Key'] = key;
    final response = await http.Response.fromStream(await client.send(request));
    return (
      response.statusCode,
      response.body.isEmpty ? null : jsonDecode(response.body),
      response.headers,
    );
  }

  Future<(int, dynamic)> call(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final (status, answer, _) = await send(method, path, body: body);
    return (status, answer);
  }

  Future<Map<String, dynamic>> overview() async {
    final (status, body) = await call('GET', '/rewards/overview');
    expect(status, 200);
    return body['data'] as Map<String, dynamic>;
  }

  Future<List<dynamic>> requests([String query = '']) async {
    final (status, body) = await call('GET', '/rewards/redemptions$query');
    expect(status, 200);
    return body['data'] as List;
  }

  Future<List<dynamic>> entries([String query = '?limit=500']) async {
    final (status, body) = await call('GET', '/rewards/ledger$query');
    expect(status, 200);
    return body['data'] as List;
  }

  group('GET /rewards/overview', () {
    test('names everybody who takes part with their points, the most '
        'first', () async {
      server
        ..setParticipant(ada, true)
        ..setParticipant(ben, true)
        ..addBonus(ada, 28)
        ..addBonus(ben, 103);

      final balances = (await overview())['balances'] as List;

      expect(
        [for (final b in balances) (b['id'], b['balance'], b['rank'])],
        [(ben, 103, 1), (ada, 28, 2)],
      );
      expect(balances.first['display_name'], 'Ben');
      expect(balances.first['avatar_color'], '#0A84FF');
    });

    test('the household\'s order breaks a tie, and both share a '
        'rank', () async {
      server
        ..setParticipant(ada, true)
        ..setParticipant(ben, true)
        ..addBonus(ben, 10)
        ..addBonus(ada, 10);

      final balances = (await overview())['balances'] as List;

      expect(
        [for (final b in balances) (b['id'], b['rank'])],
        [(ada, 1), (ben, 1)],
      );
    });

    test('an account that does not take part gets all of them too, and is '
        'not among them', () async {
      server
        ..setParticipant(ben, true)
        ..addBonus(ben, 12);

      final data = await overview();

      expect([for (final b in data['balances'] as List) b['id']], [ben]);
      expect(data['me'], ada);
    });

    test('a balance can be below zero', () async {
      server
        ..setParticipant(ada, true)
        ..addBonus(ada, -5, reason: 'Korrektur');

      final balances = (await overview())['balances'] as List;

      expect(balances.single['balance'], -5);
    });

    test('lists the active rewards by order, price and name, a sold out one '
        'with nothing remaining and none that is switched off', () async {
      server
        ..setParticipant(ada, true)
        ..addBonus(ada, 100);
      final cinema = server.addReward(
        'Kinoabend',
        50,
        icon: '🎬',
        description: 'Ein Film nach Wahl',
      );
      final late = server.addReward('Länger aufbleiben', 20);
      final ice = server.addReward('Eis essen', 10, icon: '🍦', quantity: 1);
      final two = server.addReward('Zwei Stück', 20, quantity: 2);
      server.addReward('Alte Prämie', 5, active: false);
      final first = server.addReward('Ganz vorn', 90, sortOrder: -1);
      server.decideRedemption(server.addRedemption(ada, ice), fulfill: true);
      server.decideRedemption(server.addRedemption(ada, two), fulfill: true);

      final catalog = (await overview())['catalog'] as List;

      expect(
        [for (final c in catalog) (c['id'], c['cost'], c['remaining'])],
        [
          (first, 90, null),
          (ice, 10, 0),
          (late, 20, null),
          (two, 20, 1),
          (cinema, 50, null),
        ],
      );
      final shown = catalog.last as Map<String, dynamic>;
      expect(shown['name'], 'Kinoabend');
      expect(shown['icon'], '🎬');
      expect(shown['description'], 'Ein Film nach Wahl');
      expect(catalog[1]['quantity'], 1);
      expect(catalog[2]['icon'], isNull);
    });

    test('an open request holds points and no unit', () async {
      server
        ..setParticipant(ada, true)
        ..addBonus(ada, 100);
      final ice = server.addReward('Eis essen', 10, quantity: 1);
      server.addRedemption(ada, ice);

      final catalog = (await overview())['catalog'] as List;

      expect(catalog.single['remaining'], 1);
    });

    test('counts the open requests for rewards of the whole household, and '
        'no request for pocket money', () async {
      server
        ..setParticipant(ada, true)
        ..setParticipant(ben, true)
        ..addBonus(ada, 100)
        ..addBonus(ben, 100);
      final reward = server.addReward('Länger aufbleiben', 20);
      server
        ..addRedemption(ada, reward)
        ..addRedemption(ben, reward)
        ..addRedemption(ben, reward, kind: 'withdrawal')
        ..addRedemption(ada, reward, kind: 'withdrawal');
      server.decideRedemption(server.addRedemption(ben, reward), fulfill: true);

      final data = await overview();

      expect(data['pendingCount'], 2);
      expect(data['moneyPendingCount'], 1);
    });

    test('a device is never an admin, also not with the account of '
        'one', () async {
      server.role = 'admin';

      expect((await overview())['isAdmin'], isFalse);
      final (_, me) = await call('GET', '/auth/me');
      expect(me['user']['role'], 'admin');
      expect(me['permissions']['admin'], isFalse);
      expect(me['permissions']['modules']['rewards'], 'write');
    });
  });

  group('GET /rewards/redemptions', () {
    late int reward;

    setUp(() {
      server
        ..setParticipant(ada, true)
        ..setParticipant(ben, true)
        ..addBonus(ada, 200)
        ..addBonus(ben, 200);
      reward = server.addReward('Länger aufbleiben', 20, icon: '🌙');
    });

    test('answers only the caller\'s own, also to the account of an '
        'admin', () async {
      final mine = server.addRedemption(ada, reward, note: 'Am Samstag bitte');
      server.addRedemption(ben, reward);
      server.role = 'admin';

      final rows = await requests();

      expect([for (final r in rows) r['id']], [mine]);
      expect(rows.single, {
        'id': mine,
        'user_id': ada,
        'catalog_id': reward,
        'kind': 'reward',
        'currency': null,
        'reward_name': 'Länger aufbleiben',
        'reward_icon': '🌙',
        'cost': 20,
        'status': 'pending',
        'note': 'Am Samstag bitte',
        'decision_reason': null,
        'decided_at': null,
        'created_at': '2026-11-26T12:00:00Z',
        'user_name': 'Ada',
        'user_color': '#FF2D55',
        'user_avatar': null,
        'decided_by_name': null,
        'user_balance': 180,
        'minor_unit': null,
      });
    });

    test('open ones come first, then the newest', () async {
      final old = server.addRedemption(ada, reward);
      later();
      final fulfilled = server.addRedemption(ada, reward);
      later();
      final rejected = server.addRedemption(ada, reward);
      later();
      final open = server.addRedemption(ada, reward);
      later();
      server
        ..decideRedemption(fulfilled, fulfill: true, by: ben)
        ..decideRedemption(rejected, fulfill: false, by: ben);

      final rows = await requests();

      expect(
        [for (final r in rows) (r['id'], r['status'])],
        [
          (open, 'pending'),
          (old, 'pending'),
          (rejected, 'rejected'),
          (fulfilled, 'fulfilled'),
        ],
      );
      expect(rows[2]['decided_by_name'], 'Ben');
      expect(rows[2]['decided_at'], '2026-11-26T12:04:00Z');
    });

    test('without `kind` no request for pocket money, with it those '
        'too', () async {
      final points = server.addRedemption(ada, reward);
      final money = server.addRedemption(ada, reward, kind: 'withdrawal');

      expect([for (final r in await requests()) r['id']], [points]);
      expect([
        for (final r in await requests('?kind=all')) r['id'],
      ], unorderedEquals([points, money]));
      expect((await call('GET', '/rewards/redemptions?kind=x')).$1, 400);
    });

    test('a request refused because no unit was left says so', () async {
      final ice = server.addReward('Eis essen', 10, quantity: 1);
      final first = server.addRedemption(ada, ice);
      final second = server.addRedemption(ada, ice);
      server
        ..decideRedemption(first, fulfill: true)
        ..decideRedemption(second, fulfill: true);

      final rows = {for (final r in await requests()) r['id']: r};

      expect(rows[first]['status'], 'fulfilled');
      expect(rows[second]['status'], 'rejected');
      expect(rows[second]['decision_reason'], 'out_of_stock');
      // The points of the refused one came back.
      expect(server.balanceOf(ada), 190);
    });
  });

  group('GET /rewards/ledger', () {
    test('answers the entries of everybody, the newest first', () async {
      server
        ..setParticipant(ada, true)
        ..setParticipant(ben, true);
      final first = server.addBonus(ada, 10, reason: 'Fürs Helfen', by: ben);
      later();
      final second = server.addBonus(ben, 5);
      final third = server.addBonus(ada, -3, reason: 'Korrektur');

      final rows = await entries();

      expect([for (final r in rows) r['id']], [third, second, first]);
      expect(rows.last, {
        'id': first,
        'user_id': ada,
        'delta': 10,
        'type': 'bonus',
        'reason': 'Fürs Helfen',
        'task_id': null,
        'decay_days': null,
        'base_points': null,
        'redemption_id': null,
        'note': null,
        'created_at': '2026-11-26T12:00:00Z',
        'user_name': 'Ada',
        'user_color': '#FF2D55',
        'user_avatar': null,
        'actor_name': 'Ben',
      });
      expect(rows.first['type'], 'adjust');
      expect(rows[1]['reason'], isNull);
    });

    test('answers 100 without a limit, at most 500 with one, and one person '
        'on demand', () async {
      server
        ..setParticipant(ada, true)
        ..setParticipant(ben, true);
      for (var i = 0; i < 501; i++) {
        server.addBonus(i.isEven ? ada : ben, 1);
      }
      final newest = server.ledger.last['id'];
      final oldest = server.ledger.first['id'];

      expect(await entries(''), hasLength(100));
      expect(await entries('?limit=0'), hasLength(100));
      expect(await entries('?limit=3'), hasLength(3));
      final most = await entries('?limit=500');
      expect(most, hasLength(500));
      expect(most.first['id'], newest);
      // The oldest of 501 is the one that is left out.
      expect([for (final r in most) r['id']], isNot(contains(oldest)));
      expect(await entries('?limit=1000'), hasLength(500));
      final bens = await entries('?limit=500&user_id=$ben');
      expect(bens, hasLength(250));
      expect(bens.every((r) => r['user_id'] == ben), isTrue);
      final (status, body) = await call('GET', '/rewards/ledger?limit=abc');
      expect(status, 400);
      expect(body['reason'], 'validation');
    });

    test('a request and its way back are two entries that name the '
        'request', () async {
      server
        ..setParticipant(ada, true)
        ..addBonus(ada, 50);
      final reward = server.addReward('Länger aufbleiben', 20);
      later();
      final request = server.addRedemption(ada, reward);
      later();
      server.decideRedemption(request, fulfill: false, by: ben);

      final rows = await entries();

      expect(
        [
          for (final r in rows.take(2))
            (r['type'], r['delta'], r['reason'], r['redemption_id']),
        ],
        [
          ('reversal', 20, 'Länger aufbleiben', request),
          ('redeem', -20, 'Länger aufbleiben', request),
        ],
      );
    });

    test('the entry for a private task of somebody else comes without the '
        'task, the caller\'s own with it', () async {
      server
        ..setParticipant(ada, true)
        ..setParticipant(ben, true);
      final secret = server.addTask('Geheim');
      server.tasks[secret]!.addAll({
        'points': 4,
        'visibility': 'private',
        'created_by': ben,
      });
      final open = server.addTask('Müll rausbringen');
      server.tasks[open]!.addAll({'points': 7, 'created_by': ben});
      final mine = server.addTask('Meins');
      server.tasks[mine]!.addAll({
        'points': 2,
        'visibility': 'private',
        'created_by': ada,
      });
      server
        ..setTaskStatus(secret, 'done', by: ben)
        ..setTaskStatus(open, 'done', by: ben)
        ..setTaskStatus(mine, 'done', by: ada);

      final rows = {for (final r in await entries()) r['delta']: r};

      expect(rows[4]['user_id'], ben);
      expect(rows[4]['type'], 'earn');
      expect(rows[4]['reason'], isNull);
      expect(rows[4]['task_id'], isNull);
      expect(rows[7]['reason'], 'Müll rausbringen');
      expect(rows[7]['task_id'], open);
      expect(rows[2]['reason'], 'Meins');
      expect(rows[2]['task_id'], mine);
    });

    test('once a task is deleted its entry stays with its owner', () async {
      server
        ..setParticipant(ada, true)
        ..setParticipant(ben, true);
      final task = server.addTask('Müll rausbringen');
      server.tasks[task]!['points'] = 7;
      server.tasks[task]!['assigned_users'] = [
        {'id': ada},
        {'id': ben},
      ];
      server
        ..setTaskStatus(task, 'done', by: ada)
        ..removeTask(task);

      final rows = {for (final r in await entries()) r['user_id']: r};

      expect(rows[ada]['reason'], 'Müll rausbringen');
      expect(rows[ada]['task_id'], isNull);
      expect(rows[ben]['reason'], isNull);
      expect(rows[ben]['delta'], 7);
    });
  });

  group('what somebody else does', () {
    late int reward;

    setUp(() {
      server
        ..setParticipant(ada, true)
        ..addBonus(ada, 50);
      reward = server.addReward('Länger aufbleiben', 20);
    });

    test('taking somebody out of the rewards takes them out of the '
        'balances, and their entries stay', () async {
      server.setParticipant(ada, false);

      expect((await overview())['balances'], isEmpty);
      expect(await entries(), hasLength(1));
    });

    test('a reward switched off or deleted is no longer listed', () async {
      final other = server.addReward('Kinoabend', 50);
      server.setRewardActive(reward, false);
      expect(
        [for (final c in (await overview())['catalog'] as List) c['id']],
        [other],
      );

      server.removeReward(other);
      expect((await overview())['catalog'], isEmpty);
    });

    test('a request keeps name and price of a reward that is '
        'deleted', () async {
      final request = server.addRedemption(ada, reward);
      server.removeReward(reward);

      final row = (await requests()).single;

      expect(row['id'], request);
      expect(row['catalog_id'], isNull);
      expect(row['reward_name'], 'Länger aufbleiben');
      expect(row['cost'], 20);
    });

    test('agreeing leaves the points gone, rejecting books them '
        'back', () async {
      final agreed = server.addRedemption(ada, reward);
      final refused = server.addRedemption(ada, reward);
      expect(server.balanceOf(ada), 10);

      server
        ..decideRedemption(agreed, fulfill: true)
        ..decideRedemption(refused, fulfill: false);

      expect(server.balanceOf(ada), 30);
      expect((await overview())['pendingCount'], 0);
    });

    test('taking a rejection back opens the request again, and the entry '
        'that booked the points back is gone', () async {
      final request = server.addRedemption(ada, reward);
      server.decideRedemption(request, fulfill: false);
      final before = [for (final r in await entries()) r['id']];
      expect(before, hasLength(3));

      server.reopenRedemption(request);

      final after = await entries();
      expect(after, hasLength(2));
      expect(after.any((r) => r['type'] == 'reversal'), isFalse);
      expect(server.balanceOf(ada), 30);
      final row = (await requests()).single;
      expect(row['status'], 'pending');
      expect(row['decided_at'], isNull);
      expect(row['decided_by_name'], isNull);
    });
  });

  group('POST /rewards/redemptions', () {
    late int reward;

    setUp(() {
      server
        ..setParticipant(ada, true)
        ..addBonus(ada, 28);
      reward = server.addReward('Länger aufbleiben', 20);
    });

    test('files the request and takes the points at once', () async {
      later();
      final (status, body) = await call(
        'POST',
        '/rewards/redemptions',
        body: {'catalog_id': reward, 'note': ' Am Samstag bitte '},
      );

      expect(status, 201);
      final row = body['data'] as Map<String, dynamic>;
      expect(row['status'], 'pending');
      expect(row['user_id'], ada);
      expect(row['catalog_id'], reward);
      expect(row['reward_name'], 'Länger aufbleiben');
      expect(row['cost'], 20);
      // Without the space around it.
      expect(row['note'], 'Am Samstag bitte');
      expect(row['created_at'], '2026-11-26T12:01:00Z');
      expect(row['decided_at'], isNull);
      // The answer does not say who decided; the list does.
      expect(row.containsKey('decided_by_name'), isFalse);
      expect(server.balanceOf(ada), 8);
      expect((await overview())['balances'][0]['balance'], 8);
      expect((await requests()).single['id'], row['id']);
      final booked = (await entries()).first;
      expect(
        (booked['type'], booked['delta'], booked['redemption_id']),
        ('redeem', -20, row['id']),
      );
    });

    test('a note is cut to 500 characters and an empty one is none', () async {
      server.addBonus(ada, 100);
      final (_, long) = await call(
        'POST',
        '/rewards/redemptions',
        body: {'catalog_id': reward, 'note': 'x' * 600},
      );
      final (_, empty) = await call(
        'POST',
        '/rewards/redemptions',
        body: {'catalog_id': reward, 'note': '   '},
      );

      expect((long['data']['note'] as String).length, 500);
      expect(empty['data']['note'], isNull);
    });

    test('a device asks for itself, whoever it names', () async {
      server
        ..setParticipant(ben, true)
        ..addBonus(ben, 100)
        ..role = 'admin';

      final (status, body) = await call(
        'POST',
        '/rewards/redemptions',
        body: {'catalog_id': reward, 'user_id': ben},
      );

      expect(status, 201);
      expect(body['data']['user_id'], ada);
      expect(server.balanceOf(ben), 100);
      expect(server.balanceOf(ada), 8);
    });

    test('with the household\'s approval switched off it is fulfilled at '
        'once', () async {
      server.requireApproval = false;

      final (status, body) = await call(
        'POST',
        '/rewards/redemptions',
        body: {'catalog_id': reward},
      );

      expect(status, 201);
      expect(body['data']['status'], 'fulfilled');
      expect(body['data']['decided_at'], isNotNull);
      expect(server.balanceOf(ada), 8);
      expect((await requests()).single['decided_by_name'], 'Ada');
      expect((await overview())['pendingCount'], 0);
      final (_, preferences) = await call('GET', '/preferences');
      expect(preferences['data']['rewards_require_approval'], isFalse);
    });

    test('the same key a second time answers the same and files nothing '
        'more', () async {
      final body = {'catalog_id': reward, 'note': 'idem'};
      final (firstStatus, first, firstHeaders) = await send(
        'POST',
        '/rewards/redemptions',
        body: body,
        key: 'key-1',
      );
      final (secondStatus, second, secondHeaders) = await send(
        'POST',
        '/rewards/redemptions',
        // The same content put together in another order.
        body: {'note': 'idem', 'catalog_id': reward},
        key: 'key-1',
      );

      expect(firstStatus, 201);
      expect(firstHeaders['idempotent-replayed'], isNull);
      expect(secondStatus, 201);
      expect(secondHeaders['idempotent-replayed'], 'true');
      expect(second, first);
      expect(server.redemptions, hasLength(1));
      expect(server.balanceOf(ada), 8);
    });

    test('a refusal is not kept: the same key may try again', () async {
      server.addBonus(ada, -20);
      final (refused, _, _) = await send(
        'POST',
        '/rewards/redemptions',
        body: {'catalog_id': reward},
        key: 'key-2',
      );
      server.addBonus(ada, 20);
      final (accepted, _, headers) = await send(
        'POST',
        '/rewards/redemptions',
        body: {'catalog_id': reward},
        key: 'key-2',
      );

      expect(refused, 400);
      expect(accepted, 201);
      expect(headers['idempotent-replayed'], isNull);
    });

    test('a request whose answer got lost was carried out, and its key '
        'answers it again', () async {
      server.unanswered.add((
        method: 'POST',
        path: RegExp(r'^/rewards/redemptions$'),
      ));
      await expectLater(
        send(
          'POST',
          '/rewards/redemptions',
          body: {'catalog_id': reward},
          key: 'key-3',
        ),
        throwsA(isA<http.ClientException>()),
      );
      expect(server.redemptions, hasLength(1));

      final (status, body, headers) = await send(
        'POST',
        '/rewards/redemptions',
        body: {'catalog_id': reward},
        key: 'key-3',
      );

      expect(status, 201);
      expect(headers['idempotent-replayed'], 'true');
      expect(body['data']['id'], server.redemptions.keys.single);
      expect(server.balanceOf(ada), 8);
    });
  });

  group('PATCH /rewards/redemptions/{id}', () {
    test('`cancel` on an own open request books the points back', () async {
      server
        ..setParticipant(ada, true)
        ..addBonus(ada, 28);
      final reward = server.addReward('Länger aufbleiben', 20);
      final request = server.addRedemption(ada, reward);
      expect(server.balanceOf(ada), 8);
      later();

      final (status, body) = await call(
        'PATCH',
        '/rewards/redemptions/$request',
        body: {'action': 'cancel'},
      );

      expect(status, 200);
      expect(body['data']['status'], 'cancelled');
      expect(body['data']['decided_at'], '2026-11-26T12:01:00Z');
      expect(server.balanceOf(ada), 28);
      final booked = (await entries()).first;
      expect(
        (booked['type'], booked['delta'], booked['redemption_id']),
        ('reversal', 20, request),
      );
      expect((await requests()).single['decided_by_name'], 'Ada');
    });
  });

  group('refusals', () {
    late int reward;

    setUp(() {
      server
        ..setParticipant(ada, true)
        ..addBonus(ada, 28);
      reward = server.addReward('Länger aufbleiben', 20);
    });

    Future<(int, dynamic)> redeem(Object? id) =>
        call('POST', '/rewards/redemptions', body: {'catalog_id': ?id});
    Future<(int, dynamic)> decide(int id, String action) =>
        call('PATCH', '/rewards/redemptions/$id', body: {'action': action});

    test('redeeming without enough points: 400 '
        '`rewards_insufficient_points`', () async {
      final cinema = server.addReward('Kinoabend', 50);

      final (status, body) = await redeem(cinema);

      expect(status, 400);
      expect(body['reason'], 'rewards_insufficient_points');
      expect(server.redemptions, isEmpty);
      expect(server.balanceOf(ada), 28);
    });

    test('redeeming a reward with no unit left: 409 `out_of_stock`, and '
        'nothing is booked', () async {
      final ice = server.addReward('Eis essen', 10, quantity: 1);
      server.decideRedemption(server.addRedemption(ada, ice), fulfill: true);
      final before = server.ledger.length;

      final (status, body) = await redeem(ice);

      expect(status, 409);
      expect(body['reason'], 'out_of_stock');
      expect(server.ledger, hasLength(before));
      expect(server.redemptions, hasLength(1));
    });

    test('redeeming a reward that is deleted, switched off or not named: '
        '404 `rewards_reward_not_found`', () async {
      final off = server.addReward('Alte Prämie', 5, active: false);
      final gone = server.addReward('Weg', 5);
      server.removeReward(gone);

      for (final id in [off, gone, null]) {
        final (status, body) = await redeem(id);
        expect(status, 404, reason: '$id');
        expect(body['reason'], 'rewards_reward_not_found');
      }
      final (status, body) = await redeem('abc');
      expect(status, 400);
      expect(body['reason'], 'validation');
      expect(server.redemptions, isEmpty);
    });

    test('redeeming with an account that does not take part: 400 '
        '`rewards_not_participating`', () async {
      server.setParticipant(ada, false);

      final (status, body) = await redeem(reward);

      expect(status, 400);
      expect(body['reason'], 'rewards_not_participating');
    });

    test('taking back what is decided: 409 '
        '`rewards_redemption_decided`', () async {
      final request = server.addRedemption(ada, reward);
      server.decideRedemption(request, fulfill: true);

      final (status, body) = await decide(request, 'cancel');

      expect(status, 409);
      expect(body['reason'], 'rewards_redemption_decided');
      expect((await decide(request, 'fulfill')).$1, 409);
      expect(server.redemptions[request]!['status'], 'fulfilled');
    });

    test('taking back a request the server does not know: 404 '
        '`rewards_redemption_not_found`', () async {
      final (status, body) = await decide(4711, 'cancel');

      expect(status, 404);
      expect(body['reason'], 'rewards_redemption_not_found');
    });

    test('taking back the open request of somebody else: 403', () async {
      server
        ..setParticipant(ben, true)
        ..addBonus(ben, 50);
      final request = server.addRedemption(ben, reward);

      final (status, _) = await decide(request, 'cancel');

      expect(status, 403);
      expect(server.redemptions[request]!['status'], 'pending');
    });

    test('an action the server does not know: 400 `validation`', () async {
      final request = server.addRedemption(ada, reward);

      final (status, body) = await decide(request, 'nonsense');

      expect(status, 400);
      expect(body['reason'], 'validation');
    });

    test('agreeing, rejecting, bonus, rewards and participants from a '
        'device: 403 `device_credential`, also for an admin', () async {
      server.role = 'admin';
      final request = server.addRedemption(ada, reward);
      final attempts = [
        await decide(request, 'fulfill'),
        await decide(request, 'reject'),
        await call(
          'POST',
          '/rewards/bonus',
          body: {'user_id': ada, 'delta': 10},
        ),
        await call(
          'POST',
          '/rewards/catalog',
          body: {'name': 'Neu', 'cost': 1},
        ),
        await call(
          'PATCH',
          '/rewards/catalog/$reward',
          body: {'is_active': false},
        ),
        await call('DELETE', '/rewards/catalog/$reward'),
        await call('GET', '/rewards/participants'),
        await call(
          'PUT',
          '/rewards/participants/$ben',
          body: {'enabled': true},
        ),
      ];

      for (final (status, body) in attempts) {
        expect(status, 403);
        expect(body['reason'], 'device_credential');
      }
      expect(server.redemptions[request]!['status'], 'pending');
      expect(server.balanceOf(ada), 8);
      expect(server.catalog, hasLength(1));
      expect(server.participants, {ada});
    });

    test('writing with read-only access: 403 `module_read_only`, and '
        'reading goes on', () async {
      final request = server.addRedemption(ada, reward);
      server.rewards = 'read';

      for (final (status, body) in [
        await redeem(reward),
        await decide(request, 'cancel'),
      ]) {
        expect(status, 403);
        expect(body['reason'], 'module_read_only');
      }
      expect(server.redemptions, hasLength(1));
      expect(server.redemptions[request]!['status'], 'pending');
      expect((await overview())['balances'], hasLength(1));
      expect(await requests(), hasLength(1));
      expect(await entries(), isNotEmpty);
    });

    test('reading or writing without access: 403 `module_access_denied`, '
        'and the overview of the day still answers', () async {
      final request = server.addRedemption(ada, reward);
      server.rewards = 'none';

      for (final (status, body) in [
        await call('GET', '/rewards/overview'),
        await call('GET', '/rewards/redemptions'),
        await call('GET', '/rewards/ledger?limit=500'),
        await redeem(reward),
        await decide(request, 'cancel'),
      ]) {
        expect(status, 403);
        expect(body['reason'], 'module_access_denied');
      }
      final (status, day) = await call('GET', '/dashboard');
      expect(status, 200);
      expect(day['rewards'], isEmpty);
      final (_, me) = await call('GET', '/auth/me');
      expect(me['permissions']['modules']['rewards'], 'none');
    });

    test('the same key with other content: 409 '
        '`idempotency_key_reused`', () async {
      await send(
        'POST',
        '/rewards/redemptions',
        body: {'catalog_id': reward},
        key: 'key-4',
      );

      final (status, body, _) = await send(
        'POST',
        '/rewards/redemptions',
        body: {'catalog_id': reward, 'note': 'anders'},
        key: 'key-4',
      );

      expect(status, 409);
      expect(body['reason'], 'idempotency_key_reused');
      expect(server.redemptions, hasLength(1));
    });
  });
}
