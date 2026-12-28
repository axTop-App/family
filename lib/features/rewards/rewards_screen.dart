import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/providers.dart';
import '../../core/reminders/reminder_origins.dart';
import '../../core/rewards/rewards_reader.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/sync_status.dart';
import '../../core/widgets/no_access.dart';
import 'bonus_sheet.dart';
import 'rewards_catalog.dart';
import 'rewards_history.dart';
import '../money/household_money_card.dart' show householdMoneyProvider;
import 'rewards_overview.dart';
import 'rewards_providers.dart';

/// Opens the rewards page of the web app on the household's server, where
/// the history goes back further than the app keeps it.
Future<void> openRewardsInWeb(Uri server) => launchUrl(
  Uri.parse('$server${WebArea.rewards.path}'),
  mode: LaunchMode.externalApplication,
);

/// Points and rewards: the own balance and the way to the next reward, the
/// rewards to redeem, and the history. Everything on it comes from the
/// device; a sync brings it in line with the server.
class RewardsScreen extends ConsumerStatefulWidget {
  const RewardsScreen({super.key, this.tab, this.person});

  /// `catalog` or `history` to open there; anything else is the overview.
  final String? tab;

  /// With `history`: the person whose entries to show.
  final int? person;

  @override
  ConsumerState<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends ConsumerState<RewardsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: 3,
    vsync: this,
    initialIndex: switch (widget.tab) {
      'catalog' => 1,
      'history' => 2,
      _ => 0,
    },
  );

  /// Whose entries the history shows once somebody chose; `null` is
  /// everybody. Until then it is the person's own, or everybody's for an
  /// account that does not take part.
  late int? _person = widget.person;
  late bool _personChosen = widget.person != null;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  /// A sync somebody asked for. It reads more than the rewards, and it can
  /// get through although reading the rewards failed; the page then says
  /// so, because nothing else would.
  Future<void> _refresh() async {
    final db = ref.read(databaseProvider);
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final before = await db.readMeta(rewardsReadAtKey);
    // The accounts of the household are read with the administration.
    ref.invalidate(householdMoneyProvider);
    await ref.read(syncProvider.notifier).syncNow();
    if (!mounted) return;
    if (ref.read(syncProvider).phase != SyncPhase.idle) return;
    if (await db.readMeta(rewardsReadAtKey) != before) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(l.rewardsReadFailed)));
  }

  void _showHistoryOf(int person) {
    setState(() {
      _person = person;
      _personChosen = true;
    });
    _tabs.animateTo(2);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final session = ref.watch(authProvider).value;
    final canRead = session?.canRead('rewards') ?? false;

    // The right was taken away while the page was open: it closes.
    ref.listen(authProvider, (previous, next) {
      final could = previous?.value?.canRead('rewards') ?? false;
      final can = next.value?.canRead('rewards') ?? false;
      if (could && !can && next.value != null && context.canPop()) {
        context.pop();
      }
    });

    if (session == null || !canRead) {
      return Scaffold(
        appBar: AppBar(title: Text(l.moduleRewards)),
        body: const NoAccessState(module: 'rewards'),
      );
    }

    final state = ref.watch(rewardsStateProvider).value;
    final me = session.account.user.id;
    final participating = ref.watch(ownPointsProvider) != null;
    final shownPerson = _personChosen ? _person : (participating ? me : null);

    Widget tab(Widget Function() content) {
      // Nothing was ever read: say so rather than show empty lists.
      final Widget child;
      if (state == null) {
        child = const Center(child: CircularProgressIndicator());
      } else if (!state.loaded) {
        child = ScrollableFill(
          child: ref.watch(syncProvider).phase == SyncPhase.syncing
              ? const Center(child: CircularProgressIndicator())
              : EmptyState(
                  icon: Icons.cloud_off_outlined,
                  title: l.rewardsNotLoadedTitle,
                  description: l.rewardsNotLoadedBody,
                ),
        );
      } else {
        child = content();
      }
      return RefreshIndicator(onRefresh: _refresh, child: child);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l.moduleRewards),
        actions: [
          const SyncStatusButton(),
          // The device does not see other people's requests for money, so
          // the way to them does not wait for a hint.
          if (session.account.user.isAdmin && session.canWrite('rewards'))
            PopupMenuButton<String>(
              tooltip: l.more,
              onSelected: (choice) => context.push('/more/rewards/$choice'),
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'requests',
                  child: Text(l.rewardDecideTitle),
                ),
                PopupMenuItem(
                  value: 'accounts',
                  child: Text(l.moneyAdminTitle),
                ),
                PopupMenuItem(value: 'setup', child: Text(l.rewardSetupTitle)),
              ],
            ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: l.rewardsTabOverview),
            Tab(text: l.rewardsTabCatalog),
            Tab(text: l.rewardsTabHistory),
          ],
        ),
      ),
      // Points by hand, for admins, as in the web app: on the overview
      // and the history, where somebody takes part.
      floatingActionButton: ListenableBuilder(
        listenable: _tabs,
        builder: (context, _) {
          final admin =
              session.account.user.isAdmin && session.canWrite('rewards');
          if (admin && _tabs.index == 1) {
            // The rewards themselves are kept on a page of their own.
            return FloatingActionButton.extended(
              onPressed: () => context.push('/more/rewards/catalog'),
              icon: const Icon(Icons.edit_outlined),
              label: Text(l.rewardAdminTitle),
            );
          }
          final offered =
              admin &&
              (ref.watch(rewardStandingsProvider).value ?? const []).isNotEmpty;
          if (!offered) return const SizedBox.shrink();
          return FloatingActionButton.extended(
            onPressed: () => showBonusSheet(
              context,
              person: _tabs.index == 2 ? shownPerson : null,
            ),
            icon: const Icon(Icons.add),
            label: Text(l.rewardBonusTitle),
          );
        },
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          tab(
            () => RewardsOverview(
              session: session,
              state: state!,
              onRefresh: _refresh,
              onPerson: _showHistoryOf,
            ),
          ),
          tab(
            () => RewardsCatalog(
              session: session,
              state: state!,
              onRefresh: _refresh,
            ),
          ),
          tab(
            () => RewardsHistory(
              session: session,
              person: shownPerson,
              onPerson: (person) => setState(() {
                _person = person;
                _personChosen = true;
              }),
            ),
          ),
        ],
      ),
    );
  }
}
