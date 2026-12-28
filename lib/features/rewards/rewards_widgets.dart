import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/widgets/common.dart';
import 'rewards_providers.dart';

/// Something the person should know about the page, with what they can do
/// about it where there is something.
class RewardNotice extends StatelessWidget {
  const RewardNotice({
    super.key,
    required this.icon,
    required this.text,
    this.title,
    this.action,
    this.onAction,
    this.onTap,
  });

  final IconData icon;
  final String? title;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  /// The whole notice leads somewhere, such as to the requests to decide.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tone = scheme.onSecondaryContainer;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Material(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: tone),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            title!,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: tone,
                            ),
                          ),
                        ),
                      Text(text, style: TextStyle(color: tone)),
                      if (action != null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: onAction,
                            child: Text(action!),
                          ),
                        ),
                    ],
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.open_in_new, size: 18, color: tone),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The sign of a reward: the one the household gave it, or a present.
class RewardIcon extends StatelessWidget {
  const RewardIcon({super.key, this.icon, this.muted = false});

  final String? icon;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sign = icon;
    return Opacity(
      opacity: muted ? 0.45 : 1,
      child: CircleAvatar(
        backgroundColor: scheme.secondaryContainer,
        foregroundColor: scheme.onSecondaryContainer,
        child: sign == null || sign.isEmpty
            ? const Icon(Icons.card_giftcard)
            : Text(sign, style: const TextStyle(fontSize: 20)),
      ),
    );
  }
}

/// What stands above the lists of every tab that offers something to do:
/// why nothing is offered, where that is so.
List<Widget> rewardNotices(
  BuildContext context, {
  required Session session,
  required RewardsState state,
  required Future<void> Function() onRefresh,
}) {
  final l = context.l10n;
  return [
    // As in the web app, a wall display is not told it only reads: it
    // redeems for others.
    if (!session.canWrite('rewards') && !session.display)
      RewardNotice(
        icon: Icons.visibility_outlined,
        text: l.rewardsReadOnlyNotice,
      ),
    if (state.unsettled != null)
      RewardNotice(
        icon: Icons.help_outline,
        text: l.rewardsUnsettledNotice,
        action: l.rewardsUnsettledCheck,
        onAction: onRefresh,
      ),
  ];
}
