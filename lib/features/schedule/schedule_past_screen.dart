import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/calendar/holidays.dart';
import '../../core/providers.dart';
import '../../core/schedule/schedule_days.dart';
import '../../core/schedule/schedule_held.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import 'schedule_screen.dart';
import 'schedule_sheets.dart';
import '../../core/look/clock.dart' show FormatsScope;

/// The own days of the last months. Who may write the schedule corrects
/// them and enters what was missing, in the sheets of the schedule. An
/// admin chooses another member and does the same for them.
class SchedulePastScreen extends ConsumerStatefulWidget {
  const SchedulePastScreen({super.key});

  @override
  ConsumerState<SchedulePastScreen> createState() => _SchedulePastScreenState();
}

class _SchedulePastScreenState extends ConsumerState<SchedulePastScreen> {
  /// Whose days the page shows; `null` for the own.
  ScheduleMember? _person;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final held = ref.watch(scheduleHeldProvider);
    final session = ref.watch(authProvider).value;
    final today = householdToday(ref.watch(householdZoneProvider).value);
    final writes = session?.canWrite(scheduleArea) ?? false;
    final earliest = scheduleEarliestDay(today);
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
      appBar: AppBar(title: Text(l.schedulePastTitle)),
      body: held == null
          ? const Center(child: CircularProgressIndicator())
          : SchedulePastPage(
              held: held,
              today: today,
              userId: person?.id ?? user?.id ?? -1,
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
              onDay: writes
                  ? (day) => editShiftEntry(
                      context,
                      ref,
                      day: day,
                      extra: day.source == ShiftSource.extra,
                      earliest: earliest,
                      person: person,
                    )
                  : null,
              onAdd: writes
                  ? () => addShiftEntry(
                      context,
                      ref,
                      earliest: earliest,
                      start: DateTime.utc(
                        today.year,
                        today.month,
                        today.day - 1,
                      ),
                      person: person,
                    )
                  : null,
            ),
    );
  }
}

/// The list of the page: the days of [userId] before [today], the latest
/// first, week by week, each with the holidays that fell on it, under the
/// [choice] of the person where there is one. Without [onDay] a tap opens
/// nothing, without [onAdd] it offers no new entry.
class SchedulePastPage extends StatelessWidget {
  const SchedulePastPage({
    super.key,
    required this.held,
    required this.today,
    required this.userId,
    this.choice,
    this.person,
    this.onDay,
    this.onAdd,
  });

  /// What the device holds of the plan.
  final ScheduleHeld held;
  final DateTime today;
  final int userId;
  final Widget? choice;

  /// The name of the member whose days these are; `null` for the own.
  final String? person;
  final void Function(ShiftDay day)? onDay;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final past = held.pastOwn(today, userId);
    final holidays = held.holidays;
    final short = DateFormat.MMMd(l.localeName);
    final children = <Widget>[
      if (choice case final choice?)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: choice,
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text(
          switch (person) {
            final name? => l.schedulePastHintFor(name),
            null => l.schedulePastHint,
          },
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      if (onAdd != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.tonalIcon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: Text(l.scheduleAdd),
            ),
          ),
        ),
      if (past.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 32),
          child: EmptyState(icon: Icons.history, title: l.schedulePastEmpty),
        ),
    ];
    final formats = FormatsScope.of(context);
    DateTime? shown;
    DateTime? marked;
    for (final entry in past) {
      // Weeks begin with the household's first day.
      final first = formats.weekOf(entry.day);
      if (first != shown) {
        shown = first;
        final last = DateTime(first.year, first.month, first.day + 6);
        children.add(
          SectionHeader('${short.format(first)} – ${short.format(last)}'),
        );
      }
      final tap = onDay;
      children.add(
        ShiftLine(
          entry: entry,
          title: shiftDayTitle(l, entry.day, today),
          detail: [
            entry.name ?? l.scheduleFree,
            ?shiftDayTimes(l, entry),
          ].join(' · '),
          // Once a day: an extra shift stands under what the day has.
          holidays: entry.day == marked
              ? const []
              : holidaysOn(holidays, entry.day),
          onTap: tap == null ? null : () => tap(entry),
        ),
      );
      marked = entry.day;
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: children,
    );
  }
}
