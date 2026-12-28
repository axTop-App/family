import '../reminders/reminder_choice.dart';
import '../time/household_time.dart';
import 'event_draft.dart';
import 'event_scope.dart';
import 'event_time.dart';

// The person's own reminders of an appointment. The server keeps them as
// moments, up to five per person and appointment, and does not move them
// when the appointment moves; whoever saves has to send them along. For a
// single appointment and a whole series they are replaced as a list of
// moments, for one occurrence and for "this and all following" they travel
// with the appointment as lead times in minutes.
//
// A series keeps its reminders at its first start: they remind once, before
// the first appointment. A later occurrence only reminds with reminders of
// its own.

/// How many reminders one person can have at one appointment.
const maxEventReminders = 5;

/// The hour lead times of an appointment of whole days count from, on its
/// first day in the time of the household. The web app and the server use
/// the same.
const _wholeDayAnchorHour = 9;

/// The moment the lead times of an appointment count from, when it starts
/// at [start] as the server writes it: a day, wall-clock time of the
/// household or an instant. `null` when [start] cannot be read.
DateTime? reminderAnchor({
  required String start,
  required bool allDay,
  String? zone,
}) {
  final span = eventSpan(start: start, allDay: allDay, zone: zone);
  if (span == null) return null;
  if (!span.allDay) return span.start;
  final day = wallDay(span.firstDay)!;
  return wallTimeInstant(
    day.year,
    day.month,
    day.day,
    hour: _wholeDayAnchorHour,
    zone: zone,
  );
}

/// The moment the lead times count from for what the form shows.
DateTime draftAnchor(
  EventDraft draft, {
  String? zone,
  Device device = const Device(),
}) {
  if (!draft.allDay) return device.instant(draft.start);
  final nine = draft.start.add(const Duration(hours: _wholeDayAnchorHour));
  return zoneNamed(zone) == null
      ? device.instant(nine)
      : wallTimeInstant(
          nine.year,
          nine.month,
          nine.day,
          hour: nine.hour,
          zone: zone,
        );
}

DateTime _moment(ReminderChoice choice, DateTime anchor) =>
    momentOf(choice, anchor) ?? anchor;

/// What the stored reminders show as in the form, the earliest first: a
/// lead time where one matches, a moment of its own otherwise, also for a
/// lead time the web app made up and for a reminder after the start.
List<ReminderChoice> reminderChoices(
  Iterable<DateTime> stored,
  DateTime? anchor,
) {
  final choices = <ReminderChoice>[];
  final sorted = stored.map((at) => at.toUtc()).toList()..sort();
  for (final at in sorted) {
    final choice = choiceFor(due: anchor, remindAt: at);
    if (!choices.contains(choice)) choices.add(choice);
  }
  return choices;
}

/// The moments [choices] come to where the appointment starts at [anchor],
/// each once, the earliest first.
List<DateTime> reminderMoments(
  Iterable<ReminderChoice> choices,
  DateTime anchor,
) {
  final moments = <int, DateTime>{};
  for (final choice in choices) {
    if (choice is NoReminder) continue;
    final at = _moment(choice, anchor);
    moments[at.millisecondsSinceEpoch] = at;
  }
  return moments.values.toList()..sort();
}

/// [choices] as whole minutes before [anchor], each once, the longest
/// first: the form in which one occurrence takes its reminders. A moment
/// after the start has no lead time and comes out negative.
List<int> reminderLeadMinutes(
  Iterable<ReminderChoice> choices,
  DateTime anchor,
) {
  final minutes = <int>{
    for (final at in reminderMoments(choices, anchor))
      (anchor.difference(at).inSeconds / 60).round(),
  };
  return minutes.toList()..sort((a, b) => b.compareTo(a));
}

/// Why the reminders in the form cannot be saved as they are.
enum ReminderProblem {
  /// More than [maxEventReminders].
  tooMany,

  /// A moment after the start, at one occurrence or at "this and all
  /// following": those take lead times only.
  afterStart,

  /// The same lead times as the series has. The server takes that as no
  /// difference, gives the occurrence no reminder of its own, and nothing
  /// would remind of it.
  sameAsSeries,
}

/// [seriesLeads] are the lead times, in minutes, of the series' own
/// reminders; only [EventScope.thisOnly] needs them.
ReminderProblem? reminderProblem({
  required EventScope scope,
  required bool touched,
  required Iterable<ReminderChoice> choices,
  required DateTime anchor,
  Iterable<int> seriesLeads = const [],
}) {
  final moments = reminderMoments(choices, anchor);
  if (moments.length > maxEventReminders) return ReminderProblem.tooMany;
  final asLeads = scope == EventScope.thisOnly || scope == EventScope.following;
  if (!touched || !asLeads) return null;
  if (moments.any((at) => at.isAfter(anchor))) {
    return ReminderProblem.afterStart;
  }
  if (scope == EventScope.thisOnly) {
    final own = reminderLeadMinutes(choices, anchor).toSet();
    final series = seriesLeads.toSet();
    if (own.isNotEmpty &&
        own.length == series.length &&
        own.containsAll(series)) {
      return ReminderProblem.sameAsSeries;
    }
  }
  return null;
}

/// What a save has to tell the server about the reminders.
sealed class EventReminderChange {
  const EventReminderChange();
}

/// Nothing: they are as they were, or will be once the server has moved or
/// inherited them itself.
final class KeepEventReminders extends EventReminderChange {
  const KeepEventReminders();
}

/// The whole list, to replace what the server keeps for the appointment or
/// the series. An empty list removes every reminder.
final class SetEventReminders extends EventReminderChange {
  const SetEventReminders(this.at);
  final List<DateTime> at;
}

/// Lead times in minutes, to go with the request that changes one
/// occurrence or this and all following ones.
final class OffsetEventReminders extends EventReminderChange {
  const OffsetEventReminders(this.minutes);
  final List<int> minutes;
}

/// Decides what a save sends about the reminders.
///
/// [stored] is what the server keeps, `null` when the device could not read
/// it. [choices] is what the form shows and [touched] whether the person
/// changed it. [anchor] is the moment the lead times count from after the
/// save.
///
/// A single appointment, a new one and a whole series get the list when it
/// differs from [stored]. That is also the case when only the start moved:
/// a lead time keeps its distance, a moment of its own stays. One occurrence
/// and "this and all following" get lead times only when the person changed
/// them; left alone, the server keeps or inherits them.
EventReminderChange eventReminderChange({
  required EventScope scope,
  required List<DateTime>? stored,
  required List<ReminderChoice> choices,
  required bool touched,
  required DateTime anchor,
}) {
  if (scope == EventScope.thisOnly || scope == EventScope.following) {
    return touched
        ? OffsetEventReminders(reminderLeadMinutes(choices, anchor))
        : const KeepEventReminders();
  }
  if (stored == null) return const KeepEventReminders();
  final wanted = reminderMoments(choices, anchor);
  final have = {for (final at in stored) at.toUtc().millisecondsSinceEpoch};
  final same =
      wanted.length == have.length &&
      wanted.every((at) => have.contains(at.millisecondsSinceEpoch));
  return same ? const KeepEventReminders() : SetEventReminders(wanted);
}

/// A moment the way the server takes it in `remind_ats`.
String remindAtStamp(DateTime at) =>
    '${at.toUtc().toIso8601String().substring(0, 19)}Z';
