import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/areas/day_keys.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/availability/availability_providers.dart';
import '../../core/birthdays/birthdays.dart';
import '../../core/birthdays/birthdays_held.dart';
import '../../core/calendar/event_time.dart';
import '../../core/db/database.dart';
import '../../core/housekeeping/housekeeping.dart';
import '../../core/meals/meals.dart';
import '../../core/pantry/pantry.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/sync/sync_engine.dart' show dayNotesKey;
import '../../core/time/clock.dart';
import '../../core/today/countdowns.dart';
import '../../core/today/day_notes.dart';
import '../../core/today/wall_mode.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/row_group.dart';
import '../../core/widgets/sync_status.dart';
import '../../core/look/clock.dart';
import '../../core/notes/notes.dart';
import '../../l10n/app_localizations.dart';
import '../calendar/calendar_providers.dart';
import '../calendar/event_tile.dart';
import '../notes/notes_providers.dart';
import '../rewards/reward_words.dart';
import '../rewards/rewards_providers.dart';
import '../shopping/shopping_lists_screen.dart' show shoppingListsProvider;
import '../search/search_screen.dart';
import '../tasks/tasks_screen.dart';
import 'today_extras.dart';
import '../housekeeping/housekeeping_screen.dart';
import 'day_extras.dart';
import 'quick_create.dart';
import 'today_health.dart';
import 'today_overview.dart';
import '../meals/meals_providers.dart';
import '../meals/meals_screen.dart' show mealTodayDetail;
import '../pantry/pantry_providers.dart' show pantryTodayItemsProvider;
import 'availability_dialog.dart';
import 'family_day.dart';
import 'today_family.dart';
import 'today_links.dart';
import 'today_sheet.dart';
import 'wall_surface.dart';

/// Collections and shifts as the overview of the server named them last.
final dayNotesProvider = StreamProvider<DayNotes>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(dayNotesKey)))
      .watchSingleOrNull()
      .map((row) => row?.value)
      .distinct()
      .map(DayNotes.decode);
});

/// What a shift says about its times, as the schedule keeps them.
String? shiftTimes(AppLocalizations l, Shift shift) => shiftTimesText(
  l,
  start: shift.start,
  end: shift.end,
  crossesMidnight: shift.crossesMidnight,
);

/// The start page: what the day brings, from appointments, tasks,
/// collections, the own shift and the shopping lists. Everything on it is
/// worked out on the device, so it follows the clock and every change made
/// here, with or without a connection.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  var _onlyMine = false;

  @override
  Widget build(BuildContext context) {
    // The wall of this device stands in for the page, as on `/` of the web.
    if (ref.watch(wallModeProvider).value ?? false) return const WallSurface();
    final display = ref.watch(isDisplayProvider);
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final session = ref.watch(authProvider).value;
    final me = session?.account.user.id;
    final canWriteTasks = session?.canWrite('tasks') ?? false;
    final now = ref.watch(clockProvider);
    final today = dayOfClock(now);
    // The person's own points as the device holds them. They are no part
    // of the day: no section, and "mine" leaves them alone.
    final ownPoints = ref.watch(ownPointsProvider);

    final allTasks = ref.watch(allTasksProvider).value ?? const <TaskRow>[];
    final subtasks = groupBy(
      allTasks.where((t) => t.parentId != null),
      (TaskRow t) => t.parentId!,
    );
    final notes = ref.watch(dayNotesProvider).value ?? const DayNotes();
    final placed = ref.watch(placedEventsProvider);
    // The weather of today and the countdowns, as the server named them
    // last; the days counted here. "Mine" leaves them alone: they belong
    // to the household.
    final weather = weatherOn(ref.watch(todayWeatherProvider).value, today);
    final countdowns = countdownsOn(
      notes.countdowns,
      today,
      ref.watch(countdownGraceProvider).value ?? countdownGraceDefault,
    );
    final moreCountdowns = notes.countdownTotal - notes.countdowns.length;
    // The household's links, its next birthdays and its notes: as the
    // overview of the web app shows them, and "mine" leaves them alone.
    final links = notes.quickLinks;
    final todayDate =
        parseDayKey(today) ?? DateTime(now.year, now.month, now.day);
    final occasions =
        session != null &&
            session.canRead(birthdaysModule) &&
            !session.switchedOff(birthdaysSwitch)
        ? birthdayOccasions(
            (ref.watch(birthdaysHeldProvider) ?? BirthdaysHeld.empty).upcoming(
              todayDate,
            ),
            todayDate,
          )
        : const <BirthdayOccasion>[];
    final noteList = session?.canRead(notesArea) ?? false
        ? ref.watch(notesProvider) ?? const <Note>[]
        : const <Note>[];
    final formats =
        ref.watch(householdFormatsProvider).value ?? householdFormats;
    // The household helps who are here right now.
    final present = ref.watch(presentHousekeepersProvider);
    // What a paired display knows of both, which reads neither module.
    final onWall = display ? dayExtrasOf(ref, today) : const DayExtras();
    final meals = ref.watch(todayMealsProvider);
    final expiring = ref.watch(pantryTodayItemsProvider);
    // The own health: doses still open, cycle, fasting, nutrition.
    final healthTiles = [
      ...todayHealthTiles(context, ref, clock: now, onlyMine: _onlyMine),
      // Redemptions to confirm, the month of the budget, the others' shifts.
      ...todayOverviewTiles(context, ref, clock: now, onlyMine: _onlyMine),
    ];
    final mealNames = ref.watch(mealTypeNamesProvider).value ?? const {};
    final memberList = ref.watch(membersProvider).value ?? const <MemberRow>[];
    final members = {for (final m in memberList) m.id: m};
    // What each member has ahead today, as the tile "Familie" of the web
    // app: not in a household of one, not under "Mine", and bound to the
    // right to read contacts as there.
    final family =
        !_onlyMine &&
            memberList.length >= 2 &&
            (session?.canRead('contacts') ?? false)
        ? familyDay(
            members: memberList,
            events: placed,
            tasks: allTasks,
            today: today,
            now: now,
            me: me,
            myShifts: notes.shifts,
            availability: ref.watch(activeAvailabilityProvider),
            withEvents: session!.canRead('calendar'),
            withTasks: session.canRead('tasks'),
          )
        : null;
    final sheet = composeToday(
      today: today,
      events: placed,
      tasks: allTasks,
      openPerList: [
        for (final list in ref.watch(shoppingListsProvider).value ?? const [])
          list.open,
      ],
      notes: notes,
      onlyMine: _onlyMine,
      me: me,
      canReadCalendar: session?.canRead('calendar') ?? false,
      canReadTasks: session?.canRead('tasks') ?? false,
      canReadShopping: session?.canRead('shopping') ?? false,
    );
    // What lies beyond tomorrow; a wall display keeps to the day.
    final ahead = display
        ? const TodayAhead()
        : composeAhead(
            today: today,
            events: placed,
            tasks: allTasks,
            onlyMine: _onlyMine,
            me: me,
            canReadCalendar: session?.canRead('calendar') ?? false,
            canReadTasks: session?.canRead('tasks') ?? false,
          );

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l.today),
            Text(
              DateFormat.MMMMEEEEd(l.localeName).format(now),
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [..._barActions(display: display, ownPoints: ownPoints)],
      ),
      // A wall display makes nothing.
      floatingActionButton: display
          ? null
          : quickCreateButton(context, ref, session, today),
      body: Column(
        children: [
          // A wall display has no "me".
          ..._mineSwitch(display: display),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(syncProvider.notifier).syncNow(),
              child:
                  sheet.isEmpty &&
                      family == null &&
                      countdowns.isEmpty &&
                      links.isEmpty &&
                      occasions.isEmpty &&
                      noteList.isEmpty &&
                      present.isEmpty &&
                      onWall.expiring.isEmpty &&
                      onWall.helpers.isEmpty &&
                      meals.isEmpty &&
                      healthTiles.isEmpty &&
                      ahead.isEmpty &&
                      expiring.isEmpty
                  ? ScrollableFill(
                      child: Column(
                        children: [
                          if (weather != null)
                            WeatherCard(weather: weather, now: now),
                          Expanded(
                            child: EmptyState(
                              icon: Icons.wb_sunny_outlined,
                              title: l.todayEmptyTitle,
                              description: _onlyMine
                                  ? l.todayEmptyMine
                                  : l.todayEmptyBody,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      // Room for "New appointment" below the last entry.
                      padding: const EdgeInsets.only(bottom: 96),
                      children: [
                        if (weather != null)
                          WeatherCard(weather: weather, now: now),
                        if (links.isNotEmpty) QuickLinksRow(links: links),
                        ..._eventsTasksFamily(
                          sheet: sheet,
                          today: today,
                          now: now,
                          subtasks: subtasks,
                          members: members,
                          canWriteTasks: canWriteTasks,
                          family: family,
                          memberList: memberList,
                          me: me,
                        ),
                        ..._alsoToday(
                          sheet: sheet,
                          present: present,
                          onWall: onWall,
                          meals: meals,
                          healthTiles: healthTiles,
                          expiring: expiring,
                          mealNames: mealNames,
                        ),
                        ..._laterSections(
                          countdowns: countdowns,
                          allTasks: allTasks,
                          placed: placed,
                          moreCountdowns: moreCountdowns,
                          occasions: occasions,
                          todayDate: todayDate,
                          formats: formats,
                          sheet: sheet,
                          now: now,
                          ahead: ahead,
                          subtasks: subtasks,
                          members: members,
                          canWriteTasks: canWriteTasks,
                          today: today,
                          noteList: noteList,
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  /// Search, the wall, the own points and the state of the sync.
  List<Widget> _barActions({required bool display, required int? ownPoints}) {
    final l = context.l10n;
    return [
      if (!display) const SearchButton(),
      IconButton(
        key: const Key('wall enter'),
        tooltip: l.wallEnter,
        icon: const Icon(Icons.fullscreen),
        onPressed: () => enterWall(context, ref),
      ),
      if (ownPoints != null)
        ActionChip(
          avatar: const Icon(Icons.emoji_events_outlined, size: 18),
          label: Text(pointsText(l, ownPoints)),
          tooltip: l.moduleRewards,
          visualDensity: VisualDensity.compact,
          onPressed: () => context.push('/more/rewards'),
        ),
      const SyncStatusButton(),
      const SizedBox(width: 4),
    ];
  }

  /// All of the household or only what is mine.
  List<Widget> _mineSwitch({required bool display}) {
    final l = context.l10n;
    return [
      if (!display)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: false, label: Text(l.filterAll)),
                ButtonSegment(value: true, label: Text(l.filterMine)),
              ],
              selected: {_onlyMine},
              onSelectionChanged: (value) =>
                  setState(() => _onlyMine = value.first),
            ),
          ),
        ),
    ];
  }

  /// The events and tasks of the day and what each member has ahead.
  List<Widget> _eventsTasksFamily({
    required TodaySheet sheet,
    required String today,
    required DateTime now,
    required Map<int, List<TaskRow>> subtasks,
    required Map<int, MemberRow> members,
    required bool canWriteTasks,
    required FamilyDay? family,
    required List<MemberRow> memberList,
    required int? me,
  }) {
    final l = context.l10n;
    return [
      if (sheet.events.isNotEmpty) ...[
        SectionHeader(l.todayEvents),
        RowGroup(
          margin: pageSides,
          indent: eventTileIndent,
          children: [
            for (final event in sheet.events)
              EventTile(event: event, day: today, now: now),
          ],
        ),
      ],
      if (sheet.tasks.isNotEmpty) ...[
        SectionHeader(l.navTasks),
        RowGroup(
          margin: pageSides,
          indent: taskTileIndent,
          children: [
            for (final task in sheet.tasks)
              TaskTile(
                task: task,
                subtasks: subtasks[task.id] ?? const [],
                members: members,
                canWrite: canWriteTasks,
                today: today,
              ),
          ],
        ),
      ],
      if (family != null)
        TodayFamilySection(
          family: family,
          today: today,
          everyone: memberList.length,
          me: me,
          onSetAvailability: ref.watch(canSetAvailabilityProvider)
              ? () => showAvailabilityDialog(context)
              : null,
        ),
    ];
  }

  /// What else the day holds: its notes, meals, the pantry, who is here, and the tiles of health and overview.
  List<Widget> _alsoToday({
    required TodaySheet sheet,
    required List<Housekeeper> present,
    required DayExtras onWall,
    required List<Meal> meals,
    required List<Widget> healthTiles,
    required List<PantryItem> expiring,
    required Map<String, String> mealNames,
  }) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return [
      if (sheet.hasNotes ||
          present.isNotEmpty ||
          onWall.expiring.isNotEmpty ||
          onWall.helpers.isNotEmpty ||
          meals.isNotEmpty ||
          healthTiles.isNotEmpty ||
          expiring.isNotEmpty) ...[
        SectionHeader(l.todayNotes),
        RowGroup(
          margin: pageSides,
          indent: RowGroup.iconIndent,
          children: [
            ...healthTiles,
            for (final meal in meals)
              TodayHintTile(
                key: ValueKey('today meal ${meal.id}'),
                icon: Icons.restaurant_outlined,
                color: scheme.primary,
                title: meal.title,
                detail: mealTodayDetail(l, mealNames, meal),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/meals'),
              ),
            if (expiring.isNotEmpty)
              TodayHintTile(
                key: const ValueKey('today pantry'),
                icon: Icons.kitchen_outlined,
                color: scheme.tertiary,
                title: expiring.map((i) => i.name).join(', '),
                detail: l.pantryExpiresToday,
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/pantry'),
              ),
            if (onWall.expiring.isNotEmpty)
              TodayHintTile(
                key: const ValueKey('today pantry'),
                icon: Icons.kitchen_outlined,
                color: scheme.tertiary,
                title: expiringTitle(l, onWall),
                detail: l.pantryExpiresToday,
              ),
            for (final help in onWall.helpers)
              TodayHintTile(
                key: const ValueKey('today help'),
                icon: Icons.cleaning_services_outlined,
                color: scheme.primary,
                title: help.name ?? l.housekeepingPresent,
                detail: help.since == null
                    ? l.housekeepingPresent
                    : l.housekeepingPresentSince(
                        housekeepingClock(ref, l, help.since!),
                      ),
              ),
            for (final worker in present)
              TodayHintTile(
                icon: Icons.cleaning_services_outlined,
                color: parseHexColor(
                  worker.color ?? '',
                  fallback: scheme.primary,
                ),
                title: worker.name,
                detail: l.housekeepingPresentSince(
                  housekeepingClock(ref, l, worker.current!.checkIn),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/housekeeping'),
              ),
            for (final pickup in sheet.pickupsToday)
              _PickupTile(pickup: pickup, detail: l.todayPickupToday),
            for (final pickup in sheet.pickupsTomorrow)
              _PickupTile(pickup: pickup, detail: l.todayPickupTomorrow),
            for (final shift in sheet.shifts)
              TodayHintTile(
                icon: Icons.work_history_outlined,
                color: parseHexColor(
                  shift.color ?? '',
                  fallback: scheme.primary,
                ),
                title: shift.name,
                detail: [l.todayShift, ?shiftTimes(l, shift)].join(' · '),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/schedule'),
              ),
            if (sheet.shopping case final open?)
              TodayHintTile(
                icon: Icons.shopping_basket_outlined,
                color: scheme.primary,
                title: l.todayShoppingOpen(open.items),
                detail: l.todayShoppingLists(open.lists),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go('/shopping'),
              ),
          ],
        ),
      ],
    ];
  }

  /// What lies beyond the day: countdowns, birthdays, tomorrow, what is ahead, and the notes.
  List<Widget> _laterSections({
    required List<({Countdown countdown, int days})> countdowns,
    required List<TaskRow> allTasks,
    required List<PlacedEvent> placed,
    required int moreCountdowns,
    required List<BirthdayOccasion> occasions,
    required DateTime todayDate,
    required HouseholdFormats formats,
    required TodaySheet sheet,
    required DateTime now,
    required TodayAhead ahead,
    required Map<int, List<TaskRow>> subtasks,
    required Map<int, MemberRow> members,
    required bool canWriteTasks,
    required String today,
    required List<Note> noteList,
  }) {
    final l = context.l10n;
    return [
      if (countdowns.isNotEmpty) ...[
        SectionHeader(l.todayCountdowns),
        RowGroup(
          margin: pageSides,
          indent: RowGroup.iconIndent,
          children: [
            for (final entry in countdowns)
              CountdownTile(
                countdown: entry.countdown,
                days: entry.days,
                onTap: () => openCountdown(
                  context,
                  countdown: entry.countdown,
                  tasks: allTasks,
                  events: placed,
                ),
              ),
          ],
        ),
        if (moreCountdowns > 0)
          _More(text: l.todayCountdownMore(moreCountdowns)),
      ],
      if (occasions.isNotEmpty) ...[
        SectionHeader(l.moduleBirthdays),
        RowGroup(
          margin: pageSides,
          indent: RowGroup.avatarIndent,
          children: [
            for (final occasion in occasions.take(todayListRows))
              BirthdayOccasionTile(
                occasion: occasion,
                when: occasionWhen(l, occasion, todayDate, formats),
                today: todayDate,
              ),
          ],
        ),
        if (occasions.length > todayListRows)
          _More(text: l.todayCountdownMore(occasions.length - todayListRows)),
      ],
      if (sheet.tomorrowEvents.isNotEmpty) ...[
        SectionHeader(l.tomorrow),
        RowGroup(
          margin: pageSides,
          indent: eventTileIndent,
          children: [
            for (final event in sheet.tomorrowEvents)
              EventTile(event: event, day: sheet.tomorrow, now: now),
          ],
        ),
      ],
      if (ahead.events.isNotEmpty) ...[
        SectionHeader(l.todayAhead),
        for (final day in {for (final entry in ahead.events) entry.day}) ...[
          // The day once, over its appointments.
          _More(text: formatDay(context, day)),
          RowGroup(
            margin: pageSides,
            indent: eventTileIndent,
            children: [
              for (final entry in ahead.events)
                if (entry.day == day)
                  EventTile(
                    key: ValueKey(
                      'today ahead ${entry.event.event.eventId} '
                      '${entry.event.event.occurrence} '
                      '${entry.day}',
                    ),
                    event: entry.event,
                    day: entry.day,
                    now: now,
                  ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ],
      if (ahead.tasks.isNotEmpty || ahead.undated > 0) ...[
        SectionHeader(l.todayLaterTasks),
        if (ahead.tasks.isNotEmpty)
          RowGroup(
            margin: pageSides,
            indent: taskTileIndent,
            children: [
              for (final task in ahead.tasks)
                TaskTile(
                  task: task,
                  subtasks: subtasks[task.id] ?? const [],
                  members: members,
                  canWrite: canWriteTasks,
                  today: today,
                ),
            ],
          ),
        if (ahead.moreTasks > 0 || ahead.undated > 0)
          _More(
            key: const ValueKey('today later more'),
            text: [
              if (ahead.moreTasks > 0) l.todayLaterMore(ahead.moreTasks),
              if (ahead.undated > 0) l.todayUndatedTasks(ahead.undated),
            ].join(' · '),
          ),
      ],
      if (noteList.isNotEmpty) ...[
        SectionHeader(l.moduleNotes),
        RowGroup(
          margin: pageSides,
          indent: RowGroup.iconIndent,
          children: [
            for (final note in noteList.take(todayListRows))
              TodayNoteTile(note: note),
          ],
        ),
        if (noteList.length > todayListRows)
          _More(text: l.todayCountdownMore(noteList.length - todayListRows)),
      ],
    ];
  }
}

/// "+N weitere" below a section.
class _More extends StatelessWidget {
  const _More({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// A collection of the waste module. A tap opens the area of the app.
class _PickupTile extends StatelessWidget {
  const _PickupTile({required this.pickup, required this.detail});

  final WastePickup pickup;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TodayHintTile(
      // The web app names an icon of its own set; one sign for all kinds,
      // in the colour of the kind, tells them apart here.
      icon: Icons.delete_outline,
      color: parseHexColor(pickup.color ?? '', fallback: scheme.primary),
      title: pickup.name,
      detail: detail,
      trailing: Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
      onTap: () => context.push('/more/waste'),
    );
  }
}

/// One row under "Notes" of "Today": a sign, a title and a line under it.
class TodayHintTile extends StatelessWidget {
  const TodayHintTile({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.detail,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String detail;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 16, right: 16),
      leading: Icon(icon, color: color),
      title: Text(title),
      subtitle: Text(
        detail,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: trailing,
      onTap: onTap,
    );
  }
}
