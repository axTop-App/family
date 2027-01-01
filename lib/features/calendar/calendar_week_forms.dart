import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/calendar/event_icons.dart';
import '../../core/calendar/event_time.dart';
import '../../core/calendar/time_grid.dart';
import '../../core/db/database.dart';
import '../../core/icons/lucide.dart';
import '../../core/look/clock.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../schedule/schedule_screen.dart' show shiftDayTimes;
import '../tasks/tasks_repository.dart' show decodeIds;
import '../tasks/tasks_screen.dart' show MemberAvatar, priorityLabel;
import 'calendar_person_filter.dart';
import 'calendar_time_grid.dart';
import 'event_look.dart';
import 'event_tile.dart' show eventTone;

/// What the entries of the week open.
class WeekActions {
  const WeekActions({
    required this.onOpenDay,
    required this.onOpenEvent,
    required this.onOpenTask,
    required this.onOpenShift,
    required this.onOpenPickup,
    this.onAdd,
  });

  final ValueChanged<String> onOpenDay;
  final ValueChanged<PlacedEvent> onOpenEvent;
  final ValueChanged<TaskRow> onOpenTask;
  final VoidCallback onOpenShift;
  final VoidCallback onOpenPickup;

  /// Opens the form for a new appointment on a day, for these people;
  /// `null` where the account may not write the calendar.
  final void Function(String day, List<int>? people)? onAdd;
}

/// One entry of a day in the week by blocks or by person: one line, with
/// the minute it is sorted by.
class WeekLine {
  const WeekLine({
    required this.id,
    required this.title,
    required this.color,
    required this.semantics,
    this.minute = -1,
    this.end = -1,
    this.time = '',
    this.people = const {},
    this.household = false,
    this.icon,
    this.glyph,
    this.band = false,
    this.faded = false,
    this.cancelled = false,
    this.onTap,
  });

  /// Names the entry within its day.
  final String id;
  final String title;
  final Color color;
  final String semantics;

  /// The minute of the day it begins and ends at; -1 for what has no time
  /// of its own and stands above the timed entries.
  final int minute;
  final int end;

  /// The time before the title, short.
  final String time;

  /// Whose it is; nobody's belongs to the whole family.
  final Set<int> people;

  /// Whether it belongs to the household and not to a person: a holiday, a
  /// yearly day, a collection.
  final bool household;
  final IconData? icon;
  final String? glyph;
  final bool band;
  final bool faded;
  final bool cancelled;
  final VoidCallback? onTap;
}

/// The entries of [day]: what has no time first, then by the clock.
List<WeekLine> weekLines(
  BuildContext context,
  GridDay day, {
  required DateTime now,
  required WeekActions actions,
}) {
  final l = context.l10n;
  final muted = Theme.of(context).colorScheme.onSurfaceVariant;
  final clock = ClockFormat(l.localeName);
  final lines = <WeekLine>[
    for (final h in day.holidays)
      WeekLine(
        id: 'holiday ${h.title}',
        title: h.title,
        color: parseHexColor(h.color ?? '', fallback: muted),
        semantics: h.school
            ? l.scheduleHolidaySchool(h.spoken)
            : l.scheduleHolidayPublic(h.spoken),
        household: true,
      ),
    for (final e in day.events)
      _eventLine(context, l, clock, e, day, now, actions),
    for (final p in day.layers.pickups)
      WeekLine(
        id: 'pickup ${p.typeId}',
        title: p.name,
        color: parseHexColor(p.color ?? '', fallback: muted),
        semantics: l.calendarLayerEntry(l.calendarLayerWaste, p.name),
        household: true,
        icon: Icons.delete_outline,
        onTap: actions.onOpenPickup,
      ),
    for (final (i, s) in day.layers.shifts.indexed)
      () {
        final slot = shiftBand(s.shift.start, s.shift.end);
        return WeekLine(
          id: 'shift ${s.shift.userId} $i',
          title: s.label,
          color: parseHexColor(s.shift.color ?? '', fallback: muted),
          semantics: [
            l.calendarLayerEntry(l.calendarLayerSchedule, s.label),
            ?shiftDayTimes(l, s.shift),
          ].join(', '),
          minute: slot?.start ?? -1,
          end: slot?.end ?? -1,
          people: {s.shift.userId},
          icon: Icons.work_history_outlined,
          onTap: actions.onOpenShift,
        );
      }(),
    for (final task in day.layers.tasks)
      () {
        final time = switch (task.dueTime) {
          final due? => clockOfText(due, l.localeName),
          null => null,
        };
        final minute = _minuteOf(task.dueTime);
        return WeekLine(
          id: 'task ${task.id}',
          title: task.title,
          color: muted,
          semantics: [
            l.calendarTaskEntry(task.title),
            if (task.priority != 'none')
              l.calendarLayerEntry(
                l.taskPriorityLabel,
                priorityLabel(l, task.priority),
              ),
            ?time,
          ].join(', '),
          minute: minute,
          end: minute,
          time: time ?? '',
          people: decodeIds(task.assigneeIds).toSet(),
          icon: Icons.radio_button_unchecked,
          onTap: () => actions.onOpenTask(task),
        );
      }(),
  ];
  // Those at the same time keep the order they came in.
  final order = List.generate(lines.length, (i) => i)
    ..sort((a, b) {
      final byStart = lines[a].minute.compareTo(lines[b].minute);
      if (byStart != 0) return byStart;
      final byEnd = lines[a].end.compareTo(lines[b].end);
      return byEnd != 0 ? byEnd : a.compareTo(b);
    });
  return [for (final i in order) lines[i]];
}

int _minuteOf(String? time) {
  final parts = (time ?? '').split(':');
  if (parts.length < 2) return -1;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  return hour == null || minute == null ? -1 : hour * 60 + minute;
}

WeekLine _eventLine(
  BuildContext context,
  AppLocalizations l,
  ClockFormat clock,
  PlacedEvent e,
  GridDay day,
  DateTime now,
  WeekActions actions,
) {
  final event = e.event;
  final on = timeOnDay(e.span, day.day);
  final whole = on is WholeDay;
  final slot = whole ? null : gridSlot(e.span, day.day);
  final title = eventTitle(l, event, day.day);
  final cancelled = isCancelled(event);
  return WeekLine(
    id: 'event ${event.eventId} ${event.occurrence}',
    title: title,
    color: eventTone(context, event),
    semantics: [
      title,
      if (cancelled) l.eventCancelled,
      timeOnDayLabel(l, on),
    ].join(', '),
    minute: slot?.start ?? -1,
    end: slot?.end ?? -1,
    time: whole ? '' : shortTime(clock, on),
    people: {for (final person in assigneesOf(event)) person.id},
    household: isYearlyDay(event),
    glyph: ownEventIcon(event.icon),
    band: event.isMarker,
    faded: cancelled || isOver(e.span, now),
    cancelled: cancelled,
    onTap: () => actions.onOpenEvent(e),
  );
}

/// How high one entry is, with the gap under it: it grows with the size of
/// the device's text, so that the views know how many fit.
double weekLineHeight(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16).ceilToDouble() + 6;

class _LineChip extends StatelessWidget {
  const _LineChip({super.key, required this.line});

  final WeekLine line;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = line.faded
        ? theme.colorScheme.onSurfaceVariant
        : theme.colorScheme.onSurface;
    final color = line.color.withValues(alpha: line.faded ? 0.5 : 1);
    return Semantics(
      button: line.onTap != null,
      label: line.semantics,
      excludeSemantics: true,
      child: SizedBox(
        height: weekLineHeight(context),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: InkWell(
            onTap: line.onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: AlignmentDirectional.centerStart,
              decoration: line.band
                  ? BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: color, width: 3),
                      ),
                    )
                  : BoxDecoration(
                      color: line.color.withValues(
                        alpha: line.faded ? 0.1 : 0.18,
                      ),
                      border: Border(left: BorderSide(color: color, width: 3)),
                      borderRadius: BorderRadius.circular(4),
                    ),
              child: Row(
                children: [
                  if (line.icon case final icon?)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 2),
                      child: Icon(icon, size: 11, color: color),
                    ),
                  if (line.glyph case final glyph?)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 2),
                      child: LucideIcon(
                        glyph,
                        size: 11,
                        color: ink,
                        extra: true,
                      ),
                    ),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          if (line.time.isNotEmpty)
                            TextSpan(
                              text: '${line.time} ',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          TextSpan(text: line.title),
                        ],
                      ),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: ink,
                        decoration: line.cancelled
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "+3 weitere" under the entries that fit, which opens the day.
class _MoreLine extends StatelessWidget {
  const _MoreLine({
    super.key,
    required this.count,
    required this.semantics,
    required this.onTap,
  });

  final int count;
  final String semantics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = context.l10n.calendarMoreEvents(count);
    return Semantics(
      button: true,
      label: '$text, $semantics',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: weekLineHeight(context),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The number of a day, on a filled circle for today.
class _DayNumber extends StatelessWidget {
  const _DayNumber({required this.day, required this.today});

  final DateTime day;
  final bool today;
  static const size = 26.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: today
          ? BoxDecoration(color: scheme.primary, shape: BoxShape.circle)
          : null,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '${day.day}',
          style: theme.textTheme.titleSmall?.copyWith(
            color: today ? scheme.onPrimary : null,
            fontWeight: today ? FontWeight.w700 : null,
          ),
        ),
      ),
    );
  }
}

String _weekday(AppLocalizations l, DateTime day) =>
    DateFormat.E(l.localeName).format(day).replaceAll('.', '');

String _longDay(AppLocalizations l, DateTime day) =>
    DateFormat.MMMMEEEEd(l.localeName).format(day);

/// The week as seven blocks, one for each day and without hours: what
/// stands on the day, one line each, as far as the block has room.
class CalendarWeekBlocks extends StatelessWidget {
  const CalendarWeekBlocks({
    super.key,
    required this.days,
    required this.today,
    required this.now,
    required this.actions,
  });

  final List<GridDay> days;
  final String today;
  final DateTime now;
  final WeekActions actions;

  static const _gap = 4.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 640;
      final columns = wide ? 4 : 2;
      final rows = wide ? 2 : 4;
      // On a very low screen the blocks keep a height that shows
      // something, and the week scrolls.
      final floor = 48 + 3 * weekLineHeight(context);
      final height = math.max(
        constraints.maxHeight - _gap,
        rows * floor + (rows - 1) * _gap,
      );
      Widget block(GridDay day) => _Block(
        day: day,
        lines: weekLines(context, day, now: now, actions: actions),
        today: day.day == today,
        actions: actions,
      );
      return SingleChildScrollView(
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(
            children: [
              for (var row = 0; row < rows; row++) ...[
                if (row > 0) const SizedBox(height: _gap),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var column = 0; column < columns; column++) ...[
                        if (column > 0) const SizedBox(width: _gap),
                        // Seven days leave the last place free, where the
                        // button for a new appointment stands.
                        Expanded(
                          child: switch (row * columns + column) {
                            final i when i < days.length => block(days[i]),
                            _ => const SizedBox(),
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class _Block extends StatelessWidget {
  const _Block({
    required this.day,
    required this.lines,
    required this.today,
    required this.actions,
  });

  final GridDay day;
  final List<WeekLine> lines;
  final bool today;
  final WeekActions actions;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final date = DateTime.parse(day.day);
    final spoken = _longDay(l, date);
    void open() => actions.onOpenDay(day.day);
    return Material(
      key: ValueKey('block ${day.day}'),
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: today ? scheme.primary : scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        // The free room of a block opens its day, as its head does.
        excludeFromSemantics: true,
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 36,
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        button: true,
                        header: true,
                        label: l.calendarOpenDayOf(spoken),
                        excludeSemantics: true,
                        child: InkWell(
                          key: ValueKey('block day ${day.day}'),
                          onTap: open,
                          child: Row(
                            children: [
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  _weekday(l, date),
                                  maxLines: 1,
                                  overflow: TextOverflow.clip,
                                  softWrap: false,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: today
                                        ? scheme.primary
                                        : scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              _DayNumber(day: date, today: today),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (actions.onAdd case final add?)
                      IconButton(
                        key: ValueKey('block add ${day.day}'),
                        tooltip: l.calendarNewEventAt(spoken),
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        icon: const Icon(Icons.add),
                        onPressed: () => add(day.day, null),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (lines.isEmpty) {
                      return Semantics(
                        label: l.calendarDayEmpty,
                        child: const SizedBox.expand(),
                      );
                    }
                    final room =
                        constraints.maxHeight ~/ weekLineHeight(context);
                    // Where not all fit, the last line counts the rest.
                    final shown = lines.length <= room
                        ? lines.length
                        : math.max(0, room - 1);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final line in lines.take(shown))
                          _LineChip(
                            key: ValueKey('block ${day.day} ${line.id}'),
                            line: line,
                          ),
                        if (shown < lines.length && room > 0)
                          _MoreLine(
                            key: ValueKey('block more ${day.day}'),
                            count: lines.length - shown,
                            semantics: l.calendarOpenDayOf(spoken),
                            onTap: open,
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A column of the week by person: somebody, or the whole family (`null`).
class PersonColumn {
  const PersonColumn({
    required this.id,
    required this.name,
    this.color = '',
    this.canAdd = false,
  });

  final int? id;
  final String name;
  final String color;

  /// Whether a new appointment can be opened for them: the form offers the
  /// household's members and nobody in particular.
  final bool canAdd;
}

/// The columns of [days], as the web app's `columnsFor`: the whole family,
/// then the [members], as far as [filter] shows them. Somebody who has an
/// appointment or a shift without being a member gets a column too, as
/// their entries would otherwise stand nowhere.
List<PersonColumn> personColumns({
  required List<GridDay> days,
  required List<MemberRow> members,
  required CalendarPersonFilter filter,
  required int? me,
  required String family,
}) {
  final people = <int, PersonColumn>{
    for (final m in members)
      m.id: PersonColumn(
        id: m.id,
        name: m.displayName,
        color: m.avatarColor,
        canAdd: true,
      ),
  };
  for (final day in days) {
    for (final e in day.events) {
      for (final person in assigneesOf(e.event)) {
        people.putIfAbsent(
          person.id,
          () => PersonColumn(
            id: person.id,
            name: person.name,
            color: person.color ?? '',
          ),
        );
      }
    }
  }
  for (final day in days) {
    for (final s in day.layers.shifts) {
      people.putIfAbsent(
        s.shift.userId,
        () => PersonColumn(id: s.shift.userId, name: s.who ?? ''),
      );
    }
  }
  final shown = [
    for (final person in people.values)
      if (filter.showsColumn(person.id, me: me)) person,
  ];
  return [
    if (shown.isEmpty || filter.showsColumn(null, me: me))
      PersonColumn(id: null, name: family, canAdd: true),
    ...shown,
  ];
}

/// The week by person: the days one under the other, a column for the
/// whole family and one for each person. What belongs to the household
/// goes across all of them. More columns than fit scroll sideways; the
/// days and the names stay.
class CalendarWeekPeople extends StatefulWidget {
  const CalendarWeekPeople({
    super.key,
    required this.days,
    required this.columns,
    required this.today,
    required this.now,
    required this.actions,
  });

  final List<GridDay> days;
  final List<PersonColumn> columns;
  final String today;
  final DateTime now;
  final WeekActions actions;

  /// A cell shows so many entries; the rest stands behind "+n".
  static const maxLines = 5;
  static const dateWidth = 44.0;
  static const minColumn = 112.0;

  @override
  State<CalendarWeekPeople> createState() => _CalendarWeekPeopleState();
}

class _CalendarWeekPeopleState extends State<CalendarWeekPeople> {
  final _across = ScrollController();
  final _names = ScrollController();

  static const _headHeight = 40.0;
  static const _footHeight = 20.0;

  @override
  void initState() {
    super.initState();
    // The names follow the cells sideways.
    _across.addListener(() {
      if (_names.hasClients) _names.jumpTo(_across.offset);
    });
  }

  @override
  void dispose() {
    _across.dispose();
    _names.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lineHeight = weekLineHeight(context);
    final mayAdd = widget.actions.onAdd != null;
    final rows = [
      for (final day in widget.days)
        () {
          final lines = weekLines(
            context,
            day,
            now: widget.now,
            actions: widget.actions,
          );
          final cells = [
            for (final column in widget.columns)
              [
                for (final line in lines)
                  if (!line.household &&
                      (column.id == null
                          ? line.people.isEmpty
                          : line.people.contains(column.id)))
                    line,
              ],
          ];
          final across = [
            for (final line in lines)
              if (line.household) line,
          ];
          final most = cells.fold(0, (n, cell) {
            final shown = cell.length > CalendarWeekPeople.maxLines
                ? CalendarWeekPeople.maxLines + 1
                : cell.length;
            return math.max(n, shown);
          });
          final cellHeight = most * lineHeight + (mayAdd ? _footHeight : 4);
          // Room for the day, whatever stands on it.
          final height = math.max(
            56.0,
            across.length * lineHeight + cellHeight,
          );
          return (day: day, across: across, cells: cells, height: height);
        }(),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final room = constraints.maxWidth - CalendarWeekPeople.dateWidth;
        final width = math.max(
          room / widget.columns.length,
          CalendarWeekPeople.minColumn,
        );
        final total = width * widget.columns.length;
        final physics = total > room + 0.5
            ? const ClampingScrollPhysics()
            // All fit: the sideways swipe is left to turning the week.
            : const NeverScrollableScrollPhysics();
        return Column(
          children: [
            Row(
              children: [
                const SizedBox(
                  width: CalendarWeekPeople.dateWidth,
                  height: _headHeight,
                ),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    controller: _names,
                    physics: const NeverScrollableScrollPhysics(),
                    child: Row(
                      children: [
                        for (final column in widget.columns)
                          _name(column, width),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            Expanded(
              child: SingleChildScrollView(
                key: const ValueKey('people days'),
                // The last day comes out from under the add button.
                padding: const EdgeInsets.only(bottom: 88),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: CalendarWeekPeople.dateWidth,
                      child: Column(
                        children: [
                          for (final row in rows)
                            _date(row.day.day, row.height),
                        ],
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        key: const ValueKey('people columns'),
                        scrollDirection: Axis.horizontal,
                        controller: _across,
                        physics: physics,
                        child: SizedBox(
                          width: total,
                          child: Column(
                            children: [
                              for (final row in rows)
                                Container(
                                  height: row.height,
                                  foregroundDecoration: _under(scheme),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      // It begins where the days end,
                                      // however far the columns are
                                      // scrolled: its name stays in view.
                                      for (final line in row.across)
                                        AnimatedBuilder(
                                          animation: _across,
                                          builder: (context, child) => Padding(
                                            padding: EdgeInsets.only(
                                              left: _across.hasClients
                                                  ? _across.offset.clamp(
                                                      0.0,
                                                      total,
                                                    )
                                                  : 0,
                                            ),
                                            child: child,
                                          ),
                                          child: _LineChip(
                                            key: ValueKey(
                                              'people ${row.day.day} ${line.id}',
                                            ),
                                            line: line,
                                          ),
                                        ),
                                      Expanded(
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            for (final (i, column)
                                                in widget.columns.indexed)
                                              SizedBox(
                                                width: width,
                                                child: _cell(
                                                  row.day.day,
                                                  column,
                                                  row.cells[i],
                                                  last:
                                                      i ==
                                                      widget.columns.length - 1,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  BoxDecoration _under(ColorScheme scheme) => BoxDecoration(
    border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
  );

  Widget _name(PersonColumn column, double width) {
    final theme = Theme.of(context);
    return SizedBox(
      key: ValueKey('people head ${column.id ?? 'none'}'),
      width: width,
      height: _headHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            ExcludeSemantics(
              child: switch (column.id) {
                final id? => MemberAvatar(
                  radius: 11,
                  member: MemberRow(
                    id: id,
                    displayName: column.name,
                    avatarColor: column.color,
                  ),
                ),
                null => Icon(
                  Icons.group_outlined,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              },
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                column.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _date(String day, double height) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final date = DateTime.parse(day);
    final today = day == widget.today;
    return Container(
      width: CalendarWeekPeople.dateWidth,
      height: height,
      foregroundDecoration: _under(scheme),
      child: Semantics(
        button: true,
        label: l.calendarOpenDayOf(_longDay(l, date)),
        excludeSemantics: true,
        child: InkWell(
          key: ValueKey('people day $day'),
          onTap: () => widget.actions.onOpenDay(day),
          child: Column(
            children: [
              const SizedBox(height: 4),
              Text(
                _weekday(l, date),
                maxLines: 1,
                textScaler: MediaQuery.textScalerOf(context)
                    .clamp(maxScaleFactor: 1.3),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: today ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
              _DayNumber(day: date, today: today),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cell(
    String day,
    PersonColumn column,
    List<WeekLine> lines, {
    required bool last,
  }) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final spoken = '${column.name}, ${_longDay(l, DateTime.parse(day))}';
    final add = column.canAdd ? widget.actions.onAdd : null;
    final rest = lines.length - CalendarWeekPeople.maxLines;
    return Container(
      foregroundDecoration: last
          ? null
          : BoxDecoration(
              border: BorderDirectional(
                end: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
            ),
      child: Stack(
        children: [
          // The free room of a cell is the button for a new appointment of
          // this person on this day.
          Positioned.fill(
            child: add == null
                ? const SizedBox()
                : Semantics(
                    button: true,
                    label: l.calendarNewEventAt(spoken),
                    excludeSemantics: true,
                    child: InkWell(
                      key: ValueKey('people add $day ${column.id ?? 'none'}'),
                      onTap: () => add(day, [?column.id]),
                      child: Align(
                        alignment: AlignmentDirectional.bottomEnd,
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(
                            Icons.add,
                            size: 16,
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: 0.6,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
          Container(
            key: ValueKey('people cell $day ${column.id ?? 'none'}'),
            padding: const EdgeInsets.symmetric(horizontal: 1),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final line in lines.take(CalendarWeekPeople.maxLines))
                  _LineChip(
                    key: ValueKey(
                      'people $day ${column.id ?? 'none'} ${line.id}',
                    ),
                    line: line,
                  ),
                if (rest > 0)
                  _MoreLine(
                    key: ValueKey('people more $day ${column.id ?? 'none'}'),
                    count: rest,
                    semantics: spoken,
                    onTap: () => widget.actions.onOpenDay(day),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
