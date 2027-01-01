import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/calendar/event_time.dart';
import '../../core/calendar/holidays.dart';
import '../../core/calendar/time_grid.dart';
import '../../core/db/database.dart' show TaskRow;
import '../../core/look/clock.dart';
import '../../core/widgets/common.dart';
import '../schedule/schedule_screen.dart' show shiftDayTimes;
import '../tasks/tasks_screen.dart' show priorityLabel;
import 'calendar_layers.dart';
import 'event_look.dart';
import 'event_tile.dart' show eventTone;

/// What one day of the grid holds, already filtered.
class GridDay {
  const GridDay({
    required this.day,
    this.events = const [],
    this.holidays = const [],
    this.layers = const LayerDay(),
    this.shiftsBefore = const [],
  });

  /// `YYYY-MM-DD`.
  final String day;
  final List<PlacedEvent> events;
  final List<Holiday> holidays;
  final LayerDay layers;

  /// The shifts of the day before, as far as they are shown: one that
  /// runs past midnight stands in the first hours of this day.
  final List<LayerShift> shiftsBefore;
}

/// Whether [event] stands over the hours: what takes whole days, and a thin
/// band whatever its times, as in the web app.
bool standsOnTop(PlacedEvent event) =>
    event.event.isMarker || wholeDayLike(event.span);

/// The week or the day as a time grid, as in the web app: the days' heads,
/// a row of what takes whole days, and the 24 hours with the appointments
/// by start and end, those at the same time side by side.
class CalendarTimeGrid extends StatefulWidget {
  const CalendarTimeGrid({
    super.key,
    required this.days,
    required this.today,
    required this.now,
    required this.onOpenEvent,
    this.onOpenTask,
    this.onOpenDay,
    this.shiftBlocks = false,
    this.onOpenShift,
  });

  final List<GridDay> days;
  final String today;
  final DateTime now;
  final ValueChanged<PlacedEvent> onOpenEvent;

  /// Whether a shift with times stands in the hours as a band at the edge
  /// of its day instead of among the whole days, as the web app's "shifts
  /// as time blocks".
  final bool shiftBlocks;

  /// Opens the schedule from a band.
  final VoidCallback? onOpenShift;

  /// How wide the band of a shift is.
  static const bandWidth = 16.0;

  /// Opens a task due on a day.
  final ValueChanged<TaskRow>? onOpenTask;

  /// Opens one day as the day view; `null` where only one is shown.
  final ValueChanged<String>? onOpenDay;

  static const hourHeight = 56.0;
  static const gutter = 48.0;

  @override
  State<CalendarTimeGrid> createState() => _CalendarTimeGridState();
}

class _CalendarTimeGridState extends State<CalendarTimeGrid> {
  late final ScrollController _hours;

  @override
  void initState() {
    super.initState();
    final starts = [
      for (final day in widget.days)
        for (final e in day.events)
          // Where it begins: a night going on from the day before does
          // not pull the grid to midnight.
          if (!standsOnTop(e) && e.span.firstDay == day.day)
            gridSlot(e.span, day.day).start,
    ];
    final todayShown = widget.days.any((d) => d.day == widget.today);
    final hour = gridStartHour(
      starts,
      nowHour: todayShown ? widget.now.hour : null,
    );
    _hours = ScrollController();
    // After the first layout, where the end of the hours is known.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_hours.hasClients) return;
      // A little above the hour, so its label shows whole.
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

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final clock = ClockFormat(l.localeName);

    final anyWholeDay = widget.days.any(
      (d) =>
          d.holidays.isNotEmpty ||
          d.layers.pickups.isNotEmpty ||
          d.layers.tasks.isNotEmpty ||
          _chipShifts(d).isNotEmpty ||
          d.events.any(standsOnTop),
    );

    return Column(
      children: [
        Row(
          children: [
            const SizedBox(width: CalendarTimeGrid.gutter),
            for (final day in widget.days) _head(day),
          ],
        ),
        if (anyWholeDay)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: CalendarTimeGrid.gutter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2, right: 4),
                    // One line in the narrow edge, however long the word.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerEnd,
                      child: Text(
                        l.calendarAllDayShort,
                        maxLines: 1,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
                for (final day in widget.days) _wholeDays(day),
              ],
            ),
          ),
        const Divider(height: 1),
        Expanded(
          child: SingleChildScrollView(
            key: const ValueKey('grid hours'),
            controller: _hours,
            // The last hours can come out from under the add button.
            padding: const EdgeInsets.only(bottom: 88),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width =
                    (constraints.maxWidth - CalendarTimeGrid.gutter) /
                    widget.days.length;
                const hour = CalendarTimeGrid.hourHeight;
                return SizedBox(
                  height: 24 * hour,
                  child: Stack(
                    children: [
                      for (var h = 0; h < 24; h++) ...[
                        Positioned(
                          top: h * hour,
                          left: CalendarTimeGrid.gutter,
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
                            width: CalendarTimeGrid.gutter - 6,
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
                          left: CalendarTimeGrid.gutter + i * width,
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

  Widget _column(GridDay day, double width) {
    final scheme = Theme.of(context).colorScheme;
    final l = context.l10n;
    final clock = ClockFormat(context.l10n.localeName);
    final timed = [
      for (final e in day.events)
        if (!standsOnTop(e)) e,
    ];
    final slots = [for (final e in timed) gridSlot(e.span, day.day)];
    final lanes = gridLanes(slots);
    const hour = CalendarTimeGrid.hourHeight;
    const band = CalendarTimeGrid.bandWidth;
    final bands = _bandsOf(day);
    final bandLanes = gridLanes([for (final (_, slot, _) in bands) slot]);
    // An appointment gives way to the bands that run in its time and
    // keeps the whole column outside any shift.
    double inset(GridSlot slot) {
      var taken = 0;
      for (var i = 0; i < bands.length; i++) {
        final at = bands[i].$2;
        if (at.start < slot.end &&
            slot.start < at.end &&
            bandLanes[i].lane >= taken) {
          taken = bandLanes[i].lane + 1;
        }
      }
      return taken * band;
    }

    final muted = scheme.onSurfaceVariant;
    return SizedBox(
      width: width,
      height: 24 * hour,
      child: Stack(
        children: [
          for (var i = 0; i < bands.length; i++)
            Positioned(
              top: bands[i].$2.start / 60 * hour,
              height: (bands[i].$2.end - bands[i].$2.start) / 60 * hour - 2,
              left: bandLanes[i].lane * band + 1,
              width: band - 2,
              child: _ShiftBand(
                key: ValueKey(
                  'grid shift ${day.day} ${bands[i].$1.shift.userId} '
                  '${bands[i].$2.start} $i',
                ),
                label: bands[i].$1.label,
                top: bands[i].$2.start / 60 * hour,
                height: (bands[i].$2.end - bands[i].$2.start) / 60 * hour - 2,
                scroll: _hours,
                semantics: [
                  l.calendarLayerEntry(
                    l.calendarLayerSchedule,
                    bands[i].$1.label,
                  ),
                  // The rest of a night ends today: "until 06:00".
                  if (bands[i].$3)
                    l.eventTimeUntil(
                      clockOfText(bands[i].$1.shift.end!, l.localeName),
                    )
                  else
                    ?shiftDayTimes(l, bands[i].$1.shift),
                ].join(', '),
                color: parseHexColor(
                  bands[i].$1.shift.color ?? '',
                  fallback: muted,
                ),
                onTap: widget.onOpenShift,
              ),
            ),
          for (var i = 0; i < timed.length; i++)
            Positioned(
              top: slots[i].start / 60 * hour,
              height: (slots[i].end - slots[i].start) / 60 * hour - 1,
              left:
                  inset(slots[i]) +
                  (width - inset(slots[i])) / lanes[i].lanes * lanes[i].lane +
                  1,
              width: (width - inset(slots[i])) / lanes[i].lanes - 2,
              child: _Block(
                key: ValueKey(
                  'grid event ${timed[i].event.eventId} '
                  '${timed[i].event.occurrence} ${day.day}',
                ),
                title: eventTitle(l, timed[i].event, day.day),
                time: timeOnDayLabel(l, timeOnDay(timed[i].span, day.day)),
                shortTime: shortTime(clock, timeOnDay(timed[i].span, day.day)),
                color: eventTone(context, timed[i].event),
                past: isOver(timed[i].span, widget.now),
                reminder: timed[i].event.hasReminder == true,
                onTap: () => widget.onOpenEvent(timed[i]),
              ),
            ),
          if (day.day == widget.today)
            Positioned(
              top: (widget.now.hour * 60 + widget.now.minute) / 60 * hour - 1,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Container(
                  key: const ValueKey('grid now'),
                  height: 2,
                  color: scheme.error,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _wholeDays(GridDay day) {
    final scheme = Theme.of(context).colorScheme;
    final l = context.l10n;
    final several = widget.days.length > 1;
    final theme = Theme.of(context);
    final muted = scheme.onSurfaceVariant;
    final chips = <Widget>[
      for (final h in day.holidays)
        _chip(
          h.title,
          parseHexColor(h.color ?? '', fallback: muted),
          semantics: h.school
              ? l.scheduleHolidaySchool(h.spoken)
              : l.scheduleHolidayPublic(h.spoken),
        ),
      for (final p in day.layers.pickups)
        _chip(p.name, parseHexColor(p.color ?? '', fallback: muted)),
      for (final s in _chipShifts(day))
        _chip(s.label, parseHexColor(s.shift.color ?? '', fallback: muted)),
      // A task due on the day: with the open ring, its time behind the
      // title, and no place in the hours, as in the web app.
      for (final task in day.layers.tasks)
        _chip(
          [
            task.title,
            if (task.dueTime case final time?) clockOfText(time, l.localeName),
          ].join(' · '),
          muted,
          key: ValueKey('grid task ${task.id} ${day.day}'),
          icon: Icons.radio_button_unchecked,
          onTap: widget.onOpenTask == null
              ? null
              : () => widget.onOpenTask!(task),
          semantics: [
            l.calendarTaskEntry(task.title),
            if (task.priority != 'none')
              l.calendarLayerEntry(
                l.taskPriorityLabel,
                priorityLabel(l, task.priority),
              ),
            if (task.dueTime case final time?) clockOfText(time, l.localeName),
          ].join(', '),
        ),
      for (final e in day.events)
        if (standsOnTop(e))
          _chip(
            [
              eventTitle(l, e.event, day.day),
              if (!wholeDayLike(e.span))
                timeOnDayLabel(l, timeOnDay(e.span, day.day)),
            ].join(' · '),
            eventTone(context, e.event),
            band: e.event.isMarker,
            key: ValueKey(
              'grid event ${e.event.eventId} ${e.event.occurrence} '
              '${day.day}',
            ),
            onTap: () => widget.onOpenEvent(e),
          ),
    ];
    const most = 2;
    final folded = several && chips.length > most + 1;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...folded ? chips.take(most) : chips,
            if (folded)
              InkWell(
                key: ValueKey('grid more ${day.day}'),
                onTap: widget.onOpenDay == null
                    ? null
                    : () => widget.onOpenDay!(day.day),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    l.calendarMoreEvents(chips.length - most),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The row of whole days names a shift on the day it begins.
  List<LayerShift> _chipShifts(GridDay day) {
    final bands = {
      for (final (s, _, rest) in _bandsOf(day))
        if (!rest) s,
    };
    return [
      for (final s in day.layers.shifts)
        if (!bands.contains(s)) s,
    ];
  }

  /// The shifts that stand in the hours, each with where and whether it
  /// is the rest of a night that began the day before; the others stay
  /// with the whole days.
  List<(LayerShift, GridSlot, bool)> _bandsOf(GridDay day) => [
    if (widget.shiftBlocks) ...[
      for (final s in day.layers.shifts)
        if (shiftBand(s.shift.start, s.shift.end) case final slot?)
          (s, slot, false),
      for (final s in day.shiftsBefore)
        if (shiftTailBand(s.shift.start, s.shift.end) case final slot?)
          (s, slot, true),
    ],
  ];

  Widget _chip(
    String text,
    Color color, {
    Key? key,
    VoidCallback? onTap,
    String? semantics,
    IconData? icon,
    bool band = false,
  }) {
    final theme = Theme.of(context);
    final label = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.labelSmall,
    );
    final body = Container(
      margin: const EdgeInsets.only(bottom: 2),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: band
          ? BoxDecoration(
              border: Border(bottom: BorderSide(color: color, width: 3)),
            )
          : BoxDecoration(
              color: color.withValues(alpha: 0.18),
              border: Border(left: BorderSide(color: color, width: 3)),
              borderRadius: BorderRadius.circular(4),
            ),
      child: icon == null
          ? label
          : Row(
              children: [
                Icon(icon, size: 11, color: color),
                const SizedBox(width: 2),
                Expanded(child: label),
              ],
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

  Widget _head(GridDay day) {
    final theme = Theme.of(context);
    final scheme = Theme.of(context).colorScheme;
    final weekday = DateFormat.E(context.l10n.localeName);
    final l = context.l10n;
    final several = widget.days.length > 1;
    final date = DateTime.parse(day.day);
    final isToday = day.day == widget.today;
    final number = Text(
      '${date.day}',
      style: theme.textTheme.titleMedium?.copyWith(
        color: isToday ? scheme.onPrimary : null,
        fontWeight: isToday ? FontWeight.w600 : null,
      ),
    );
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
            child: number,
          ),
        ],
      ),
    );
    final label = DateFormat.MMMMEEEEd(l.localeName).format(date);
    return Expanded(
      child: several && widget.onOpenDay != null
          ? Semantics(
              button: true,
              label: label,
              excludeSemantics: true,
              child: InkWell(
                key: ValueKey('grid day ${day.day}'),
                onTap: () => widget.onOpenDay!(day.day),
                child: content,
              ),
            )
          : Semantics(label: label, excludeSemantics: true, child: content),
    );
  }
}

/// A shift in the hours: a narrow band at the edge of its day, so the
/// appointments beside it stay what is read. Its label stands upright at
/// the top and stays in view: an early shift is eight hours high, and
/// where the hours begin later its name keeps to the edge that is seen,
/// as in the web app.
class _ShiftBand extends StatelessWidget {
  const _ShiftBand({
    super.key,
    required this.label,
    required this.top,
    required this.height,
    required this.scroll,
    required this.semantics,
    required this.color,
    required this.onTap,
  });

  final String label;

  /// Where the band begins in the hours, and how high it is.
  final double top;
  final double height;

  /// The scrolling of the hours the label follows.
  final ScrollController scroll;
  final String semantics;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: onTap != null,
      label: semantics,
      excludeSemantics: true,
      child: Material(
        color: color.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(4),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: color, width: 3)),
            ),
            alignment: Alignment.topCenter,
            child: AnimatedBuilder(
              animation: scroll,
              builder: (context, child) {
                final at = scroll.hasClients
                    ? scroll.offset
                    : scroll.initialScrollOffset;
                // Pushed down by what is scrolled past the start of the
                // band, as long as there is band left to stand in.
                final room = height - 48;
                final push = room <= 0 ? 0.0 : (at - top).clamp(0.0, room);
                return Padding(
                  padding: EdgeInsets.only(top: 3 + push),
                  child: child,
                );
              },
              child: RotatedBox(
                quarterTurns: 1,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.clip,
                  style: theme.textTheme.labelSmall?.copyWith(fontSize: 9),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One appointment in the hours.
class _Block extends StatelessWidget {
  const _Block({
    super.key,
    required this.title,
    required this.time,
    required this.shortTime,
    required this.color,
    required this.past,
    required this.reminder,
    required this.onTap,
  });

  final String title;
  final String time;

  /// A reminder of the signed-in person will go off for it. The bell stands
  /// only where the block is wide enough for its whole time.
  final bool reminder;

  /// For a narrow block: where it begins, or where it ends if not here.
  final String shortTime;
  final Color color;
  final bool past;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: [title, time, if (reminder) context.l10n.reminderBell].join(', '),
      excludeSemantics: true,
      child: Material(
        color: color.withValues(alpha: past ? 0.12 : 0.22),
        borderRadius: BorderRadius.circular(6),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: color, width: 3)),
            ),
            padding: const EdgeInsets.fromLTRB(4, 2, 2, 2),
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Narrow, a word would break in the middle.
                final narrow = constraints.maxWidth < 100;
                // How many lines fit follows the size of the text; a
                // block too low for one cuts it off.
                final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
                return SingleChildScrollView(
                  physics: const NeverScrollableScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            // Before the title: a long one is cut at its end.
                            if (reminder && !narrow)
                              WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    end: 3,
                                  ),
                                  child: Icon(
                                    Icons.notifications_outlined,
                                    key: const ValueKey('grid event bell'),
                                    size: 13,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            TextSpan(text: title),
                          ],
                        ),
                        maxLines: !narrow && constraints.maxHeight > 44 * scale
                            ? 2
                            : 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (constraints.maxHeight > 30 * scale)
                        Text(
                          narrow ? shortTime : time,
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          softWrap: false,
                          style: theme.textTheme.labelSmall,
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// A time where there is little room: when it begins, or "– 02:00" where
/// only its end lies on the day.
String shortTime(ClockFormat clock, TimeOnDay time) => switch (time) {
  WholeDay() => '',
  AtTime(:final start) ||
  FromTo(:final start) ||
  FromTime(:final start) => clock.format(start),
  UntilTime(:final end) => '– ${clock.format(end)}',
};
