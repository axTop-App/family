import 'package:material_ui/material_ui.dart';

import '../../core/tasks/task_history.dart';
import '../../core/widgets/common.dart';

/// How many tasks are open, in progress and done.
typedef TaskCounts = ({int open, int inProgress, int done});

/// The numbers over the history: the tasks by status, and how many were
/// done on each day of a range.
class TaskStatsSection extends StatelessWidget {
  const TaskStatsSection({
    super.key,
    required this.counts,
    required this.filtered,
    required this.days,
    required this.range,
    required this.failed,
    required this.onRange,
    required this.onRetry,
  });

  final TaskCounts counts;

  /// Whether the list of tasks is narrowed, and with it [counts].
  final bool filtered;

  /// The days of the range, the oldest first; `null` until they are read.
  final List<TaskDayCount>? days;

  /// How many days are shown, one of [taskStatsRanges].
  final int range;
  final bool failed;
  final ValueChanged<int> onRange;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final note = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final days = this.days;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (final (key, label, count) in [
                ('open', l.statusOpen, counts.open),
                ('in_progress', l.statusInProgress, counts.inProgress),
                ('done', l.statusDone, counts.done),
              ])
                Expanded(
                  child: MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: note),
                        Text(
                          '$count',
                          key: ValueKey('task count $key'),
                          style: theme.textTheme.headlineSmall,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          if (filtered) ...[
            const SizedBox(height: 4),
            Text(l.taskStatsFiltered, style: note),
          ],
          const SizedBox(height: 16),
          Semantics(
            header: true,
            child: Text(l.taskStatsPerDay, style: theme.textTheme.titleSmall),
          ),
          const SizedBox(height: 4),
          Semantics(
            label: l.taskStatsRange,
            container: true,
            child: Wrap(
              spacing: 8,
              children: [
                for (final count in taskStatsRanges)
                  ChoiceChip(
                    key: ValueKey('task stats $count'),
                    label: Text(l.taskStatsDays(count)),
                    selected: count == range,
                    onSelected: (_) => onRange(count),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (failed) ...[
            Text(l.taskStatsLoadError, style: note),
            TextButton(
              key: const ValueKey('task stats retry'),
              onPressed: onRetry,
              child: Text(l.retry),
            ),
          ] else if (days == null)
            const SizedBox(
              height: TaskDayChart.height,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (days.every((day) => day.count == 0))
            Text(l.taskStatsNone, style: note)
          else
            // A day picked in one range is not picked in another.
            TaskDayChart(key: ValueKey('task chart $range'), days: days),
        ],
      ),
    );
  }
}

/// One bar per day against the best of them. Touching a bar names its day
/// and its number.
class TaskDayChart extends StatefulWidget {
  const TaskDayChart({super.key, required this.days});

  static const height = 96.0;

  final List<TaskDayCount> days;

  @override
  State<TaskDayChart> createState() => _TaskDayChartState();
}

class _TaskDayChartState extends State<TaskDayChart> {
  int? _picked;

  void _pick(double x, double width) {
    final days = widget.days.length;
    final at = Directionality.of(context) == TextDirection.rtl ? width - x : x;
    final index = (at / width * days).floor().clamp(0, days - 1);
    if (index != _picked) setState(() => _picked = index);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final formats = MaterialLocalizations.of(context);
    final days = widget.days;
    final most = days.fold(0, (m, day) => day.count > m ? day.count : m);
    String said(TaskDayCount day) =>
        '${formats.formatShortMonthDay(day.date)}: ${day.count}';
    final picked = switch (_picked) {
      final index? when index < days.length => index,
      _ => null,
    };
    final style = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return Semantics(
      container: true,
      label: l.taskStatsPerDay,
      value: [
        for (final day in days)
          if (day.count > 0) said(day),
      ].join(', '),
      child: ExcludeSemantics(
        child: Column(
          children: [
            LayoutBuilder(
              builder: (context, box) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (touch) =>
                    _pick(touch.localPosition.dx, box.maxWidth),
                onHorizontalDragUpdate: (touch) =>
                    _pick(touch.localPosition.dx, box.maxWidth),
                child: Container(
                  height: TaskDayChart.height,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: scheme.outlineVariant),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final (index, day) in days.indexed)
                        Expanded(
                          child: Container(
                            key: ValueKey('task day $index'),
                            height:
                                (TaskDayChart.height - 1) * day.count / most,
                            margin: EdgeInsets.symmetric(
                              horizontal: days.length > 31 ? 0.5 : 1,
                            ),
                            decoration: BoxDecoration(
                              color: picked == null || picked == index
                                  ? scheme.primary
                                  : scheme.primary.withValues(alpha: 0.4),
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(days.length > 31 ? 1 : 4),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    formats.formatShortMonthDay(days.first.date),
                    style: style,
                  ),
                ),
                Text(
                  picked == null ? l.taskStatsMax(most) : said(days[picked]),
                  key: const ValueKey('task chart said'),
                  style: picked == null
                      ? style
                      : style?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                ),
                Expanded(
                  child: Text(
                    formats.formatShortMonthDay(days.last.date),
                    textAlign: TextAlign.end,
                    style: style,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
