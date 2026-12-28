import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../providers.dart';
import 'reward_failure.dart';
import 'rewards_reader.dart';

// Redeeming for somebody else is for admins, and a device is none: it goes
// with the sign-in of the administration. For the own points the device
// asks itself, see `RewardWriter.redeem`.

/// What became of a request for somebody else.
sealed class RedeemForOutcome {
  const RedeemForOutcome();
}

/// The server filed the request; [status] is `pending` where the household
/// wants somebody to agree, `fulfilled` where it does not.
final class RedeemedFor extends RedeemForOutcome {
  const RedeemedFor(this.status);

  final String status;

  bool get waiting => status == 'pending';
}

/// The server said no for a reason of the rewards; nothing was filed.
/// [failure] is one of [redeemForRefusals].
final class RedeemForRefused extends RedeemForOutcome {
  const RedeemForRefused(this.failure);

  final RewardFailure failure;
}

/// The refusals that say something about the person or the reward, not
/// about the connection or the administration.
const redeemForRefusals = {
  RewardFailure.notParticipating,
  RewardFailure.tooFewPoints,
  RewardFailure.soldOut,
  RewardFailure.rewardGone,
};

/// Files a request for the reward [itemId] for the member [userId]. [key]
/// names the try: the same key with the same values files one request,
/// however often it is sent.
Future<RedeemForOutcome> redeemFor(
  ApiClient api, {
  required int itemId,
  required int userId,
  String? note,
  required String key,
}) async {
  final Object? answer;
  try {
    answer = await api.post(
      '/rewards/redemptions',
      body: {'catalog_id': itemId, 'user_id': userId, 'note': ?note},
      idempotencyKey: key,
    );
  } on ApiException catch (e) {
    if (e.reason != null) {
      final failure = rewardFailureOf(e);
      if (redeemForRefusals.contains(failure)) return RedeemForRefused(failure);
    }
    rethrow;
  }
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  final status = data is Map<String, dynamic> ? data['status'] : null;
  // An answer without a status is still a filed request; the next read
  // says what became of it.
  return RedeemedFor(status is String ? status : 'pending');
}

/// Redeems for somebody else with the sign-in of the administration;
/// failures of the connection and the administration come as
/// [AccountException]. Afterwards the next sync reads the rewards at once,
/// also after a refusal, which says the device's picture is old.
class RewardRedeemFor {
  RewardRedeemFor(this._ref);

  final Ref _ref;

  Future<RedeemForOutcome> redeem({
    required int itemId,
    required int userId,
    String? note,
    required String key,
  }) async {
    final outcome = await _ref
        .read(ownAccountProvider)
        .administered(
          (api) => redeemFor(
            api,
            itemId: itemId,
            userId: userId,
            note: note,
            key: key,
          ),
        );
    await _ref.read(databaseProvider).writeMeta(rewardsDueKey, '1');
    _ref.read(accountSyncProvider)();
    return outcome;
  }
}

final rewardRedeemForProvider = Provider<RewardRedeemFor>(RewardRedeemFor.new);

/// Files a request for a member from a wall display, which may do that
/// itself with its own credential. Afterwards the next sync reads the
/// rewards at once, as after a request through the administration.
class RedeemFromDisplay {
  RedeemFromDisplay(this._ref);

  final Ref _ref;

  Future<RedeemForOutcome> redeem({
    required int itemId,
    required int userId,
    String? note,
    required String key,
  }) async {
    final api = _ref.read(apiClientProvider);
    if (api == null) throw const ApiException(ApiErrorKind.unauthorized);
    final outcome = await redeemFor(
      api,
      itemId: itemId,
      userId: userId,
      note: note,
      key: key,
    );
    await _ref.read(databaseProvider).writeMeta(rewardsDueKey, '1');
    _ref.read(accountSyncProvider)();
    return outcome;
  }
}

final redeemFromDisplayProvider = Provider<RedeemFromDisplay>(
  RedeemFromDisplay.new,
);
