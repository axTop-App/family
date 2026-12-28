import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/db/database.dart';
import '../../core/rewards/reward_bonus.dart';
import '../../core/widgets/common.dart';
import '../admin/account_action.dart';
import 'reward_words.dart';
import 'rewards_providers.dart';

/// Opens "Bonus vergeben"; [person] is chosen first where given and taking
/// part.
Future<void> showBonusSheet(BuildContext context, {int? person}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => BonusSheet(person: person),
  );
}

/// Gives or takes points by hand, with the administration.
class BonusSheet extends ConsumerStatefulWidget {
  const BonusSheet({super.key, this.person, this.newKey});

  final int? person;

  /// Makes the key of a try; a fresh UUID unless a test says otherwise.
  final String Function()? newKey;

  @override
  ConsumerState<BonusSheet> createState() => _BonusSheetState();
}

class _BonusSheetState extends ConsumerState<BonusSheet> {
  final _points = TextEditingController();
  final _reason = TextEditingController();
  late int? _person = widget.person;

  /// Whether the member to start with was settled.
  bool _settled = false;
  bool _debit = false;
  bool _sending = false;
  String? _error;

  /// The key of the last try and the values it was sent with: the same
  /// values go again under the same key, so that they book once.
  String? _key;
  String? _keyFor;

  @override
  void initState() {
    super.initState();
    _points.addListener(_changed);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _points.dispose();
    _reason.dispose();
    super.dispose();
  }

  int? get _amount {
    final amount = int.tryParse(_points.text);
    return amount == null || amount < 1 || amount > maxBonusPoints
        ? null
        : amount;
  }

  /// The member chosen. Until somebody chooses, the one the sheet was
  /// opened for, else the first; once chosen it stays: where the member
  /// leaves the list, nobody is chosen rather than somebody else.
  RewardStandingRow? _chosen(List<RewardStandingRow> standings) {
    bool listed(int? id) => standings.any((s) => s.userId == id);
    if (!_settled && standings.isNotEmpty) {
      _settled = true;
      if (!listed(_person)) _person = standings.first.userId;
    }
    for (final standing in standings) {
      if (standing.userId == _person) return standing;
    }
    return null;
  }

  Future<void> _send(RewardStandingRow member, int amount) async {
    final l = context.l10n;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final delta = _debit ? -amount : amount;
    final reason = _reason.text.trim();
    final values = '${member.userId}|$delta|$reason';
    if (_keyFor != values) {
      _key = (widget.newKey ?? () => const Uuid().v4())();
      _keyFor = values;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final outcome = await withBooking(
        ref,
        l,
        () => ref
            .read(rewardBonusProvider)
            .book(
              userId: member.userId,
              delta: delta,
              reason: reason.isEmpty ? null : reason,
              key: _key!,
            ),
      );
      if (!mounted) return;
      switch (outcome) {
        case BonusBooked():
          navigator.pop();
          final points = pointsText(l, amount);
          messenger
            ..clearSnackBars()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  _debit
                      ? l.rewardBonusDebited(points, member.name)
                      : l.rewardBonusCredited(points, member.name),
                ),
              ),
            );
        case BonusNotParticipating():
          setState(() {
            _sending = false;
            _error = l.rewardBonusNotParticipating(member.name);
          });
      }
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = adminErrorText(
          l,
          e,
          ref.read(adminUnlockProvider).stage,
          signedOut: l.rewardBonusNeedsAdmin,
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
    final standings =
        ref.watch(rewardStandingsProvider).value ?? const <RewardStandingRow>[];
    final member = _chosen(standings);
    final amount = _amount;
    final after = member == null || amount == null
        ? null
        : member.balance + (_debit ? -amount : amount);
    final error = _error;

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
            Text(l.rewardBonusTitle, style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            DropdownMenu<int>(
              key: ValueKey(member?.userId),
              initialSelection: member?.userId,
              enabled: !_sending,
              expandedInsets: EdgeInsets.zero,
              label: Text(l.rewardBonusMember),
              onSelected: (id) => setState(() => _person = id),
              dropdownMenuEntries: [
                for (final standing in standings)
                  DropdownMenuEntry(
                    value: standing.userId,
                    label:
                        '${standing.name} · ${pointsText(l, standing.balance)}',
                  ),
              ],
            ),
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: false,
                  label: Text(l.rewardBonusKindCredit),
                  icon: const Icon(Icons.add),
                ),
                ButtonSegment(
                  value: true,
                  label: Text(l.rewardBonusKindDebit),
                  icon: const Icon(Icons.remove),
                ),
              ],
              selected: {_debit},
              onSelectionChanged: _sending
                  ? null
                  : (chosen) => setState(() => _debit = chosen.single),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _points,
              enabled: !_sending,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(7),
              ],
              decoration: InputDecoration(
                labelText: l.rewardBonusPoints,
                hintText: '10',
                helperText: after == null
                    ? null
                    : l.rewardBonusAfter(pointsText(l, after)),
                errorText: _points.text.isNotEmpty && amount == null
                    ? l.rewardBonusPointsRange
                    : null,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reason,
              enabled: !_sending,
              maxLength: maxBonusReason,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: l.rewardBonusReason,
                hintText: l.rewardBonusReasonHint,
                border: const OutlineInputBorder(),
              ),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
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
            if (standings.isEmpty)
              Text(l.rewardsNobodyBody, style: TextStyle(color: muted)),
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
                  // Locked while a booking is on its way.
                  onPressed: _sending || member == null || amount == null
                      ? null
                      : () => _send(member, amount),
                  child: Text(
                    _debit ? l.rewardBonusDebit : l.rewardBonusCredit,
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
