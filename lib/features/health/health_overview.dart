import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/areas/day_keys.dart';
import '../../core/health/activities.dart';
import '../../core/health/cycle.dart';
import '../../core/health/cycle_forecast.dart';
import '../../core/health/fasting.dart';
import '../../core/health/health.dart';
import '../../core/health/health_overview.dart';
import '../../core/health/labs.dart';
import '../../core/health/nutrition.dart';
import '../../core/health/prevention.dart';
import '../../core/look/clock.dart';
import '../../l10n/app_localizations.dart';
import 'activity_pane.dart';
import 'cycle_hero.dart';
import 'cycle_parts.dart';
import 'fasting_pane.dart';
import 'fasting_parts.dart';
import 'health_providers.dart';
import 'lab_pane.dart';
import 'nutrition_pane.dart';
import 'prevention_pane.dart';

/// What the overview of the health page gets beside what the page holds.
class HealthOverview {
  const HealthOverview({this.statuses, this.onAddActivity, this.onShown});

  /// How the parts stand that only the server knows; `null` until read.
  final HealthStatuses? statuses;

  /// Opens the form for a new activity; `null` leaves the button out.
  final VoidCallback? onAddActivity;

  /// The overview was chosen again: time to read [statuses] anew.
  final VoidCallback? onShown;
}

/// Whose statuses are read and on which day, with the parts the account
/// has at all.
typedef HealthStatusKey = ({
  int userId,
  String today,
  bool cycle,
  bool fasting,
});

/// How far back the latest activity is looked for.
const healthStatusActivityDays = 365;

/// Asks every part for what its line says, all at once. Each for itself
/// and quietly: a part that cannot be read leaves its line without a
/// status, the others still say theirs.
Future<HealthStatuses> readHealthStatuses({
  required int userId,
  required DateTime today,
  PreventionClient? prevention,
  LabClient? labs,
  ActivityClient? activities,
  NutritionClient? nutrition,
  FastingClient? fasting,
  CycleClient? cycle,
}) async {
  Future<T?> quiet<T>(Future<T?> Function() read) async {
    try {
      return await read();
    } on Exception {
      return null;
    }
  }

  final (due, lab, activity, kcal, fastMinutes, forecast) = await (
    quiet(() async => (await prevention?.due(userId))?.firstOrNull),
    quiet(() async {
      LabReport? latest;
      for (final report in await labs?.read(userId) ?? const <LabReport>[]) {
        if (latest == null ||
            report.reportDate.compareTo(latest.reportDate) > 0) {
          latest = report;
        }
      }
      return latest;
    }),
    quiet(
      () async => (await activities?.read(
        userId,
        today.subtract(const Duration(days: healthStatusActivityDays)),
        today,
      ))?.firstOrNull,
    ),
    quiet(() async {
      final kcal = (await nutrition?.summary(userId))?.totals['energy_kcal'];
      return kcal != null && kcal > 0 ? kcal : null;
    }),
    quiet(() async {
      final state = await fasting?.state(userId);
      final start = state?.active?.startAt;
      return state == null || start == null
          ? null
          : state.serverNow.difference(start).inMinutes;
    }),
    quiet(() async {
      if (cycle == null) return null;
      // `Future.wait`, not a record: its error is the first failure
      // itself, which `quiet` knows how to take.
      final answers = await Future.wait<Object?>([
        cycle.periods(userId),
        cycle.days(userId),
        // The settings are the person's own and may be missing: the
        // forecast then goes by the history alone, as in the web app.
        quiet(cycle.settings),
      ]);
      final periods = answers[0] as List<CyclePeriod>;
      final days = answers[1] as List<CycleDay>;
      final settings = answers[2] as CycleSettings?;
      return cycleForecast(
        periods,
        settings ?? const CycleSettings(),
        dayKey(today),
        days,
      );
    }),
  ).wait;
  return HealthStatuses(
    due: due,
    lab: lab,
    activity: activity,
    kcal: kcal,
    fastMinutes: fastMinutes,
    cycle: forecast,
  );
}

/// The statuses of the account's own parts. Read again whenever it is
/// invalidated; what was read before stays until the new answer is there.
final healthStatusesProvider = FutureProvider.autoDispose
    .family<HealthStatuses, HealthStatusKey>(
      (ref, key) => readHealthStatuses(
        userId: key.userId,
        today: parseDayKey(key.today) ?? DateTime.now(),
        prevention: ref.watch(preventionClientProvider),
        labs: ref.watch(labClientProvider),
        activities: ref.watch(activityClientProvider),
        nutrition: ref.watch(nutritionClientProvider),
        fasting: key.fasting ? ref.watch(fastingClientProvider) : null,
        cycle: key.cycle ? ref.watch(cycleClientProvider) : null,
      ),
    );

/// A day as the lines write it: without the year while it is this one.
String _day(DateTime day, DateTime today) =>
    day.year == today.year ? numericDayMonth(day) : numericDate(day);

/// The names of the medications [userId] takes on the day of [now].
String? healthMedsStatus(
  Iterable<Medication> medications,
  int? userId,
  DateTime now,
) {
  final names = [
    for (final medication in medications)
      if (medication.currentOn(now) && medication.userId == userId)
        medication.name,
  ];
  return names.isEmpty ? null : names.join(', ');
}

/// The latest measurement of [userId]: kind and value.
String? healthVitalsStatus(
  AppLocalizations l,
  Iterable<Vital> vitals,
  int? userId,
) {
  final latest = latestVital(vitals.where((v) => v.userId == userId));
  return latest == null
      ? null
      : '${vitalTypeName(l, latest.type)} ${vitalValueText(l, latest)}';
}

/// "Tetanus · in 12 Tagen".
String? healthPreventionStatus(AppLocalizations l, PreventionDue? due) =>
    due == null
    ? null
    : '${due.typeName} · ${preventionDueText(l, due.daysLeft)}';

/// The day of the latest report, and how many of its values stand out.
String? healthLabStatus(AppLocalizations l, LabReport? lab, DateTime today) {
  if (lab == null) return null;
  final date = labDayText(lab.reportDate, today);
  final outside = lab.outsideCount;
  return outside > 0 ? '$date · ${l.healthLabAbnormal(outside)}' : date;
}

/// "Laufen · 18.12.".
String? healthActivityStatus(
  AppLocalizations l,
  Activity? activity,
  DateTime today,
) => activity == null
    ? null
    : '${activityTypeLabel(l, activity.type)} · '
          '${_day(activity.performedAt, today)}';

/// "Heute: 1.250 kcal".
String? healthNutritionStatus(AppLocalizations l, num? kcal) => kcal == null
    ? null
    : '${l.nutritionTodayTitle}: ${healthNumber(l, kcal.round())} '
          '${l.nutritionUnitKcal}';

/// "Fastenzeit: 5 Std. 12 Min.".
String? healthFastingStatus(AppLocalizations l, int? minutes) => minutes == null
    ? null
    : '${l.fastingElapsed}: ${fastingDuration(l, minutes)}';

/// "Zyklustag 12 · Follikelphase", or that a pregnancy is on.
String? healthCycleStatus(AppLocalizations l, CycleForecast? forecast) {
  if (forecast == null) return null;
  if (forecast.isPregnant) return l.cyclePregnancyTitle;
  final day = forecast.cycleDay;
  if (!forecast.hasData || day == null) return null;
  return l.healthOverviewCycleDay(
    day,
    cyclePhaseText(l, forecast.phase ?? CyclePhase.follicular),
  );
}
