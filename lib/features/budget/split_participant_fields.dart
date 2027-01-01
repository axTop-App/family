import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/budget/budget.dart';
import '../../core/widgets/common.dart';

/// Who takes part in a split, each with the value the way of splitting
/// asks for, and below them [hint], or what is wrong.
class SplitParticipantFields extends StatelessWidget {
  const SplitParticipantFields({
    super.key,
    required this.draft,
    required this.names,
    required this.hint,
    required this.fault,
    required this.onChange,
  });

  final SplitExpenseDraft draft;

  /// The names of the members by their account.
  final Map<int, String> names;
  final String hint;
  final SplitFault? fault;
  final void Function(SplitExpenseDraft Function(SplitExpenseDraft) change)
  onChange;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.splitParticipants, style: theme.textTheme.titleSmall),
        for (final user in draft.members)
          Row(
            children: [
              Checkbox(
                value: draft.participants.contains(user),
                onChanged: (on) => onChange(
                  (d) => d.copyWith(
                    participants: on == true
                        ? {...d.participants, user}
                        : ({...d.participants}..remove(user)),
                  ),
                ),
              ),
              Expanded(child: Text(names[user] ?? '$user')),
              if (draft.method != 'equal')
                SizedBox(
                  width: 128,
                  child: TextFormField(
                    key: ValueKey('${draft.method}-$user'),
                    initialValue: draft.valueOf(user),
                    enabled: draft.participants.contains(user),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: switch (draft.method) {
                        'percentage' => '30',
                        'shares' => '1',
                        _ => splitShown(0, draft.shareDigits),
                      },
                      suffixText: switch (draft.method) {
                        'percentage' => '%',
                        'exact' => draft.shareCurrency,
                        _ => null,
                      },
                    ),
                    keyboardType: draft.method == 'shares'
                        ? TextInputType.number
                        : const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: draft.method == 'shares'
                        ? [FilteringTextInputFormatter.digitsOnly]
                        : null,
                    onChanged: (text) =>
                        onChange((d) => d.withValue(user, text)),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 4),
        Text(
          fault == SplitFault.participants ? l.splitParticipantsRequired : hint,
          style: fault == SplitFault.participants || fault == SplitFault.split
              ? TextStyle(color: theme.colorScheme.error)
              : theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
        ),
      ],
    );
  }
}
