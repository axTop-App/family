import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/calendar/event_icons.dart';
import '../../core/calendar/event_time.dart';
import '../../core/db/database.dart';
import '../../core/icons/lucide.dart';
import '../../core/widgets/common.dart';
import '../../core/look/clock.dart';
import '../../core/places/place.dart';
import '../tasks/tasks_screen.dart' show AvatarStack;
import 'event_look.dart';

/// The colour an appointment is marked with; the app's own where neither
/// the appointment nor its people nor its calendar bring one.
Color eventTone(BuildContext context, CalendarEventRow event) => parseHexColor(
  eventColor(event) ?? '',
  fallback: Theme.of(context).colorScheme.primary,
);

/// The first and the last day of an appointment of several days: "28. Nov.
/// – 2. Dez.", with the times where it has them: "25. Nov., 22:00 – 26.
/// Nov., 02:00".
String dayRangeLabel(String locale, EventSpan span) {
  final day = DateFormat.MMMd(locale);
  final start = span.startClock;
  final end = span.endClock;
  if (start != null && end != null) {
    String moment(DateTime at) => dayAndClock(day, at, locale);
    if (span.endDay != null) {
      return '${moment(start)} – ${day.format(parseDay(span.lastDay)!)}';
    }
    return '${moment(start)} – ${moment(end)}';
  }
  final first = parseDay(span.firstDay);
  final last = parseDay(span.lastDay);
  if (first == null || last == null) return '';
  return '${day.format(first)} – ${day.format(last)}';
}

/// The people of an appointment as overlapping initials.
class EventPeople extends StatelessWidget {
  const EventPeople({super.key, required this.people});

  final List<EventPerson> people;

  @override
  Widget build(BuildContext context) {
    return AvatarStack(
      members: [
        for (final person in people)
          MemberRow(
            id: person.id,
            displayName: person.name,
            avatarColor: person.color ?? '',
          ),
      ],
    );
  }
}

/// One appointment in a list of a day. Calendar and "Today" show the same
/// line, so an appointment looks the same wherever it turns up.
/// Where the title of an [EventTile] begins: behind its bar of colour.
const eventTileIndent = 36.0;

class EventTile extends StatelessWidget {
  const EventTile({
    super.key,
    required this.event,
    required this.day,
    required this.now,
    this.rangeForSeveralDays = false,
  });

  final PlacedEvent event;

  /// The day the line stands under; it decides what the line says about
  /// the time.
  final String day;
  final DateTime now;

  /// In a list that names an appointment of several days once: its first
  /// and last day instead of what it does on [day].
  final bool rangeForSeveralDays;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final row = event.event;
    final span = event.span;
    final cancelled = isCancelled(row);
    // Only what lies behind on this very day steps back; a day in the past
    // is over as a whole and needs no telling.
    final over = day == dayOfClock(now) && isOver(span, now);
    final faded = over || cancelled;
    final muted = scheme.onSurfaceVariant;
    final people = assigneesOf(row);
    final place = placeText(row.location);

    final tone = eventTone(context, row).withValues(alpha: faded ? 0.35 : 1);
    final glyph = ownEventIcon(row.icon);
    final title = eventTitle(l, row, span.firstDay);
    final titleStyle = TextStyle(
      color: faded ? muted : null,
      decoration: cancelled ? TextDecoration.lineThrough : null,
    );

    final time = rangeForSeveralDays && span.severalDays
        ? dayRangeLabel(l.localeName, span)
        : timeOnDayLabel(l, timeOnDay(span, day));

    return ListTile(
      contentPadding: const EdgeInsets.only(left: 16, right: 16),
      leading: Container(
        width: 4,
        height: 40,
        decoration: BoxDecoration(
          color: tone,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      minLeadingWidth: 4,
      title: glyph == null
          ? Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: titleStyle,
            )
          : Text.rich(
              TextSpan(
                children: [
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: LucideIcon(
                        glyph,
                        size: 18,
                        color: tone,
                        extra: true,
                      ),
                    ),
                  ),
                  TextSpan(text: title),
                ],
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: titleStyle,
            ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(
          [
            if (cancelled) l.eventCancelled,
            time,
            if (place.isNotEmpty) place,
          ].join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: cancelled ? scheme.error : muted,
          ),
        ),
      ),
      trailing:
          people.isEmpty &&
              row.recurrenceRule == null &&
              row.hasReminder != true
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // A reminder of the signed-in person will go off for it.
                if (row.hasReminder == true)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      Icons.notifications_outlined,
                      size: 16,
                      color: muted,
                      semanticLabel: l.reminderBell,
                    ),
                  ),
                if (row.recurrenceRule != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      Icons.repeat,
                      size: 16,
                      color: muted,
                      semanticLabel: l.eventRepeats,
                    ),
                  ),
                if (people.isNotEmpty) EventPeople(people: people),
              ],
            ),
      onTap: () => context.push(eventRoute(row), extra: row),
    );
  }
}
