import 'package:material_ui/material_ui.dart';

import '../reminders/reminder_choice.dart';
import 'common.dart';

/// What the sheet answers when the person wants to name a moment of their
/// own, which takes two more questions (see [pickReminderMoment]).
const reminderOwnMoment = #ownMoment;

/// The choices for a reminder, each with the moment it comes to where
/// [anchor] is the moment a task is due or an appointment starts. Answers
/// with a [ReminderChoice] or [reminderOwnMoment].
class ReminderSheet extends StatelessWidget {
  const ReminderSheet({
    super.key,
    required this.title,
    required this.leadLabel,
    required this.current,
    required this.anchor,
    required this.now,
    this.offerNone = true,
    this.taken = const {},
    this.shorterThan,
    this.note,
  });

  final String title;

  /// What a lead time is called: "at the due moment" for a task, "at the
  /// start" for an appointment.
  final String Function(Duration lead) leadLabel;
  final ReminderChoice? current;
  final DateTime? anchor;
  final DateTime now;

  /// Whether "none" is one of the choices. Where a thing has several
  /// reminders, one is taken away instead.
  final bool offerNone;

  /// Lead times that are chosen already and cannot be chosen a second time.
  final Set<Duration> taken;

  /// Leads of this long or longer are left out but for the chosen one: they
  /// would be over before they can ring. `null` for all.
  final Duration? shorterThan;

  /// Something to say below the choices, for example why none can be made.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final current = this.current;
    final anchor = this.anchor;
    final note = this.note;

    Widget option({
      required String title,
      required bool selected,
      required Object answer,
      DateTime? moment,
      bool enabled = true,
    }) => ListTile(
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
      ),
      title: Text(title),
      subtitle: moment == null ? null : Text(formatMoment(context, moment)),
      enabled: enabled,
      onTap: () => Navigator.of(context).pop(answer),
    );

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(title, style: theme.textTheme.titleMedium),
            ),
            if (offerNone)
              option(
                title: l.taskReminderNone,
                selected: current is NoReminder,
                answer: const NoReminder(),
              ),
            for (final lead in reminderLeads)
              if (current == LeadReminder(lead) ||
                  lead < (shorterThan ?? const Duration(days: 366)))
                option(
                  title: leadLabel(lead),
                  selected: current == LeadReminder(lead),
                  answer: LeadReminder(lead),
                  moment: anchor?.subtract(lead),
                  // What is over can no longer be chosen, nor what is chosen
                  // already.
                  enabled:
                      isStillAhead(anchor?.subtract(lead), now) &&
                      (current == LeadReminder(lead) || !taken.contains(lead)),
                ),
            option(
              title: l.taskReminderOwnMomentChoose,
              selected: current is MomentReminder,
              answer: reminderOwnMoment,
              moment: current is MomentReminder ? current.at : null,
              enabled: anchor != null,
            ),
            if (note != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Text(
                  note,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Asks for a day and a time of the person's own choosing, on this device's
/// clock, starting at [initial]. `null` when the person backed out, and when
/// the moment is not ahead any more or lies after [notAfter]: the app says
/// so and takes nothing.
Future<DateTime?> pickReminderMoment(
  BuildContext context, {
  required DateTime initial,
  DateTime? notAfter,
  String? tooLate,
}) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final now = DateTime.now();
  final start = initial.isBefore(now) ? now : initial;

  final day = await showDatePicker(
    context: context,
    initialDate: start,
    firstDate: DateTime(now.year, now.month, now.day),
    lastDate: DateTime(now.year + 10),
  );
  if (day == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(start),
  );
  if (time == null) return null;
  final at = DateTime(day.year, day.month, day.day, time.hour, time.minute);
  if (!isStillAhead(at, DateTime.now())) {
    messenger.showSnackBar(SnackBar(content: Text(l.taskReminderPast)));
    return null;
  }
  if (notAfter != null && at.isAfter(notAfter)) {
    messenger.showSnackBar(
      SnackBar(content: Text(tooLate ?? l.taskReminderPast)),
    );
    return null;
  }
  return at;
}
