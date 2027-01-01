import 'dart:convert';

import 'package:yuvomi_mobile/core/db/database.dart';

var _nextEventId = 1000;

/// An appointment as the device holds it, with everything a test does not
/// name left the way a plain event of the household's own calendar has it.
CalendarEventRow event(
  String title,
  String start, {
  String? end,
  bool allDay = false,
  int? id,
  String occurrence = '',
  int? seriesId,
  String? location,
  String? description,
  String? color,
  String? sourceColor,
  String? sourceName,
  String? localCalendarColor,
  String? localCalendarName = 'Yuvomi',
  String visibility = 'all',
  String? recurrenceRule,
  String? providerStatus,
  String? birthdayName,
  String? birthdayDate,
  String? birthdayKind,
  String? attachmentName,
  String icon = 'calendar',
  bool countdown = false,
  bool marker = false,
  String? birthdayPeople,
  bool? hasReminder,
  List<({int id, String name, String color})> assignees = const [],
}) {
  return CalendarEventRow(
    eventId: id ?? _nextEventId++,
    occurrence: occurrence,
    seriesId: seriesId,
    title: title,
    description: description,
    location: location,
    startsAt: start,
    endsAt: end,
    allDay: allDay,
    color: color,
    sourceColor: sourceColor,
    sourceName: sourceName,
    localCalendarColor: localCalendarColor,
    localCalendarName: localCalendarName,
    icon: icon,
    countdown: countdown,
    isMarker: marker,
    birthdayPeople: birthdayPeople,
    visibility: visibility,
    recurrenceRule: recurrenceRule,
    createdBy: 1,
    externalSource: 'local',
    providerStatus: providerStatus,
    birthdayName: birthdayName,
    birthdayDate: birthdayDate,
    birthdayKind: birthdayKind,
    attachmentName: attachmentName,
    hasReminder: hasReminder,
    assignees: jsonEncode([
      for (final a in assignees) {'id': a.id, 'name': a.name, 'color': a.color},
    ]),
  );
}
