import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/db/database.dart';
import '../../core/displays/display_people.dart';
import '../../core/rewards/reward_goal.dart';
import '../../core/rewards/reward_rules.dart';
import '../../core/widgets/common.dart';
import 'redeem_sheet.dart';
import 'reward_words.dart';
import 'rewards_providers.dart';
import 'rewards_widgets.dart';

/// The second tab: what the household offers for points, and "redeem"
/// where the person can.
class RewardsCatalog extends ConsumerWidget {
  const RewardsCatalog({
    super.key,
    required this.session,
    required this.state,
    required this.onRefresh,
  });

  final Session session;
  final RewardsState state;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final items = ref.watch(rewardItemsProvider).value ?? const [];
    final own = ref.watch(ownPointsProvider);
    // An admin redeems for whoever takes part, as in the web app, and a
    // wall display for whom it may.
    final forOthers = session.display
        ? ref.watch(displayPeopleProvider).redeem.isNotEmpty
        : session.account.user.isAdmin &&
              (ref.watch(rewardStandingsProvider).value?.isNotEmpty ?? false);
    final notices = rewardNotices(
      context,
      session: session,
      state: state,
      onRefresh: onRefresh,
    );

    if (items.isEmpty) {
      return ScrollableFill(
        child: Column(
          children: [
            ...notices,
            Expanded(
              child: EmptyState(
                icon: Icons.card_giftcard,
                title: l.rewardsCatalogEmptyTitle,
                description: l.rewardsCatalogEmptyBody,
              ),
            ),
          ],
        ),
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      // Room below the last line for the button of the page.
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        ...notices,
        const SizedBox(height: 4),
        for (final item in items)
          _RewardTile(
            item: item,
            can: redeemabilityOf(
              item: item,
              balance: own,
              canWrite: session.canWrite('rewards') || session.display,
              unsettled: state.unsettled != null,
              forOthers: forOthers,
            ),
            onRedeem: () => showRedeemSheet(context, item),
          ),
      ],
    );
  }
}

class _RewardTile extends StatelessWidget {
  const _RewardTile({
    required this.item,
    required this.can,
    required this.onRedeem,
  });

  final RewardItemRow item;
  final Redeemability can;
  final VoidCallback onRedeem;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final soldOut = !isRedeemable(item);
    final description = item.description;
    final remaining = item.remaining;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RewardIcon(icon: item.icon, muted: soldOut),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: soldOut ? muted : null,
                  ),
                ),
                if (description != null)
                  Text(
                    description,
                    style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    [
                      pointsText(l, item.cost),
                      if (soldOut)
                        l.rewardSoldOut
                      else if (remaining != null)
                        l.rewardRemaining(remaining),
                    ].join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: soldOut ? scheme.error : muted,
                    ),
                  ),
                ),
                // What is missing is said wherever points are missing,
                // also where something else stands in the way as well.
                if (can.missing > 0 && !soldOut)
                  Text(
                    l.rewardMissing(can.missing),
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
              ],
            ),
          ),
          if (can.allowed) ...[
            const SizedBox(width: 12),
            FilledButton.tonal(
              onPressed: onRedeem,
              child: Text(l.rewardRedeem),
            ),
          ],
        ],
      ),
    );
  }
}
