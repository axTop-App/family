import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/rewards/reward_catalog_admin.dart';
import '../../core/widgets/common.dart';
import '../admin/account_action.dart';
import 'reward_words.dart';
import 'rewards_widgets.dart';

/// Every reward of the household, the hidden ones too, to add, change and
/// delete. Needs the open administration of an admin and the network.
class RewardCatalogAdminScreen extends ConsumerStatefulWidget {
  const RewardCatalogAdminScreen({super.key});

  @override
  ConsumerState<RewardCatalogAdminScreen> createState() =>
      _RewardCatalogAdminScreenState();
}

class _RewardCatalogAdminScreenState
    extends ConsumerState<RewardCatalogAdminScreen> {
  List<AdminReward>? _rewards;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final l = context.l10n;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rewards = await withAdministration(
        ref,
        l,
        () => ref.read(rewardCatalogAdminProvider).all(),
      );
      if (!mounted) return;
      setState(() {
        _rewards = rewards;
        _loading = false;
      });
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = adminErrorText(
          l,
          e,
          ref.read(adminUnlockProvider).stage,
          signedOut: l.rewardAdminNeedsAdmin,
        );
        _loading = false;
      });
    }
  }

  Future<void> _open([AdminReward? reward]) async {
    final changed = await context.push<bool>(
      '/more/rewards/catalog/edit',
      extra: reward,
    );
    if (changed == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final rewards = _rewards;
    return Scaffold(
      appBar: AppBar(title: Text(l.rewardAdminTitle)),
      floatingActionButton: rewards == null || _error != null
          ? null
          : FloatingActionButton.extended(
              onPressed: _open,
              icon: const Icon(Icons.add),
              label: Text(l.rewardAdminAdd),
            ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          // Pulling down reads again, also with a short list.
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 8, bottom: 96),
          children: [
            if (_loading && rewards == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error case final error?) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Text(error, style: muted),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AdminRetry(
                    onBack: _load,
                    retry: OutlinedButton(
                      onPressed: _load,
                      child: Text(l.retry),
                    ),
                  ),
                ),
              ),
            ] else if (rewards == null || rewards.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(l.rewardAdminNone, style: muted),
              )
            else
              for (final reward in rewards)
                ListTile(
                  leading: RewardIcon(icon: reward.icon, muted: !reward.active),
                  title: Text(reward.name),
                  subtitle: Text(
                    [
                      pointsText(l, reward.cost),
                      switch ((reward.quantity, reward.remaining)) {
                        (final int quantity, final int remaining) =>
                          l.rewardAdminUnits(quantity, remaining),
                        _ => l.rewardAdminUnlimited,
                      },
                      if (!reward.active) l.rewardAdminHidden,
                    ].join(' · '),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(reward),
                ),
          ],
        ),
      ),
    );
  }
}
