import '../db/database.dart';

// What a balance is heading for. The rule is the one of the web app
// (`public/utils/reward-goal.js` of Yuvomi), so that both name the same
// goal for the same points.

/// Whether a reward can be had right now. One whose units are all given
/// away stays in the list, but nobody can head for it.
bool isRedeemable(RewardItemRow item) => item.remaining != 0;

sealed class RewardGoal {
  const RewardGoal();
}

/// The points are enough for every reward that can be had.
final class GoalReached extends RewardGoal {
  const GoalReached();
}

/// The next step: the cheapest reward the points are not enough for yet.
final class GoalAhead extends RewardGoal {
  const GoalAhead({
    required this.target,
    required this.missing,
    required this.percent,
  });

  final RewardItemRow target;

  /// How many points are still to come. Counted from where the balance is:
  /// who stands at -5 needs 65 for a reward of 60.
  final int missing;

  /// How far the bar is filled, 0 to 100. A balance below zero leaves it
  /// empty.
  final int percent;
}

/// The goal of [balance] among [items]; `null` when there is no reward to
/// be had, because a bar would then claim a way nobody laid out.
RewardGoal? nextRewardGoal(int balance, List<RewardItemRow> items) {
  final open = items.where(isRedeemable).toList();
  if (open.isEmpty) return null;
  RewardItemRow? target;
  for (final item in open) {
    if (item.cost <= balance) continue;
    // Of two at the same price the one the household lists first.
    if (target == null || item.cost < target.cost) target = item;
  }
  if (target == null) return const GoalReached();
  return GoalAhead(
    target: target,
    missing: target.cost - balance,
    percent: (balance / target.cost * 100).round().clamp(0, 100),
  );
}
