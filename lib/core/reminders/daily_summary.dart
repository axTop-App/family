import 'dart:convert';

import '../../features/tasks/tasks_repository.dart' show TaskStatus, decodeIds;
import '../../l10n/app_localizations.dart';
import '../calendar/calendar_window.dart';
import '../calendar/event_people.dart';
import '../calendar/event_time.dart';
import '../db/database.dart';
import '../look/clock.dart';
import '../time/household_time.dart';
import 'reminder_notifier.dart';
import 'reminder_origins.dart';

// The daily summary: once a day the appointments and the tasks due, at the
// time the account chose. The server keeps the choice and sends it to
// browsers and channels only; a device plans the same message itself, from
// what it holds, for the days ahead.

/// The kind the notification carries where a reminder names its area.
const dailySummaryKind = 'daily_summary';

/// Where the device keeps the choice as last read, and what it has handed
/// to the system.
const dailySummaryKey = 'daily_summary';
const dailySummaryPlannedKey = 'daily_summary_planned';

/// How many days ahead are planned. Each sync plans them anew; a device
/// that stays without one for longer shows none rather than an old one.
const dailySummaryDays = 7;

/// So many appointments and so many tasks are named, the rest is a number;
/// as the server's own message.
const _maxNamed = 6;
const _maxTitle = 80;

/// What the account chose (`/push/daily-summary`).
class DailySummary {
  const DailySummary({this.enabled = false, this.time = '07:00', this.locale});

  /// `{data: …}` of an answer or what the device kept; `null` for anything
  /// else.
  static DailySummary? of(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is! Map<String, dynamic>) return null;
    final time = data['time'];
    return DailySummary(
      enabled: data['enabled'] == true,
      time: time is String && _clock.hasMatch(time) ? time : '07:00',
      locale: data['locale'] is String ? data['locale'] as String : null,
    );
  }

  static DailySummary? decode(String? kept) {
    if (kept == null) return null;
    try {
      return of(jsonDecode(kept));
    } on FormatException {
      return null;
    }
  }

  static final _clock = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

  final bool enabled;

  /// `HH:MM` on the household's clock.
  final String time;

  /// The language the server words its own messages in.
  final String? locale;

  int get hour => int.parse(time.substring(0, 2));
  int get minute => int.parse(time.substring(3));

  String encode() => jsonEncode({
    'data': {'enabled': enabled, 'time': time, 'locale': locale},
  });
}

/// The message of one day.
class DaySummary {
  const DaySummary({required this.day, required this.at, required this.body});

  /// `YYYY-MM-DD` of the household.
  final String day;
  final DateTime at;
  final String body;

  /// The number of the notification. Reminders count up from 1; below zero
  /// no reminder gets in the way, and a day keeps its number.
  int get id =>
      -1 -
      DateTime.parse('${day}T00:00:00Z').millisecondsSinceEpoch ~/
          Duration.millisecondsPerDay;

  ReminderNotification notification(AppLocalizations l) =>
      ReminderNotification.of(
        PlannedReminderRow(
          id: id,
          entityType: dailySummaryKind,
          entityId: 0,
          entityTitle: '',
          firesAt: at,
          title: l.dailySummaryTitle,
          body: body,
          locale: l.localeName,
          channel: ReminderChannel.summary.name,
          target: '/today',
          state: '',
        ),
      );
}

String _cut(String title) {
  final plain = title.replaceAll(RegExp(r'\s+'), ' ').trim();
  final signs = plain.runes.toList();
  return signs.length > _maxTitle
      ? '${String.fromCharCodes(signs.take(_maxTitle - 3))}...'
      : plain;
}

List<String> _named(List<String> all) => all.length > _maxNamed
    ? [...all.take(_maxNamed), '+${all.length - _maxNamed}']
    : all;

/// The messages of the days ahead of [now], in the words of [l]: what is
/// [me]'s or nobody's. A day with nothing in it has none, and neither has a
/// day whose time has passed.
List<DaySummary> daySummaries({
  required DailySummary summary,
  required Iterable<CalendarEventRow> events,
  required Iterable<TaskRow> tasks,
  required int me,
  required DateTime now,
  required AppLocalizations l,
  required HouseholdFormats formats,
  String? zone,
  int days = dailySummaryDays,
}) {
  if (!summary.enabled) return const [];
  DateTime wall(DateTime instant) => wallClockAt(instant, zone: zone);
  final mine = placeEvents(
    [
      for (final event in events)
        if (event.providerStatus?.toUpperCase() != 'CANCELLED')
          if (peopleOf(event) case final people
              when people.isEmpty || people.contains(me))
            event,
    ],
    zone: zone,
    clock: wall,
  );
  final open = [
    for (final task in tasks)
      if (task.parentId == null &&
          !task.pendingDelete &&
          task.status != TaskStatus.done &&
          task.dueDate != null)
        if (decodeIds(task.assigneeIds) case final people
            when people.isEmpty || people.contains(me))
          task,
  ];
  final today = dayOfClock(wall(now));
  return [
    for (var ahead = 0; ahead <= days; ahead++)
      if (_daySummary(
            day: shiftDay(today, ahead),
            summary: summary,
            events: mine,
            tasks: open,
            l: l,
            formats: formats,
            zone: zone,
          )
          case final message? when message.at.isAfter(now))
        message,
  ];
}

DaySummary? _daySummary({
  required String day,
  required DailySummary summary,
  required List<PlacedEvent> events,
  required List<TaskRow> tasks,
  required AppLocalizations l,
  required HouseholdFormats formats,
  required String? zone,
}) {
  final date = DateTime.parse(day);
  final at = wallTimeInstant(
    date.year,
    date.month,
    date.day,
    hour: summary.hour,
    minute: summary.minute,
    zone: zone,
  );
  final lines = <String>[];
  for (final event in eventsOn(day, events)) {
    final span = event.span;
    final title = _cut(event.event.title);
    if (span.allDay) {
      lines.add(title);
      continue;
    }
    // Over by the time the message comes.
    if (!(span.end ?? span.start!).isAfter(at)) continue;
    lines.add(
      span.firstDay == day
          ? '${clockText(span.startClock!, l.localeName, formats)} $title'
          : title,
    );
  }
  final due = [
    for (final task in tasks)
      if (task.dueDate == day &&
          (task.startDate == null || task.startDate!.compareTo(day) <= 0))
        task,
  ];
  // Those with a time first, by it, as the server lists them.
  due.sort((a, b) {
    final byTime = (a.dueTime ?? '99').compareTo(b.dueTime ?? '99');
    return byTime != 0
        ? byTime
        : (a.serverId ?? a.id).compareTo(b.serverId ?? b.id);
  });
  final shown = _named(lines);
  if (due.isNotEmpty) {
    shown.add(
      l.dailySummaryTasks(
        _named([for (final task in due) _cut(task.title)]).join(', '),
      ),
    );
  }
  return shown.isEmpty
      ? null
      : DaySummary(day: day, at: at, body: shown.join('\n'));
}
