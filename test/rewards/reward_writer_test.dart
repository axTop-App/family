import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/rewards/reward_failure.dart';
import 'package:yuvomi_mobile/core/rewards/reward_rules.dart';
import 'package:yuvomi_mobile/core/rewards/reward_writer.dart';
import 'package:yuvomi_mobile/core/rewards/rewards_reader.dart';

import '../support/rewards_bench.dart';

/// Redeeming a reward and taking a request back, against the stand-in
/// server: what reaches it, and what the device shows afterwards.
void main() {
  late RewardsBench bench;
  const ada = RewardsBench.ada;
  const ben = RewardsBench.ben;

  setUp(() async {
    bench = RewardsBench();
    await bench.read();
    bench.pass(const Duration(seconds: 30));
  });

  tearDown(() => bench.close());

  Future<RedeemOutcome> redeem(int item, {String? note, String key = 'k1'}) =>
      bench.writer.redeem(itemId: item, key: key, note: note);

  RewardFailure failureOf(Object outcome) => switch (outcome) {
    NotRedeemed(:final failure) => failure,
    NotWithdrawn(:final failure) => failure,
    NotUndone(:final failure) => failure,
    _ => fail('went through: $outcome'),
  };

  group('redeeming a reward', () {
    test('with a note: the server gets one request for the reward with the '
        'note, and request and balance are right before anything is read '
        'again', () async {
      bench.reading = false;

      final outcome = await redeem(bench.late, note: 'Am Samstag bitte');

      expect(outcome, isA<Redeemed>());
      final filed = bench.server.redemptions.values.single;
      expect(
        (filed['user_id'], filed['catalog_id'], filed['note']),
        (ada, bench.late, 'Am Samstag bitte'),
      );
      expect(bench.server.bodies['POST /rewards/redemptions'], {
        'catalog_id': bench.late,
        'note': 'Am Samstag bitte',
      });
      expect(
        bench.server.headers['POST /rewards/redemptions']!['Idempotency-Key'],
        'k1',
      );
      // On the device, without a read.
      expect(bench.sent('GET /rewards/overview'), 1);
      final held = (await bench.requests()).single;
      expect(
        (held.id, held.name, held.cost, held.note, held.status),
        (filed['id'], 'Länger aufbleiben', 20, 'Am Samstag bitte', 'pending'),
      );
      expect((outcome as Redeemed).request.id, held.id);
      expect(await bench.balance(), 8);
      // Nobody else's points moved.
      expect(await bench.balance(ben), 103);
      expect(await bench.unsettled(), isNull);
      // And the read was asked for.
      expect(bench.refreshes, 1);
    });

    test('the read that follows brings the history and agrees with what '
        'the device worked out', () async {
      await redeem(bench.late);
      await bench.settled();

      expect(bench.sent('GET /rewards/overview'), 2);
      expect(await bench.balance(), 8);
      expect((await bench.requests()).single.status, 'pending');
      final entry = (await bench.entries()).first;
      expect(
        (entry.type, entry.delta, entry.reason),
        ('redeem', -20, 'Länger aufbleiben'),
      );
    });

    test('without a note none is sent', () async {
      await redeem(bench.late);

      expect(bench.server.bodies['POST /rewards/redemptions'], {
        'catalog_id': bench.late,
      });
      expect(bench.server.redemptions.values.single['note'], isNull);
    });

    test('a new request stands before the ones the device held', () async {
      final earlier = bench.server.addRedemption(ada, bench.ice);
      bench.server.addBonus(ada, 50);
      await bench.read();
      bench.reading = false;

      await redeem(bench.late);

      final held = await bench.requests();
      expect(held.map((r) => r.id).last, earlier);
      expect(held, hasLength(2));
      expect(held.first.name, 'Länger aufbleiben');
    });

    test('closing the question without confirming sends nothing', () async {
      // Nothing was confirmed: the writer was never asked.
      expect(bench.sent('POST /rewards/redemptions'), 0);
      expect(bench.server.redemptions, isEmpty);
      expect(await bench.balance(), 28);
    });
  });

  group('the approval of the household', () {
    test('needed: the request is open afterwards', () async {
      expect(await bench.db.readMeta(rewardsRequireApprovalKey), '1');

      final outcome = await redeem(bench.late) as Redeemed;

      expect(outcome.request.status, 'pending');
      expect((await bench.requests()).single.status, 'pending');
    });

    test('not needed: the request is redeemed at once', () async {
      bench.server.requireApproval = false;
      bench.pass(const Duration(minutes: 11));
      await bench.read();
      expect(await bench.db.readMeta(rewardsRequireApprovalKey), '0');
      bench.reading = false;

      final outcome = await redeem(bench.late) as Redeemed;

      expect(outcome.request.status, 'fulfilled');
      expect((await bench.requests()).single.status, 'fulfilled');
      expect(await bench.balance(), 8);
    });

    test('changed in the meantime: the device still expects an approval, '
        'and shows the request as redeemed, as the server answered', () async {
      bench.server.requireApproval = false;
      expect(await bench.db.readMeta(rewardsRequireApprovalKey), '1');
      bench.reading = false;

      final outcome = await redeem(bench.late) as Redeemed;

      expect(outcome.request.status, 'fulfilled');
      expect((await bench.requests()).single.status, 'fulfilled');
    });

    test('not known: redeeming goes through all the same', () async {
      await (bench.db.delete(
        bench.db.meta,
      )..where((m) => m.key.equals(rewardsRequireApprovalKey))).go();

      expect(await redeem(bench.late), isA<Redeemed>());
    });
  });

  group('the server refuses to redeem', () {
    test('the points are no longer enough: the device shows the balance of '
        'the server', () async {
      // Spent on another device meanwhile.
      bench.server.addRedemption(ada, bench.late);

      final outcome = await redeem(bench.late);
      await bench.settled();

      expect(failureOf(outcome), RewardFailure.tooFewPoints);
      expect(bench.server.redemptions, hasLength(1));
      expect(await bench.balance(), 8);
      expect(await bench.unsettled(), isNull);
      expect(bench.refreshes, 1);
    });

    test('sold out meanwhile: the reward is marked so', () async {
      bench.server.decideRedemption(
        bench.server.addRedemption(ben, bench.ice),
        fulfill: true,
      );
      expect((await bench.item(bench.ice))!.remaining, 1);

      final outcome = await redeem(bench.ice);
      await bench.settled();

      expect(failureOf(outcome), RewardFailure.soldOut);
      expect((await bench.item(bench.ice))!.remaining, 0);
      expect(await bench.balance(), 28);
      expect(await bench.requests(), isEmpty);
    });

    test('the reward no longer exists: it leaves the list', () async {
      bench.server.setRewardActive(bench.late, false);

      final outcome = await redeem(bench.late);
      await bench.settled();

      expect(failureOf(outcome), RewardFailure.rewardGone);
      expect(await bench.item(bench.late), isNull);
      expect(await bench.balance(), 28);
    });

    test('no longer takes part: no balance of its own any more', () async {
      bench.server.setParticipant(ada, false);

      final outcome = await redeem(bench.late);
      await bench.settled();

      expect(failureOf(outcome), RewardFailure.notParticipating);
      expect(await bench.balance(), isNull);
      expect(await bench.balance(ben), 103);
    });

    test('the server is disturbed for the moment: nothing changes, and it '
        'stays open what became of the try', () async {
      bench.failNext('POST', 500);

      final outcome = await redeem(bench.late);
      await bench.settled();

      expect(failureOf(outcome), RewardFailure.temporary);
      expect(mayTryAgain(failureOf(outcome)), isTrue);
      expect(await bench.balance(), 28);
      expect(await bench.requests(), isEmpty);
      expect(await bench.unsettled(), 'k1');
      expect(bench.refreshes, 0);
    });

    test('too many requests: the same', () async {
      bench.failNext('POST', 429);

      final outcome = await redeem(bench.late);

      expect(failureOf(outcome), RewardFailure.rateLimited);
      expect(mayTryAgain(failureOf(outcome)), isTrue);
      expect(await bench.unsettled(), 'k1');
    });

    test('another refusal: the rewards are read again', () async {
      bench.failNext('POST', 422);

      final outcome = await redeem(bench.late);
      await bench.settled();

      expect(failureOf(outcome), RewardFailure.refused);
      expect(await bench.balance(), 28);
      expect(await bench.unsettled(), isNull);
      expect(bench.refreshes, 1);
      expect(bench.sent('GET /rewards/overview'), 2);
    });
  });

  group('without a connection', () {
    test('redeeming: nothing changes, nothing is filed and nothing '
        'waits', () async {
      bench.server.offline = true;

      final outcome = await redeem(bench.late);

      expect(failureOf(outcome), RewardFailure.offline);
      expect(await bench.balance(), 28);
      expect(await bench.requests(), isEmpty);
      expect(await bench.db.select(bench.db.outbox).get(), isEmpty);
      expect(await bench.unsettled(), isNull);
      expect(bench.refreshes, 0);

      // The connection is back and the person confirms again.
      bench.server.offline = false;
      final again = await redeem(bench.late);
      expect(again, isA<Redeemed>());
      expect(bench.server.redemptions, hasLength(1));
      expect(await bench.balance(), 8);
    });

    test('taking back: the request stays open', () async {
      final request = bench.server.addRedemption(ada, bench.late);
      await bench.read();
      bench.server.offline = true;

      final outcome = await bench.writer.withdraw(request);

      expect(failureOf(outcome), RewardFailure.offline);
      expect((await bench.requests()).single.status, 'pending');
      expect(await bench.balance(), 8);
      expect(await bench.db.select(bench.db.outbox).get(), isEmpty);
      expect(await bench.unsettled(), isNull);
      bench.server.offline = false;
      expect(bench.server.redemptions[request]!['status'], 'pending');
    });
  });

  group('a read and a request at the same time', () {
    test('a read that began before the request does not put its older '
        'state over what the device worked out', () async {
      bench.reading = false;
      // The answers of a read are on their way while the person redeems.
      Future<RedeemOutcome>? redeeming;
      bench.server.onRequest = (request) async {
        if (request == 'GET /rewards/ledger' && redeeming == null) {
          redeeming = redeem(bench.late, note: 'Dazwischen');
          await redeeming;
        }
      };
      bench.pass(const Duration(minutes: 3));
      await bench.engine.run();
      bench.server.onRequest = null;

      expect(await redeeming, isA<Redeemed>());
      // Overview and requests were answered before the request existed.
      expect(await bench.balance(), 8);
      expect((await bench.requests()).single.note, 'Dazwischen');

      // The read the writer asked for is the one that counts.
      await bench.read();
      expect(await bench.balance(), 8);
      expect((await bench.requests()).single.status, 'pending');
      expect((await bench.entries()).first.type, 'redeem');
    });

    test('a read that was faster than the answer is not counted '
        'twice', () async {
      bench.reading = false;
      // The server has filed the request, and before its answer reaches
      // the device a read brings request and balance.
      bench.server.onAnswered = (request) async {
        if (request != 'POST /rewards/redemptions') return;
        bench.server.onAnswered = null;
        await bench.read();
        expect(await bench.balance(), 8);
        expect((await bench.requests()).single.status, 'pending');
      };

      final outcome = await redeem(bench.late, note: 'Schon da');

      expect(outcome, isA<Redeemed>());
      // The points went once, not once more with the answer.
      expect(await bench.balance(), 8);
      expect((await bench.requests()).single.note, 'Schon da');
      expect(bench.server.balanceOf(ada), 8);
    });

    test('taking back: a read that was faster than the answer is not '
        'counted twice either', () async {
      final request = bench.server.addRedemption(ada, bench.late);
      await bench.read();
      expect(await bench.balance(), 8);
      bench.reading = false;
      bench.server.onAnswered = (r) async {
        if (r != 'PATCH /rewards/redemptions/$request') return;
        bench.server.onAnswered = null;
        await bench.read();
        expect(await bench.balance(), 28);
      };

      final outcome = await bench.writer.withdraw(request);

      expect(outcome, isA<Withdrawn>());
      expect(await bench.balance(), 28);
      expect((await bench.requests()).single.status, 'cancelled');
    });
  });

  group('taking a request back', () {
    late int request;

    setUp(() async {
      request = bench.server.addRedemption(
        ada,
        bench.late,
        note: 'Am Samstag bitte',
      );
      await bench.read();
      bench.pass(const Duration(seconds: 30));
      expect(await bench.balance(), 8);
    });

    test('the server gets it, and the device shows the request as taken '
        'back and the points again, before anything is read', () async {
      bench.reading = false;

      final outcome = await bench.writer.withdraw(request);

      expect(outcome, isA<Withdrawn>());
      expect(bench.server.bodies['PATCH /rewards/redemptions/$request'], {
        'action': 'cancel',
      });
      expect(bench.server.redemptions[request]!['status'], 'cancelled');
      final held = (await bench.requests()).single;
      expect(
        (held.id, held.status, held.note),
        (request, 'cancelled', 'Am Samstag bitte'),
      );
      expect(held.decidedAt, isNotNull);
      expect(await bench.balance(), 28);
      expect(await bench.unsettled(), isNull);
      expect(bench.refreshes, 1);
    });

    test('the read that follows brings the entry of the points that came '
        'back', () async {
      await bench.writer.withdraw(request);
      await bench.settled();

      expect(await bench.balance(), 28);
      final entry = (await bench.entries()).first;
      expect(
        (entry.type, entry.delta, entry.requestId),
        ('reversal', 20, request),
      );
      expect((await bench.requests()).single.decidedByName, 'Ada');
    });

    test('it is only offered at an open request of an account that may '
        'write', () async {
      final decided = bench.server.addRedemption(ada, bench.ice);
      final refused = bench.server.addRedemption(ada, bench.ice);
      bench.server
        ..decideRedemption(decided, fulfill: true)
        ..decideRedemption(refused, fulfill: false);
      await bench.read();
      await bench.writer.withdraw(request);
      final byId = {for (final r in await bench.requests()) r.id: r};
      bool offered(RewardRequestRow row, {bool canWrite = true}) =>
          canWithdraw(request: row, canWrite: canWrite, unsettled: null);

      expect(byId[decided]!.status, 'fulfilled');
      expect(offered(byId[decided]!), isFalse);
      expect(byId[refused]!.status, 'rejected');
      expect(offered(byId[refused]!), isFalse);
      expect(byId[request]!.status, 'cancelled');
      expect(offered(byId[request]!), isFalse);

      final open = RewardRequestRow(
        id: 99,
        name: 'Länger aufbleiben',
        cost: 20,
        status: 'pending',
        createdAt: '2026-11-26T12:00:00Z',
        position: 0,
      );
      expect(offered(open), isTrue);
      expect(offered(open, canWrite: false), isFalse);
      // While another request is unanswered, only that one may be asked
      // about again.
      expect(
        canWithdraw(request: open, canWrite: true, unsettled: 'k1'),
        isFalse,
      );
      expect(
        canWithdraw(request: open, canWrite: true, unsettled: withdrawMark(99)),
        isTrue,
      );
    });
  });

  group('the server refuses to take back', () {
    late int request;

    setUp(() async {
      request = bench.server.addRedemption(ada, bench.late);
      await bench.read();
      bench.pass(const Duration(seconds: 30));
    });

    test('decided meanwhile: the device shows it as redeemed', () async {
      bench.server.decideRedemption(request, fulfill: true, by: ben);

      final outcome = await bench.writer.withdraw(request);
      await bench.settled();

      expect(failureOf(outcome), RewardFailure.alreadyDecided);
      final held = (await bench.requests()).single;
      expect((held.status, held.decidedByName), ('fulfilled', 'Ben'));
      expect(await bench.balance(), 8);
      expect(await bench.unsettled(), isNull);
    });

    test('rejected meanwhile: the device shows that, with the points '
        'back', () async {
      bench.server.decideRedemption(request, fulfill: false, by: ben);

      final outcome = await bench.writer.withdraw(request);
      await bench.settled();

      expect(failureOf(outcome), RewardFailure.alreadyDecided);
      expect((await bench.requests()).single.status, 'rejected');
      expect(await bench.balance(), 28);
    });

    test('the request no longer exists: it disappears', () async {
      bench.server.redemptions.remove(request);

      final outcome = await bench.writer.withdraw(request);
      await bench.settled();

      expect(failureOf(outcome), RewardFailure.requestGone);
      expect(await bench.requests(), isEmpty);
    });

    test('the server is disturbed for the moment: the request stays '
        'open', () async {
      bench.failNext('PATCH', 502);

      final outcome = await bench.writer.withdraw(request);

      expect(failureOf(outcome), RewardFailure.temporary);
      expect((await bench.requests()).single.status, 'pending');
      expect(await bench.balance(), 8);
      expect(bench.server.redemptions[request]!['status'], 'pending');

      // Asking the same again is what settles it.
      expect(await bench.unsettled(), withdrawMark(request));
      expect(await bench.writer.withdraw(request), isA<Withdrawn>());
      expect(await bench.unsettled(), isNull);
      expect(await bench.balance(), 28);
    });
  });

  group('taking the own withdrawal back', () {
    late int request;

    setUp(() async {
      request = bench.server.addRedemption(ada, bench.late);
      await bench.read();
      bench.pass(const Duration(seconds: 30));
      expect(await bench.writer.withdraw(request), isA<Withdrawn>());
      await bench.settled();
      expect(await bench.balance(), 28);
    });

    test('the request is open again and its points bound again, before '
        'anything is read', () async {
      bench.reading = false;

      final outcome = await bench.writer.undoWithdraw(request);

      expect(outcome, isA<WithdrawUndone>());
      expect(bench.server.bodies['PATCH /rewards/redemptions/$request'], {
        'action': 'reopen',
      });
      expect(bench.server.redemptions[request]!['status'], 'pending');
      expect((await bench.requests()).single.status, 'pending');
      expect(await bench.balance(), 8);
      expect(await bench.unsettled(), isNull);
    });

    test('the read that follows agrees', () async {
      await bench.writer.undoWithdraw(request);
      await bench.settled();

      expect((await bench.requests()).single.status, 'pending');
      expect(await bench.balance(), 8);
    });

    test('after ten minutes the server refuses: it stays taken back', () async {
      bench.pass(const Duration(minutes: 11));

      final outcome = await bench.writer.undoWithdraw(request);

      expect(failureOf(outcome), RewardFailure.undoExpired);
      expect(bench.server.redemptions[request]!['status'], 'cancelled');
      expect((await bench.requests()).single.status, 'cancelled');
      expect(await bench.balance(), 28);
      expect(await bench.unsettled(), isNull);
    });

    test('the points went elsewhere meanwhile: too few', () async {
      expect(await redeem(bench.late, key: 'k2'), isA<Redeemed>());
      await bench.settled();
      expect(await bench.balance(), 8);

      final outcome = await bench.writer.undoWithdraw(request);

      expect(failureOf(outcome), RewardFailure.tooFewPoints);
      expect(bench.server.redemptions[request]!['status'], 'cancelled');
    });

    test('open already: counts as done', () async {
      expect(await bench.writer.undoWithdraw(request), isA<WithdrawUndone>());
      await bench.settled();

      expect(await bench.writer.undoWithdraw(request), isA<WithdrawUndone>());
      expect(await bench.balance(), 8);
      expect(await bench.unsettled(), isNull);
    });

    test('the answer got lost but it had arrived: open after reading '
        'again', () async {
      bench.loseAnswer('PATCH');

      final outcome = await bench.writer.undoWithdraw(request);

      expect(outcome, isA<WithdrawUndone>());
      expect((await bench.requests()).single.status, 'pending');
      expect(await bench.balance(), 8);
      expect(await bench.unsettled(), isNull);
    });

    test('it had not arrived: still taken back, said so', () async {
      bench.loseRequest('PATCH');

      final outcome = await bench.writer.undoWithdraw(request);

      expect(outcome, isA<UndoLost>());
      expect(bench.server.redemptions[request]!['status'], 'cancelled');
      expect((await bench.requests()).single.status, 'cancelled');
      expect(await bench.balance(), 28);
    });

    test('without a connection nothing changes', () async {
      bench.server.offline = true;

      final outcome = await bench.writer.undoWithdraw(request);

      expect(failureOf(outcome), RewardFailure.offline);
      expect((await bench.requests()).single.status, 'cancelled');
      expect(await bench.unsettled(), isNull);
    });
  });

  group('taking back without an answer', () {
    late int request;

    setUp(() async {
      request = bench.server.addRedemption(ada, bench.late);
      await bench.read();
      bench.pass(const Duration(seconds: 30));
    });

    test('it had arrived: after reading again the request is taken back '
        'with its points, and no refusal is reported', () async {
      bench.loseAnswer('PATCH');

      final outcome = await bench.writer.withdraw(request);

      expect(outcome, isA<Withdrawn>());
      expect(bench.server.redemptions[request]!['status'], 'cancelled');
      expect((await bench.requests()).single.status, 'cancelled');
      expect(await bench.balance(), 28);
      expect(await bench.unsettled(), isNull);
      // One request, and not a second one that would have been refused.
      expect(bench.sent('PATCH /rewards/redemptions/$request'), 1);
    });

    test('it had not arrived: after reading again the request is still '
        'open and can be taken back once more', () async {
      bench.loseRequest('PATCH');

      final outcome = await bench.writer.withdraw(request);

      expect(outcome, isA<WithdrawLost>());
      expect(bench.server.redemptions[request]!['status'], 'pending');
      final held = (await bench.requests()).single;
      expect(held.status, 'pending');
      expect(await bench.balance(), 8);
      expect(await bench.unsettled(), isNull);
      expect(
        canWithdraw(request: held, canWrite: true, unsettled: null),
        isTrue,
      );

      expect(await bench.writer.withdraw(request), isA<Withdrawn>());
      expect(await bench.balance(), 28);
    });

    test('nothing can be read either: it stays open what became of it, '
        'and the next read tells', () async {
      bench.loseAnswer('PATCH');
      bench.server.failures.add((
        method: 'GET',
        path: RegExp(r'^/rewards/overview$'),
        status: 500,
      ));

      final outcome = await bench.writer.withdraw(request);

      expect(failureOf(outcome), RewardFailure.unanswered);
      expect(await bench.unsettled(), withdrawMark(request));
      expect((await bench.requests()).single.status, 'pending');
      // Until then nothing is redeemed.
      expect(await redeem(bench.ice), isA<RedeemHeld>());
      expect(bench.sent('POST /rewards/redemptions'), 0);

      await bench.read();
      expect(await bench.unsettled(), isNull);
      expect((await bench.requests()).single.status, 'cancelled');
      expect(await bench.balance(), 28);
    });

    test('decided by an admin while the answer was missing: the device '
        'says so', () async {
      bench.loseRequest('PATCH');
      bench.server.onRequest = (r) async {
        if (r == 'GET /rewards/overview') {
          bench.server.onRequest = null;
          bench.server.decideRedemption(request, fulfill: true, by: ben);
        }
      };

      final outcome = await bench.writer.withdraw(request);

      expect(failureOf(outcome), RewardFailure.alreadyDecided);
      expect((await bench.requests()).single.status, 'fulfilled');
    });
  });

  group('the rights of the account', () {
    late int request;

    setUp(() async {
      request = bench.server.addRedemption(ada, bench.ice);
      await bench.read();
      bench.pass(const Duration(seconds: 30));
    });

    test('writing was taken away: the hint, and the rights are read '
        'again', () async {
      bench.server.rewards = 'read';

      final redeemed = await redeem(bench.late);
      final withdrawn = await bench.writer.withdraw(request);

      expect(failureOf(redeemed), RewardFailure.readOnly);
      expect(failureOf(withdrawn), RewardFailure.readOnly);
      expect(bench.rightsRead, 2);
      expect(bench.sessionsEnded, 0);
      expect(await bench.balance(), 18);
      expect((await bench.requests()).single.status, 'pending');
      expect(await bench.unsettled(), isNull);
    });

    test('access was taken away: the hint, and the rights are read '
        'again', () async {
      bench.server.rewards = 'none';

      final redeemed = await redeem(bench.late);
      final withdrawn = await bench.writer.withdraw(request);

      expect(failureOf(redeemed), RewardFailure.noAccess);
      expect(failureOf(withdrawn), RewardFailure.noAccess);
      expect(bench.rightsRead, 2);
      expect(bench.server.redemptions, hasLength(1));
      expect(bench.server.redemptions[request]!['status'], 'pending');
    });

    test('the sign-in has ended: the way every other sync takes', () async {
      bench.server.credential = 'another-credential';

      final redeemed = await redeem(bench.late);
      final withdrawn = await bench.writer.withdraw(request);

      expect(failureOf(redeemed), RewardFailure.signedOut);
      expect(failureOf(withdrawn), RewardFailure.signedOut);
      expect(bench.sessionsEnded, 2);
      expect(bench.rightsRead, 0);
      expect(await bench.unsettled(), isNull);
    });
  });
}
