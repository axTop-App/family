import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/own_account.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/rewards/reward_failure.dart';
import 'package:yuvomi_mobile/core/rewards/reward_redeem_for.dart';
import 'package:yuvomi_mobile/core/rewards/rewards_reader.dart';

import '../account/account_pages.dart';
import '../support/fake_server.dart';

/// Redeeming for somebody else with the administration, as an admin does
/// in the web app.
void main() {
  group('with the administration', () {
    late AccountPages app;
    late int cinema;
    late int ice;

    setUp(() {
      app = AccountPages(modules: const {'rewards': 'write'});
      app.server
        ..setParticipant(2, true)
        ..addBonus(2, 45);
      cinema = app.server.addReward('Kinoabend', 30);
      ice = app.server.addReward('Eis essen', 10, quantity: 1);
    });

    Future<RedeemForOutcome> redeem(
      WidgetTester tester, {
      int? item,
      int user = 2,
      String? note,
      String key = 'a',
    }) async {
      late RedeemForOutcome outcome;
      await tester.runAsync(() async {
        outcome = await app.container
            .read(rewardRedeemForProvider)
            .redeem(itemId: item ?? cinema, userId: user, note: note, key: key);
      });
      return outcome;
    }

    testWidgets('files a request for Ben that waits where the household '
        'wants approval', (tester) async {
      await app.show(tester, const SizedBox());

      final outcome = await redeem(tester, note: 'am Samstag');

      expect(outcome, isA<RedeemedFor>().having((o) => o.waiting, 'w', true));
      final row = app.server.redemptions.values.single;
      expect(row['user_id'], 2);
      expect(row['requested_by'], 1);
      expect(row['note'], 'am Samstag');
      expect(row['status'], 'pending');
      expect(app.server.balanceOf(2), 15);
      expect(await app.db.readMeta(rewardsDueKey), '1');
      expect(app.syncs, 1);
    });

    testWidgets('fulfilled at once where nobody has to agree', (tester) async {
      app.server.requireApproval = false;
      await app.show(tester, const SizedBox());

      final outcome = await redeem(tester);

      expect(outcome, isA<RedeemedFor>().having((o) => o.waiting, 'w', false));
      expect(app.server.redemptions.values.single['status'], 'fulfilled');
    });

    testWidgets('the same key with the same values files one request', (
      tester,
    ) async {
      await app.show(tester, const SizedBox());

      await redeem(tester);
      final again = await redeem(tester);

      expect(again, isA<RedeemedFor>());
      expect(app.server.redeemedByAdmin, 1);
      expect(app.server.redemptions, hasLength(1));
      expect(app.server.balanceOf(2), 15);
    });

    testWidgets('the same key for somebody else is refused', (tester) async {
      app.server.setParticipant(1, true);
      app.server.addBonus(1, 50);
      await app.show(tester, const SizedBox());

      await redeem(tester);
      Object? error;
      await tester.runAsync(() async {
        try {
          await app.container
              .read(rewardRedeemForProvider)
              .redeem(itemId: cinema, userId: 1, key: 'a');
        } catch (e) {
          error = e;
        }
      });

      expect(
        error,
        isA<AccountException>().having(
          (e) => e.failure,
          'failure',
          AccountFailure.refused,
        ),
      );
      expect(app.server.redemptions, hasLength(1));
    });

    for (final (name, prepare, failure) in [
      (
        'Ben no longer takes part',
        (FakeServer s, int ice) => s.setParticipant(2, false),
        RewardFailure.notParticipating,
      ),
      (
        'Ben has too few points',
        (FakeServer s, int ice) => s.addBonus(2, -40),
        RewardFailure.tooFewPoints,
      ),
      (
        'the reward is gone',
        (FakeServer s, int ice) => s.catalog.clear(),
        RewardFailure.rewardGone,
      ),
    ]) {
      testWidgets('refused: $name, and the rewards are read again', (
        tester,
      ) async {
        prepare(app.server, ice);
        await app.show(tester, const SizedBox());

        final outcome = await redeem(tester);

        expect(
          outcome,
          isA<RedeemForRefused>().having((o) => o.failure, 'f', failure),
        );
        expect(app.server.redemptions, isEmpty);
        expect(await app.db.readMeta(rewardsDueKey), '1');
      });
    }

    testWidgets('refused: sold out', (tester) async {
      final given = app.server.addRedemption(2, ice);
      app.server.decideRedemption(given, fulfill: true);
      await app.show(tester, const SizedBox());

      final outcome = await redeem(tester, item: ice);

      expect(
        outcome,
        isA<RedeemForRefused>().having(
          (o) => o.failure,
          'f',
          RewardFailure.soldOut,
        ),
      );
    });
  });

  group('device', () {
    test('a device asks for itself: the person named goes unheard', () async {
      final server = FakeServer()
        ..setParticipant(2, true)
        ..addBonus(2, 45);
      final cinema = server.addReward('Kinoabend', 30);
      final api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      );

      final outcome = await redeemFor(api, itemId: cinema, userId: 2, key: 'a');

      // Ada, whose device it is, does not take part.
      expect(
        outcome,
        isA<RedeemForRefused>().having(
          (o) => o.failure,
          'f',
          RewardFailure.notParticipating,
        ),
      );
      expect(server.balanceOf(2), 45);
    });
  });
}
