import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/areas/day_keys.dart' show parseDayKey;
import '../../core/auth/auth_controller.dart';
import '../../core/db/database.dart' show MemberRow;
import '../../core/health/health.dart';
import '../../core/health/health_held.dart';
import '../../core/health/health_overview.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../health/cycle_parts.dart';
import '../health/fasting_pane.dart';
import '../health/health_overview.dart';
import '../health/nutrition_pane.dart';
import '../tasks/tasks_screen.dart' show membersProvider;
import 'today_screen.dart' show TodayHintTile;

/// What "Today" says of the own health beside the doses: nutrition,
/// fasting and cycle, as the tiles of the web app's overview do. Only
/// these three are asked for; the health page reads more.
final todayHealthProvider = FutureProvider.autoDispose
    .family<HealthStatuses, HealthStatusKey>(
      (ref, key) => readHealthStatuses(
        userId: key.userId,
        today: parseDayKey(key.today) ?? DateTime.now(),
        nutrition: ref.watch(nutritionClientProvider),
        fasting: key.fasting ? ref.watch(fastingClientProvider) : null,
        cycle: key.cycle ? ref.watch(cycleClientProvider) : null,
      ),
    );

/// The doses of [medications] that [userId] still has to take on the day
/// of [now]: neither taken nor skipped.
List<Dose> openDosesOf(
  List<Medication> medications,
  int userId,
  DateTime now,
) => [
  for (final dose in dosesOn([
    for (final medication in medications)
      if (medication.userId == userId) medication,
  ], now))
    if (dose.state == DoseState.open || dose.state == DoseState.overdue) dose,
];

/// The rows of "Today" about health: the own doses still open today and,
/// unless [onlyMine], those of whom the account cares for, from what the
/// device holds, so also without a connection; and one row each for the own
/// cycle, fasting and nutrition where the server has something to say.
/// Nothing for an account that may not read health.
List<Widget> todayHealthTiles(
  BuildContext context,
  WidgetRef ref, {
  required DateTime clock,
  required bool onlyMine,
}) {
  final session = ref.watch(authProvider).value;
  if (session == null ||
      ref.watch(isDisplayProvider) ||
      !session.canRead(healthArea)) {
    return const [];
  }
  final l = context.l10n;
  final scheme = Theme.of(context).colorScheme;
  final zone = ref.watch(householdZoneProvider).value;
  final now = householdToday(zone, clock);
  final me = session.account.user.id;
  final held = ref.watch(healthHeldProvider) ?? HealthHeld.empty;
  final open = openDosesOf(held.medications, me, now);
  // Those the account cares for, in the order of the household.
  final cared = [
    if (!onlyMine)
      for (final member
          in ref.watch(membersProvider).value ?? const <MemberRow>[])
        if (held.cared.contains(member.id))
          (
            id: member.id,
            name: member.displayName,
            doses: openDosesOf(held.medications, member.id, now),
          ),
  ];
  final statuses = ref
      .watch(
        todayHealthProvider((
          userId: me,
          today: dayKey(now),
          cycle: ref.watch(cycleShownProvider).value ?? false,
          fasting: session.mayFast,
        )),
      )
      .value;
  void openHealth() => context.push('/more/health');
  const arrow = Icon(Icons.chevron_right);
  final next = open.firstOrNull;
  return [
    if (next != null)
      TodayHintTile(
        key: const ValueKey('today doses'),
        icon: Icons.medication_outlined,
        color: next.state == DoseState.overdue ? scheme.error : scheme.primary,
        title: open.length == 1
            ? next.medication.name
            : l.todayDosesOpen(open.length),
        detail: open.length > 1
            ? l.todayNextUp(next.medication.name)
            : next.state == DoseState.overdue
            ? l.todayDoseOverdue(clockText(next.at, l.localeName))
            : l.todayDoseAt(clockText(next.at, l.localeName)),
        trailing: arrow,
        onTap: openHealth,
      ),
    for (final person in cared)
      if (person.doses.firstOrNull case final next?)
        TodayHintTile(
          key: ValueKey('today doses of ${person.id}'),
          icon: Icons.medication_outlined,
          color: next.state == DoseState.overdue
              ? scheme.error
              : scheme.primary,
          title: l.todayDosesOf(person.name, person.doses.length),
          detail: next.state == DoseState.overdue
              ? l.todayDoseOfOverdue(
                  next.medication.name,
                  clockText(next.at, l.localeName),
                )
              : l.todayDoseOfAt(
                  next.medication.name,
                  clockText(next.at, l.localeName),
                ),
          trailing: arrow,
          onTap: openHealth,
        ),
    if (healthCycleStatus(l, statuses?.cycle) case final line?)
      TodayHintTile(
        key: const ValueKey('today cycle'),
        icon: Icons.water_drop_outlined,
        color: scheme.tertiary,
        title: line,
        detail: l.moduleHealth,
        trailing: arrow,
        onTap: openHealth,
      ),
    if (healthFastingStatus(l, statuses?.fastMinutes) case final line?)
      TodayHintTile(
        key: const ValueKey('today fasting'),
        icon: Icons.timer_outlined,
        color: scheme.tertiary,
        title: line,
        detail: l.moduleHealth,
        trailing: arrow,
        onTap: openHealth,
      ),
    if (healthNutritionStatus(l, statuses?.kcal) case final line?)
      TodayHintTile(
        key: const ValueKey('today nutrition'),
        icon: Icons.restaurant_menu_outlined,
        color: scheme.tertiary,
        title: line,
        detail: l.moduleHealth,
        trailing: arrow,
        onTap: openHealth,
      ),
  ];
}
