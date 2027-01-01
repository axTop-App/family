import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/areas/area_providers.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/health/health.dart';
import '../../core/health/health_failure.dart';
import '../../core/health/health_writer.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../core/look/clock.dart';

/// Files doses and measurements on the server; `null` while nobody is
/// signed in. One for as long as the sign-in holds, because it remembers
/// what it took off the stock.
final healthWriterProvider = Provider<HealthWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return HealthWriter(
    api: api,
    store: ref.watch(areaStoreProvider),
    refresh: () => ref.read(syncProvider.notifier).syncNow(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// What the app says when a change in the health area did not go through.
String healthFailureText(AppLocalizations l, HealthFailure failure) =>
    switch (failure) {
      HealthFailure.offline => l.noteFailOffline,
      HealthFailure.unanswered => l.noteFailUnanswered,
      HealthFailure.temporary => l.noteFailTemporary,
      HealthFailure.signedOut => l.noteFailSignedOut,
      HealthFailure.readOnly => l.healthFailReadOnly,
      HealthFailure.noAccess => l.healthFailNoAccess,
      HealthFailure.notYours => l.healthFailNotYours,
      HealthFailure.gone => l.healthFailGone,
      HealthFailure.invalidOrder => l.healthFaultBpOrder,
      HealthFailure.outOfRange => l.healthFaultRange,
      HealthFailure.invalidUnit => l.healthFailInvalidUnit,
      HealthFailure.typeGone => l.preventionRecFailTypeGone,
      HealthFailure.noServings => l.recipeAteNeedsServings,
      HealthFailure.recipeGone => l.recipeFailGone,
      HealthFailure.noRecipes => l.recipeFailNoAccess,
      HealthFailure.invalid => l.inventoryFailInvalid,
      HealthFailure.refused => l.noteFailRefused,
    };

String vitalFaultText(AppLocalizations l, VitalFault fault) => switch (fault) {
  VitalFault.missing => l.healthFaultMissing,
  VitalFault.notANumber => l.healthFaultNumber,
  VitalFault.outOfRange => l.healthFaultRange,
  VitalFault.bpOrder => l.healthFaultBpOrder,
  VitalFault.noteTooLong => l.inventoryFaultTooLong,
};

String vitalTypeName(AppLocalizations l, String type) => switch (type) {
  'bp' => l.healthVitalBp,
  'weight' => l.healthVitalWeight,
  'temp' => l.healthVitalTemp,
  'glucose' => l.healthVitalGlucose,
  'spo2' => l.healthVitalSpo2,
  'height' => l.healthVitalHeight,
  'head_circumference' => l.healthVitalHead,
  'sleep' => l.healthVitalSleep,
  'mood' => l.healthVitalMood,
  _ => type,
};

/// A number as a person reads it: without digits it does not need.
String healthNumber(AppLocalizations l, num value) =>
    NumberFormat.decimalPattern(numberLocale(l.localeName)).format(value);

/// A step of the mood in words.
String moodText(AppLocalizations l, int level) => switch (level) {
  1 => l.healthMood1,
  2 => l.healthMood2,
  3 => l.healthMood3,
  4 => l.healthMood4,
  _ => l.healthMood5,
};

/// What was measured, with its unit: "81,4 kg", "128/82 mmHg"; sleep in
/// hours and minutes, the mood in words.
String vitalValueText(AppLocalizations l, Vital vital) {
  final first = vital.value;
  final second = vital.value2;
  if (first != null && vital.type == 'mood') {
    return moodText(l, moodLevel(first));
  }
  if (first != null && vital.type == 'sleep' && (vital.unit ?? 'h') == 'h') {
    final parts = sleepParts(first);
    return parts.minutes == 0
        ? l.healthSleepHours(parts.hours)
        : l.healthSleepValue(parts.hours, parts.minutes);
  }
  final value = first == null
      ? '–'
      : vital.type == 'bp' && second != null
      ? '${healthNumber(l, first)}/${healthNumber(l, second)}'
      : healthNumber(l, first);
  final unit = vital.unit;
  if (unit == null) return value;
  return unit == '%' ? '$value %' : '$value $unit';
}

/// When something was measured, seen from [now]: "Heute 08:15",
/// "27. Nov. 07:10".
String vitalWhenText(AppLocalizations l, DateTime at, DateTime now) {
  final days = DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(at.year, at.month, at.day)).inDays;
  final day = switch (days) {
    0 => l.today,
    1 => l.yesterday,
    _ =>
      at.year == now.year
          ? DateFormat.MMMd(l.localeName).format(at)
          : DateFormat.yMMMd(l.localeName).format(at),
  };
  return '$day ${clockText(at, l.localeName)}';
}

/// The plan of a medication in words: "täglich 08:00, 20:00 · Sa 23:30".
String planText(AppLocalizations l, Medication medication) {
  // The first of January 2024 was a Monday.
  String dayName(int index) =>
      DateFormat.E(l.localeName).format(DateTime.utc(2024, 1, 1 + index));
  return [
    for (final part in planOf(medication))
      if (part.daysMask case final mask?)
        l.healthPlanDays(
          [
            for (var day = 0; day < 7; day++)
              if ((mask >> day) & 1 == 1) dayName(day),
          ].join(', '),
          _times(l, part.times),
        )
      else
        l.healthPlanDaily(_times(l, part.times)),
  ].join(' · ');
}

String _times(AppLocalizations l, List<DoseSchedule> times) => [
  for (final time in times)
    clockText(DateTime.utc(2024, 1, 1, time.hour, time.minute), l.localeName),
].join(', ');
