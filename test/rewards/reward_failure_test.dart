import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/rewards/reward_failure.dart';

/// Every answer of the server that is not a success, and the case the app
/// makes of it. One test per line of the table in the design.
void main() {
  ApiException answer(int status, [String? reason]) => ApiException(
    switch (status) {
      401 => ApiErrorKind.unauthorized,
      403 => ApiErrorKind.forbidden,
      404 => ApiErrorKind.notFound,
      429 => ApiErrorKind.rateLimited,
      >= 500 => ApiErrorKind.server,
      _ => ApiErrorKind.rejected,
    },
    statusCode: status,
    reason: reason,
  );

  group('no answer', () {
    test('no connection: nothing was sent', () {
      const error = ApiException(ApiErrorKind.network);

      expect(rewardFailureOf(error), RewardFailure.offline);
    });

    test('the connection broke after the request was sent: open', () {
      const error = ApiException(ApiErrorKind.network, maybeDelivered: true);

      expect(rewardFailureOf(error), RewardFailure.unanswered);
    });

    test('the answer did not come in time: open', () {
      const error = ApiException(
        ApiErrorKind.network,
        message: 'timeout',
        maybeDelivered: true,
      );

      expect(rewardFailureOf(error), RewardFailure.unanswered);
    });

    test('an answer that cannot be read: open', () {
      const error = ApiException(ApiErrorKind.protocol, statusCode: 200);

      expect(rewardFailureOf(error), RewardFailure.unanswered);
    });
  });

  group('the server cannot right now', () {
    test('5xx: for the moment', () {
      expect(rewardFailureOf(answer(500)), RewardFailure.temporary);
      expect(rewardFailureOf(answer(503)), RewardFailure.temporary);
    });

    test('429: too many requests', () {
      expect(rewardFailureOf(answer(429)), RewardFailure.rateLimited);
    });

    test('409 `idempotency_in_progress`: the first try is still at work, '
        'so it is open', () {
      expect(
        rewardFailureOf(answer(409, 'idempotency_in_progress')),
        RewardFailure.unanswered,
      );
    });
  });

  group('the account', () {
    test('401: the sign-in has ended', () {
      expect(rewardFailureOf(answer(401)), RewardFailure.signedOut);
    });

    test('403 `module_read_only`: read only', () {
      expect(
        rewardFailureOf(answer(403, 'module_read_only')),
        RewardFailure.readOnly,
      );
    });

    test('403 `module_access_denied`: no access', () {
      expect(
        rewardFailureOf(answer(403, 'module_access_denied')),
        RewardFailure.noAccess,
      );
    });

    test('every other 403: not allowed', () {
      expect(
        rewardFailureOf(answer(403, 'device_credential')),
        RewardFailure.forbidden,
      );
      expect(rewardFailureOf(answer(403)), RewardFailure.forbidden);
    });
  });

  group('what the server refuses', () {
    test('400 `rewards_insufficient_points`: the points are not enough', () {
      expect(
        rewardFailureOf(answer(400, 'rewards_insufficient_points')),
        RewardFailure.tooFewPoints,
      );
    });

    test('409 `out_of_stock`: sold out', () {
      expect(
        rewardFailureOf(answer(409, 'out_of_stock')),
        RewardFailure.soldOut,
      );
    });

    test('404 `rewards_reward_not_found`: the reward is gone', () {
      expect(
        rewardFailureOf(answer(404, 'rewards_reward_not_found')),
        RewardFailure.rewardGone,
      );
    });

    test('400 `rewards_not_participating`: does not take part', () {
      expect(
        rewardFailureOf(answer(400, 'rewards_not_participating')),
        RewardFailure.notParticipating,
      );
    });

    test('409 `rewards_redemption_decided`: already decided', () {
      expect(
        rewardFailureOf(answer(409, 'rewards_redemption_decided')),
        RewardFailure.alreadyDecided,
      );
    });

    test('404 `rewards_redemption_not_found`: the request is gone', () {
      expect(
        rewardFailureOf(answer(404, 'rewards_redemption_not_found')),
        RewardFailure.requestGone,
      );
    });

    test('every other 4xx: refused', () {
      expect(rewardFailureOf(answer(400, 'validation')), RewardFailure.refused);
      expect(
        rewardFailureOf(answer(409, 'idempotency_key_reused')),
        RewardFailure.refused,
      );
      expect(rewardFailureOf(answer(404)), RewardFailure.refused);
      expect(rewardFailureOf(answer(422)), RewardFailure.refused);
    });
  });

  group('what follows from a case', () {
    test('the outcome is open after a lost answer, a 5xx and a 429, and '
        'known after everything else', () {
      expect(
        RewardFailure.values.where(outcomeIsOpen),
        unorderedEquals([
          RewardFailure.unanswered,
          RewardFailure.temporary,
          RewardFailure.rateLimited,
        ]),
      );
    });

    test('the same request may go again when nothing about it was '
        'refused', () {
      expect(
        RewardFailure.values.where(mayTryAgain),
        unorderedEquals([
          RewardFailure.offline,
          RewardFailure.unanswered,
          RewardFailure.temporary,
          RewardFailure.rateLimited,
        ]),
      );
    });

    test('the rights are read again after every 403', () {
      expect(
        RewardFailure.values.where(rewardRightsAreStale),
        unorderedEquals([
          RewardFailure.readOnly,
          RewardFailure.noAccess,
          RewardFailure.forbidden,
        ]),
      );
    });

    test('the rewards are read again after every refusal of the server '
        'and after a lost answer, not without a connection', () {
      expect(
        RewardFailure.values.where(rewardsAreStale),
        unorderedEquals([
          RewardFailure.unanswered,
          RewardFailure.tooFewPoints,
          RewardFailure.soldOut,
          RewardFailure.rewardGone,
          RewardFailure.notParticipating,
          RewardFailure.alreadyDecided,
          RewardFailure.requestGone,
          RewardFailure.undoExpired,
          RewardFailure.refused,
        ]),
      );
    });
  });
}
