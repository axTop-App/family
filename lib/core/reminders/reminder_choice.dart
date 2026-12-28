// What a person chose to be reminded with, and the sums between a moment a
// thing is due or starts, a lead time and the moment to remind at. The
// server keeps only moments and knows nothing of lead times; the web app
// works a lead time out each time it shows a reminder. Tasks and
// appointments do the same sums here, so that both show the same choice for
// the same reminder.

/// The lead times a person can choose from, as in the web app: at the
/// moment a task is due or an appointment starts, and 15 minutes, 1 hour,
/// 1 day, 2 days, 1 week and 2 weeks before it.
const reminderLeads = [
  Duration.zero,
  Duration(minutes: 15),
  Duration(hours: 1),
  Duration(days: 1),
  Duration(days: 2),
  Duration(days: 7),
  Duration(days: 14),
];

final _leadKeys = {
  for (final (index, key) in const [
    'atDue',
    'min15',
    'hour1',
    'day1',
    'day2',
    'week1',
    'week2',
  ].indexed)
    reminderLeads[index]: key,
};

/// The name [lead] goes by in the texts of the app.
String reminderLeadKey(Duration lead) => _leadKeys[lead] ?? 'other';

/// What a person chose for a reminder.
sealed class ReminderChoice {
  const ReminderChoice();
}

class NoReminder extends ReminderChoice {
  const NoReminder();

  @override
  bool operator ==(Object other) => other is NoReminder;

  @override
  int get hashCode => 0;
}

/// One of [reminderLeads] before a task is due or an appointment starts.
/// It moves with that moment.
class LeadReminder extends ReminderChoice {
  const LeadReminder(this.lead);

  final Duration lead;

  @override
  bool operator ==(Object other) => other is LeadReminder && other.lead == lead;

  @override
  int get hashCode => lead.hashCode;

  @override
  String toString() => 'LeadReminder($lead)';
}

/// A moment of its own. It stays where it is when the task or the
/// appointment moves.
class MomentReminder extends ReminderChoice {
  MomentReminder(DateTime at) : at = at.toUtc();

  final DateTime at;

  @override
  bool operator ==(Object other) =>
      other is MomentReminder && other.at.isAtSameMomentAs(at);

  @override
  int get hashCode => at.millisecondsSinceEpoch.hashCode;

  @override
  String toString() => 'MomentReminder($at)';
}

/// The moment [choice] stands for where [due] is the moment a task is due
/// or an appointment starts; `null` for no reminder and for a lead time
/// without such a moment.
DateTime? momentOf(ReminderChoice choice, DateTime? due) => switch (choice) {
  NoReminder() => null,
  LeadReminder(:final lead) => due?.subtract(lead),
  MomentReminder(:final at) => at,
};

/// Whether [moment] can still be chosen at [now]: a reminder in the past is
/// neither offered nor accepted.
bool isStillAhead(DateTime? moment, DateTime now) =>
    moment != null && moment.isAfter(now);

/// The choice a stored reminder at [remindAt] shows as, where [due] is the
/// moment a task is due or an appointment starts.
///
/// As in the web app a lead time only matches to the millisecond, and a
/// distance that rounds to no minute at all counts as "at the due moment".
/// Everything else is a moment of its own, also one after that moment.
ReminderChoice choiceFor({
  required DateTime? due,
  required DateTime? remindAt,
}) {
  if (remindAt == null) return const NoReminder();
  if (due == null) return MomentReminder(remindAt);
  final distance = due.difference(remindAt);
  if (reminderLeads.contains(distance)) return LeadReminder(distance);
  // Rounds a half up, as the web app's `Math.round` does.
  final minutes = (distance.inMilliseconds / 60000 + 0.5).floor();
  return minutes == 0
      ? const LeadReminder(Duration.zero)
      : MomentReminder(remindAt);
}
