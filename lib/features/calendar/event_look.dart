import 'package:intl/intl.dart';

import '../../core/birthdays/birthdays.dart' show YearlyDayKind;
import '../../core/calendar/event_people.dart';
import '../../core/calendar/event_time.dart';
import '../../core/db/database.dart';
import '../../core/look/clock.dart';
import '../../l10n/app_localizations.dart';

export '../../core/calendar/event_people.dart';

// How an appointment is named and coloured, wherever it is shown.

/// The colour of an appointment as `#RRGGBB`, picked like the web app does:
/// its own colour; without one that of the first assigned person; then that
/// of the calendar it comes from. `null` leaves it to the app's own colour.
String? eventColor(CalendarEventRow event) {
  String? given(String? color) =>
      color == null || color.trim().isEmpty ? null : color;
  return given(event.color) ??
      given(assigneesOf(event).firstOrNull?.color) ??
      given(event.sourceColor) ??
      given(event.localCalendarColor);
}

/// The title of an appointment on its [day]. Appointments the server makes
/// from the household's birthdays carry a title in the household's
/// language; here they are named in the app's, with the age the person
/// reaches on that day where the year of birth is known.
String eventTitle(AppLocalizations l, CalendarEventRow event, String day) {
  final name = event.birthdayName;
  if (name == null || name.isEmpty) return event.title;
  return occasionTitle(
    l,
    name: name,
    kind: event.birthdayKind,
    date: event.birthdayDate,
    day: day,
  );
}

/// The name of a birthday, a name day or another yearly day on its [day],
/// with the years since [date] where that is known. [kind] is as the
/// server writes it into the appointment; none means a birthday.
String occasionTitle(
  AppLocalizations l, {
  required String name,
  required String? kind,
  required String? date,
  required String? day,
}) {
  if (kind == 'name_day') return l.eventNameDayOf(name);
  final since = int.tryParse((date ?? '').split('-').first);
  final year = int.tryParse((day ?? '').split('-').first);
  final years = since == null || year == null ? 0 : year - since;
  final counted = years > 0;
  return switch (YearlyDayKind.of(kind)) {
    YearlyDayKind.birthday =>
      counted ? l.eventBirthdayTurns(name, years) : l.eventBirthdayOf(name),
    YearlyDayKind.anniversary =>
      counted
          ? l.eventAnniversaryYears(years, name)
          : l.eventAnniversaryOf(name),
    YearlyDayKind.memorial =>
      counted ? l.eventMemorialYears(years, name) : l.eventMemorialOf(name),
    YearlyDayKind.other =>
      counted ? l.eventYearlyDayYears(years, name) : l.eventYearlyDayOf(name),
  };
}

/// Whether the source of the appointment called it off.
bool isCancelled(CalendarEventRow event) =>
    event.providerStatus?.toUpperCase() == 'CANCELLED';

/// What the line of an appointment says about its time on one day, in the
/// app's language and with times as the device's clock shows them.
String timeOnDayLabel(AppLocalizations l, TimeOnDay time) {
  final clock = ClockFormat(l.localeName);
  return switch (time) {
    WholeDay() => l.eventAllDay,
    AtTime(:final start) => clock.format(start),
    FromTo(:final start, :final end) => l.eventTimeRange(
      clock.format(start),
      clock.format(end),
    ),
    FromTime(:final start) => l.eventTimeFrom(clock.format(start)),
    UntilTime(:final end) => l.eventTimeUntil(clock.format(end)),
  };
}

/// When an appointment takes place, for its own page: one or two lines
/// that name its first and its last day, whichever day it was opened from.
List<String> eventWhen(AppLocalizations l, EventSpan span) {
  final locale = l.localeName;
  DateTime day(String key) => DateTime.parse(key);
  final clock = ClockFormat(locale);

  if (span.allDay) {
    return [
      if (span.severalDays)
        '${DateFormat.MMMEd(locale).format(day(span.firstDay))} – '
            '${DateFormat.yMMMEd(locale).format(day(span.lastDay))}'
      else
        DateFormat.yMMMMEEEEd(locale).format(day(span.firstDay)),
      l.eventAllDay,
    ];
  }
  final start = span.startClock!;
  final end = span.endClock;
  if (!span.severalDays) {
    return [
      DateFormat.yMMMMEEEEd(locale).format(start),
      end == null || span.end == span.start
          ? clock.format(start)
          : l.eventTimeRange(clock.format(start), clock.format(end)),
    ];
  }
  return [
    '${DateFormat.MMMEd(locale).format(start)}, ${clock.format(start)} –',
    if (span.endDay != null)
      DateFormat.yMMMEd(locale).format(day(span.lastDay))
    else
      '${DateFormat.yMMMEd(locale).format(end!)}, ${clock.format(end)}',
  ];
}

/// Where an appointment of a subscribed calendar comes from and that a
/// change stays in Yuvomi; `null` for every other one.
String? icsSourceHint(AppLocalizations l, CalendarEventRow? row) =>
    row?.externalSource != 'ics'
    ? null
    : [
        l.eventIcsSource,
        if (row!.userModified == true) l.eventIcsEdited,
      ].join(' ');
