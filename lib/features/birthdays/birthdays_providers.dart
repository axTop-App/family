import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/areas/area_providers.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/birthdays/birthday_draft.dart';
import '../../core/birthdays/birthday_writer.dart';
import '../../core/birthdays/birthdays_held.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../l10n/app_localizations.dart';

/// The photos of the birthdays the device holds, decoded once for every
/// state of the rows, so that a list does not decode them on every build.
final birthdayPhotosProvider = Provider<Map<int, Uint8List>>(
  (ref) => ref.watch(birthdaysHeldProvider)?.photos ?? const {},
);

/// Changes birthdays on the server; `null` while nobody is signed in.
final birthdayWriterProvider = Provider<BirthdayWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return BirthdayWriter(
    api: api,
    store: ref.watch(areaStoreProvider),
    refresh: () => ref.read(syncProvider.notifier).syncNow(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// Whether anniversaries, memorial days and whom a day concerns can be
/// filed: the birthdays the device holds tell it, or the server is asked.
final yearlyDayKindsProvider = FutureProvider.autoDispose<bool>((ref) async {
  final named = ref.watch(
    birthdaysHeldProvider.select((held) => held?.namesKinds ?? false),
  );
  if (named) return true;
  return await ref.watch(birthdayWriterProvider)?.offersKinds() ?? false;
});

/// What the app says when a change to a birthday did not go through.
String birthdayFailureText(AppLocalizations l, BirthdayFailure failure) =>
    switch (failure) {
      BirthdayFailure.offline => l.noteFailOffline,
      BirthdayFailure.unanswered => l.noteFailUnanswered,
      BirthdayFailure.temporary => l.noteFailTemporary,
      BirthdayFailure.signedOut => l.noteFailSignedOut,
      BirthdayFailure.readOnly => l.birthdayFailReadOnly,
      BirthdayFailure.noAccess => l.birthdayFailNoAccess,
      BirthdayFailure.gone => l.birthdayGone,
      BirthdayFailure.invalid => l.contactFailInvalid,
      BirthdayFailure.refused => l.noteFailRefused,
      BirthdayFailure.contactsDenied => l.birthdayFailContactsDenied,
      BirthdayFailure.contactTaken => l.birthdayFailContactTaken,
      BirthdayFailure.memberNotLinkable => l.birthdayFailMemberNotLinkable,
      BirthdayFailure.contactMissing => l.birthdayFailContactMissing,
      BirthdayFailure.personMissing => l.birthdayFailPersonMissing,
    };

/// [minutes] in the largest unit that goes into them whole.
String birthdayDuration(AppLocalizations l, int minutes) {
  final abs = minutes.abs();
  return abs % 10080 == 0
      ? l.birthdayDurationWeeks(abs ~/ 10080)
      : abs % 1440 == 0
      ? l.birthdayDurationDays(abs ~/ 1440)
      : abs % 60 == 0
      ? l.birthdayDurationHours(abs ~/ 60)
      : l.birthdayDurationMinutes(abs);
}

/// A number of a reminder unit as the server names it.
String birthdayUnitAmount(AppLocalizations l, int amount, String unit) =>
    switch (unit) {
      'minutes' => l.birthdayDurationMinutes(amount),
      'hours' => l.birthdayDurationHours(amount),
      'weeks' => l.birthdayDurationWeeks(amount),
      _ => l.birthdayDurationDays(amount),
    };

/// The name of a choice of the reminder: a preset, or a stored value no
/// preset names, by what it does.
String birthdayReminderLabel(AppLocalizations l, String offset) =>
    switch (offset) {
      '' => l.birthdayReminderNone,
      '0' => l.birthdayReminderOnDay,
      '1440' => l.birthdayReminder1Day,
      '2880' => l.birthdayReminder2Days,
      '10080' => l.birthdayReminder1Week,
      'custom' => l.birthdayReminderCustom,
      _ =>
        reminderMinutes(offset) < 0
            ? l.birthdayReminderAfterNoon(
                birthdayDuration(l, reminderMinutes(offset)),
              )
            : l.birthdayReminderBefore(
                birthdayDuration(l, reminderMinutes(offset)),
              ),
    };

/// The choices of the reminder for [shown]: the presets, and a stored value
/// no preset names before "custom".
List<String> birthdayReminderChoices(String shown) => [
  for (final preset in birthdayReminderPresets) ...[
    if (preset == 'custom' && !birthdayReminderPresets.contains(shown)) shown,
    preset,
  ],
];
