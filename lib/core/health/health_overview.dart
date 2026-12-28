import 'activities.dart';
import 'cycle_forecast.dart';
import 'health.dart';
import 'labs.dart';
import 'prevention.dart';

/// How many days in a row, back from [today], every planned dose of the
/// medications taken at present was taken (`computeAdherenceStreak` of the
/// web app). A day without a plan is skipped. Today does not end the row
/// while doses are still open; it counts once all are taken. No further
/// back than the device holds doses. A medication that has ended counts up
/// to its last day.
int doseStreak(
  Iterable<Medication> medications,
  DateTime today, {
  int maxDays = healthDoseDays + 1,
}) {
  final current = [
    for (final medication in medications)
      if (medication.active) medication,
  ];
  DateTime dayOf(DateTime at) => DateTime.utc(at.year, at.month, at.day);
  final taken = <DateTime, int>{};
  for (final medication in current) {
    for (final log in medication.logs) {
      final at = log.scheduledAt;
      // A dose taken when needed has no planned time and no plan to keep.
      if (at == null || !log.taken || medication.endedOn(at)) continue;
      taken.update(dayOf(at), (count) => count + 1, ifAbsent: () => 1);
    }
  }
  final last = dayOf(today);
  var streak = 0;
  for (var back = 0; back < maxDays; back++) {
    final day = DateTime.utc(last.year, last.month, last.day - back);
    var planned = 0;
    for (final medication in current) {
      for (final schedule in medication.schedules) {
        if (medication.plannedOn(schedule, day)) planned++;
      }
    }
    if (planned == 0) continue;
    if ((taken[day] ?? 0) >= planned) {
      streak++;
    } else if (back > 0) {
      break;
    }
  }
  return streak;
}

/// The latest of [vitals], whatever its kind; `null` without any.
Vital? latestVital(Iterable<Vital> vitals) {
  Vital? latest;
  for (final vital in vitals) {
    if (latest == null || vital.measuredAt.isAfter(latest.measuredAt)) {
      latest = vital;
    }
  }
  return latest;
}

/// How the parts of the health area stand that only the server knows, for
/// the lines of the overview. Every field is `null` where there is nothing
/// to say, or where it could not be read.
class HealthStatuses {
  const HealthStatuses({
    this.due,
    this.lab,
    this.activity,
    this.kcal,
    this.fastMinutes,
    this.cycle,
  });

  /// The vaccination or check-up that is due next, or longest overdue.
  final PreventionDue? due;

  /// The latest lab report.
  final LabReport? lab;

  /// The latest activity.
  final Activity? activity;

  /// The energy of today's entries; `null` without any.
  final num? kcal;

  /// How long the running fast lasts; `null` when nobody fasts.
  final int? fastMinutes;

  /// Where the cycle stands; `null` where it is off or could not be read.
  final CycleForecast? cycle;
}
