import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/areas/day_keys.dart' show parseDayKey;
import '../../core/health/fasting.dart';
import '../../core/look/clock.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

/// `HH:MM:SS`, the hours without a bound, as the web app's timer.
String fastingClock(Duration length) {
  final seconds = math.max(0, length.inSeconds);
  String two(int value) => '$value'.padLeft(2, '0');
  return '${two(seconds ~/ 3600)}:${two(seconds ~/ 60 % 60)}:'
      '${two(seconds % 60)}';
}

/// A length as the web app writes it: `1 Tg. 2 Std.`, `16 Std. 30 Min.`,
/// `0 Min.`.
String fastingDuration(AppLocalizations l, int minutes) {
  final total = math.max(0, minutes);
  final days = total ~/ 1440;
  final hours = total % 1440 ~/ 60;
  final rest = total % 60;
  return [
    if (days > 0) l.fastingDays(days),
    if (hours > 0) l.fastingHours(hours),
    if (rest > 0 || (days == 0 && hours == 0)) l.fastingMinutes(rest),
  ].join(' ');
}

/// A moment on the clock of [zone], the zone the fast began in: `12.12. ·
/// 20:00`, with the year where it is not [today]'s.
String fastingStamp(
  AppLocalizations l,
  DateTime at,
  String? zone,
  DateTime today,
) {
  final wall = wallClockAt(at, zone: zone);
  final day = wall.year == today.year
      ? numericDayMonth(wall)
      : numericDate(wall);
  return '$day · ${clockText(wall, l.localeName)}';
}

/// The goals the web app offers, in hours, with their eating window.
const fastingPresets = [12, 14, 15, 16, 18, 20, 23];

/// The highest goal of one's own, in hours.
const fastingGoalMaxHours = 336;

/// A ring: the share of the way to the goal, the time inside.
class FastingDial extends StatelessWidget {
  const FastingDial({
    super.key,
    required this.progress,
    required this.child,
    this.phases = const [],
    this.size = 220,
  });

  /// 0 to 1.
  final double progress;
  final Widget child;

  /// The general phases as parts of the ring, each from and to (0 to 1).
  final List<(double, double)> phases;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _DialPainter(
          progress: progress.clamp(0, 1).toDouble(),
          track: scheme.surfaceContainerHighest,
          arc: scheme.primary,
          phases: phases,
          phaseColors: fastingPhaseColors(scheme),
        ),
        child: Center(child: child),
      ),
    );
  }
}

/// The colours of the three phases, in the order of [fastingPhaseHours].
List<Color> fastingPhaseColors(ColorScheme scheme) => [
  scheme.tertiary,
  scheme.secondary,
  scheme.primary,
];

/// The general phases of the web app, in hours since the start: the last
/// meal, stored energy, more fat and ketones.
const fastingPhaseHours = [(0, 12), (8, 20), (12, 24)];

/// [fastingPhaseHours] on a ring of [spanHours], cut at its full circle.
List<(double, double)> fastingPhases(double spanHours) => [
  for (final (from, to) in fastingPhaseHours)
    if (from < spanHours)
      (from / spanHours, math.min(1, to / spanHours).toDouble()),
];

class _DialPainter extends CustomPainter {
  _DialPainter({
    required this.progress,
    required this.track,
    required this.arc,
    required this.phases,
    required this.phaseColors,
  });

  final double progress;
  final Color track;
  final Color arc;
  final List<(double, double)> phases;
  final List<Color> phaseColors;

  @override
  void paint(Canvas canvas, Size size) {
    const width = 14.0;
    final rect = Offset.zero & size;
    final ring = rect.deflate(width / 2);
    canvas.drawArc(
      ring,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );
    for (final (index, (from, to)) in phases.indexed) {
      canvas.drawArc(
        rect.deflate(width + 6 + index * 6),
        -math.pi / 2 + math.pi * 2 * from,
        math.pi * 2 * (to - from),
        false,
        Paint()
          ..color = phaseColors[index % phaseColors.length]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
    if (progress <= 0) return;
    canvas.drawArc(
      ring,
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      Paint()
        ..color = arc
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = width,
    );
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.progress != progress ||
      old.track != track ||
      old.arc != arc ||
      !_same(old.phases, phases);

  static bool _same(List<(double, double)> a, List<(double, double)> b) =>
      a.length == b.length &&
      [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((same) => same);
}

/// "Dein Ziel": none, the presets and one's own hours.
class FastingGoalChoice extends StatelessWidget {
  const FastingGoalChoice({
    super.key,
    required this.minutes,
    required this.onChosen,
    this.enabled = true,
  });

  /// The goal now, `null` for none.
  final int? minutes;
  final ValueChanged<int?> onChosen;
  final bool enabled;

  Future<void> _own(BuildContext context) async {
    final hours = await showDialog<int>(
      context: context,
      builder: (context) =>
          _GoalHoursDialog(hours: minutes == null ? null : minutes! ~/ 60),
    );
    if (hours != null) onChosen(hours * 60);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final hours = minutes == null ? null : minutes! ~/ 60;
    final own = hours != null && !fastingPresets.contains(hours);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.fastingGoalTitle, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              key: const ValueKey('fasting goal none'),
              label: Text(l.fastingNoGoal),
              selected: hours == null,
              showCheckmark: false,
              onSelected: enabled ? (_) => onChosen(null) : null,
            ),
            for (final preset in fastingPresets)
              ChoiceChip(
                key: ValueKey('fasting goal $preset'),
                label: Text('$preset:${24 - preset}'),
                selected: hours == preset,
                showCheckmark: false,
                onSelected: enabled ? (_) => onChosen(preset * 60) : null,
              ),
            ChoiceChip(
              key: const ValueKey('fasting goal own'),
              label: Text(own ? l.fastingHours(hours) : l.fastingCustom),
              selected: own,
              showCheckmark: false,
              onSelected: enabled ? (_) => _own(context) : null,
            ),
          ],
        ),
      ],
    );
  }
}

class _GoalHoursDialog extends StatefulWidget {
  const _GoalHoursDialog({this.hours});

  final int? hours;

  @override
  State<_GoalHoursDialog> createState() => _GoalHoursDialogState();
}

class _GoalHoursDialogState extends State<_GoalHoursDialog> {
  late final _hours = TextEditingController(
    text: widget.hours == null ? '' : '${widget.hours}',
  );
  var _tried = false;

  @override
  void dispose() {
    _hours.dispose();
    super.dispose();
  }

  int? get _value {
    final value = int.tryParse(_hours.text.trim());
    return value == null || value < 1 || value > fastingGoalMaxHours
        ? null
        : value;
  }

  void _done() {
    setState(() => _tried = true);
    final value = _value;
    if (value != null) Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.fastingCustom),
      content: TextField(
        key: const ValueKey('fasting goal hours'),
        controller: _hours,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: l.fastingGoalHours,
          helperText: l.fastingGoalHint,
          errorText: _tried && _value == null ? l.fastingGoalHint : null,
        ),
        onSubmitted: (_) => _done(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const ValueKey('fasting goal hours done'),
          onPressed: _done,
          child: Text(l.save),
        ),
      ],
    );
  }
}

/// A finished fast: begin and end on the clock it began with, the note,
/// how long it lasted and the stars.
class FastingHistoryTile extends StatelessWidget {
  const FastingHistoryTile({
    super.key,
    required this.fast,
    required this.today,
    this.onTap,
  });

  final Fast fast;
  final DateTime today;

  /// Opens the fast for a change; `null` where it may not be changed.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final end = fast.endAt;
    final rating = fast.rating;
    return ListTile(
      onTap: onTap,
      title: Text(
        fastingStamp(l, fast.startAt, fast.startZone, today),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        [
          if (end != null) fastingStamp(l, end, fast.startZone, today),
          ?fast.note,
        ].join('\n'),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            fastingDuration(l, fast.length(today).inMinutes),
            style: theme.textTheme.titleSmall,
          ),
          if (rating != null)
            Semantics(
              label: l.fastingRatingValue('$rating'),
              child: ExcludeSemantics(
                child: Text(
                  '${'★' * rating}${'☆' * (5 - rating)}',
                  style: TextStyle(color: theme.colorScheme.tertiary),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The statistics: three spans, the streaks and the last seven days.
class FastingStatsView extends StatelessWidget {
  const FastingStatsView({super.key, required this.stats});

  final FastingStats stats;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    Widget span(String title, FastingSpan span, String key) => Card.outlined(
      key: ValueKey('fasting span $key'),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            for (final (label, value) in [
              (l.fastingStatsCount, '${span.count}'),
              (l.fastingStatsTotal, fastingDuration(l, span.totalMinutes)),
              (l.fastingStatsAverage, fastingDuration(l, span.averageMinutes)),
            ])
              Row(
                children: [
                  Expanded(child: Text(label)),
                  Text(value, style: theme.textTheme.titleSmall),
                ],
              ),
          ],
        ),
      ),
    );
    Widget streak(String label, int value, String key) => Expanded(
      child: Card.outlined(
        key: ValueKey('fasting streak $key'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label),
              Text('$value', style: theme.textTheme.headlineSmall),
            ],
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(l.fastingStatsTitle),
        span(l.fastingAllTime, stats.allTime, 'all'),
        span(l.fastingThisYear, stats.year, 'year'),
        span(l.fastingLast30Days, stats.last30Days, '30'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              streak(l.fastingStatsCurrentStreak, stats.currentStreak, 'now'),
              streak(l.fastingStatsLongestStreak, stats.longestStreak, 'top'),
            ],
          ),
        ),
        if (stats.weekly.isNotEmpty) ...[
          SectionHeader(l.fastingStatsWeekly),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              l.fastingChartLegend,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          _WeekBars(days: stats.weekly),
        ],
      ],
    );
  }
}

class _WeekBars extends StatelessWidget {
  const _WeekBars({required this.days});

  final List<FastingDay> days;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final top = days.fold<int>(
      1,
      (top, day) =>
          math.max(top, math.max(day.totalMinutes, day.goalMinutes ?? 0)),
    );
    const height = 96.0;
    Widget bar(int minutes, Color color) => Container(
      width: 10,
      height: math.max(minutes > 0 ? 2.0 : 0.0, height * minutes / top),
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (index, day) in days.indexed)
            Expanded(
              // Two lengths of neighbouring days must not run together.
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Semantics(
                  key: ValueKey('fasting day $index'),
                  container: true,
                  child: Column(
                    children: [
                      Text(
                        day.hasRecord
                            ? fastingDuration(l, day.totalMinutes)
                            : l.fastingNoRecord,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: day.hasRecord ? null : scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: height,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            bar(day.totalMinutes, scheme.primary),
                            const SizedBox(width: 2),
                            bar(day.goalMinutes ?? 0, scheme.tertiary),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(switch (parseDayKey(day.date)) {
                        final DateTime date => numericDayMonth(date),
                        null => day.date,
                      }, style: theme.textTheme.labelSmall),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Über diese Phasen": what the arcs on the dial mean, as the web app
/// says it.
Future<void> showFastingPhases(BuildContext context) {
  final l = context.l10n;
  final scheme = Theme.of(context).colorScheme;
  final colors = fastingPhaseColors(scheme);
  final items = [
    (colors[0], l.fastingZoneMeal),
    (colors[1], l.fastingZoneStored),
    (colors[2], l.fastingZoneKetones),
    (null, l.fastingZoneLater),
  ];
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l.fastingZoneDetails),
      content: SingleChildScrollView(
        child: Column(
          key: const ValueKey('fasting phases text'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.fastingZoneVariability),
            const SizedBox(height: 12),
            for (final (color, text) in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 5, right: 8),
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: color ?? scheme.outline,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    Expanded(child: Text(text)),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            Text(l.fastingSafetyDialog),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    ),
  );
}
