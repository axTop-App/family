import '../db/database.dart';
import 'reward_goal.dart';
import 'reward_texts.dart';
import 'reward_writer.dart' show withdrawMark;

// What can be redeemed, and why not. The server decides in the end; this
// keeps the app from offering what it would refuse anyway.

/// Why "redeem" is not offered at a reward, the first that applies.
enum RedeemBlock {
  /// The account does not take part in the rewards.
  notParticipating,

  /// The account may read the rewards, not write them.
  readOnly,

  /// Every unit of the reward is given away.
  soldOut,

  /// The points on the device are not enough for the price.
  tooFewPoints,

  /// It is not known yet what became of the last request, see
  /// `rewardsUnsettledKey`.
  unsettled,
}

class Redeemability {
  const Redeemability({this.block, this.missing = 0});

  /// `null` when the reward can be redeemed.
  final RedeemBlock? block;

  /// How many points an account that takes part is short of the price,
  /// whatever else stands in the way; 0 when the points are enough.
  final int missing;

  bool get allowed => block == null;
}

/// [balance] is the account's own points, `null` when it does not take
/// part. [unsettled] is whether an earlier request is still unanswered.
///
/// [forOthers] is an admin who may write while somebody takes part: as in
/// the web app it is offered at every reward that is not sold out, and the
/// sheet asks for whom; whether that person's points are enough, the sheet
/// says. No points are named as missing then, as in the web app.
Redeemability redeemabilityOf({
  required RewardItemRow item,
  required int? balance,
  required bool canWrite,
  required bool unsettled,
  bool forOthers = false,
}) {
  if (forOthers && canWrite) {
    return isRedeemable(item)
        ? const Redeemability()
        : const Redeemability(block: RedeemBlock.soldOut);
  }
  if (balance == null) {
    return const Redeemability(block: RedeemBlock.notParticipating);
  }
  final missing = item.cost > balance ? item.cost - balance : 0;
  final block = !canWrite
      ? RedeemBlock.readOnly
      : !isRedeemable(item)
      ? RedeemBlock.soldOut
      : missing > 0
      ? RedeemBlock.tooFewPoints
      : unsettled
      ? RedeemBlock.unsettled
      : null;
  return Redeemability(block: block, missing: missing);
}

/// Whether "take back" is offered at a request: it is open, the account
/// may write, and nothing else is still unanswered. [unsettled] is the note
/// of an unanswered try, `null` without one; taking the same request back
/// once more is what settles it.
bool canWithdraw({
  required RewardRequestRow request,
  required bool canWrite,
  required String? unsettled,
}) =>
    canWrite &&
    requestStateOf(request.status, request.decisionReason) ==
        RequestState.open &&
    (unsettled == null || unsettled == withdrawMark(request.id));
