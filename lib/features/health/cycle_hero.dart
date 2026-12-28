import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/health/cycle.dart';
import '../../core/health/cycle_forecast.dart';
import '../../core/health/cycle_trends.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'cycle_parts.dart';

/// The colours of the phases, as the web app has them, light and dark.
Color cyclePhaseColor(CyclePhase phase, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return switch (phase) {
    CyclePhase.menstruation =>
      dark ? const Color(0xFFF871A0) : const Color(0xFFC81E5A),
    CyclePhase.fertile =>
      dark ? const Color(0xFF34D3B0) : const Color(0xFF0E8C74),
    CyclePhase.ovulation =>
      dark ? const Color(0xFF56C7F5) : const Color(0xFF0E7FB0),
    _ => dark ? const Color(0xFFDB60CB) : const Color(0xFF9E1E88),
  };
}

/// The colour of the health area: the dot of today on the ring.
Color cycleAccent(Brightness brightness) => brightness == Brightness.dark
    ? const Color(0xFFDB60CB)
    : const Color(0xFF9E1E88);

String cyclePhaseText(AppLocalizations l, CyclePhase phase) => switch (phase) {
  CyclePhase.menstruation => l.cyclePhaseMenstruation,
  CyclePhase.follicular => l.cyclePhaseFollicular,
  CyclePhase.fertile => l.cyclePhaseFertile,
  CyclePhase.ovulation => l.cyclePhaseOvulation,
  CyclePhase.luteal => l.cyclePhaseLuteal,
};

/// "heute erwartet", "in 3 Tagen", "2 Tage überfällig".
String cycleCountdown(AppLocalizations l, int days) => days == 0
    ? l.cycleStatusToday
    : days < 0
    ? l.cycleOverdueDays(-days)
    : l.cycleInDays(days);

/// What the card "Heute" says once the period is due: `null` before.
String? cycleTodayHint(
  AppLocalizations l,
  CycleForecast forecast, {
  required bool running,
  CycleSigns? signs,
}) {
  final days = forecast.daysUntilNext;
  if (!forecast.hasData || forecast.isPregnant || days == null) return null;
  if (days <= 0) {
    if (running) return l.cycleBubblePeriodStillOpen;
    return days == 0
        ? l.cycleBubblePeriodToday
        : l.cyclePeriodOverdueHint(-days);
  }
  if (signs == null) return null;
  final today = signs.today;
  // The web app's bubble, in its order; one sentence only.
  final peak = signs.peakPain;
  if (peak != null && peak.cycleDay == forecast.cycleDay) {
    return l.cycleBubblePeakPainDay(cycleSymptomText(l, peak.symptom));
  }
  final likely = [
    for (final MapEntry(:key, :value) in signs.likelihoods.entries)
      if (value.today) key,
  ];
  if (likely.isNotEmpty) {
    return l.cycleBubbleLikelySymptomsToday(
      likely.take(3).map((key) => cycleSymptomText(l, key)).join(', '),
    );
  }
  final pms = signs.pms;
  if (pms != null) {
    final startsIn = cycleDaysBetween(today, pms.start);
    final inside =
        today.compareTo(pms.start) >= 0 && today.compareTo(pms.end) <= 0;
    if (inside || (startsIn >= 0 && startsIn <= 3)) {
      return l.cycleBubblePmsWindow(cycleWeekdayText(l, pms.start));
    }
  }
  final upcoming = [
    for (final MapEntry(:key, :value) in signs.likelihoods.entries)
      if (value.next case final String next
          when cycleDaysBetween(today, next) >= 0 &&
              cycleDaysBetween(today, next) <= 7)
        (symptom: key, date: next),
  ];
  mergeSort(upcoming, compare: (a, b) => a.date.compareTo(b.date));
  if (upcoming.firstOrNull case final first?) {
    return l.cycleBubbleUpcomingSymptom(
      cycleWeekdayText(l, first.date),
      cycleSymptomText(l, first.symptom),
    );
  }
  return null;
}

/// "Mo" to "So" of a day.
String cycleWeekdayText(AppLocalizations l, String key) =>
    switch (cycleDay(key)!.weekday) {
      DateTime.monday => l.cycleWeekdayMon,
      DateTime.tuesday => l.cycleWeekdayTue,
      DateTime.wednesday => l.cycleWeekdayWed,
      DateTime.thursday => l.cycleWeekdayThu,
      DateTime.friday => l.cycleWeekdayFri,
      DateTime.saturday => l.cycleWeekdaySat,
      _ => l.cycleWeekdaySun,
    };

/// The ring, the phase and the figures of the cycle.
class CycleHero extends StatelessWidget {
  const CycleHero({
    super.key,
    required this.forecast,
    required this.today,
    required this.own,
  });

  final CycleForecast forecast;
  final DateTime today;

  /// Whether it is the account's own cycle: the source line says "deine".
  final bool own;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final ring = cycleRing(forecast)!;
    final phase = forecast.phase!;
    final stats = forecast.stats;
    String date(String key) => cycleDateText(key, today);
    Widget legend(CyclePhase phase, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: cyclePhaseColor(phase, brightness),
            shape: phase == CyclePhase.ovulation
                ? BoxShape.circle
                : BoxShape.rectangle,
            borderRadius: phase == CyclePhase.ovulation
                ? null
                : BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(text, style: theme.textTheme.bodySmall),
      ],
    );
    final source = switch (stats.source) {
      CycleSource.settings => null,
      CycleSource.history =>
        own
            ? l.cycleSourceHistory(stats.count)
            : l.cycleSourceHistoryOther(stats.count),
      CycleSource.insufficientHistory => l.cycleSourceInsufficient(
        math.max(1, cycleMinHistoryGaps - math.max(0, stats.count - 1)),
      ),
      CycleSource.defaults => l.cycleStatsSourceDefault,
    };
    final typical = stats.avgCycle >= 24 && stats.avgCycle <= 38;
    final range = forecast.nextStartRange;
    return Column(
      key: const ValueKey('cycle hero'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Center(
          child: Semantics(
            label: l.cycleRingLabel(
              cyclePhaseText(l, phase),
              forecast.cycleDay!,
              ring.total,
            ),
            excludeSemantics: true,
            child: SizedBox.square(
              dimension: 220,
              child: CustomPaint(
                painter: _RingPainter(
                  ring: ring,
                  track: theme.colorScheme.outlineVariant,
                  surface: theme.colorScheme.surface,
                  brightness: brightness,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(40),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        l.cycleRingDayBadge('${forecast.cycleDay}'),
                        key: const ValueKey('cycle ring day'),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        cyclePhaseText(l, phase),
                        key: const ValueKey('cycle ring phase'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: switch (phase) {
                            CyclePhase.menstruation ||
                            CyclePhase.fertile ||
                            CyclePhase.ovulation => cyclePhaseColor(
                              phase,
                              brightness,
                            ),
                            _ => null,
                          },
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${l.cycleStatusNextPeriod}: '
                        '${cycleCountdown(l, forecast.daysUntilNext!)}',
                        key: const ValueKey('cycle ring next'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: cycleAccent(brightness),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 16,
          runSpacing: 6,
          children: [
            legend(CyclePhase.menstruation, l.cycleLegendPeriod),
            if (forecast.trackFertility) ...[
              legend(CyclePhase.fertile, l.cycleLegendFertile),
              legend(CyclePhase.ovulation, l.cycleLegendOvulation),
            ],
          ],
        ),
        const SizedBox(height: 12),
        if (forecast.perimenopause && range != null)
          _Tile(
            key: const ValueKey('cycle tile range'),
            icon: Icons.event_outlined,
            label: l.cycleStatusNextPeriod,
            value: '${date(range.$1)} – ${date(range.$2)}',
            below: l.cycleStatusNextPeriodRangeSub(date(forecast.nextStart!)),
          ),
        if (forecast.trackFertility)
          _Tile(
            key: const ValueKey('cycle tile fertile'),
            icon: Icons.auto_awesome_outlined,
            label: l.cycleStatusFertileWindow,
            value:
                '${date(forecast.fertileStart!)} – '
                '${date(forecast.fertileEnd!)}',
            below:
                '${forecast.ovulationConfirmed ? l.cycleStatusOvulationConfirmed : l.cycleStatusOvulation}: '
                '${date(forecast.ovulationDate!)}',
          )
        else if (forecast.fertilitySuppressed)
          _Tile(
            key: const ValueKey('cycle tile suppressed'),
            icon: Icons.info_outline,
            value: l.cycleStatusFertilitySuppressedNote,
          ),
        _Tile(
          key: const ValueKey('cycle tile variation'),
          icon: Icons.show_chart,
          label: l.cycleStatusCycleVariation,
          value: stats.variation == null
              ? l.cycleStatusNotEnoughData
              : l.cycleDays(stats.variation!),
          below: switch (stats.regular) {
            true => l.cycleStatusRegular,
            false => l.cycleStatusIrregular,
            null => null,
          },
        ),
        _Tile(
          key: const ValueKey('cycle tile averages'),
          icon: Icons.repeat,
          label: l.cycleStatusAvgCycle,
          value: l.cycleDays(stats.avgCycle),
          badge:
              stats.source == CycleSource.history ||
                  stats.source == CycleSource.settings
              ? (
                  typical ? l.cycleTrendsTypical : l.cycleTrendsAtypical,
                  typical,
                )
              : null,
          second: (l.cycleStatusAvgPeriod, l.cycleDays(stats.avgPeriod)),
          below: source,
        ),
      ],
    );
  }
}

/// One figure of the cycle, as the web app's tiles.
class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.icon,
    this.label,
    required this.value,
    this.below,
    this.badge,
    this.second,
  });

  final IconData icon;
  final String? label;
  final String value;
  final String? below;

  /// "Typisch" (true) or "Untypisch".
  final (String, bool)? badge;

  /// A second label and value beside the first.
  final (String, String)? second;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    Widget figure(String? label, String value, [Widget? after]) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) Text(label, style: muted),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              value,
              style: label == null
                  ? theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    )
                  : theme.textTheme.titleMedium,
            ),
            ?after,
          ],
        ),
      ],
    );
    final badge = this.badge;
    final second = this.second;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: scheme.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: figure(
                          label,
                          value,
                          badge == null
                              ? null
                              : Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: badge.$2
                                        ? scheme.secondaryContainer
                                        : scheme.errorContainer,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    badge.$1,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: badge.$2
                                          ? scheme.onSecondaryContainer
                                          : scheme.onErrorContainer,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                      if (second != null)
                        Expanded(child: figure(second.$1, second.$2)),
                    ],
                  ),
                  if (below != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(below!, style: muted),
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

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.ring,
    required this.track,
    required this.surface,
    required this.brightness,
  });

  final CycleRing ring;
  final Color track;
  final Color surface;
  final Brightness brightness;

  static const _stroke = 20.0;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - _stroke / 2 - 6;
    final rect = Rect.fromCircle(center: center, radius: radius);
    // From the top, clockwise.
    double angle(double at) => -math.pi / 2 + at * 2 * math.pi;
    Offset point(double at) =>
        center +
        Offset(math.cos(angle(at)), math.sin(angle(at))) * radius.toDouble();
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke
        ..color = track.withValues(alpha: 0.75),
    );
    for (final arc in ring.arcs) {
      if (arc.end <= arc.start) continue;
      canvas.drawArc(
        rect,
        angle(arc.start),
        (arc.end - arc.start) * 2 * math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _stroke
          ..color = cyclePhaseColor(arc.phase, brightness),
      );
    }
    final ovulation = ring.ovulationAt;
    if (ovulation != null) {
      final colour = cyclePhaseColor(CyclePhase.ovulation, brightness);
      final at = point(ovulation);
      if (ring.ovulationConfirmed) {
        canvas.drawCircle(
          at,
          8,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = colour,
        );
      }
      canvas.drawCircle(at, 5.5 + 1.25, Paint()..color = surface);
      canvas.drawCircle(at, 5.5, Paint()..color = colour);
    }
    final now = point(ring.todayAt);
    canvas.drawCircle(now, 7.5 + 3, Paint()..color = surface);
    canvas.drawCircle(now, 7.5, Paint()..color = cycleAccent(brightness));
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.ring != ring ||
      old.track != track ||
      old.surface != surface ||
      old.brightness != brightness;
}

/// Pregnancy instead of the forecast: week, trimester, days left.
class CyclePregnancyCard extends StatelessWidget {
  const CyclePregnancyCard({
    super.key,
    required this.pregnancy,
    required this.today,
    this.onSettings,
  });

  final CyclePregnancy pregnancy;
  final DateTime today;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final accent = cycleAccent(theme.brightness);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final due = pregnancy.dueDate;
    final until = pregnancy.daysUntilDue;
    return Card(
      key: const ValueKey('cycle pregnancy'),
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.child_friendly_outlined, color: accent),
                const SizedBox(width: 8),
                Text(
                  l.cyclePregnancyTitle,
                  style: theme.textTheme.titleMedium?.copyWith(color: accent),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (due != null && until != null) ...[
              Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    l.cyclePregnancyWeek('${pregnancy.weeks}', pregnancy.days!),
                    style: theme.textTheme.headlineSmall,
                  ),
                  Chip(
                    label: Text(
                      l.cyclePregnancyTrimester(pregnancy.trimester!),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                until < 0
                    ? l.cyclePregnancyOverdue(-until)
                    : l.cyclePregnancyCountdown(until),
                style: muted,
              ),
              const SizedBox(height: 10),
              Semantics(
                label: l.cyclePregnancyProgressLabel,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: pregnancy.progress,
                    minHeight: 8,
                    color: accent,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(l.cyclePregnancyDueDate(cycleDateText(due, today))),
            ] else
              Text(l.cyclePregnancyNoDate, style: muted),
            const SizedBox(height: 8),
            Text(l.cyclePregnancyPaused, style: muted),
            if (onSettings != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const ValueKey('cycle pregnancy settings'),
                  onPressed: onSettings,
                  icon: const Icon(Icons.tune),
                  label: Text(l.cycleSettingsOpen),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The hint at the end: the calendar method where the fertile window
/// shows, else the general one.
class CycleFooterNote extends StatelessWidget {
  const CycleFooterNote({super.key, this.forecast});

  final CycleForecast? forecast;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final forecast = this.forecast;
    final fertility =
        forecast != null &&
        forecast.trackFertility &&
        forecast.hasData &&
        !forecast.isPregnant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      child: Text(
        !fertility
            ? l.healthDisclaimer
            : forecast.ovulationConfirmed
            ? l.cycleFertilityDisclaimerConfirmed
            : l.cycleFertilityDisclaimer,
        key: const ValueKey('cycle disclaimer'),
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
