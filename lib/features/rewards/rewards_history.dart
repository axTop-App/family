import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/db/database.dart';
import '../../core/rewards/reward_texts.dart';
import '../../core/rewards/rewards_reader.dart' show rewardEntryLimit;
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import 'reward_words.dart';
import 'rewards_providers.dart';
import 'rewards_screen.dart' show openRewardsInWeb;

/// The third tab: every booking of points the device holds, the newest
/// first, for one person or for everybody.
class RewardsHistory extends ConsumerWidget {
  const RewardsHistory({
    super.key,
    required this.session,
    required this.person,
    required this.onPerson,
  });

  final Session session;

  /// Whose entries are shown; `null` is everybody.
  final int? person;
  final void Function(int? person) onPerson;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final me = session.account.user.id;
    final standings = ref.watch(rewardStandingsProvider).value ?? const [];
    final all = ref.watch(rewardEntriesProvider).value ?? const [];
    final entries = person == null
        ? all
        : [
            for (final entry in all)
              if (entry.userId == person) entry,
          ];
    // The signed-in person first, then the others as the server lists them.
    final people = [
      for (final row in standings)
        if (row.userId == me) row,
      for (final row in standings)
        if (row.userId != me) row,
    ];
    // The device holds as many entries as one answer carries. When it holds
    // that many, there may be older ones it never saw.
    final cutOff = all.length >= rewardEntryLimit;

    final filter = SizedBox(
      height: 56,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        children: [
          for (final row in people)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(row.name),
                selected: person == row.userId,
                onSelected: (_) => onPerson(row.userId),
              ),
            ),
          ChoiceChip(
            label: Text(l.rewardsHistoryAll),
            selected: person == null,
            onSelected: (_) => onPerson(null),
          ),
        ],
      ),
    );

    if (entries.isEmpty) {
      return ScrollableFill(
        child: Column(
          children: [
            filter,
            Expanded(
              child: EmptyState(
                icon: Icons.history,
                title: l.rewardsHistoryEmpty,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      // Room below the last line for the button of the page.
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: entries.length + (cutOff ? 2 : 1),
      itemBuilder: (context, index) {
        if (index == 0) return filter;
        if (index > entries.length) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              children: [
                Text(
                  l.rewardsHistoryOlder,
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
                TextButton(
                  onPressed: () => openRewardsInWeb(session.server),
                  child: Text(l.rewardsOpenInWeb),
                ),
              ],
            ),
          );
        }
        return _EntryTile(
          entry: entries[index - 1],
          // In the history of everybody each entry says whose it is.
          showPerson: person == null,
        );
      },
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry, required this.showPerson});

  final RewardEntryRow entry;
  final bool showPerson;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final text = entryTextOf(entry);
    final at = momentOfStamp(entry.createdAt);
    final late = lateLine(l, text);

    return ListTile(
      leading: SizedBox(
        width: 56,
        child: Text(
          deltaText(entry.delta),
          textAlign: TextAlign.end,
          style: theme.textTheme.titleMedium?.copyWith(
            color: entry.delta > 0 ? scheme.success : scheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      title: Text(entryLine(l, text)),
      subtitle: Text(
        [
          if (showPerson && entry.userName.isNotEmpty) entry.userName,
          if (at != null) formatMoment(context, at),
          // Which request it came from: two of the same reward differ here.
          if (entry.note case final note?) l.rewardRequestNote(note),
          ?late,
        ].join(' · '),
        style: theme.textTheme.bodySmall?.copyWith(color: muted),
      ),
    );
  }
}
