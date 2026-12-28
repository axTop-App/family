import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/health/health_failure.dart';
import '../../core/widgets/common.dart';

/// Whose data the parts of the health page with a choice of person show;
/// `null` for the account's own. One choice for the whole area, as in the
/// web app; a new sign-in starts with the account's own again.
final healthPersonProvider = NotifierProvider<HealthPerson, int?>(
  HealthPerson.new,
);

class HealthPerson extends Notifier<int?> {
  @override
  int? build() {
    ref.watch(authProvider.select((session) => session.value?.server));
    return null;
  }

  void choose(int? person) => state = person;
}

/// The person chosen, where the household still has them, else the
/// account.
int? healthPersonOf(int? chosen, int? userId, Map<int, String> names) =>
    chosen != null && names.containsKey(chosen) ? chosen : userId;

/// "Person" with the members of the household, the account first, and
/// below it whose data are shown, where they are another's.
class HealthPersonPicker extends StatelessWidget {
  const HealthPersonPicker({
    super.key,
    required this.userId,
    required this.person,
    required this.names,
    required this.mayWrite,
    required this.onChanged,
  });

  final int? userId;
  final int? person;
  final Map<int, String> names;
  final bool mayWrite;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final people = <int, String>{
      ?userId: l.preventionRecPersonMe(names[userId] ?? ''),
      for (final MapEntry(:key, :value) in names.entries)
        if (key != userId) key: value,
    };
    final other = person == null || person == userId ? null : names[person];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (people.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            // A node of its own: otherwise the screen reader takes the whole
            // part with its texts for this one button.
            child: Semantics(
              container: true,
              child: DropdownButtonFormField<int>(
                key: ValueKey('health person $person'),
                initialValue: person,
                decoration: InputDecoration(labelText: l.preventionRecPerson),
                items: [
                  for (final MapEntry(:key, :value) in people.entries)
                    DropdownMenuItem(value: key, child: Text(value)),
                ],
                onChanged: (chosen) {
                  if (chosen != null && chosen != person) onChanged(chosen);
                },
              ),
            ),
          ),
        if (other != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              mayWrite
                  ? l.preventionRecCareBanner(other)
                  : l.preventionRecReadOnlyBanner(other),
              key: const ValueKey('health person banner'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

/// What a part that is read from the server says when that did not work,
/// with a way to try again.
class HealthLoadFailed extends StatelessWidget {
  const HealthLoadFailed({
    super.key,
    required this.failure,
    required this.fallback,
    required this.onRetry,
  });

  final HealthFailure failure;

  /// The part's own sentence for every other failure.
  final String fallback;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Text(switch (failure) {
            HealthFailure.offline => l.noteFailOffline,
            HealthFailure.signedOut => l.noteFailSignedOut,
            HealthFailure.noAccess => l.healthFailNoAccess,
            _ => fallback,
          }, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton.tonal(onPressed: onRetry, child: Text(l.retry)),
        ],
      ),
    );
  }
}
