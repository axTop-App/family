import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/look/clock.dart';
import '../../core/tasks/task_history.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'tasks_screen.dart' show MemberAvatar;

/// Who did it, as the web app names them: the person, else "Via sync" for a
/// reminder app, else that they are no longer in the household.
String completionPerson(AppLocalizations l, TaskCompletion entry) =>
    entry.personName ??
    (entry.viaSync ? l.taskHistoryViaSync : l.taskHistoryUnknownMember);

/// "ticked off by …" when somebody ticked it off for the person.
String? completionTickedBy(AppLocalizations l, TaskCompletion entry) =>
    entry.tickedForSomebody
    ? l.taskHistoryTickedBy(entry.userName ?? l.taskHistoryUnknownMember)
    : null;

/// "Heute", "Gestern" or the weekday with the date, as the web app heads a
/// day of the history.
String historyDayLabel(BuildContext context, DateTime moment) {
  final l = context.l10n;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(moment.year, moment.month, moment.day);
  final diff = day.difference(today).inDays;
  if (diff == 0) return l.today;
  if (diff == -1) return l.yesterday;
  final locale = Localizations.localeOf(context).toLanguageTag();
  return day.year == now.year
      ? DateFormat.MMMMEEEEd(locale).format(day)
      : DateFormat.yMMMMEEEEd(locale).format(day);
}

String historyClock(BuildContext context, DateTime moment) =>
    clockText(moment, Localizations.localeOf(context).toLanguageTag());

/// The completions grouped by the day they fall on, newest first.
List<(DateTime, List<TaskCompletion>)> completionsByDay(
  List<TaskCompletion> entries,
) {
  final days = <DateTime, List<TaskCompletion>>{};
  for (final entry in entries) {
    final at = entry.completedAt;
    days.putIfAbsent(DateTime(at.year, at.month, at.day), () => []).add(entry);
  }
  return [for (final e in days.entries) (e.key, e.value)];
}

/// One completion in the history: who, the task, the time.
class CompletionTile extends StatelessWidget {
  const CompletionTile({
    super.key,
    required this.entry,
    this.member,
    this.onTap,
  });

  final TaskCompletion entry;

  /// The person as the device knows them, for the picture.
  final MemberRow? member;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final by = completionTickedBy(l, entry);
    return ListTile(
      onTap: onTap,
      leading: member != null
          ? MemberAvatar(member: member!, radius: 16)
          : CircleAvatar(
              radius: 16,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              child: Icon(
                entry.viaSync ? Icons.sync : Icons.person_outline,
                size: 18,
                color: muted,
              ),
            ),
      title: Text(entry.title),
      subtitle: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: completionPerson(l, entry)),
            if (by != null) TextSpan(text: ' · $by'),
            if (entry.recurring)
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(Icons.repeat, size: 14, color: muted),
                ),
              ),
          ],
        ),
      ),
      trailing: Text(
        historyClock(context, entry.completedAt),
        style: theme.textTheme.bodySmall?.copyWith(color: muted),
      ),
    );
  }
}
