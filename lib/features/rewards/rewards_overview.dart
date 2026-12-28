import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/db/database.dart';
import '../../core/rewards/reward_failure.dart';
import '../../core/rewards/reward_goal.dart';
import '../../core/rewards/reward_rules.dart';
import '../../core/rewards/reward_texts.dart';
import '../../core/rewards/reward_writer.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_circle.dart';
import '../../l10n/app_localizations.dart';
import '../money/household_money_card.dart';
import '../money/money_providers.dart';
import '../money/money_screen.dart';
import '../tasks/tasks_screen.dart' show initialsOf;
import 'reward_words.dart';
import 'rewards_providers.dart';
import 'rewards_widgets.dart';

/// The first tab: the own points and the way to the next reward, the own
/// requests, and the points of everybody else who takes part.
class RewardsOverview extends ConsumerStatefulWidget {
  const RewardsOverview({
    super.key,
    required this.session,
    required this.state,
    required this.onRefresh,
    required this.onPerson,
  });

  final Session session;
  final RewardsState state;
  final Future<void> Function() onRefresh;

  /// Somebody tapped a person: show their history.
  final void Function(int person) onPerson;

  @override
  ConsumerState<RewardsOverview> createState() => _RewardsOverviewState();
}

class _RewardsOverviewState extends ConsumerState<RewardsOverview> {
  /// The request that is being taken back right now.
  int? _withdrawing;

  Future<void> _withdraw(RewardRequestRow request) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final writer = ref.read(rewardWriterProvider);
    if (writer == null) return;
    // No question first: the message offers the way back, as the web app
    // does.
    setState(() => _withdrawing = request.id);
    final outcome = await writer.withdraw(request.id);
    if (mounted) setState(() => _withdrawing = null);
    final message = switch (outcome) {
      Withdrawn() => l.rewardWithdrawn,
      WithdrawLost() => l.rewardWithdrawLost,
      WithdrawHeld() => l.rewardRedeemHeld,
      // The sign-in screen says why it shows.
      NotWithdrawn(failure: RewardFailure.signedOut) => null,
      NotWithdrawn(:final failure) => withdrawFailureText(l, failure),
    };
    if (message == null) return;
    final undo = outcome is Withdrawn;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          persist: false,
          duration: undo
              ? const Duration(seconds: 6)
              : const Duration(milliseconds: 4000),
          action: undo
              ? SnackBarAction(
                  label: l.undo,
                  onPressed: () => _undo(writer, messenger, l, request.id),
                )
              : null,
        ),
      );
  }

  /// Takes the withdrawal of [id] back; works also when the page is gone.
  static Future<void> _undo(
    RewardWriter writer,
    ScaffoldMessengerState messenger,
    AppLocalizations l,
    int id,
  ) async {
    final outcome = await writer.undoWithdraw(id);
    final message = switch (outcome) {
      WithdrawUndone() => l.rewardWithdrawUndone,
      UndoLost() => l.rewardWithdrawUndoLost,
      UndoHeld() => l.rewardRedeemHeld,
      NotUndone(failure: RewardFailure.signedOut) => null,
      NotUndone(:final failure) => l.rewardFailure(failure.name),
    };
    if (message == null) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final session = widget.session;
    final state = widget.state;
    final me = session.account.user.id;
    final standings = ref.watch(rewardStandingsProvider).value ?? const [];
    final items = ref.watch(rewardItemsProvider).value ?? const [];
    final requests = ref.watch(rewardRequestsProvider).value ?? const [];
    final own = ref.watch(ownPointsProvider);
    final others = [
      for (final row in standings)
        if (row.userId != me) row,
    ];
    final open = <RewardRequestRow>[];
    final decided = <RewardRequestRow>[];
    for (final request in requests) {
      final state = requestStateOf(request.status, request.decisionReason);
      (state == RequestState.open ? open : decided).add(request);
    }
    final canWrite = session.canWrite('rewards');
    final setsUp = session.account.user.isAdmin && canWrite;
    final householdShown =
        session.account.user.isAdmin &&
        (ref.watch(householdMoneyProvider).value?.accounts.isNotEmpty ?? false);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      // Room below the last line for the button of the page.
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        ...rewardNotices(
          context,
          session: session,
          state: state,
          onRefresh: widget.onRefresh,
        ),
        if (own != null)
          _OwnPoints(points: own, goal: nextRewardGoal(own, items))
        else if (standings.isEmpty)
          // Nobody takes part: say that instead of showing empty lists.
          // An admin sets it up in the app; everybody else is told who does.
          RewardNotice(
            icon: Icons.emoji_events_outlined,
            title: l.rewardsNobodyTitle,
            text: l.rewardsNobodyBody,
            action: setsUp ? l.rewardSetupTitle : null,
            onAction: setsUp ? () => context.push('/more/rewards/setup') : null,
          )
        // A wall display is nobody who could take part.
        else if (!session.display)
          RewardNotice(
            icon: Icons.info_outline,
            text: l.rewardsNotParticipating,
            action: setsUp ? l.rewardSetupTitle : null,
            onAction: setsUp ? () => context.push('/more/rewards/setup') : null,
          ),
        // An admin sees every account, with the administration; the own
        // one is among them, as in the web app.
        if (session.account.user.isAdmin) const HouseholdMoneyCard(),
        // Pocket money has its own page; who has none sees nothing of it.
        if (ref.watch(moneyBookProvider)?.account case final account?
            when !householdShown)
          MoneyCard(
            account: account,
            onTap: () => context.push('/more/rewards/money'),
          ),
        // Deciding is for admins, with the administration.
        if (session.account.user.isAdmin && state.householdPending > 0)
          RewardNotice(
            icon: Icons.pending_actions_outlined,
            title: l.rewardsHouseholdPending(state.householdPending),
            text: l.rewardsHouseholdPendingHint,
            onTap: () => context.push('/more/rewards/requests'),
          ),
        if (open.isNotEmpty) ...[
          SectionHeader(l.rewardsOpenRequestsTitle),
          for (final request in open)
            _RequestTile(
              request: request,
              busy: _withdrawing == request.id,
              onWithdraw:
                  canWithdraw(
                        request: request,
                        canWrite: canWrite,
                        unsettled: state.unsettled,
                      ) &&
                      _withdrawing == null
                  ? () => _withdraw(request)
                  : null,
            ),
        ],
        if (decided.isNotEmpty)
          Theme(
            // No lines around the folded section.
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.fromLTRB(20, 8, 12, 0),
              title: Text(
                l.rewardsDecidedRequestsTitle(decided.length),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              children: [
                for (final request in decided) _RequestTile(request: request),
              ],
            ),
          ),
        if (others.isNotEmpty) ...[
          SectionHeader(l.rewardsOthersTitle),
          for (final person in others)
            ListTile(
              leading: MemberCircle(
                id: person.userId,
                color: parseHexColor(person.color),
                child: Text(
                  initialsOf(person.name),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              title: Text(person.name),
              trailing: Text(
                pointsText(l, person.balance),
                style: theme.textTheme.titleMedium,
              ),
              onTap: () => widget.onPerson(person.userId),
            ),
        ],
      ],
    );
  }
}

class _OwnPoints extends StatelessWidget {
  const _OwnPoints({required this.points, required this.goal});

  final int points;
  final RewardGoal? goal;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final goal = this.goal;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.rewardsYourPoints,
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              pointsText(l, points),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (goal is GoalAhead) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l.rewardsGoalNext(goal.target.name),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    l.rewardsGoalMissing(goal.missing),
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // The share stands beside it in words; read once.
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: goal.percent / 100,
                    minHeight: 8,
                  ),
                ),
              ),
            ],
            if (goal is GoalReached) ...[
              const SizedBox(height: 12),
              Text(
                l.rewardsGoalReached,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One request: what was asked for, at what price, when, with which note,
/// and how far it got.
class _RequestTile extends StatelessWidget {
  const _RequestTile({
    required this.request,
    this.onWithdraw,
    this.busy = false,
  });

  final RewardRequestRow request;

  /// `null` where taking back is not offered.
  final VoidCallback? onWithdraw;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final state = requestStateOf(request.status, request.decisionReason);
    final asked = momentOfStamp(request.createdAt);
    final decidedAt = momentOfStamp(request.decidedAt);
    final note = request.note;

    final stateLine = state == RequestState.open
        ? '${requestStateText(l, state)} · ${l.rewardRequestWaiting}'
        : [
            requestStateText(l, state),
            ?request.decidedByName,
            if (decidedAt != null) formatMoment(context, decidedAt),
          ].join(' · ');
    final stateColor = switch (state) {
      RequestState.fulfilled => scheme.primary,
      RequestState.rejected || RequestState.rejectedSoldOut => scheme.error,
      _ => muted,
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RewardIcon(icon: request.icon),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(request.name, style: theme.textTheme.bodyLarge),
                Text(
                  [
                    pointsText(l, request.cost),
                    if (asked != null)
                      l.rewardRequestedOn(formatMoment(context, asked)),
                  ].join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
                if (note != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('„$note“', style: theme.textTheme.bodyMedium),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    stateLine,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: stateColor,
                    ),
                  ),
                ),
                if (pointsReturned(state))
                  Text(
                    l.rewardRequestPointsBack,
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                if (onWithdraw != null || busy)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: busy ? null : onWithdraw,
                      child: Text(l.rewardWithdraw),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
