import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/rewards/redeem_attempt.dart';
import 'package:yuvomi_mobile/core/rewards/reward_failure.dart';
import 'package:yuvomi_mobile/core/rewards/reward_rules.dart';
import 'package:yuvomi_mobile/core/rewards/reward_writer.dart';

import '../support/rewards_bench.dart';

/// The question "redeem this?" from its first confirmation to the moment it
/// is known what the server made of it: one attempt is one request, however
/// often it is confirmed and whatever gets lost on the way.
void main() {
  late RewardsBench bench;
  const ada = RewardsBench.ada;

  setUp(() async {
    bench = RewardsBench();
    await bench.read();
    bench.pass(const Duration(seconds: 30));
    // What the device holds is looked at before any read, unless a test
    // asks for one.
    bench.reading = false;
  });

  tearDown(() => bench.close());

  var keys = 0;
  Future<RedeemAttempt> attemptFor(int itemId, {String note = ''}) async =>
      RedeemAttempt(
        writer: bench.writer,
        item: (await bench.item(itemId))!,
        newKey: () => 'key-${++keys}',
      )..note = note;

  RewardFailure failureOf(RedeemOutcome? outcome) => switch (outcome) {
    NotRedeemed(:final failure) => failure,
    _ => fail('not a failure: $outcome'),
  };

  String? keySent() =>
      bench.server.headers['POST /rewards/redemptions']?['Idempotency-Key'];

  Future<bool> offered(int itemId) async => redeemabilityOf(
    item: (await bench.item(itemId))!,
    balance: await bench.balance(),
    canWrite: true,
    unsettled: await bench.unsettled() != null,
  ).allowed;

  group('one question, one request', () {
    test('what the question says before it is confirmed', () async {
      final attempt = await attemptFor(bench.late, note: 'Am Samstag bitte');

      expect(attempt.item.name, 'Länger aufbleiben');
      expect(attempt.item.cost, 20);
      expect(attempt.balanceAfter((await bench.balance())!), 8);
      expect(attempt.sending, isFalse);
      expect(attempt.outcome, isNull);
      expect(attempt.key, isNull);
      expect(attempt.noteFixed, isFalse);
      // Closed without confirming: the server hears nothing.
      attempt.dispose();
      expect(bench.sent('POST /rewards/redemptions'), 0);
      expect(await bench.balance(), 28);
    });

    test('two quick confirmations come to one request', () async {
      final attempt = await attemptFor(bench.late, note: 'Am Samstag bitte');
      var told = 0;
      attempt.addListener(() => told++);

      final first = attempt.confirm();
      expect(attempt.sending, isTrue);
      final second = attempt.confirm();
      final outcomes = await Future.wait([first, second]);

      expect(outcomes, everyElement(isA<Redeemed>()));
      expect(bench.sent('POST /rewards/redemptions'), 1);
      expect(bench.server.redemptions, hasLength(1));
      expect(
        bench.server.redemptions.values.single['note'],
        'Am Samstag bitte',
      );
      expect(await bench.balance(), 8);
      expect(attempt.sending, isFalse);
      expect(attempt.outcome, isA<Redeemed>());
      // Told when it began and when it ended.
      expect(told, 2);
    });

    test('a note is sent without the space around it, and one of nothing '
        'but space not at all', () async {
      final padded = await attemptFor(bench.late, note: '  Am Samstag  ');
      await padded.confirm();
      expect(
        bench.server.bodies['POST /rewards/redemptions']!['note'],
        'Am Samstag',
      );

      bench.server.addBonus(ada, 100);
      await bench.read();
      final blank = await attemptFor(bench.cinema, note: '   ');
      await blank.confirm();
      expect(
        bench.server.bodies['POST /rewards/redemptions']!.containsKey('note'),
        isFalse,
      );
    });

    test('the note takes no more than 500 characters', () async {
      final attempt = await attemptFor(bench.late, note: 'x' * 600);

      expect(attempt.note.length, maxRewardNoteLength);
      expect(maxRewardNoteLength, 500);
    });

    test('once a request was sent the note stays what was sent', () async {
      final attempt = await attemptFor(bench.late, note: 'Am Samstag bitte');
      bench.failNext('POST', 500);
      await attempt.confirm();

      attempt.note = 'Doch am Sonntag';

      expect(attempt.noteFixed, isTrue);
      expect(attempt.note, 'Am Samstag bitte');
    });
  });

  group('redeeming without an answer', () {
    test('the answer is missing: the device says it does not know, offers '
        'another try and changes nothing', () async {
      final attempt = await attemptFor(bench.late);
      bench.loseAnswer('POST');

      final outcome = await attempt.confirm();

      expect(failureOf(outcome), RewardFailure.unanswered);
      expect(mayTryAgain(failureOf(outcome)), isTrue);
      expect(await bench.balance(), 28);
      expect(await bench.requests(), isEmpty);
      expect(await bench.unsettled(), 'key-$keys');
    });

    test('tried again, and it had arrived: one request, the points taken '
        'once', () async {
      final attempt = await attemptFor(bench.late, note: 'Am Samstag bitte');
      bench.loseAnswer('POST');
      await attempt.confirm();
      expect(bench.server.redemptions, hasLength(1));
      final first = keySent();

      final outcome = await attempt.confirm();

      expect(outcome, isA<Redeemed>());
      expect(keySent(), first);
      expect(bench.sent('POST /rewards/redemptions'), 2);
      expect(bench.server.redemptions, hasLength(1));
      expect(bench.server.balanceOf(ada), 8);
      expect(await bench.balance(), 8);
      expect((await bench.requests()).single.note, 'Am Samstag bitte');
      expect(await bench.unsettled(), isNull);
    });

    test('tried again, and it had not arrived: the server files exactly '
        'one', () async {
      final attempt = await attemptFor(bench.late);
      bench.loseRequest('POST');
      final lost = await attempt.confirm();
      expect(failureOf(lost), RewardFailure.unanswered);
      expect(bench.server.redemptions, isEmpty);

      final outcome = await attempt.confirm();

      expect(outcome, isA<Redeemed>());
      expect(bench.server.redemptions, hasLength(1));
      expect(bench.server.balanceOf(ada), 8);
      expect(await bench.balance(), 8);
    });

    test('tried again after a read had brought the request: still one, and '
        'the points are not taken a second time on the device', () async {
      final attempt = await attemptFor(bench.late);
      bench.loseAnswer('POST');
      await attempt.confirm();
      // The read the writer asked for, or any sync, comes first.
      await bench.read();
      expect(await bench.balance(), 8);
      expect(await bench.requests(), hasLength(1));
      expect(await bench.unsettled(), isNull);

      final outcome = await attempt.confirm();

      expect(outcome, isA<Redeemed>());
      expect(bench.server.redemptions, hasLength(1));
      expect(await bench.balance(), 8);
      expect(await bench.requests(), hasLength(1));
    });

    test('not tried again: the question is closed, the rewards are read as '
        'soon as that works and show the request, and until then nothing '
        'else is redeemed', () async {
      final attempt = await attemptFor(bench.late);
      bench.loseAnswer('POST');
      await attempt.confirm();
      attempt.dispose();
      // The writer asked for a read at once.
      expect(bench.refreshes, 1);

      // Until it is read, the device offers nothing and sends nothing.
      expect(await offered(bench.ice), isFalse);
      final other = await attemptFor(bench.ice);
      expect(await other.confirm(), isA<RedeemHeld>());
      expect(bench.sent('POST /rewards/redemptions'), 1);

      // The next sync reads the rewards although they are not due yet.
      bench.pass(const Duration(seconds: 5));
      await bench.engine.run();

      expect(await bench.unsettled(), isNull);
      final held = (await bench.requests()).single;
      expect((held.name, held.status), ('Länger aufbleiben', 'pending'));
      expect(await bench.balance(), 8);
      // Not enough for the ice any more would be another matter: it is
      // offered again as far as the points go.
      bench.server.addBonus(ada, 10);
      await bench.read();
      expect(await offered(bench.ice), isTrue);
    });

    test('not tried again, and it had not arrived: after the next read '
        'everything is as before and can be redeemed', () async {
      final attempt = await attemptFor(bench.late);
      bench.loseRequest('POST');
      await attempt.confirm();
      attempt.dispose();
      expect(await offered(bench.late), isFalse);

      bench.pass(const Duration(seconds: 5));
      await bench.engine.run();

      expect(await bench.unsettled(), isNull);
      expect(await bench.requests(), isEmpty);
      expect(await bench.balance(), 28);
      expect(await offered(bench.late), isTrue);
    });
  });

  group('the server cannot right now', () {
    test('a 5xx leaves the question open with its note, and the next try '
        'carries the same key', () async {
      final attempt = await attemptFor(bench.late, note: 'Am Samstag bitte');
      bench.failNext('POST', 503);

      final refused = await attempt.confirm();

      expect(failureOf(refused), RewardFailure.temporary);
      expect(attempt.outcome, same(refused));
      expect(attempt.sending, isFalse);
      expect(attempt.note, 'Am Samstag bitte');
      final first = keySent();
      expect(first, attempt.key);

      final outcome = await attempt.confirm();

      expect(outcome, isA<Redeemed>());
      expect(keySent(), first);
      expect(
        bench.server.redemptions.values.single['note'],
        'Am Samstag bitte',
      );
      expect(bench.server.redemptions, hasLength(1));
      expect(await bench.unsettled(), isNull);
    });

    test('too many requests: the same', () async {
      final attempt = await attemptFor(bench.late);
      bench.failNext('POST', 429);

      final refused = await attempt.confirm();
      final first = keySent();
      final outcome = await attempt.confirm();

      expect(failureOf(refused), RewardFailure.rateLimited);
      expect(outcome, isA<Redeemed>());
      expect(keySent(), first);
      expect(bench.server.redemptions, hasLength(1));
    });

    test('the server says the first try is still at work: it stays open '
        'what became of it, and the next try carries the same key', () async {
      final attempt = await attemptFor(bench.late);
      bench.server.refusals.add((
        method: 'POST',
        path: RegExp(r'^/rewards/redemptions$'),
        status: 409,
        reason: 'idempotency_in_progress',
      ));

      final refused = await attempt.confirm();

      expect(failureOf(refused), RewardFailure.unanswered);
      expect(await bench.unsettled(), attempt.key);
      expect(await bench.balance(), 28);

      final outcome = await attempt.confirm();
      expect(outcome, isA<Redeemed>());
      expect(keySent(), attempt.key);
      expect(bench.server.redemptions, hasLength(1));
    });
  });

  group('the note of an unanswered try', () {
    test('outlives the writer: a new one on the same database sends '
        'nothing else until it is settled', () async {
      final attempt = await attemptFor(bench.late);
      bench.loseAnswer('POST');
      await attempt.confirm();
      final mark = await bench.unsettled();
      expect(mark, isNotNull);

      // As after the app was closed and opened again.
      bench.writer = bench.newWriter();
      final after = await attemptFor(bench.ice);

      expect(await after.confirm(), isA<RedeemHeld>());
      expect(await bench.writer.withdraw(4711), isA<WithdrawHeld>());
      expect(bench.sent('POST /rewards/redemptions'), 1);
      expect(await bench.unsettled(), mark);
    });

    test('is removed by the next read that gets through', () async {
      final attempt = await attemptFor(bench.late);
      bench.loseAnswer('POST');
      await attempt.confirm();
      bench.writer = bench.newWriter();

      // A read that fails leaves it.
      bench.server.failures.add((
        method: 'GET',
        path: RegExp(r'^/rewards/ledger$'),
        status: 500,
      ));
      await bench.read();
      expect(await bench.unsettled(), isNotNull);

      await bench.read();
      expect(await bench.unsettled(), isNull);
      final after = await attemptFor(bench.ice);
      // Eight points are left, the ice costs ten.
      expect(failureOf(await after.confirm()), RewardFailure.tooFewPoints);
      expect(bench.sent('POST /rewards/redemptions'), 2);
    });

    test('is not left behind by an answer of success, by a refusal or '
        'without a connection', () async {
      final fine = await attemptFor(bench.late);
      await fine.confirm();
      expect(await bench.unsettled(), isNull);

      // Eight points are left.
      final refused = await attemptFor(bench.cinema);
      expect(failureOf(await refused.confirm()), RewardFailure.tooFewPoints);
      expect(await bench.unsettled(), isNull);

      bench.server.offline = true;
      final offline = await attemptFor(bench.ice);
      expect(failureOf(await offline.confirm()), RewardFailure.offline);
      expect(await bench.unsettled(), isNull);
    });

    test('a refusal on the second try answers the question', () async {
      final attempt = await attemptFor(bench.late);
      bench.loseRequest('POST');
      await attempt.confirm();
      expect(await bench.unsettled(), isNotNull);
      // Meanwhile the reward was switched off.
      bench.server.setRewardActive(bench.late, false);

      final outcome = await attempt.confirm();

      expect(failureOf(outcome), RewardFailure.rewardGone);
      expect(await bench.unsettled(), isNull);
      expect(bench.server.redemptions, isEmpty);
    });
  });

  test('a row of the device is enough to ask', () {
    // The question is put together from what the device holds.
    final attempt = RedeemAttempt(
      writer: bench.writer,
      item: const RewardItemRow(
        id: 3,
        name: 'Länger aufbleiben',
        cost: 20,
        position: 0,
      ),
    );

    expect(attempt.balanceAfter(28), 8);
    expect(attempt.balanceAfter(20), 0);
  });
}
