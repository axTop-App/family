import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/api/api_exception.dart';
import '../../core/db/database.dart';
import '../../core/displays/display_people.dart';
import '../../core/rewards/redeem_attempt.dart';
import '../../core/rewards/reward_failure.dart';
import '../../core/rewards/reward_redeem_for.dart';
import '../../core/rewards/reward_writer.dart';
import '../../core/widgets/common.dart';
import '../admin/account_action.dart';
import 'reward_words.dart';
import 'rewards_providers.dart';

/// Asks whether [item] is to be redeemed, and does it. The sheet stays open
/// while that can still be tried again as it is; everything else closes it
/// and is said on the page.
Future<void> showRedeemSheet(BuildContext context, RewardItemRow item) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => RedeemSheet(item: item),
  );
}

/// "Redeem this?" for the own points, and for an admin who may write also
/// for whoever else takes part: then the sheet asks for whom, as in the web
/// app. For the own points the device asks itself; for somebody else it
/// goes with the administration, because a device is never an admin.
class RedeemSheet extends ConsumerStatefulWidget {
  const RedeemSheet({super.key, required this.item, this.newKey});

  final RewardItemRow item;

  /// Makes the key of a try for somebody else; a fresh UUID unless a test
  /// says otherwise.
  final String Function()? newKey;

  @override
  ConsumerState<RedeemSheet> createState() => _RedeemSheetState();
}

class _RedeemSheetState extends ConsumerState<RedeemSheet> {
  final _note = TextEditingController();
  RedeemAttempt? _attempt;

  /// The member chosen, for an admin; see [_chosen].
  int? _person;
  bool _settled = false;

  /// A request for somebody else on its way, and why the last one did not
  /// go through.
  bool _sendingFor = false;
  String? _errorFor;

  /// The key of the last try for somebody else and the values it was sent
  /// with: the same values go again under the same key, so that the server
  /// files one request.
  String? _key;
  String? _keyFor;

  @override
  void initState() {
    super.initState();
    final writer = ref.read(rewardWriterProvider);
    if (writer == null) return;
    _attempt = RedeemAttempt(writer: writer, item: widget.item)
      ..addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _attempt
      ?..removeListener(_changed)
      ..dispose();
    _note.dispose();
    super.dispose();
  }

  /// The member chosen. Until somebody chooses, oneself where one takes
  /// part, else the first, as in the web app; once chosen it stays: where
  /// the member leaves the list, nobody is chosen rather than somebody
  /// else.
  RewardStandingRow? _chosen(List<RewardStandingRow> standings, int me) {
    if (!_settled && standings.isNotEmpty) {
      _settled = true;
      _person = standings.any((s) => s.userId == me)
          ? me
          : standings.first.userId;
    }
    for (final standing in standings) {
      if (standing.userId == _person) return standing;
    }
    return null;
  }

  Future<void> _confirm() async {
    final attempt = _attempt;
    if (attempt == null) return;
    final l = context.l10n;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    attempt.note = _note.text;
    final outcome = await attempt.confirm();
    final message = switch (outcome) {
      Redeemed(:final request) =>
        request.status == 'pending'
            ? l.rewardRedeemedPending
            : l.rewardRedeemedAtOnce,
      RedeemHeld() => l.rewardRedeemHeld,
      // Shown in the sheet, with the way to try again.
      NotRedeemed(:final failure) when mayTryAgain(failure) => null,
      NotRedeemed(:final failure) => redeemFailureText(l, failure),
    };
    if (message == null || !mounted) return;
    navigator.pop();
    // The sign-in screen says itself why it shows.
    if (outcome case NotRedeemed(failure: RewardFailure.signedOut)) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmFor(RewardStandingRow member) async {
    final l = context.l10n;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final item = widget.item;
    final note = _note.text.trim();
    final values = '${member.userId}|$note';
    if (_keyFor != values) {
      _key = (widget.newKey ?? () => const Uuid().v4())();
      _keyFor = values;
    }
    setState(() {
      _sendingFor = true;
      _errorFor = null;
    });
    try {
      // A wall display files it itself; anybody else needs the
      // administration.
      final outcome = ref.read(authProvider).value?.display ?? false
          ? await ref
                .read(redeemFromDisplayProvider)
                .redeem(
                  itemId: item.id,
                  userId: member.userId,
                  note: note.isEmpty ? null : note,
                  key: _key!,
                )
          : await withBooking(
              ref,
              l,
              () => ref
                  .read(rewardRedeemForProvider)
                  .redeem(
                    itemId: item.id,
                    userId: member.userId,
                    note: note.isEmpty ? null : note,
                    key: _key!,
                  ),
            );
      if (!mounted) return;
      switch (outcome) {
        case RedeemedFor(:final waiting):
          navigator.pop();
          messenger
            ..clearSnackBars()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  waiting
                      ? l.rewardRedeemForPending(member.name)
                      : l.rewardRedeemForDone(item.name, member.name),
                ),
              ),
            );
        case RedeemForRefused(:final failure):
          setState(() {
            _sendingFor = false;
            _errorFor = failure == RewardFailure.notParticipating
                ? l.rewardRedeemForNotParticipating(member.name)
                : l.rewardFailure(failure.name);
          });
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _sendingFor = false;
        _errorFor = describeError(l, e);
      });
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _sendingFor = false;
        _errorFor = adminErrorText(
          l,
          e,
          ref.read(adminUnlockProvider).stage,
          signedOut: l.rewardRedeemForNeedsAdmin,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final item = widget.item;
    final attempt = _attempt;
    final session = ref.watch(authProvider).value;
    final me = session?.account.user.id;
    // A wall display redeems for whom `/displays/people` allows it.
    final display = session?.display ?? false;
    final allowed = ref.watch(displayPeopleProvider).redeem;
    final standings = [
      for (final standing
          in ref.watch(rewardStandingsProvider).value ??
              const <RewardStandingRow>[])
        if (!display || allowed.contains(standing.userId)) standing,
    ];
    // An admin who may write chooses for whom, as in the web app.
    final choosing =
        session != null &&
        me != null &&
        (display ||
            session.account.user.isAdmin && session.canWrite('rewards')) &&
        standings.isNotEmpty;
    final member = choosing ? _chosen(standings, me) : null;
    final forOther = member != null && (display || member.userId != me);
    final balance = choosing ? member?.balance : ref.watch(ownPointsProvider);
    final missing = balance == null || balance >= item.cost
        ? 0
        : item.cost - balance;
    final approval = ref.watch(rewardsStateProvider).value?.requireApproval;
    final sending = (attempt?.sending ?? false) || _sendingFor;
    // Once a request for oneself was sent, every further try sends the
    // same, for the same person.
    final fixed = attempt?.noteFixed ?? false;
    final failure = forOther
        ? null
        : switch (attempt?.outcome) {
            NotRedeemed(:final failure) => failure,
            _ => null,
          };
    final error = forOther
        ? _errorFor
        : failure == null
        ? null
        : redeemFailureText(l, failure);
    final ready = choosing
        ? member != null && missing == 0 && (forOther || attempt != null)
        : attempt != null;

    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: TextStyle(color: muted)),
          ),
          Text(value, style: theme.textTheme.titleMedium),
        ],
      ),
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.rewardRedeemTitle(item.name),
              style: theme.textTheme.titleLarge,
            ),
            if (choosing) ...[
              const SizedBox(height: 16),
              DropdownMenu<int>(
                key: ValueKey(member?.userId),
                initialSelection: member?.userId,
                enabled: !sending && !fixed,
                expandedInsets: EdgeInsets.zero,
                label: Text(l.rewardRedeemMember),
                onSelected: (id) => setState(() {
                  _person = id;
                  _errorFor = null;
                }),
                dropdownMenuEntries: [
                  for (final standing in standings)
                    DropdownMenuEntry(
                      value: standing.userId,
                      label:
                          '${standing.name} · ${pointsText(l, standing.balance)}',
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            line(l.rewardRedeemCost, pointsText(l, item.cost)),
            if (balance != null && missing == 0)
              line(
                l.rewardRedeemBalanceAfter,
                pointsText(l, balance - item.cost),
              ),
            if (missing > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  l.rewardMissing(missing),
                  style: TextStyle(color: scheme.error),
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              // What was sent once for oneself is what every further try
              // sends.
              enabled: !sending && !(fixed && !forOther),
              maxLength: maxRewardNoteLength,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: l.rewardRedeemNoteLabel,
                border: const OutlineInputBorder(),
              ),
            ),
            // What the household has set, as far as the device knows it.
            // What becomes of the request is taken from the answer.
            if (approval != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  approval ? l.rewardRedeemNeedsApproval : l.rewardRedeemAtOnce,
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.error_outline, color: scheme.error, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(error, style: TextStyle(color: scheme.error)),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l.cancel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  // Locked while a request is on its way: a second tap
                  // would be a second request.
                  onPressed: sending || !ready
                      ? null
                      : forOther
                      ? () => _confirmFor(member)
                      : _confirm,
                  child: Text(
                    sending
                        ? l.rewardRedeemSending
                        : failure != null
                        ? l.rewardRedeemRetry
                        : display
                        ? l.rewardRequestAction
                        : l.rewardRedeem,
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
