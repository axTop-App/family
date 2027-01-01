import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/budget/budget.dart';
import '../../core/widgets/common.dart';
import 'budget_providers.dart';
import 'split_expense_form_screen.dart';
import 'split_expenses_screen.dart';
import 'split_participant_fields.dart';

/// "Diese Ausgabe aufteilen": in which group a new entry is shared, who
/// paid and how it is split. What the expense costs and when comes from
/// the entry.
class BudgetSplitFields extends ConsumerWidget {
  const BudgetSplitFields({
    super.key,
    required this.on,
    required this.groups,
    required this.group,
    required this.draft,
    required this.fault,
    required this.onSwitch,
    required this.onGroup,
    required this.onChange,
  });

  final bool on;

  /// The active groups of the person; never empty.
  final List<SplitGroup> groups;
  final SplitGroup group;

  /// How [group] shares it, with the amount of the entry; `null` until the
  /// members are read.
  final SplitExpenseDraft? draft;
  final SplitFault? fault;
  final ValueChanged<bool> onSwitch;
  final ValueChanged<SplitGroup> onGroup;
  final void Function(SplitExpenseDraft Function(SplitExpenseDraft) change)
  onChange;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final members = ref.watch(splitMembersProvider(group.id));
    final draft = this.draft;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          key: const ValueKey('budget split'),
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.call_split),
          title: Text(l.budgetSplitToggle),
          subtitle: Text(l.budgetSplitToggleHint),
          value: on,
          onChanged: onSwitch,
        ),
        if (on) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            key: const ValueKey('budget split group'),
            initialValue: group.id,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: l.budgetSplitGroup,
              border: const OutlineInputBorder(),
            ),
            items: [
              for (final group in groups)
                DropdownMenuItem(value: group.id, child: Text(group.name)),
            ],
            onChanged: (id) {
              final chosen = groups.where((g) => g.id == id).firstOrNull;
              if (chosen != null) onGroup(chosen);
            },
          ),
          const SizedBox(height: 16),
          if (draft != null && members.hasValue)
            ..._sharing(context, draft, members.value!)
          else if (members.hasError && !members.isLoading)
            Row(
              children: [
                Expanded(
                  child: Text(
                    budgetFailureOf(members.error!) == BudgetFailure.offline
                        ? l.splitOffline
                        : budgetFailureText(l, members.error!),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      ref.invalidate(splitMembersProvider(group.id)),
                  child: Text(l.retry),
                ),
              ],
            )
          else
            const Center(child: CircularProgressIndicator()),
        ],
      ],
    );
  }

  List<Widget> _sharing(
    BuildContext context,
    SplitExpenseDraft draft,
    List<SplitMember> members,
  ) {
    final l = context.l10n;
    return [
      DropdownButtonFormField<int>(
        key: ValueKey('budget split payer ${group.id}'),
        initialValue: draft.payer,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: l.splitPaidBy,
          border: const OutlineInputBorder(),
        ),
        items: [
          for (final member in members)
            DropdownMenuItem(value: member.userId, child: Text(member.name)),
        ],
        onChanged: (user) => onChange((d) => d.copyWith(payer: user)),
      ),
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        key: ValueKey('budget split method ${group.id}'),
        initialValue: draft.method,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: l.splitMethod,
          border: const OutlineInputBorder(),
        ),
        items: [
          for (final method in splitMethods)
            DropdownMenuItem(
              value: method,
              child: Text(splitMethodLabel(l, method)),
            ),
        ],
        onChanged: (method) => onChange((d) => d.copyWith(method: method)),
      ),
      const SizedBox(height: 16),
      SplitParticipantFields(
        key: ValueKey('budget split people ${group.id}'),
        draft: draft,
        names: {for (final member in members) member.userId: member.name},
        hint: splitShareHint(l, draft),
        fault: fault,
        onChange: onChange,
      ),
    ];
  }
}
