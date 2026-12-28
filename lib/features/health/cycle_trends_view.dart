import 'dart:math' as math;

import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';

import '../../core/health/cycle.dart';
import '../../core/health/cycle_forecast.dart';
import '../../core/health/cycle_trends.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'cycle_hero.dart';
import 'cycle_parts.dart';
import '../../core/look/clock.dart' show numberLocale;

String cycleBucketText(AppLocalizations l, CycleBucket bucket) =>
    switch (bucket) {
      CycleBucket.menstruation => l.cyclePhaseMenstruation,
      CycleBucket.luteal => l.cyclePhaseLuteal,
      CycleBucket.other => l.cycleTrendsPhaseOther,
    };

/// The period as in the calendar, the luteal phase in the colour of the
/// area, the rest muted (`SYMPTOM_PHASE_COLOR`).
Color cycleBucketColor(CycleBucket bucket, ThemeData theme) => switch (bucket) {
  CycleBucket.menstruation => cyclePhaseColor(
    CyclePhase.menstruation,
    theme.brightness,
  ),
  CycleBucket.luteal => cycleAccent(theme.brightness),
  CycleBucket.other => theme.colorScheme.onSurfaceVariant,
};

String cycleIntensityText(AppLocalizations l, int intensity) =>
    switch (intensity) {
      1 => l.cycleIntensityMild,
      2 => l.cycleIntensityModerate,
      _ => l.cycleIntensitySevere,
    };

/// The sentence of a symptom's pattern (`symptomCyclePatternSentence`):
/// the days before the period where two cycles agree, else the usual
/// phase, else that it did not come again.
String cyclePatternSentence(
  AppLocalizations l,
  CyclePattern pattern,
  String label,
) {
  if (pattern.total < 2) return '';
  if (pattern.daysBeforePeriod case final days?) {
    return l.cycleTrendsCyclePatternDaysBefore(label, days);
  }
  if (pattern.commonBucket case final bucket?) {
    return l.cycleTrendsCyclePatternSentence(
      label,
      pattern.occurred,
      pattern.total,
      cycleBucketText(l, bucket),
    );
  }
  return l.cycleTrendsCyclePatternNone(label, pattern.total);
}

String _number(AppLocalizations l, num value, {int digits = 1}) =>
    (NumberFormat.decimalPattern(numberLocale(l.localeName))
          ..minimumFractionDigits = 0
          ..maximumFractionDigits = digits)
        .format(value);

/// Under the month: pick a symptom to see the days it usually comes.
class CycleSymptomPatternPicker extends StatelessWidget {
  const CycleSymptomPatternPicker({
    super.key,
    required this.symptoms,
    required this.selected,
    required this.sentence,
    required this.onSelect,
  });

  final List<String> symptoms;
  final String? selected;
  final String sentence;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.cycleCalendarLikelihoodCaption,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Semantics(
            container: true,
            label: l.cycleCalendarLikelihoodTitle,
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final symptom in symptoms)
                  FilterChip(
                    key: ValueKey('cycle pattern $symptom'),
                    selected: symptom == selected,
                    label: Text(cycleSymptomText(l, symptom)),
                    onSelected: (_) => onSelect(symptom),
                  ),
              ],
            ),
          ),
          if (sentence.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                sentence,
                key: const ValueKey('cycle pattern sentence'),
                style: theme.textTheme.bodyMedium,
              ),
            ),
        ],
      ),
    );
  }
}

/// "Trends" under the month: only what the data carry.
class CycleTrendsView extends StatelessWidget {
  const CycleTrendsView({
    super.key,
    required this.periods,
    required this.days,
    required this.settings,
    required this.today,
    required this.now,
  });

  final List<CyclePeriod> periods;
  final List<CycleDay> days;
  final CycleSettings settings;
  final String today;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    String date(String key) => cycleDateText(key, now);
    final lengths = cycleLengthTrend(periods);
    final symptoms = cycleSymptomFrequency(days, periods, settings, today);
    final feelings = cycleFeelingFrequency(days, periods, settings, today);
    final temps = cycleTemperatures(days);
    final avgPeriod = cycleStats(periods, settings, today).avgPeriod;
    final ended =
        [
          for (final period in periods)
            if (period.end != null) period,
        ]..sort((a, b) {
          final byDay = a.start.compareTo(b.start);
          return byDay != 0 ? byDay : a.id.compareTo(b.id);
        });
    final loads = [
      for (final period in ended)
        if (cycleFlowStats(period, days, avgPeriod) case final stats?)
          (date: period.start, load: stats.load, days: stats.days),
    ];
    final bleeding = cycleBleedingSignal(periods, days);
    final pain = cyclePainSummary(days, periods, settings, today);
    final warning = theme.brightness == Brightness.dark
        ? const Color(0xFFF5B14C)
        : const Color(0xFFB45309);
    final accent = cycleAccent(theme.brightness);

    final sections = <Widget>[
      if (pain != null)
        _Section(
          key: const ValueKey('cycle trends pain'),
          title: l.cycleTrendsPainTitle,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (value, label) in [
                ('${pain.currentDays}', l.cycleTrendsPainCurrentCycleLabel),
                (
                  pain.avgDaysPerCycle == null
                      ? '-'
                      : _number(l, pain.avgDaysPerCycle!),
                  l.cycleTrendsPainAvgPerCycleLabel,
                ),
                (
                  pain.avgIntensity == null
                      ? '-'
                      : NumberFormat(
                          '0.0',
                          numberLocale(l.localeName),
                        ).format(pain.avgIntensity),
                  l.cycleTrendsPainAvgIntensityLabel,
                ),
              ])
                Expanded(
                  child: Semantics(
                    container: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(value, style: theme.textTheme.titleLarge),
                        Text(
                          label,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      if (lengths.length >= 2)
        _Section(
          key: const ValueKey('cycle trends length'),
          title: l.cycleTrendsCycleLength,
          caption: l.cycleTrendsTypicalRangeLabel(
            cycleTypicalMin,
            cycleTypicalMax,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Chart.bars(
                key: const ValueKey('cycle chart length'),
                label: l.cycleTrendsChartLabel(
                  l.cycleTrendsCycleLength,
                  [
                    for (final e in lengths)
                      '${date(e.date)}: ${l.cycleDays(e.days)} '
                          '(${cycleTypicalLength(e.days) ? l.cycleTrendsTypical : l.cycleTrendsAtypical})',
                  ].join('; '),
                ),
                dates: [for (final e in lengths) date(e.date)],
                values: [for (final e in lengths) e.days.toDouble()],
                colors: [
                  for (final e in lengths)
                    cycleTypicalLength(e.days) ? accent : warning,
                ],
                floor: cycleTypicalMax.toDouble(),
                band: (
                  low: cycleTypicalMin.toDouble(),
                  high: cycleTypicalMax.toDouble(),
                ),
                tick: (v) => _number(l, v),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 16,
                children: [
                  _Swatch(color: accent, text: l.cycleTrendsTypical),
                  _Swatch(color: warning, text: l.cycleTrendsAtypical),
                ],
              ),
            ],
          ),
        ),
      if (loads.length >= 2)
        _Section(
          key: const ValueKey('cycle trends flow'),
          title: l.cycleTrendsFlowLoad,
          caption: l.cycleTrendsFlowLoadCaption,
          child: _Chart.bars(
            key: const ValueKey('cycle chart flow'),
            label: l.cycleTrendsChartLabel(
              l.cycleTrendsFlowLoad,
              [
                for (final e in loads)
                  '${date(e.date)}: '
                      '${l.cycleTrendsFlowLoadValue(e.load, l.cycleDays(e.days))}',
              ].join('; '),
            ),
            dates: [for (final e in loads) date(e.date)],
            values: [for (final e in loads) e.load.toDouble()],
            colors: [for (final _ in loads) accent],
            tick: (v) => _number(l, v),
          ),
        ),
      if (bleeding != null)
        Padding(
          key: const ValueKey('cycle trends bleeding'),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  bleeding == CycleBleeding.heavy
                      ? l.cycleTrendsHeavyBleedingHintHeavy
                      : l.cycleTrendsHeavyBleedingHintLong,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      if (symptoms.isNotEmpty)
        _Section(
          key: const ValueKey('cycle trends symptoms'),
          title: l.cycleTrendsSymptomFrequency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _BucketLegend(),
              for (final row in symptoms.take(8))
                _SymptomRow(
                  frequency: row,
                  pattern: cycleSymptomPattern(
                    days,
                    periods,
                    settings,
                    row.key,
                    today,
                  ),
                  intensities: cycleSymptomIntensity(days, row.key),
                  date: date,
                ),
            ],
          ),
        ),
      if (feelings.isNotEmpty)
        _Section(
          key: const ValueKey('cycle trends feelings'),
          title: l.cycleTrendsFeelingFrequency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _BucketLegend(),
              for (final row in feelings.take(6))
                _FrequencyBar(
                  key: ValueKey('cycle feeling ${row.key}'),
                  frequency: row,
                  name: cycleFeelingText(l, row.key),
                ),
            ],
          ),
        ),
      if (temps.length >= 2)
        _Section(
          key: const ValueKey('cycle trends temperature'),
          title: l.cycleBbtLabel,
          child: _Chart.line(
            key: const ValueKey('cycle chart temperature'),
            label: l.cycleTrendsChartLabel(
              l.cycleBbtLabel,
              [
                for (final t in temps)
                  '${date(t.date)}: ${_number(l, t.celsius, digits: 2)} '
                      '${l.cycleBbtCelsius}',
              ].join('; '),
            ),
            dates: [for (final t in temps) t.date],
            values: [for (final t in temps) t.celsius],
            tick: (v) =>
                NumberFormat('0.00', numberLocale(l.localeName)).format(v),
            dateText: date,
          ),
        ),
    ];
    if (sections.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('cycle trends'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [SectionHeader(l.cycleTrendsTitle), ...sections],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    super.key,
    required this.title,
    required this.child,
    this.caption,
  });

  final String title;
  final String? caption;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: theme.textTheme.titleSmall),
            if (caption != null) ...[
              const SizedBox(height: 4),
              Text(
                caption!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.text});

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 6),
      Text(text, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class _BucketLegend extends StatelessWidget {
  const _BucketLegend();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        spacing: 16,
        runSpacing: 4,
        children: [
          for (final bucket in CycleBucket.values)
            _Swatch(
              color: cycleBucketColor(bucket, theme),
              text: cycleBucketText(l, bucket),
            ),
        ],
      ),
    );
  }
}

/// A name, its count and a bar split by bucket.
class _FrequencyBar extends StatelessWidget {
  const _FrequencyBar({
    super.key,
    required this.frequency,
    required this.name,
    this.intensity,
  });

  final CycleFrequency frequency;
  final String name;

  /// The average strength, rounded: as many of three dots filled.
  final int? intensity;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final parts = [
      for (final bucket in CycleBucket.values)
        if (frequency.of(bucket) > 0) (bucket, frequency.of(bucket)),
    ];
    final strength = intensity;
    return Semantics(
      container: true,
      label: [
        '$name: ${frequency.total}',
        if (strength != null) cycleIntensityText(l, strength),
        for (final (bucket, count) in parts)
          '${cycleBucketText(l, bucket)}: $count',
      ].join(', '),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(child: Text(name)),
                      if (strength != null) ...[
                        const SizedBox(width: 8),
                        for (var i = 1; i <= 3; i++)
                          Container(
                            width: 7,
                            height: 7,
                            margin: const EdgeInsets.only(right: 3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i <= strength
                                  ? cycleAccent(theme.brightness)
                                  : theme.colorScheme.outlineVariant,
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${frequency.total}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 8,
                child: Row(
                  key: const ValueKey('cycle frequency bar'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (bucket, count) in parts)
                      Expanded(
                        flex: count,
                        child: ColoredBox(
                          color: cycleBucketColor(bucket, theme),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A symptom's bar with "Details": its pattern and how strong it was.
class _SymptomRow extends StatefulWidget {
  const _SymptomRow({
    required this.frequency,
    required this.pattern,
    required this.intensities,
    required this.date,
  });

  final CycleFrequency frequency;
  final CyclePattern pattern;
  final List<({String date, int intensity})> intensities;
  final String Function(String) date;

  @override
  State<_SymptomRow> createState() => _SymptomRowState();
}

class _SymptomRowState extends State<_SymptomRow> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final key = widget.frequency.key;
    final name = cycleSymptomText(l, key);
    final pattern = widget.pattern;
    final trend = widget.intensities;
    final avg = widget.frequency.avgIntensity;
    final withPattern = pattern.total >= 2;
    final withTrend = trend.length >= 2;
    return Column(
      key: ValueKey('cycle symptom row $key'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FrequencyBar(
          frequency: widget.frequency,
          name: name,
          intensity: avg?.round(),
        ),
        if (withPattern || withTrend)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: ValueKey('cycle symptom details $key'),
              onPressed: () => setState(() => _open = !_open),
              icon: Icon(_open ? Icons.expand_less : Icons.expand_more),
              label: Text(l.cycleTrendsDetails),
            ),
          ),
        if (_open) ...[
          if (withPattern) ...[
            Text(
              cyclePatternSentence(l, pattern, name),
              key: ValueKey('cycle symptom sentence $key'),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            for (final row in pattern.cycles)
              _PatternRow(row: row, date: widget.date(row.start)),
          ],
          if (withTrend) ...[
            const SizedBox(height: 12),
            Text(l.cycleTrendsSeverityTrend, style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            _Chart.steps(
              key: ValueKey('cycle chart severity $key'),
              label: l.cycleTrendsChartLabel(
                '$name, ${l.cycleTrendsSeverityTrend}',
                [
                  for (final e in trend)
                    '${widget.date(e.date)}: '
                        '${cycleIntensityText(l, e.intensity)}',
                ].join('; '),
              ),
              dates: [for (final e in trend) e.date],
              values: [for (final e in trend) e.intensity.toDouble()],
              tick: (v) => v == v.roundToDouble() && v >= 1 && v <= 3
                  ? cycleIntensityText(l, v.round())
                  : '',
              dateText: widget.date,
            ),
          ],
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

/// One cycle of a pattern: a cell per day in the colour of its bucket,
/// framed where the symptom was logged.
class _PatternRow extends StatelessWidget {
  const _PatternRow({required this.row, required this.date});

  final CyclePatternRow row;
  final String date;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      label: [
        date,
        l.cycleDays(row.length),
        for (final day in row.days) l.cycleRingDayBadge('$day'),
      ].join(', '),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            SizedBox(
              width: 64,
              child: Text(date, style: theme.textTheme.bodySmall),
            ),
            Expanded(
              child: Row(
                children: [
                  for (var i = 0; i < row.buckets.length; i++)
                    Expanded(
                      child: Container(
                        height: 14,
                        margin: const EdgeInsets.symmetric(horizontal: 0.5),
                        decoration: BoxDecoration(
                          color: cycleBucketColor(
                            row.buckets[i],
                            theme,
                          ).withValues(alpha: 0.7),
                          border: row.days.contains(i + 1)
                              ? Border.all(
                                  color: theme.colorScheme.onSurface,
                                  width: 2,
                                )
                              : null,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The axis of the web app's charts (`niceDomain`): three to six even
/// steps around the values.
({double min, double max, int steps}) cycleNiceDomain(double lo, double hi) {
  if (!lo.isFinite || !hi.isFinite) return (min: 0, max: 4, steps: 4);
  if (lo > hi) (lo, hi) = (hi, lo);
  if (lo == hi) {
    final pad = lo != 0 ? lo.abs() * 0.1 : 1.0;
    hi += pad;
    lo = lo >= 0 && lo - pad < 0 ? 0 : lo - pad;
  }
  double fix(double v, double step) => double.parse(
    v.toStringAsFixed(math.max(0, 2 - (math.log(step) / math.ln10).floor())),
  );
  ({double min, double max, int steps})? best;
  for (final steps in const [4, 5, 3, 6]) {
    final mag = math
        .pow(10, (math.log((hi - lo) / steps) / math.ln10).floor())
        .toDouble();
    final step =
        [
              for (final f in const [1, 2, 2.5, 5, 10, 20]) f * mag,
            ]
            .where((s) => (lo / s + 1e-9).floor() * s + steps * s >= hi - 1e-9)
            .firstOrNull;
    if (step == null) continue;
    final start = fix((lo / step + 1e-9).floor() * step, step);
    final candidate = (
      min: start,
      max: fix(start + steps * step, step),
      steps: steps,
    );
    if (best == null ||
        candidate.max - candidate.min < best.max - best.min - 1e-9) {
      best = candidate;
    }
  }
  return best ?? (min: lo, max: hi, steps: 4);
}

enum _Kind { bars, line, steps }

/// Bars by index, or a line by date that breaks after more than five days
/// without a value, or a line by order on the three strengths. The values
/// are in [label] for a screen reader.
class _Chart extends StatelessWidget {
  const _Chart.bars({
    super.key,
    required this.label,
    required this.dates,
    required this.values,
    required this.colors,
    required this.tick,
    this.floor,
    this.band,
  }) : kind = _Kind.bars,
       dateText = null;

  const _Chart.line({
    super.key,
    required this.label,
    required this.dates,
    required this.values,
    required this.tick,
    required this.dateText,
  }) : kind = _Kind.line,
       colors = const [],
       floor = null,
       band = null;

  const _Chart.steps({
    super.key,
    required this.label,
    required this.dates,
    required this.values,
    required this.tick,
    required this.dateText,
  }) : kind = _Kind.steps,
       colors = const [],
       floor = null,
       band = null;

  final _Kind kind;
  final String label;

  /// Shown under bars; date keys for a line.
  final List<String> dates;
  final List<double> values;
  final List<Color> colors;
  final String Function(double) tick;
  final String Function(String)? dateText;

  /// The axis reaches at least this high.
  final double? floor;
  final ({double low, double high})? band;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        height: kind == _Kind.steps ? 120 : 160,
        width: double.infinity,
        child: CustomPaint(
          painter: _ChartPainter(
            kind: kind,
            dates: dates,
            values: values,
            colors: colors,
            tick: tick,
            dateText: dateText,
            floor: floor,
            band: band,
            text: theme.textTheme.labelSmall!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            grid: theme.colorScheme.outlineVariant,
            line: cycleAccent(theme.brightness),
          ),
        ),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.kind,
    required this.dates,
    required this.values,
    required this.colors,
    required this.tick,
    required this.dateText,
    required this.floor,
    required this.band,
    required this.text,
    required this.grid,
    required this.line,
  });

  final _Kind kind;
  final List<String> dates;
  final List<double> values;
  final List<Color> colors;
  final String Function(double) tick;
  final String Function(String)? dateText;
  final double? floor;
  final ({double low, double high})? band;
  final TextStyle text;
  final Color grid;
  final Color line;

  TextPainter _text(String value) => TextPainter(
    text: TextSpan(text: value, style: text),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final ({double min, double max, int steps}) domain = switch (kind) {
      _Kind.steps => (min: 1, max: 3, steps: 2),
      _Kind.bars => cycleNiceDomain(
        0,
        math.max(values.reduce(math.max), floor ?? 0),
      ),
      _Kind.line => cycleNiceDomain(
        values.reduce(math.min),
        values.reduce(math.max),
      ),
    };
    final ticks = [
      for (var i = 0; i <= domain.steps; i++)
        domain.min + (domain.max - domain.min) * i / domain.steps,
    ];
    final tickTexts = [for (final v in ticks) _text(tick(v))];
    final left = tickTexts.map((t) => t.width).reduce(math.max) + 8;
    const top = 8.0;
    final bottom = size.height - 20;
    final right = size.width - 8;
    double y(double v) =>
        bottom - (v - domain.min) / (domain.max - domain.min) * (bottom - top);

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i < ticks.length; i++) {
      final at = y(ticks[i]);
      canvas.drawLine(Offset(left, at), Offset(right, at), gridPaint);
      tickTexts[i].paint(
        canvas,
        Offset(left - 6 - tickTexts[i].width, at - tickTexts[i].height / 2),
      );
    }
    final range = band;
    if (range != null) {
      final high = y(range.high);
      final low = y(range.low);
      canvas.drawRect(
        Rect.fromLTRB(left, high, right, low),
        Paint()..color = line.withValues(alpha: 0.08),
      );
      final edge = Paint()
        ..color = line.withValues(alpha: 0.35)
        ..strokeWidth = 1;
      canvas.drawLine(Offset(left, high), Offset(right, high), edge);
      canvas.drawLine(Offset(left, low), Offset(right, low), edge);
    }

    void label(String value, double x, {bool start = false, bool end = false}) {
      final t = _text(value);
      final dx = start
          ? x
          : end
          ? x - t.width
          : x - t.width / 2;
      t.paint(
        canvas,
        Offset(dx.clamp(0, size.width - t.width), size.height - t.height),
      );
    }

    final n = values.length;
    if (kind == _Kind.bars) {
      final width = (right - left) / n;
      final bar = (width * 0.5).clamp(6.0, 28.0);
      final dense = n > 8;
      final stride = dense ? (n / 8).ceil() : 1;
      for (var i = 0; i < n; i++) {
        final cx = left + width * (i + 0.5);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(cx - bar / 2, y(values[i]), cx + bar / 2, bottom),
            const Radius.circular(2),
          ),
          Paint()..color = colors[i],
        );
        if (i == 0 || i == n - 1 || i % stride == 0) {
          label(dates[i], cx, start: dense && i == 0, end: dense && i == n - 1);
        }
      }
      return;
    }

    final byDate = kind == _Kind.line;
    final span = byDate ? cycleDaysBetween(dates.first, dates.last) : n - 1;
    double x(int i) {
      if (span == 0) return (left + right) / 2;
      final at = byDate ? cycleDaysBetween(dates.first, dates[i]) : i;
      return left + (right - left) * at / span;
    }

    final stroke = Paint()
      ..color = line
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    var path = Path()..moveTo(x(0), y(values[0]));
    for (var i = 1; i < n; i++) {
      final gap = byDate ? cycleDaysBetween(dates[i - 1], dates[i]) : 1;
      if (gap > 5) {
        canvas.drawPath(path, stroke);
        path = Path()..moveTo(x(i), y(values[i]));
      } else {
        path.lineTo(x(i), y(values[i]));
      }
    }
    canvas.drawPath(path, stroke);
    final dot = Paint()..color = line;
    for (var i = 0; i < n; i++) {
      canvas.drawCircle(Offset(x(i), y(values[i])), 3, dot);
    }
    final shown = dateText!;
    label(shown(dates.first), x(0), start: n > 1);
    if (n > 1) label(shown(dates.last), x(n - 1), end: true);
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.values != values ||
      old.dates != dates ||
      old.text != text ||
      old.line != line;
}
