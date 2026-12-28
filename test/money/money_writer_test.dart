import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/money/money.dart';
import 'package:yuvomi_mobile/core/money/money_failure.dart';
import 'package:yuvomi_mobile/core/money/money_writer.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';

import '../support/fake_server.dart';

/// Asking for pocket money and taking a request back, and what every
/// refusal sets in motion.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late SyncEngine engine;
  late MoneyWriter writer;
  var refreshed = 0;
  var rights = 0;
  var ended = 0;

  const ada = 1;
  const ben = 2;
  final redemptions = RegExp(r'^/rewards/redemptions');

  setUp(() async {
    refreshed = rights = ended = 0;
    server = FakeServer()..clock = () => DateTime.utc(2026, 11, 28, 14);
    db = AppDatabase(NativeDatabase.memory());
    final api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    engine = SyncEngine(db: db, queue: OutboxQueue(db), api: api)
      ..readableModules = const {'shopping', 'tasks', 'rewards'};
    writer = MoneyWriter(
      api: api,
      store: AreaStore(db),
      // Counted, not carried out: a test sees what the device holds before
      // any read and reads when it wants to.
      refresh: () async => refreshed++,
      refreshRights: () async => rights++,
      sessionEnded: () async => ended++,
    );
    server
      ..openMoneyAccount(ada)
      ..bookMoney(ada, 500, reason: 'Taschengeld November', by: ben);
    await engine.pullMoney();
  });

  tearDown(() => db.close());

  Future<MoneyBook> book() async =>
      MoneyBook.of(await AreaStore(db).read(moneyArea));
  int sent(String request) => server.requests.where((r) => r == request).length;
  List<Map<String, dynamic>> filed() => [
    for (final r in server.redemptions.values)
      if (r['kind'] != 'reward') r,
  ];

  Future<MoneyFailure?> withdraw(
    int minor, {
    String key = 'key-1',
    String? note,
  }) => writer.request(
    kind: MoneyRequestKind.withdrawal,
    minor: minor,
    digits: 2,
    key: key,
    note: note,
  );

  group('asking', () {
    test('a withdrawal reaches the server as a decimal text with its note, '
        'and stands among the open requests at once', () async {
      expect(await withdraw(150, note: 'Eis'), isNull);

      expect(server.bodies['POST /rewards/redemptions'], {
        'kind': 'withdrawal',
        'amount': '1.50',
        'note': 'Eis',
      });
      final held = await book();
      expect(
        [for (final r in held.open) (r.kind, r.amount, r.note)],
        [(MoneyRequestKind.withdrawal, 150, 'Eis')],
      );
      // Nothing is booked before an admin agrees.
      expect(held.account!.balance, 500);
      expect(refreshed, 1);
    });

    test('a deposit may be more than the account holds', () async {
      final failure = await writer.request(
        kind: MoneyRequestKind.deposit,
        minor: 2000,
        digits: 2,
        key: 'key-1',
      );
      expect(failure, isNull);
      expect(server.bodies['POST /rewards/redemptions'], {
        'kind': 'deposit',
        'amount': '20.00',
      });
      expect((await book()).open.single.kind, MoneyRequestKind.deposit);
    });

    test('the same key with the same content files one request', () async {
      expect(await withdraw(150), isNull);
      expect(await withdraw(150), isNull);
      expect(filed(), hasLength(1));
      expect((await book()).open, hasLength(1));
    });

    test('an answer that got lost: unanswered, read again, and the same try '
        'again leaves one request', () async {
      server.unanswered.add((method: 'POST', path: redemptions));
      expect(await withdraw(150), MoneyFailure.unanswered);
      expect(refreshed, 1);
      expect((await book()).open, isEmpty);

      expect(await withdraw(150), isNull);
      expect(filed(), hasLength(1));
      expect((await book()).open, hasLength(1));
    });

    test(
      'after an unanswered try the next read shows what the server filed',
      () async {
        server.unanswered.add((method: 'POST', path: redemptions));
        await withdraw(150);
        await engine.pullMoney();
        expect((await book()).open.single.amount, 150);
      },
    );

    test('without a connection nothing is sent and nothing changes', () async {
      server.offline = true;
      expect(await withdraw(150), MoneyFailure.offline);
      expect(filed(), isEmpty);
      expect((await book()).open, isEmpty);
      expect(await OutboxQueue(db).next(), isNull);
      expect(refreshed, 0);
    });

    test(
      'more than the server holds: insufficient funds, read again',
      () async {
        // Spent elsewhere; the device still believes in 5.00.
        server.bookMoney(ada, -400, by: ben);
        expect(await withdraw(200), MoneyFailure.insufficientFunds);
        expect(refreshed, 1);
        expect(filed(), isEmpty);
      },
    );

    test('the account was closed: no account, read again', () async {
      server.closeMoneyAccount(ada);
      expect(await withdraw(100), MoneyFailure.noAccount);
      expect(refreshed, 1);
    });

    test('an amount the server does not take is invalid', () async {
      expect(await withdraw(0), MoneyFailure.invalid);
      server.refusals.add((
        method: 'POST',
        path: redemptions,
        status: 400,
        reason: 'currency_mismatch',
      ));
      expect(await withdraw(100), MoneyFailure.invalid);
      expect(refreshed, 0);
    });

    test('read-only and no access read the rights again', () async {
      server.rewards = 'read';
      expect(await withdraw(100), MoneyFailure.readOnly);
      server.rewards = 'none';
      expect(await withdraw(100), MoneyFailure.noAccess);
      expect(rights, 2);
    });

    test(
      'a server that cannot, and too many requests, are temporary',
      () async {
        server.failures.add((method: 'POST', path: redemptions, status: 500));
        expect(await withdraw(100), MoneyFailure.temporary);
        server.failures.add((method: 'POST', path: redemptions, status: 429));
        expect(await withdraw(100), MoneyFailure.temporary);
        expect(refreshed, 0);
      },
    );

    test('a sign-in that ended is passed on', () async {
      server.failures.add((method: 'POST', path: redemptions, status: 401));
      expect(await withdraw(100), MoneyFailure.signedOut);
      expect(ended, 1);
    });

    test('a refusal the app does not know reads again', () async {
      server.refusals.add((
        method: 'POST',
        path: redemptions,
        status: 409,
        reason: 'something_new',
      ));
      expect(await withdraw(100), MoneyFailure.refused);
      expect(refreshed, 1);
    });
  });

  group('taking back', () {
    late int id;

    setUp(() async {
      id = server.addMoneyRequest(ada, 'withdrawal', 200, note: 'Kiosk');
      await engine.pullMoney();
    });

    Future<MoneyFailure?> cancel() async =>
        writer.cancel((await book()).open.single, digits: 2);

    test('the request is taken back on the server and stands among the '
        'decided ones at once', () async {
      expect(await cancel(), isNull);
      expect(server.redemptions[id]!['status'], 'cancelled');
      expect(server.bodies['PATCH /rewards/redemptions/$id'], {
        'action': 'cancel',
      });
      final held = await book();
      expect(held.open, isEmpty);
      expect(held.decided.single.state, MoneyRequestState.withdrawn);
      expect(refreshed, 1);
    });

    test('decided in the meantime: said so, read again', () async {
      final request = (await book()).open.single;
      server.decideMoneyRequest(id, fulfill: true, by: ben);
      expect(
        await writer.cancel(request, digits: 2),
        MoneyFailure.alreadyDecided,
      );
      expect(refreshed, 1);
      await engine.pullMoney();
      final held = await book();
      expect(held.decided.single.state, MoneyRequestState.accepted);
      expect(held.account!.balance, 300);
    });

    test('a request the server no longer knows is gone', () async {
      final request = (await book()).open.single;
      server.redemptions.remove(id);
      expect(await writer.cancel(request, digits: 2), MoneyFailure.gone);
      expect(refreshed, 1);
      await engine.pullMoney();
      expect((await book()).open, isEmpty);
    });

    test('without a connection the request stays open', () async {
      server.offline = true;
      expect(await cancel(), MoneyFailure.offline);
      expect((await book()).open, hasLength(1));
      expect(sent('PATCH /rewards/redemptions/$id'), 0);
    });

    test('an answer that got lost: unanswered, and the next read shows what '
        'the server did', () async {
      server.unanswered.add((method: 'PATCH', path: redemptions));
      expect(await cancel(), MoneyFailure.unanswered);
      expect(refreshed, 1);
      await engine.pullMoney();
      expect((await book()).decided.single.state, MoneyRequestState.withdrawn);
    });

    test('a server that cannot leaves the request open', () async {
      server.failures.add((method: 'PATCH', path: redemptions, status: 503));
      expect(await cancel(), MoneyFailure.temporary);
      expect((await book()).open, hasLength(1));
    });

    group('and undoing it', () {
      late MoneyRequest request;

      setUp(() async {
        request = (await book()).open.single;
        expect(await cancel(), isNull);
        refreshed = 0;
      });

      test('the request is open again at once', () async {
        expect(await writer.reopen(request, digits: 2), isNull);
        expect(server.redemptions[id]!['status'], 'pending');
        expect(server.bodies['PATCH /rewards/redemptions/$id'], {
          'action': 'reopen',
        });
        final held = await book();
        expect(held.open.single.id, request.id);
        expect(held.decided, isEmpty);
        expect(refreshed, 1);
      });

      test('open already: counts as done', () async {
        expect(await writer.reopen(request, digits: 2), isNull);
        expect(await writer.reopen(request, digits: 2), isNull);
      });

      test('after ten minutes: said so, and it stays taken back', () async {
        server.clock = () => DateTime.utc(2026, 11, 28, 14, 11);
        expect(
          await writer.reopen(request, digits: 2),
          MoneyFailure.undoExpired,
        );
        expect(server.redemptions[id]!['status'], 'cancelled');
        expect(refreshed, 1);
      });
    });
  });
}
