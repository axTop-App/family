import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../providers.dart';
import 'rewards_reader.dart';

/// The most points one booking may give or take, as the server allows.
const maxBonusPoints = 1000000;

/// The longest reason the server keeps.
const maxBonusReason = 200;

/// What became of a booking by hand.
sealed class BonusOutcome {
  const BonusOutcome();
}

/// Booked; [balance] is the member's points afterwards, where the server
/// named them.
class BonusBooked extends BonusOutcome {
  const BonusBooked(this.balance);

  final int? balance;
}

/// The member does not take part (any more); nothing was booked.
class BonusNotParticipating extends BonusOutcome {
  const BonusNotParticipating();
}

/// Books [delta] points for [userId]: above zero a bonus, below a
/// correction. [key] names the try: the same key with the same values books
/// once, however often it is sent.
Future<BonusOutcome> bookBonus(
  ApiClient api, {
  required int userId,
  required int delta,
  String? reason,
  required String key,
}) async {
  final Object? answer;
  try {
    answer = await api.post(
      '/rewards/bonus',
      body: {'user_id': userId, 'delta': delta, 'reason': ?reason},
      idempotencyKey: key,
    );
  } on ApiException catch (e) {
    if (e.reason == 'rewards_not_participating') {
      return const BonusNotParticipating();
    }
    rethrow;
  }
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  final balance = data is Map<String, dynamic> ? data['balance'] : null;
  return BonusBooked(balance is int ? balance : null);
}

/// Books points by hand with the sign-in of the administration; refusals
/// come as [AccountException]. Afterwards the next sync reads the rewards
/// at once.
class RewardBonus {
  RewardBonus(this._ref);

  final Ref _ref;

  Future<BonusOutcome> book({
    required int userId,
    required int delta,
    String? reason,
    required String key,
  }) async {
    final outcome = await _ref
        .read(ownAccountProvider)
        .administered(
          (api) => bookBonus(
            api,
            userId: userId,
            delta: delta,
            reason: reason,
            key: key,
          ),
        );
    // Points (or who takes part) changed on the server.
    await _ref.read(databaseProvider).writeMeta(rewardsDueKey, '1');
    _ref.read(accountSyncProvider)();
    return outcome;
  }
}

final rewardBonusProvider = Provider<RewardBonus>(RewardBonus.new);
