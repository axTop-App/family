import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/budget/budget.dart';
import '../../core/calendar/calendar_window.dart' show shiftDay;
import '../../core/calendar/event_time.dart';
import '../../core/db/database.dart';
import '../../core/providers.dart';
import '../../core/schedule/schedule_days.dart';
import '../../core/schedule/schedule_held.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../budget/budget_conversion_note.dart';
import '../budget/budget_providers.dart';
import '../calendar/calendar_views.dart' show filterEvents;
import '../calendar/event_look.dart' show isCancelled;
import '../rewards/rewards_providers.dart';
import '../tasks/task_order.dart';
import '../tasks/tasks_repository.dart';
import 'today_screen.dart' show TodayHintTile, dayNotesProvider;

/// How far "Coming up" looks, in days from today, and how many rows each
/// of its lists shows.
const todayAheadDays = 7;
const todayAheadRows = 5;

/// What lies beyond today and tomorrow, which the rest of "Today" shows.
class TodayAhead {
  const TodayAhead({
    this.events = const [],
    this.tasks = const [],
    this.moreTasks = 0,
    this.undated = 0,
  });

  /// Appointments from the day after tomorrow on, with the day each is
  /// shown under, at most [todayAheadRows].
  final List<({String day, PlacedEvent event})> events;

  /// Open tasks due after today, the nearest first, at most
  /// [todayAheadRows]; [moreTasks] counts the rest.
  final List<TaskRow> tasks;
  final int moreTasks;

  /// Open tasks without a date.
  final int undated;

  bool get isEmpty => events.isEmpty && tasks.isEmpty && undated == 0;
}

/// One occurrence of an appointment: a series has many with one id.
String _occurrence(PlacedEvent placed) =>
    '${placed.event.eventId}:${placed.event.occurrence}';

/// Puts "Coming up" together, by the rules of the day itself
/// (`composeToday`): [onlyMine] narrows down to [me], an appointment its
/// source called off and what the account may not read are left out. An
/// appointment that began today or tomorrow already stands there and is
/// not repeated.
TodayAhead composeAhead({
  required String today,
  required Iterable<PlacedEvent> events,
  required Iterable<TaskRow> tasks,
  required bool onlyMine,
  required int? me,
  required bool canReadCalendar,
  required bool canReadTasks,
}) {
  final standing = canReadCalendar
      ? filterEvents(
          events.where((e) => !isCancelled(e.event)),
          onlyMine: onlyMine,
          me: me,
        )
      : const <PlacedEvent>[];
  final seen = {
    for (final placed in eventsOn(today, standing)) _occurrence(placed),
    for (final placed in eventsOn(shiftDay(today, 1), standing))
      _occurrence(placed),
  };
  final ahead = <({String day, PlacedEvent event})>[];
  for (
    var offset = 2;
    offset <= todayAheadDays && ahead.length < todayAheadRows;
    offset++
  ) {
    final day = shiftDay(today, offset);
    for (final placed in eventsOn(day, standing)) {
      if (!seen.add(_occurrence(placed))) continue;
      ahead.add((day: day, event: placed));
      if (ahead.length == todayAheadRows) break;
    }
  }

  final open = canReadTasks
      ? [
          for (final task in tasks)
            if (task.parentId == null &&
                !task.pendingDelete &&
                task.status != TaskStatus.done &&
                (!onlyMine || decodeIds(task.assigneeIds).contains(me)))
              task,
        ]
      : const <TaskRow>[];
  final later = [
    for (final task in open)
      if (task.dueDate case final due? when due.compareTo(today) > 0) task,
  ]..sort(compareTasksByDue);
  return TodayAhead(
    events: ahead,
    tasks: later.take(todayAheadRows).toList(),
    moreTasks: later.length > todayAheadRows
        ? later.length - todayAheadRows
        : 0,
    undated: open.where((task) => task.dueDate == null).length,
  );
}

/// The share of the income that was not spent, in whole percent; `null`
/// without an income. The balance over the income, as the web app reckons
/// it: the server names what was spent as a negative sum.
int? savingsRate(BudgetSummary summary) => summary.income <= 0
    ? null
    : (summary.balance * 100 / summary.income).round();

/// The largest expense among [entries]; `null` where nothing was spent.
/// [cents] says what an entry counts, its own amount where left out; one
/// without a rate counts nothing and is none.
BudgetEntry? largestExpense(
  Iterable<BudgetEntry> entries, {
  int? Function(BudgetEntry entry)? cents,
}) {
  BudgetEntry? top;
  var least = 0;
  for (final entry in entries) {
    final counted = cents == null ? entry.cents : cents(entry);
    if (counted == null || counted >= least) continue;
    least = counted;
    top = entry;
  }
  return top;
}

/// The shifts the others of the household have on [today], in its order.
List<ShiftDay> othersShiftsOn(ScheduleHeld held, DateTime today, int? me) => [
  for (final shift in householdShifts(held.coming(today), held.members))
    if (shift.userId != me && shift.daysFrom(today) == 0) shift,
];

/// The rows of "Today" the overview of the web app has tiles for: the
/// redemptions an admin has to confirm, the month of the budget, and the
/// shifts of the others. [onlyMine] leaves out what is the household's.
List<Widget> todayOverviewTiles(
  BuildContext context,
  WidgetRef ref, {
  required DateTime clock,
  required bool onlyMine,
}) {
  final session = ref.watch(authProvider).value;
  if (session == null || ref.watch(isDisplayProvider)) return const [];
  final l = context.l10n;
  final scheme = Theme.of(context).colorScheme;
  final me = session.account.user.id;
  const arrow = Icon(Icons.chevron_right);

  // Only an admin decides on a redemption; a child sees its own request
  // on the rewards page, not as something to do. The number is the
  // household's, as the server counts it: the list a device is given holds
  // its own requests only.
  final waiting = session.account.user.isAdmin && session.canRead('rewards')
      ? ref.watch(rewardsStateProvider).value?.householdPending ?? 0
      : 0;

  final budget = !onlyMine && session.canRead(budgetArea)
      ? ref.watch(budgetHeldProvider)
      : null;
  final month = budget?.month;
  final currency = ref.watch(householdCurrencyProvider).value ?? 'EUR';
  String money(int cents) => budgetAmountText(cents, currency, l.localeName);
  final rate = month == null ? null : savingsRate(month.summary);
  final top = month == null
      ? null
      : largestExpense(month.entries, cents: budget!.householdCents);
  final lacking = budgetConversionText(l, month?.summary.conversion);
  // What the person owes or is owed is their own, so "Mine" keeps it.
  final split = session.canRead(budgetArea)
      ? ref.watch(dayNotesProvider).value?.split
      : null;

  final zone = ref.watch(householdZoneProvider).value;
  final schedule = !onlyMine && session.canRead(scheduleArea)
      ? ref.watch(scheduleHeldProvider) ?? ScheduleHeld.empty
      : ScheduleHeld.empty;
  final names = {for (final member in schedule.members) member.id: member.name};
  final now = householdToday(zone, clock);
  final others = othersShiftsOn(
    schedule,
    DateTime.utc(now.year, now.month, now.day),
    me,
  );

  return [
    if (waiting > 0)
      TodayHintTile(
        key: const ValueKey('today approvals'),
        icon: Icons.redeem_outlined,
        color: scheme.primary,
        title: l.todayApprovals(waiting),
        detail: l.moduleRewards,
        trailing: arrow,
        onTap: () => context.push('/more/rewards?tab=requests'),
      ),
    if (month != null &&
        (month.summary.income != 0 ||
            month.summary.expenses != 0 ||
            lacking.isNotEmpty))
      TodayHintTile(
        key: const ValueKey('today budget'),
        icon: Icons.account_balance_wallet_outlined,
        color: month.summary.balance < 0 ? scheme.error : scheme.primary,
        title: l.todayBudgetMonth,
        detail: [
          l.todayBudgetLine(money(month.summary.balance)),
          if (rate != null) l.todayBudgetRate(rate),
          if (top != null)
            l.todayBudgetTop(
              top.title,
              money(budget!.householdCents(top)!.abs()),
            ),
          if (lacking.isNotEmpty) lacking,
        ].join(' · '),
        trailing: arrow,
        onTap: () => context.push('/more/budget'),
      ),
    if (split != null)
      TodayHintTile(
        key: const ValueKey('today split'),
        icon: Icons.groups_outlined,
        color: scheme.primary,
        title: l.splitTitle,
        detail: [
          split.owing
              ? l.todaySplitOwe(split.name)
              : l.todaySplitOwed(split.name),
          budgetAmountText(
            (split.mills / 10).round(),
            split.currency,
            l.localeName,
            sign: true,
            mills: split.mills,
          ),
          if (split.more > 0) '+${split.more}',
        ].join(' · '),
        trailing: arrow,
        onTap: () => context.push('/more/budget/split/${split.group}'),
      ),
    for (final shift in others)
      TodayHintTile(
        key: ValueKey('today shift of ${shift.userId} ${shift.name}'),
        icon: Icons.work_history_outlined,
        color: parseHexColor(shift.color ?? '', fallback: scheme.secondary),
        title: shift.name ?? '',
        detail: [
          l.todayShiftOf(names[shift.userId] ?? ''),
          if (shift.start != null && shift.end != null)
            '${shift.start}–${shift.end}',
        ].join(' · '),
        trailing: arrow,
        onTap: () => context.push('/more/schedule'),
      ),
  ];
}
