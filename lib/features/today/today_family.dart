// The section "Familie" of "Today": what each member has ahead today, as
// the tile of the web app's overview says it.

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/calendar/calendar_window.dart';
import '../../core/calendar/event_time.dart';
import '../../core/look/clock.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../tasks/tasks_screen.dart' show MemberAvatar;
import 'availability_dialog.dart';
import 'family_day.dart';
import '../../core/widgets/row_group.dart';

/// "Ada", "Ada und Ben", "Ada, Ben und Clara".
String familyNames(AppLocalizations l, List<String> names) => names.length < 2
    ? names.join()
    : l.todayFamilyAnd(
        names.sublist(0, names.length - 1).join(', '),
        names.last,
      );

/// A day after [today] as the web app names it (`relativeDateLabel`):
/// "Morgen", the weekday within a week, else day and month, with the year
/// where it is another.
String familyDayLabel(AppLocalizations l, String day, String today) {
  if (day == shiftDay(today, 1)) return l.tomorrow;
  final date = DateTime.parse(day);
  final ahead = date.difference(DateTime.parse(today)).inDays;
  // In a sentence, as the web app's `Intl` writes it: "Di.", not "Di".
  if (ahead > 1 && ahead <= 6) {
    return DateFormat('EEE', l.localeName).format(date);
  }
  return day.substring(0, 4) == today.substring(0, 4)
      ? numericDayMonth(date)
      : numericDate(date);
}

/// "14:00 Zahnarzt", "bis 15:00 Skiurlaub", the title alone for whole
/// days; "Di. · Elternabend" for a later day.
String familyEventText(AppLocalizations l, FamilyEvent event, String today) {
  final title = event.placed.event.title;
  if (event.day != today) {
    return '${familyDayLabel(l, event.day, today)} · $title';
  }
  final clock = ClockFormat(l.localeName);
  return switch (event.time) {
    WholeDay() => title,
    UntilTime(:final end) => '${l.eventTimeUntil(clock.format(end))} $title',
    AtTime(:final start) ||
    FromTo(:final start) ||
    FromTime(:final start) => '${clock.format(start)} $title',
  };
}

/// What the line of a member says. A status they set comes first and
/// takes the place of appointment and shift, as in the web app: who set
/// one wants it to be what the others read.
String familyStatus(AppLocalizations l, FamilyMemberDay row, String today) {
  final parts = [
    if (row.availability case final status?)
      availabilityText(l, status)
    else ...[
      if (row.nextToday case final event?) familyEventText(l, event, today),
      ?row.shift?.name,
    ],
    if (row.openTasks > 0) l.todayFamilyOpenTasks(row.openTasks),
  ];
  if (parts.isNotEmpty) return parts.join(' · ');
  if (row.sharedToday) return l.todayFamilyOnlyShared;
  if (row.hadToday) return l.todayFamilyDoneToday;
  if (row.nextLater case final event?) return familyEventText(l, event, today);
  return l.todayFamilyFree;
}

class TodayFamilySection extends StatelessWidget {
  const TodayFamilySection({
    required this.family,
    required this.today,
    required this.everyone,
    this.me,
    this.onSetAvailability,
    super.key,
  });

  final FamilyDay family;
  final String today;

  /// The signed-in person: their row opens [onSetAvailability].
  final int? me;

  /// Opens the dialog for the own status; `null` where none can be set.
  final VoidCallback? onSetAvailability;

  /// How many members the household has: the shared line says "Alle"
  /// when it is for each of them.
  final int everyone;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final quiet = theme.colorScheme.onSurfaceVariant;
    final tally = family.openToday + family.doneToday > 0
        ? l.todayFamilyTally('${family.openToday}', '${family.doneToday}')
        : l.todayFamilyCalm;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(l.todayFamily),
        RowGroup.tiles(
          margin: pageSides,
          children: [
            if (family.shared case final shared?)
              ListTile(
                key: const ValueKey('today family shared'),
                leading: CircleAvatar(
                  radius: 18,
                  backgroundColor: theme.colorScheme.secondaryContainer,
                  child: Icon(
                    Icons.group_outlined,
                    size: 20,
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                ),
                title: Text(
                  shared.people.length == everyone
                      ? l.todayFamilyEveryone
                      : familyNames(l, [
                          for (final row in family.rows)
                            if (shared.people.contains(row.member.id))
                              row.member.displayName,
                        ]),
                ),
                subtitle: Text(familyEventText(l, shared, today)),
              ),
            for (final row in family.rows)
              ListTile(
                key: ValueKey('today family ${row.member.id}'),
                leading: _Face(row: row),
                title: Text(row.member.displayName),
                subtitle: Text(familyStatus(l, row, today)),
                trailing: row.member.id == me && onSetAvailability != null
                    ? Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: quiet,
                        semanticLabel: l.availabilityTitle,
                      )
                    : null,
                onTap: row.member.id == me ? onSetAvailability : null,
              ),
          ],
        ),
        if (family.more > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
            child: Text(
              l.todayCountdownMore(family.more),
              style: theme.textTheme.bodySmall?.copyWith(color: quiet),
            ),
          ),
        // Read on its own, after the rows, not together with the header.
        Semantics(
          container: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
            child: Text(
              tally,
              key: const ValueKey('today family tally'),
              style: theme.textTheme.bodySmall?.copyWith(color: quiet),
            ),
          ),
        ),
      ],
    );
  }
}

/// The picture of a member, with a dot in the colour of their status.
class _Face extends StatelessWidget {
  const _Face({required this.row});

  final FamilyMemberDay row;

  @override
  Widget build(BuildContext context) {
    final avatar = MemberAvatar(member: row.member, radius: 18);
    final status = row.availability;
    if (status == null) return avatar;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        PositionedDirectional(
          end: -1,
          bottom: -1,
          child: Container(
            key: ValueKey('today family dot ${row.member.id}'),
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: availabilityColor(context, status.state),
              shape: BoxShape.circle,
              border: Border.all(
                color: Theme.of(context).colorScheme.surface,
                width: 2,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
