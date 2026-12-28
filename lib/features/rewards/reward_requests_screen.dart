import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/money/money.dart';
import '../../core/rewards/reward_decisions.dart';
import 'reward_words.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_circle.dart';
import '../admin/account_action.dart';
import '../tasks/tasks_screen.dart' show initialsOf;

/// The open requests of everybody in the household, for rewards and for
/// pocket money, to fulfil or reject; a decision can be taken back from the
/// message that follows it. Needs the open administration of an admin and
/// the network.
class RewardRequestsScreen extends ConsumerStatefulWidget {
  const RewardRequestsScreen({super.key});

  @override
  ConsumerState<RewardRequestsScreen> createState() =>
      _RewardRequestsScreenState();
}

class _RewardRequestsScreenState extends ConsumerState<RewardRequestsScreen> {
  List<HouseholdRequest>? _requests;
  String? _error;
  bool _loading = true;

  /// The request being decided right now.
  int? _deciding;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  String _said(AccountException e) =>
      accountErrorText(context.l10n, e, ref.read(adminUnlockProvider).stage);

  Future<void> _load() async {
    final l = context.l10n;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final requests = await withAdministration(
        ref,
        l,
        () => ref.read(rewardDecisionsProvider).open(),
      );
      if (!mounted) return;
      setState(() {
        _requests = requests;
        _loading = false;
      });
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = adminErrorText(
          l,
          e,
          ref.read(adminUnlockProvider).stage,
          signedOut: l.rewardDecideNeedsAdmin,
        );
        _loading = false;
      });
    }
  }

  String _amount(HouseholdRequest request) => formatMoney(
    request.cost,
    request.digits,
    request.currency,
    Localizations.localeOf(context).toLanguageTag(),
  );

  String _decided(HouseholdRequest request, {required bool fulfill}) {
    final l = context.l10n;
    if (request.money) {
      final amount = _amount(request);
      return fulfill
          ? l.rewardDecideMoneyFulfilled(request.kind, amount, request.person)
          : l.rewardDecideMoneyRejected(request.kind, amount, request.person);
    }
    return fulfill
        ? l.rewardDecideFulfilled(request.name, request.person)
        : l.rewardDecideRejected(request.name, request.person);
  }

  /// Decides without a dialog of its own, as the web app does: the message
  /// that follows takes it back. The system asks who decides, see
  /// [withBooking].
  Future<void> _decide(
    HouseholdRequest request, {
    required bool fulfill,
  }) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _deciding = request.id);
    try {
      final decision = await withBooking(
        ref,
        l,
        () =>
            ref.read(rewardDecisionsProvider).decide(request, fulfill: fulfill),
      );
      if (!mounted) return;
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(switch (decision) {
              Decision.done => _decided(request, fulfill: fulfill),
              Decision.soldOut => l.rewardDecideSoldOut(request.name),
              Decision.alreadyDecided => l.rewardDecideAlready,
              Decision.gone => l.rewardDecideGone,
              Decision.notCovered => l.rewardDecideNotCovered,
              Decision.tooLarge => l.rewardDecideTooLarge,
              Decision.deactivated => l.rewardDecideDeactivated,
            }),
            // With an action the message would stay until swiped away.
            persist: false,
            duration: const Duration(seconds: 6),
            action: decision == Decision.done
                ? SnackBarAction(label: l.undo, onPressed: () => _undo(request))
                : null,
          ),
        );
      if (decision == Decision.done) {
        setState(() {
          _requests = [
            for (final each in _requests ?? const <HouseholdRequest>[])
              if (each.id != request.id) each,
          ];
          _deciding = null;
        });
      } else {
        setState(() => _deciding = null);
        await _load();
      }
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(() => _deciding = null);
      messenger.showSnackBar(SnackBar(content: Text(_said(e))));
    }
  }

  /// Takes the decision about [request] back; the list is read again.
  Future<void> _undo(HouseholdRequest request) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final reopened = await withAdministration(
        ref,
        l,
        () => ref.read(rewardDecisionsProvider).reopen(request),
      );
      if (!mounted) return;
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(switch (reopened) {
              Reopened.done => l.rewardDecideUndone,
              Reopened.expired => l.rewardDecideUndoExpired,
              Reopened.notAllowed => l.rewardDecideUndoNotAllowed,
              Reopened.notCovered => l.rewardDecideUndoNotCovered,
              Reopened.open => l.rewardDecideUndoOpen,
              Reopened.gone => l.rewardDecideGone,
            }),
          ),
        );
      await _load();
    } on AccountException catch (e) {
      if (!mounted) return;
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(_said(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final requests = _requests;
    return Scaffold(
      appBar: AppBar(title: Text(l.rewardDecideTitle)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          // Pulling down reads again, also with only one request.
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (_loading && requests == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error case final error?) ...[
              Text(error, style: muted),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: AdminRetry(
                  onBack: _load,
                  retry: OutlinedButton(onPressed: _load, child: Text(l.retry)),
                ),
              ),
            ] else if (requests == null || requests.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(l.rewardDecideNone, style: muted),
              )
            else
              for (final request in requests)
                _RequestCard(
                  request: request,
                  amount: request.money ? _amount(request) : null,
                  balance: switch (request.balance) {
                    final int balance when request.money =>
                      l.rewardDecideMoneyBalance(
                        formatMoney(
                          balance,
                          request.digits,
                          request.currency,
                          Localizations.localeOf(context).toLanguageTag(),
                        ),
                      ),
                    final int balance => l.rewardDecideBalance(balance),
                    null => null,
                  },
                  busy: _deciding == request.id,
                  enabled: _deciding == null,
                  onFulfill: () => _decide(request, fulfill: true),
                  onReject: () => _decide(request, fulfill: false),
                ),
          ],
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.request,
    required this.amount,
    required this.balance,
    required this.busy,
    required this.enabled,
    required this.onFulfill,
    required this.onReject,
  });

  final HouseholdRequest request;

  /// The amount of a request for money, written out.
  final String? amount;

  /// The line about the person's balance.
  final String? balance;
  final bool busy;
  final bool enabled;
  final VoidCallback onFulfill;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final note = request.note;
    final at = request.at;
    final amount = this.amount;
    final balance = this.balance;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                MemberCircle(
                  id: request.userId,
                  color: parseHexColor(request.color),
                  radius: 18,
                  child: Text(initialsOf(request.person)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        amount != null
                            ? l.moneyRequestLine(request.kind, amount)
                            : request.name,
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        [
                          request.person,
                          if (amount == null) pointsText(l, request.cost),
                          if (at != null)
                            l.rewardRequestedOn(formatMoment(context, at)),
                        ].join(' · '),
                        style: muted,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (note != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('„$note“', style: theme.textTheme.bodyMedium),
              ),
            if (balance != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(balance, style: muted),
              ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (busy)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                TextButton(
                  onPressed: enabled ? onReject : null,
                  child: Text(l.rewardDecideReject),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: enabled ? onFulfill : null,
                  child: Text(
                    request.money
                        ? l.rewardDecideAccept
                        : l.rewardDecideFulfill,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
