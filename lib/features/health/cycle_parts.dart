import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/health/cycle.dart';
import '../../core/health/cycle_forecast.dart';
import '../../core/health/cycle_trends.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'cycle_hero.dart';

/// Reads and writes the cycle; `null` while nobody is signed in.
final cycleClientProvider = Provider<CycleClient?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return CycleClient(
    api: api,
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
  );
});

/// Whether the cycle is on for the account, as the last sync read it.
final cycleShownProvider = StreamProvider<bool>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(cycleShownKey)))
      .watchSingleOrNull()
      .map((row) => row?.value == '1');
});

String cycleFlowText(AppLocalizations l, String? flow) => switch (flow) {
  'spotting' => l.cycleFlowSpotting,
  'light' => l.cycleFlowLight,
  'medium' => l.cycleFlowMedium,
  'heavy' => l.cycleFlowHeavy,
  _ => l.cycleFlowNone,
};

String cycleSymptomText(AppLocalizations l, String key) => switch (key) {
  'cramps' => l.cycleSymptomCramps,
  'headache' => l.cycleSymptomHeadache,
  'backache' => l.cycleSymptomBackache,
  'bloating' => l.cycleSymptomBloating,
  'tender_breasts' => l.cycleSymptomTenderBreasts,
  'acne' => l.cycleSymptomAcne,
  'fatigue' => l.cycleSymptomFatigue,
  'nausea' => l.cycleSymptomNausea,
  'cravings' => l.cycleSymptomCravings,
  'insomnia' => l.cycleSymptomInsomnia,
  'constipation' => l.cycleSymptomConstipation,
  'diarrhea' => l.cycleSymptomDiarrhea,
  'joint_pain' => l.cycleSymptomJointPain,
  'dizziness' => l.cycleSymptomDizziness,
  'hot_flashes' => l.cycleSymptomHotFlashes,
  'swelling' => l.cycleSymptomSwelling,
  'libido_change' => l.cycleSymptomLibidoChange,
  'discharge_change' => l.cycleSymptomDischargeChange,
  'appetite_change' => l.cycleSymptomAppetiteChange,
  'concentration_difficulty' => l.cycleSymptomConcentrationDifficulty,
  _ => key,
};

String cycleStrengthText(AppLocalizations l, int strength) =>
    switch (strength) {
      1 => l.cycleIntensityMild,
      2 => l.cycleIntensityModerate,
      _ => l.cycleIntensitySevere,
    };

String cycleFeelingText(AppLocalizations l, String key) => switch (key) {
  'great' => l.cycleMoodGreat,
  'good' => l.cycleMoodGood,
  'neutral' => l.cycleMoodNeutral,
  'sensitive' => l.cycleMoodSensitive,
  'sad' => l.cycleMoodSad,
  'irritable' => l.cycleMoodIrritable,
  'anxious' => l.cycleMoodAnxious,
  _ => key,
};

String cycleMucusText(AppLocalizations l, String? key) => switch (key) {
  'dry' => l.cycleMucusDry,
  'sticky' => l.cycleMucusSticky,
  'creamy' => l.cycleMucusCreamy,
  'watery' => l.cycleMucusWatery,
  'eggwhite' => l.cycleMucusEggwhite,
  _ => l.cycleMucusNone,
};

String cycleTestText(AppLocalizations l, String? key) => switch (key) {
  'negative' => l.cycleTestNegative,
  'positive' => l.cycleTestPositive,
  _ => l.cycleTestUnset,
};

String cycleIntimacyText(AppLocalizations l, String? key) => switch (key) {
  'protected' => l.cycleIntimacyProtected,
  'unprotected' => l.cycleIntimacyUnprotected,
  'solo' => l.cycleIntimacySolo,
  _ => l.cycleIntimacyNone,
};

/// A date key as the page shows it: without the year in [today]'s year.
String cycleDateText(String key, DateTime today) {
  final day = cycleDay(key)!;
  final local = DateTime(day.year, day.month, day.day);
  return day.year == today.year ? numericDayMonth(local) : numericDate(local);
}

/// A date key with its year, as numbers.
String numericDateOfKey(String key) {
  final day = cycleDay(key)!;
  return numericDate(DateTime(day.year, day.month, day.day));
}

/// The month grid, Monday first, with the logged and the forecast phases,
/// the logged days and today marked.
class CycleCalendar extends StatelessWidget {
  const CycleCalendar({
    super.key,
    required this.month,
    required this.today,
    required this.plan,
    required this.days,
    required this.own,
    required this.onMonth,
    this.onDay,
    this.pms,
    this.symptomDays,
  });

  /// The PMS window of the own cycle, shown on days without a phase.
  final CyclePms? pms;

  /// The days of the symptom picked in the pattern: logged and likely.
  final ({Set<String> logged, Set<String> likely})? symptomDays;

  /// Any day of the month shown.
  final DateTime month;
  final String today;
  final CycleCalendarPlan plan;
  final List<CycleDay> days;

  /// Whether it is the account's own cycle: only then intimacy shows.
  final bool own;
  final ValueChanged<int> onMonth;
  final ValueChanged<String>? onDay;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brightness = theme.brightness;
    final byDate = {for (final day in days) day.date: day};
    final keys = cycleMonthDays(month);
    final inMonth = cycleKey(DateTime.utc(month.year, month.month))
        .substring(0, 7);
    final shown = <String>{};
    var anyConfirmed = false;
    final weekdays = [
      l.cycleWeekdayMon,
      l.cycleWeekdayTue,
      l.cycleWeekdayWed,
      l.cycleWeekdayThu,
      l.cycleWeekdayFri,
      l.cycleWeekdaySat,
      l.cycleWeekdaySun,
    ];
    final accent = cycleAccent(brightness);

    Widget cell(String key) {
      final day = byDate[key];
      final phase = plan.cell(key);
      final entry = day?.hasEntry ?? false;
      final heart = own && day?.intimacy != null;
      final isToday = key == today;
      final inside = key.startsWith(inMonth);
      final window = pms;
      final inPms =
          phase.phase == null &&
          window != null &&
          key.compareTo(window.start) >= 0 &&
          key.compareTo(window.end) <= 0;
      final symptom = symptomDays == null
          ? null
          : symptomDays!.logged.contains(key)
          ? true
          : symptomDays!.likely.contains(key)
          ? false
          : null;
      anyConfirmed |= phase.confirmed;
      if (inside) {
        if (inPms) shown.add('pms');
        if (entry) shown.add('entry');
        if (isToday) shown.add('today');
        if (heart) shown.add('heart');
        switch ((phase.phase, phase.predicted)) {
          case (CyclePhase.menstruation, false):
            shown.add('period');
          case (CyclePhase.menstruation, true):
            shown.add('predicted');
          case (CyclePhase.fertile, _):
            shown.add('fertile');
          case (CyclePhase.ovulation, true):
            shown.add('ovulation');
          default:
            break;
        }
      }
      final date = cycleDay(key)!;
      final flowRank = cycleFlows.indexOf(day?.flow ?? '') + 1;
      final label = _cellLabel(
        context.l10n,
        date,
        phase,
        day,
        isToday: isToday,
        inPms: inPms,
        entry: entry,
        heart: heart,
        symptom: symptom,
      );
      final look = _cellLook(
        phase,
        inside: inside,
        inPms: inPms,
        brightness: brightness,
      );
      final bold =
          isToday || (phase.phase == CyclePhase.ovulation && phase.confirmed);
      // A node of its own, so that a screen reader goes from day to day.
      return Semantics(
        key: ValueKey('cycle day $key'),
        container: true,
        label: label,
        button: onDay != null,
        excludeSemantics: true,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onDay == null ? null : () => onDay!(key),
          child: Container(
            margin: const EdgeInsets.all(1),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: isToday
                  ? Border.all(color: scheme.primary, width: 2)
                  : null,
            ),
            child: Container(
              margin: const EdgeInsets.all(2),
              decoration: look,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Text(
                    '${date.day}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: inside
                          ? null
                          : scheme.onSurfaceVariant.withValues(alpha: 0.5),
                      fontWeight: bold ? FontWeight.w700 : null,
                    ),
                  ),
                  if (entry)
                    Positioned(
                      bottom: 3,
                      child: Container(
                        width: flowRank == 0 ? 5 : 3.0 + flowRank,
                        height: flowRank == 0 ? 5 : 3.0 + flowRank,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: flowRank == 0
                              ? scheme.outline
                              : cyclePhaseColor(
                                  CyclePhase.menstruation,
                                  brightness,
                                ),
                        ),
                      ),
                    ),
                  if (symptom != null)
                    Positioned(
                      top: 2,
                      left: 4,
                      child: Container(
                        key: ValueKey(
                          'cycle symptom ${symptom ? 'logged' : 'likely'} $key',
                        ),
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: symptom ? accent : null,
                          border: symptom
                              ? null
                              : Border.all(color: accent, width: 1.5),
                        ),
                      ),
                    ),
                  if (heart)
                    Positioned(
                      top: 1,
                      right: 3,
                      child: Icon(
                        Icons.favorite,
                        size: 10,
                        color: scheme.tertiary,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final rows = [
      for (var week = 0; week < 6; week++)
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: cell(keys[week * 7 + i]),
                ),
              ),
          ],
        ),
    ];
    final legend = _legend(context, shown, anyConfirmed: anyConfirmed);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                key: const ValueKey('cycle month back'),
                tooltip: l.cycleCalendarPrevMonth,
                onPressed: () => onMonth(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  DateFormat.yMMMM(l.localeName)
                      .format(DateTime(month.year, month.month)),
                  key: const ValueKey('cycle month'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              IconButton(
                key: const ValueKey('cycle month next'),
                tooltip: l.cycleCalendarNextMonth,
                onPressed: () => onMonth(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          Row(
            children: [
              for (final name in weekdays)
                Expanded(
                  child: Text(
                    name,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          ...rows,
          if (legend.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Wrap(
                key: const ValueKey('cycle legend'),
                spacing: 16,
                runSpacing: 6,
                children: legend,
              ),
            ),
        ],
      ),
    );
  }

  /// What the colours of the month shown mean: only what it shows.
  List<Widget> _legend(
    BuildContext context,
    Set<String> shown, {
    required bool anyConfirmed,
  }) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final accent = cycleAccent(brightness);
    return [
      if (shown.contains('entry'))
        _swatch(
          context,
          _dot(cyclePhaseColor(CyclePhase.menstruation, brightness)),
          l.cycleLegendLogged,
        ),
      if (shown.contains('period'))
        _swatch(
          context,
          _dot(_tint(CyclePhase.menstruation, 0.22, true, brightness)),
          l.cycleLegendPeriod,
        ),
      if (shown.contains('predicted'))
        _swatch(
          context,
          _dot(
            _tint(CyclePhase.menstruation, 0.08, true, brightness),
            ring: _tint(CyclePhase.menstruation, 0.55, true, brightness),
          ),
          l.cycleLegendPredicted,
        ),
      if (shown.contains('fertile'))
        _swatch(
          context,
          _dot(_tint(CyclePhase.fertile, 0.24, true, brightness)),
          l.cycleLegendFertile,
        ),
      if (shown.contains('ovulation'))
        _swatch(
          context,
          _dot(null, ring: _tint(CyclePhase.ovulation, 0.55, true, brightness)),
          l.cycleLegendOvulation,
        ),
      if (shown.contains('today'))
        _swatch(
          context,
          _dot(null, ring: scheme.primary, width: 2),
          l.cycleLegendToday,
        ),
      if (anyConfirmed)
        _swatch(
          context,
          _dot(
            _tint(CyclePhase.ovulation, 0.2, true, brightness),
            ring: cyclePhaseColor(CyclePhase.ovulation, brightness),
            width: 2,
          ),
          l.cycleStatusOvulationConfirmed,
        ),
      if (shown.contains('heart'))
        _swatch(
          context,
          _dot(null),
          l.cycleLegendIntimacy,
          icon: Icons.favorite,
        ),
      if (shown.contains('pms'))
        _swatch(
          context,
          _dot(accent.withValues(alpha: 0.16)),
          l.cycleLegendPms,
        ),
      if (symptomDays != null) ...[
        _swatch(context, _dot(accent), l.cycleTrendsSymptomTracked),
        _swatch(
          context,
          _dot(null, ring: accent),
          l.cycleTrendsSymptomPredicted,
        ),
      ],
    ];
  }
}

Color _tint(
  CyclePhase phase,
  double alpha,
  bool inside,
  Brightness brightness,
) => cyclePhaseColor(
  phase,
  brightness,
).withValues(alpha: inside ? alpha : alpha * 0.45);

BoxDecoration _dot(Color? fill, {Color? ring, double width = 1.5}) =>
    BoxDecoration(
      shape: BoxShape.circle,
      color: fill,
      border: ring == null ? null : Border.all(color: ring, width: width),
    );

Widget _swatch(
  BuildContext context,
  BoxDecoration look,
  String text, {
  IconData? icon,
}) {
  final theme = Theme.of(context);
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (icon != null)
        Icon(icon, size: 12, color: theme.colorScheme.tertiary)
      else
        Container(width: 12, height: 12, decoration: look),
      const SizedBox(width: 6),
      Text(text, style: theme.textTheme.bodySmall),
    ],
  );
}

/// What a screen reader says of a day: its date and everything its circle
/// shows.
String _cellLabel(
  AppLocalizations l,
  DateTime date,
  CycleCell phase,
  CycleDay? day, {
  required bool isToday,
  required bool inPms,
  required bool entry,
  required bool heart,
  required bool? symptom,
}) => [
  DateFormat.yMMMMEEEEd(l.localeName)
      .format(DateTime(date.year, date.month, date.day)),
  if (isToday) l.cycleLegendToday,
  ...switch ((phase.phase, phase.predicted, phase.confirmed)) {
    (CyclePhase.menstruation, false, _) => [l.cycleLegendPeriod],
    (CyclePhase.menstruation, true, _) => [
      l.cycleLegendPeriod,
      l.cycleLegendPredicted,
    ],
    (CyclePhase.fertile, true, _) => [
      l.cycleLegendFertile,
      l.cycleLegendPredicted,
    ],
    (CyclePhase.fertile, false, _) => [l.cycleLegendFertile],
    (CyclePhase.ovulation, _, true) => [l.cycleStatusOvulationConfirmed],
    (CyclePhase.ovulation, _, _) => [
      l.cycleLegendOvulation,
      l.cycleLegendPredicted,
    ],
    _ => const <String>[],
  },
  if (inPms) l.cycleLegendPms,
  if (day?.flow != null) cycleFlowText(l, day!.flow),
  if (entry) l.cycleLegendLogged,
  if (heart) l.cycleLegendIntimacy,
  if (symptom == true) l.cycleTrendsSymptomTracked,
  if (symptom == false) l.cycleTrendsSymptomPredicted,
].join(', ');

/// How the circle of a day looks: by its phase, and by the days before a
/// period where it has none.
BoxDecoration _cellLook(
  CycleCell phase, {
  required bool inside,
  required bool inPms,
  required Brightness brightness,
}) {
  final accent = cycleAccent(brightness);
  return switch ((phase.phase, phase.predicted)) {
    (CyclePhase.menstruation, false) => BoxDecoration(
      shape: BoxShape.circle,
      color: _tint(CyclePhase.menstruation, 0.22, inside, brightness),
    ),
    (CyclePhase.menstruation, true) => BoxDecoration(
      shape: BoxShape.circle,
      color: _tint(CyclePhase.menstruation, 0.08, inside, brightness),
      border: Border.all(
        color: _tint(CyclePhase.menstruation, 0.55, inside, brightness),
        width: 1.5,
      ),
    ),
    (CyclePhase.fertile, final predicted) => BoxDecoration(
      shape: BoxShape.circle,
      color: _tint(
        CyclePhase.fertile,
        predicted ? 0.12 : 0.24,
        inside,
        brightness,
      ),
    ),
    (CyclePhase.ovulation, true) => BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(
        color: _tint(CyclePhase.ovulation, 0.55, inside, brightness),
        width: 1.5,
      ),
    ),
    (CyclePhase.ovulation, false) => BoxDecoration(
      shape: BoxShape.circle,
      color: _tint(CyclePhase.ovulation, 0.2, inside, brightness),
      border: Border.all(
        color: _tint(CyclePhase.ovulation, 1, inside, brightness),
        width: 2,
      ),
    ),
    _ when inPms => BoxDecoration(
      shape: BoxShape.circle,
      color: accent.withValues(alpha: inside ? 0.16 : 0.07),
    ),
    _ => const BoxDecoration(shape: BoxShape.circle),
  };
}

/// A period in the history: its days, the cycle to the next one and the
/// strongest bleeding logged in it.
class CyclePeriodTile extends StatelessWidget {
  const CyclePeriodTile({
    super.key,
    required this.period,
    required this.periods,
    required this.days,
    required this.avgPeriod,
    required this.today,
    this.onTap,
  });

  final CyclePeriod period;
  final List<CyclePeriod> periods;
  final List<CycleDay> days;
  final int avgPeriod;
  final DateTime today;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final length = period.length;
    final cycle = cycleLengthAfter(period, periods);
    final heaviest = cycleHeaviestFlow(period, days, avgPeriod);
    final end = period.end;
    final meta = [
      length == null ? l.cycleHistoryOngoing : l.cycleDays(length),
      if (cycle != null) l.cycleLengthDays(cycle),
      if (heaviest != null)
        l.cycleHistoryFlowHeaviest(cycleFlowText(l, heaviest)),
    ];
    return ListTile(
      key: ValueKey('cycle period ${period.id}'),
      leading: const Icon(Icons.water_drop_outlined),
      title: Text(
        end == null || end == period.start
            ? cycleDateText(period.start, today)
            : '${cycleDateText(period.start, today)} – '
                  '${cycleDateText(end, today)}',
      ),
      subtitle: Text(
        [meta.join(' · '), ?period.note].join('\n'),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: onTap,
    );
  }
}

/// What [EmptyState] shows where the person has no cycle data yet.
class CycleEmpty extends StatelessWidget {
  const CycleEmpty({super.key, this.onAdd});

  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: 32),
      child: Column(
        children: [
          EmptyState(
            icon: Icons.water_drop_outlined,
            title: l.cycleEmptyTitle,
            description: l.cycleEmptyDesc,
          ),
          if (onAdd != null)
            FilledButton.tonalIcon(
              key: const ValueKey('cycle add empty'),
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: Text(l.cycleAdd),
            ),
        ],
      ),
    );
  }
}
