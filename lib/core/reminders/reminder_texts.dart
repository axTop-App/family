import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../look/app_look.dart' show chosenAppLanguage;
import 'reminder_origins.dart';
import 'server_reminder.dart';

/// The words of one notification. They are fixed when it is planned: no code
/// of the app runs at the moment it fires.
class ReminderWording {
  const ReminderWording({required this.title, required this.body});

  /// The area the reminder comes from, as the web app names it.
  final String title;

  /// What the reminder is about.
  final String body;
}

/// The texts of the app in the language of the device, without a screen.
/// The background has no widget tree to ask.
/// Where the person chose a language for the app, that one.
AppLocalizations reminderLocalizations([List<Locale>? deviceLocales]) {
  final chosen = chosenAppLanguage;
  final wanted =
      deviceLocales ??
      [
        if (chosen != null) Locale(chosen),
        ...PlatformDispatcher.instance.locales,
      ];
  for (final locale in wanted) {
    for (final supported in AppLocalizations.supportedLocales) {
      if (supported.languageCode == locale.languageCode) {
        return lookupAppLocalizations(supported);
      }
    }
  }
  // The same choice the app itself makes for a language it does not speak.
  return lookupAppLocalizations(AppLocalizations.supportedLocales.first);
}

String reminderLabelText(AppLocalizations l, ReminderLabel label) =>
    switch (label) {
      ReminderLabel.tasks => l.navTasks,
      ReminderLabel.calendar => l.moduleCalendar,
      ReminderLabel.subscriptions => l.reminderLabelSubscriptions,
      ReminderLabel.inventory => l.moduleInventory,
      ReminderLabel.pantry => l.modulePantry,
      ReminderLabel.cycle => l.reminderLabelCycle,
      ReminderLabel.schedule => l.moduleSchedule,
      ReminderLabel.waste => l.moduleWaste,
      ReminderLabel.documents => l.moduleDocuments,
      ReminderLabel.prevention => l.reminderLabelPrevention,
      ReminderLabel.fasting => l.reminderLabelFasting,
      ReminderLabel.shopping => l.navShopping,
      ReminderLabel.meals => l.moduleMeals,
      ReminderLabel.generic => l.reminderGeneric,
    };

String reminderChannelName(AppLocalizations l, ReminderChannel channel) =>
    switch (channel) {
      ReminderChannel.tasks => l.navTasks,
      ReminderChannel.calendar => l.moduleCalendar,
      ReminderChannel.household => l.reminderChannelHousehold,
      ReminderChannel.health => l.moduleHealth,
      ReminderChannel.summary => l.dailySummaryTitle,
    };

String reminderChannelDescription(
  AppLocalizations l,
  ReminderChannel channel,
) => switch (channel) {
  ReminderChannel.tasks => l.reminderChannelTasksDescription,
  ReminderChannel.calendar => l.reminderChannelCalendarDescription,
  ReminderChannel.household => l.reminderChannelHouseholdDescription,
  ReminderChannel.health => l.reminderChannelHealthDescription,
  ReminderChannel.summary => l.dailySummaryChannelDescription,
};

/// Title and body of the notification for [reminder], worded like the web
/// app words its own reminders.
///
/// Needs the date symbols of [l]'s language (`initializeDateFormatting`).
ReminderWording describeReminder(AppLocalizations l, ServerReminder reminder) {
  final origin = reminderOriginOf(reminder.entityType);
  return ReminderWording(
    title: reminderLabelText(l, origin.label),
    body: _body(l, reminder),
  );
}

String _body(AppLocalizations l, ServerReminder r) {
  switch (r.entityType) {
    case 'shopping_move_returned':
      final notice = r.moveNotice;
      if (notice == null) break;
      return notice.waited
          ? l.reminderMoveWaited(
              notice.item,
              notice.targetList,
              notice.backList,
            )
          : l.reminderMoveRefused(
              notice.item,
              notice.backList,
              notice.targetList,
            );
    case 'fasting_goal':
      return l.reminderFastingGoal;
    case 'fasting_next_start':
      return l.reminderFastingNext;
    case 'cycle_log_nudge':
      return l.reminderCycleLogNudge;
    case 'cycle_period':
      final day = _day(l, r);
      if (!r.partnerCycle) return l.reminderCycleNextPeriod(day);
      final name = r.cycleOwnerName;
      // Without the name the text must not fall back to "next period": that
      // would claim the period is the reader's own.
      return name == null
          ? l.reminderCyclePartnerNeutral(day)
          : l.reminderCyclePartner(name, day);
    case 'health_prevention_due':
      final subject = r.preventionSubjectName;
      if (subject != null) return l.reminderPreventionFor(r.title, subject);
  }
  return r.title;
}

/// The cycle kinds carry a day where the others carry a name.
String _day(AppLocalizations l, ServerReminder r) {
  final day = DateTime.tryParse(r.title);
  if (day == null) return r.title;
  final sameYear = day.year == r.firesAt.toLocal().year;
  return (sameYear
          ? DateFormat.MMMMd(l.localeName)
          : DateFormat.yMMMMd(l.localeName))
      .format(day);
}
