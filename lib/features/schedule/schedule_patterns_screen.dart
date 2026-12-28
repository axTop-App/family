import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/providers.dart';
import '../../core/schedule/schedule_days.dart';
import '../../core/schedule/schedule_held.dart';
import '../../core/schedule/schedule_patterns.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'schedule_screen.dart';
import 'schedule_sheets.dart';

/// The own patterns of the schedule. Who may write the schedule files new
/// ones; every pattern opens on its own page. An admin chooses another
/// member and does the same for them.
class SchedulePatternsScreen extends ConsumerStatefulWidget {
  const SchedulePatternsScreen({super.key});

  @override
  ConsumerState<SchedulePatternsScreen> createState() =>
      _SchedulePatternsScreenState();
}

class _SchedulePatternsScreenState
    extends ConsumerState<SchedulePatternsScreen> {
  /// Whose patterns the page shows; `null` for the own.
  ScheduleMember? _person;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final held = ref.watch(scheduleHeldProvider);
    final writer = ref.watch(scheduleWriterProvider);
    final session = ref.watch(authProvider).value;
    final zone = ref.watch(householdZoneProvider).value;
    final mayWrite = session?.canWrite(scheduleArea) ?? false;
    final user = session?.account.user;
    final others = held == null || user == null || !user.isAdmin
        ? const <ScheduleMember>[]
        : [
            for (final member in held.members)
              if (member.id != user.id) member,
          ];
    // A member who left the schedule is not to be chosen any more.
    final person = others
        .where((member) => member.id == _person?.id)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(title: Text(l.schedulePatternsTitle)),
      body: held == null
          ? const Center(child: CircularProgressIndicator())
          : SchedulePatternsPage(
              patterns: held.patternsOf(person?.id ?? user?.id),
              today: householdToday(zone),
              person: person?.name,
              choice: user == null || others.isEmpty
                  ? null
                  : SchedulePersonChoice(
                      me: ScheduleMember(
                        id: user.id,
                        name: user.displayName.trim().isNotEmpty
                            ? user.displayName
                            : user.username,
                      ),
                      others: others,
                      chosen: person,
                      onChanged: (chosen) => setState(() => _person = chosen),
                    ),
              onOpen: (pattern) =>
                  context.push('/more/schedule/patterns/${pattern.id}'),
              onAdd: mayWrite && writer != null
                  ? () => context.push(
                      person == null
                          ? '/more/schedule/patterns/new'
                          : '/more/schedule/patterns/new?user=${person.id}',
                    )
                  : null,
            ),
    );
  }
}

/// From when until when a pattern is valid; `null` where it always is.
String? patternValidity(AppLocalizations l, ShiftPattern pattern) {
  final from = pattern.validFrom;
  final until = pattern.validUntil;
  if (from != null && until != null) {
    return l.schedulePatternValidSpanLine(
      scheduleDayText(l, from),
      scheduleDayText(l, until),
    );
  }
  if (from != null) {
    return l.schedulePatternValidFromLine(scheduleDayText(l, from));
  }
  if (until != null) {
    return l.schedulePatternValidUntilLine(scheduleDayText(l, until));
  }
  return null;
}

/// The list of the page. Without [onAdd] it offers no new pattern.
class SchedulePatternsPage extends StatelessWidget {
  const SchedulePatternsPage({
    super.key,
    required this.patterns,
    required this.today,
    required this.onOpen,
    required this.onAdd,
    this.person,
    this.choice,
  });

  /// The patterns of the person the page is about.
  final List<ShiftPattern> patterns;

  /// The name of the member whose patterns these are; `null` for the own.
  final String? person;

  /// The choice of the person, above everything else; `null` for none.
  final Widget? choice;

  /// The day of the household.
  final DateTime today;
  final void Function(ShiftPattern pattern) onOpen;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final onAdd = this.onAdd;
    // Where several say something about today, one of them is followed.
    final covering = patternsCovering(
      patterns,
      DateTime.utc(today.year, today.month, today.day),
    );
    final winner = covering.length > 1 ? covering.first : null;
    Widget hint(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(color: muted),
      ),
    );
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (choice case final choice?)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: choice,
          ),
        hint(switch (person) {
          final name? => l.schedulePatternsHintFor(name),
          null => l.schedulePatternsHint,
        }),
        if (patterns.isEmpty) hint(l.schedulePatternsEmpty),
        for (final pattern in patterns)
          ListTile(
            leading: Icon(
              pattern.active
                  ? Icons.event_repeat_outlined
                  : Icons.event_busy_outlined,
              color: pattern.active ? theme.colorScheme.primary : muted,
            ),
            title: Text(pattern.name),
            subtitle: Text(
              [
                l.schedulePatternLine(
                  pattern.cycle,
                  scheduleDayText(l, pattern.anchor),
                ),
                ?patternValidity(l, pattern),
                if (!pattern.active) l.schedulePatternInactive,
                if (winner != null && pattern.id == winner.id)
                  l.schedulePatternWins
                else if (winner != null && covering.contains(pattern))
                  l.schedulePatternHidden(winner.name)
                // Not hidden today, but from a day to come.
                else if (laterHiddenBy(
                      patterns,
                      pattern,
                      DateTime.utc(today.year, today.month, today.day),
                    )
                    case final later?)
                  l.schedulePatternHiddenFrom(
                    scheduleDayText(l, later.day),
                    later.by.name,
                  ),
              ].join('\n'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => onOpen(pattern),
          ),
        if (onAdd != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: onAdd,
                icon: const Icon(Icons.add),
                label: Text(l.schedulePatternAdd),
              ),
            ),
          ),
      ],
    );
  }
}
