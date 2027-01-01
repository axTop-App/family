// "Personen vergleichen": chosen members side by side in the time grid of
// the calendar, by week or by day, as the tab "Übersicht" of the web
// app's schedule. Worked out from what the device holds, so it works
// without a connection too.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/areas/day_keys.dart' hide dayKey;
import '../../core/auth/auth_controller.dart';
import '../../core/calendar/holidays.dart';
import '../../core/calendar/time_grid.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/schedule/schedule_compare.dart';
import '../../core/schedule/schedule_days.dart';
import '../../core/schedule/schedule_held.dart';
import '../../core/time/clock.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../calendar/calendar_time_grid.dart' show CalendarTimeGrid;
import '../tasks/tasks_screen.dart' show initialsOf;
import 'schedule_screen.dart';

class ScheduleCompareScreen extends ConsumerStatefulWidget {
  const ScheduleCompareScreen({super.key});

  @override
  ConsumerState<ScheduleCompareScreen> createState() =>
      _ScheduleCompareScreenState();
}

class _ScheduleCompareScreenState extends ConsumerState<ScheduleCompareScreen> {
  CompareChoice _choice = const CompareChoice();

  /// A day of the view; today until somebody pages.
  String? _anchor;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final stored = await ref
        .read(databaseProvider)
        .readMeta(scheduleCompareKey);
    if (!mounted || stored == null) return;
    setState(() => _choice = CompareChoice.decode(stored));
  }

  void _keep(CompareChoice choice) {
    setState(() => _choice = choice);
    ref.read(databaseProvider).writeMeta(scheduleCompareKey, choice.encode());
  }

  int get _firstWeekday {
    final index = MaterialLocalizations.of(context).firstDayOfWeekIndex;
    return index == 0 ? DateTime.sunday : index;
  }

  Future<void> _choosePeople(List<ScheduleMember> members, int? me) =>
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (context) => StatefulBuilder(
          builder: (context, update) {
            final l = context.l10n;
            final lanes = _choice.lanes(members, me);
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.scheduleComparePeople,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final member in members)
                          FilterChip(
                            key: ValueKey('compare person ${member.id}'),
                            avatar: _Face(member: member, radius: 12),
                            label: Text(member.name),
                            selected: lanes.contains(member.id),
                            showCheckmark: false,
                            onSelected: (_) {
                              _keep(_choice.toggle(member.id, lanes));
                              update(() {});
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );

  Future<void> _openEntry(
    CompareEntry block,
    ScheduleMember? person,
    DateTime today,
  ) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      final l = context.l10n;
      final entry = block.entry;
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text(
                l.scheduleEntryDetailTitle,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            SectionHeader(shiftDayTitle(l, entry.day, today)),
            ShiftLine(
              entry: entry,
              title: person?.name ?? '',
              detail: [
                shiftDayName(entry) ?? l.scheduleFreeDay,
                ?shiftDayTimes(l, entry),
              ].join(' · '),
            ),
            const SizedBox(height: 16),
          ],
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final locale = l.localeName;
    final held = ref.watch(scheduleHeldProvider);
    final me = ref.watch(authProvider).value?.account.user.id;
    final now = ref.watch(clockProvider);
    final todayDate = householdToday(
      ref.watch(householdZoneProvider).value,
      now,
    );
    final today = dayKey(todayDate);
    final members = held?.members ?? const <ScheduleMember>[];
    final people = {for (final m in members) m.id: m};
    final lanes = _choice.lanes(members, me);
    final byDay = _choice.byDay;
    final span = byDay
        ? 1
        : MediaQuery.sizeOf(context).width >= 600
        ? 7
        : 3;
    final anchor = _anchor ?? today;
    final days = gridDays(
      span == 7 ? weekStartOf(anchor, _firstWeekday) : anchor,
      span,
    );
    // Only within what the device holds.
    final window = scheduleWindow(now);
    final canBack = shiftDay(days.first, -1).compareTo(window.from) >= 0;
    final canOn = shiftDay(days.last, 1).compareTo(window.to) <= 0;
    final label = span == 1
        ? DateFormat.MMMEd(locale).format(DateTime.parse(days.first))
        : l.scheduleCompareRange(
            DateFormat.MMMd(locale).format(DateTime.parse(days.first)),
            DateFormat.MMMd(locale).format(DateTime.parse(days.last)),
          );
    final entries = held?.days ?? const <ShiftDay>[];

    final Widget body;
    if (held == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (entries.isEmpty) {
      body = EmptyState(
        icon: Icons.work_history_outlined,
        title: l.scheduleEmptyTitle,
        description: l.scheduleEmptyBody,
      );
    } else if (lanes.isEmpty) {
      body = EmptyState(
        icon: Icons.group_outlined,
        title: l.scheduleCompareEmptyTitle,
        description: l.scheduleCompareEmptyBody,
      );
    } else {
      body = _CompareGrid(
        // A new span opens on its own hours, as a page of the calendar.
        key: ValueKey('compare grid ${days.first} $span'),
        days: compareLanes(entries, days, lanes),
        people: people,
        holidays: held.holidays,
        today: today,
        now: now,
        onOpen: (block) =>
            _openEntry(block, people[block.entry.userId], todayDate),
        onOpenDay: span == 1
            ? null
            : (day) {
                _anchor = day;
                _keep(_choice.withDay(true));
              },
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l.scheduleComparePeople),
        actions: [
          IconButton(
            key: const ValueKey('compare people'),
            tooltip: lanes.isEmpty
                ? l.scheduleComparePeople
                : l.scheduleComparePeopleCount(lanes.length),
            onPressed: members.isEmpty
                ? null
                : () => _choosePeople(members, me),
            // The number is in the name already.
            icon: ExcludeSemantics(
              child: Badge(
                isLabelVisible: lanes.isNotEmpty,
                label: Text('${lanes.length}'),
                child: const Icon(Icons.group_outlined),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
            child: Row(
              children: [
                IconButton(
                  key: const ValueKey('compare prev'),
                  tooltip: byDay ? l.calendarPrevDay : l.calendarPrevWeek,
                  onPressed: canBack
                      ? () => setState(
                          () => _anchor = shiftDay(days.first, -span),
                        )
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      label,
                      key: const ValueKey('compare period'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('compare next'),
                  tooltip: byDay ? l.calendarNextDay : l.calendarNextWeek,
                  onPressed: canOn
                      ? () =>
                            setState(() => _anchor = shiftDay(days.first, span))
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
                if (!days.contains(today))
                  TextButton(
                    key: const ValueKey('compare today'),
                    onPressed: () => setState(() => _anchor = null),
                    child: Text(l.today),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: false, label: Text(l.calendarViewWeek)),
                ButtonSegment(value: true, label: Text(l.calendarViewDay)),
              ],
              selected: {byDay},
              onSelectionChanged: (chosen) =>
                  _keep(_choice.withDay(chosen.first)),
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

/// The initials of a member in their colour.
class _Face extends StatelessWidget {
  const _Face({required this.member, required this.radius});

  final ScheduleMember member;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: radius,
      backgroundColor: parseHexColor(
        member.color ?? '',
        fallback: scheme.outline,
      ),
      child: Text(
        initialsOf(member.name),
        style: TextStyle(
          fontSize: radius * 0.8,
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// The days with a lane for each person: day heads, a row for what has
/// no times and the holidays, then the hours.
class _CompareGrid extends StatefulWidget {
  const _CompareGrid({
    super.key,
    required this.days,
    required this.people,
    required this.holidays,
    required this.today,
    required this.now,
    required this.onOpen,
    this.onOpenDay,
  });

  final List<CompareDay> days;
  final Map<int, ScheduleMember> people;
  final List<Holiday> holidays;
  final String today;
  final DateTime now;
  final ValueChanged<CompareEntry> onOpen;

  /// Opens a day; `null` where only one is shown.
  final ValueChanged<String>? onOpenDay;

  @override
  State<_CompareGrid> createState() => _CompareGridState();
}

class _CompareGridState extends State<_CompareGrid> {
  late final ScrollController _hours;

  @override
  void initState() {
    super.initState();
    final starts = [
      for (final day in widget.days)
        for (final lane in day.lanes)
          for (final block in lane.entries)
            if (block.timed && !block.continuation) compareSlot(block).start,
    ];
    final hour = gridStartHour(
      starts,
      nowHour: widget.days.any((d) => d.day == widget.today)
          ? widget.now.hour
          : null,
    );
    _hours = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_hours.hasClients) return;
      final target = hour == 0 ? 0.0 : hour * CalendarTimeGrid.hourHeight - 12;
      final end = _hours.position.maxScrollExtent;
      _hours.jumpTo(target < end ? target : end);
    });
  }

  @override
  void dispose() {
    _hours.dispose();
    super.dispose();
  }

  String _who(int userId) => widget.people[userId]?.name ?? '';

  Color _tone(BuildContext context, ShiftDay entry) {
    final scheme = Theme.of(context).colorScheme;
    return entry.isFree
        ? scheme.onSurfaceVariant
        : parseHexColor(entry.color ?? '', fallback: scheme.primary);
  }

  /// What a block says under its name: its time, or how long the night
  /// goes on; then its note.
  String _timeLine(AppLocalizations l, CompareEntry block) {
    final entry = block.entry;
    final time = block.continuation
        ? l.scheduleContinuesUntil(clockOfText(entry.end!, l.localeName))
        : shiftDayTimes(l, entry);
    return [?time, ?entry.note].join(' · ');
  }

  String _name(AppLocalizations l, ShiftDay entry) =>
      entry.isFree ? l.scheduleFreeDay : entry.name!;

  /// What a narrow lane has room for: the short code, "Frei".
  String _short(AppLocalizations l, ShiftDay entry) =>
      entry.isFree ? l.scheduleFree : entry.shortCode ?? entry.name!;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final laneCount = widget.days.first.lanes.length;
    final clock = ClockFormat(l.localeName);
    const hour = CalendarTimeGrid.hourHeight;
    const gutter = CalendarTimeGrid.gutter;

    final anyWholeDay =
        laneCount > 1 ||
        widget.days.any(
          (d) =>
              holidaysOn(widget.holidays, parseDayKey(d.day)!).isNotEmpty ||
              d.lanes.any((lane) => lane.entries.any((b) => !b.timed)),
        );

    return Column(
      children: [
        Row(
          children: [
            const SizedBox(width: gutter),
            for (final day in widget.days) _head(day.day),
          ],
        ),
        if (anyWholeDay)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(width: gutter),
                for (final day in widget.days) _wholeDays(day),
              ],
            ),
          ),
        const Divider(height: 1),
        Expanded(
          child: SingleChildScrollView(
            key: const ValueKey('compare hours'),
            controller: _hours,
            padding: const EdgeInsets.only(bottom: 24),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width =
                    (constraints.maxWidth - gutter) / widget.days.length;
                return SizedBox(
                  height: 24 * hour,
                  child: Stack(
                    children: [
                      for (var h = 0; h < 24; h++) ...[
                        Positioned(
                          top: h * hour,
                          left: gutter,
                          right: 0,
                          child: Divider(
                            height: 1,
                            color: scheme.outlineVariant.withValues(alpha: 0.6),
                          ),
                        ),
                        if (h > 0)
                          Positioned(
                            top: h * hour - 8,
                            left: 0,
                            width: gutter - 6,
                            child: Text(
                              clock.format(DateTime(2000, 1, 1, h)),
                              textAlign: TextAlign.end,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                      for (var i = 0; i < widget.days.length; i++)
                        Positioned(
                          top: 0,
                          left: gutter + i * width,
                          child: _column(widget.days[i], width),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _column(CompareDay day, double width) {
    final laneCount = widget.days.first.lanes.length;
    final hour = CalendarTimeGrid.hourHeight;
    final l = context.l10n;
    final several = widget.days.length > 1;
    final scheme = Theme.of(context).colorScheme;
    final laneWidth = width / laneCount;
    final blocks = <Widget>[];
    for (final (j, lane) in day.lanes.indexed) {
      final timed = [
        for (final (i, block) in lane.entries.indexed)
          if (block.timed) (i, block),
      ];
      final slots = [for (final (_, block) in timed) compareSlot(block)];
      // Two shifts of one person at once stand side by side.
      final within = gridLanes(slots);
      for (var k = 0; k < timed.length; k++) {
        final (i, block) = timed[k];
        final part = laneWidth / within[k].lanes;
        blocks.add(
          Positioned(
            top: slots[k].start / 60 * hour,
            height: (slots[k].end - slots[k].start) / 60 * hour - 1,
            left: j * laneWidth + part * within[k].lane + 1,
            width: part - 2,
            child: _ShiftBlock(
              key: ValueKey('compare entry ${lane.userId} ${day.day} $i'),
              title: _name(l, block.entry),
              short: _short(l, block.entry),
              time: _timeLine(l, block),
              who: _who(lane.userId),
              color: _tone(context, block.entry),
              onTap: () => widget.onOpen(block),
            ),
          ),
        );
      }
    }
    return SizedBox(
      width: width,
      height: 24 * hour,
      child: Stack(
        children: [
          // Where a day begins, between the lanes of two days.
          if (several)
            Positioned(
              top: 0,
              bottom: 0,
              left: 0,
              child: Container(
                width: 1,
                color: scheme.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
          ...blocks,
          if (day.day == widget.today)
            Positioned(
              top: (widget.now.hour * 60 + widget.now.minute) / 60 * hour - 1,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Container(
                  key: const ValueKey('compare now'),
                  height: 2,
                  color: scheme.error,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _wholeDays(CompareDay day) {
    final scheme = Theme.of(context).colorScheme;
    final l = context.l10n;
    final laneCount = widget.days.first.lanes.length;
    final muted = scheme.onSurfaceVariant;
    final holidays = holidaysOn(widget.holidays, parseDayKey(day.day)!);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final h in holidays)
              _chip(
                h.title,
                parseHexColor(h.color ?? '', fallback: muted),
                semantics: h.school
                    ? l.scheduleHolidaySchool(h.spoken)
                    : l.scheduleHolidayPublic(h.spoken),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final lane in day.lanes)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: LayoutBuilder(
                        builder: (context, constraints) => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (laneCount > 1) _laneHead(lane.userId),
                            for (final (i, block) in lane.entries.indexed)
                              if (!block.timed)
                                _chip(
                                  constraints.maxWidth < 56
                                      ? _short(l, block.entry)
                                      : _name(l, block.entry),
                                  _tone(context, block.entry),
                                  key: ValueKey(
                                    'compare entry ${lane.userId} '
                                    '${day.day} $i',
                                  ),
                                  semantics: [
                                    _name(l, block.entry),
                                    _who(lane.userId),
                                    ?block.entry.note,
                                  ].join(', '),
                                  onTap: () => widget.onOpen(block),
                                ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _laneHead(int userId) {
    final theme = Theme.of(context);
    final member = widget.people[userId];
    if (member == null) return const SizedBox(height: 22);
    return Semantics(
      label: member.name,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            mainAxisAlignment: constraints.maxWidth < 56
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              _Face(member: member, radius: 10),
              if (constraints.maxWidth >= 56) ...[
                const SizedBox(width: 3),
                Expanded(
                  child: Text(
                    member.name.split(' ').first,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(
    String text,
    Color color, {
    Key? key,
    String? semantics,
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    final body = Container(
      margin: const EdgeInsets.only(bottom: 2),
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        border: Border(left: BorderSide(color: color, width: 3)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall,
      ),
    );
    return Semantics(
      button: onTap != null,
      label: semantics ?? text,
      excludeSemantics: true,
      child: onTap == null
          ? body
          : InkWell(key: key, onTap: onTap, child: body),
    );
  }

  Widget _head(String day) {
    final weekday = DateFormat.E(context.l10n.localeName);
    final theme = Theme.of(context);
    final scheme = Theme.of(context).colorScheme;
    final l = context.l10n;
    final date = DateTime.parse(day);
    final isToday = day == widget.today;
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          Text(
            weekday.format(date).replaceAll('.', ''),
            style: theme.textTheme.labelSmall?.copyWith(
              color: isToday ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: isToday
                ? BoxDecoration(color: scheme.primary, shape: BoxShape.circle)
                : null,
            child: Text(
              '${date.day}',
              style: theme.textTheme.titleMedium?.copyWith(
                color: isToday ? scheme.onPrimary : null,
                fontWeight: isToday ? FontWeight.w600 : null,
              ),
            ),
          ),
        ],
      ),
    );
    final named = DateFormat.MMMMEEEEd(l.localeName).format(date);
    final open = widget.onOpenDay;
    return Expanded(
      child: open == null
          ? Semantics(label: named, excludeSemantics: true, child: content)
          : Semantics(
              button: true,
              label: l.calendarMonthOpenDay(named),
              excludeSemantics: true,
              child: InkWell(
                key: ValueKey('compare day $day'),
                onTap: () => open(day),
                child: content,
              ),
            ),
    );
  }
}

/// One shift in the hours: its name and time, only its short code where
/// the lane is narrow.
class _ShiftBlock extends StatelessWidget {
  const _ShiftBlock({
    super.key,
    required this.title,
    required this.short,
    required this.time,
    required this.who,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String short;
  final String time;
  final String who;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: [title, who, time].where((s) => s.isNotEmpty).join(', '),
      excludeSemantics: true,
      child: Material(
        color: color.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(6),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: color, width: 3)),
            ),
            padding: const EdgeInsets.fromLTRB(3, 2, 2, 2),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 56;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      narrow ? short : title,
                      maxLines: 1,
                      overflow: narrow
                          ? TextOverflow.clip
                          : TextOverflow.ellipsis,
                      softWrap: false,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (!narrow && constraints.maxHeight > 30)
                      Text(
                        time,
                        maxLines: constraints.maxHeight > 60 ? 3 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall,
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
