import 'dart:convert';

import 'package:collection/collection.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../db/database.dart';
import 'calendar_window.dart';
import 'event_time.dart';

// Reads what `GET /calendar` answers into the rows the device keeps. Only
// documented fields are taken, and of those only what the app shows.

bool _flag(Object? value) => value == 1 || value == true;

/// Set on an event that is written into a calendar of Google, a CalDAV
/// account or Outlook.
const _syncTargetFields = [
  'target_google_calendar_id',
  'target_caldav_account_id',
  'target_outlook_account_id',
];

String? _text(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

/// Where an event of the answer comes from, as the web app's
/// `eventSourceKey`: a subscription, else a connected calendar (the one it
/// is in, or the one it is still to be written into), else one of the
/// household's own calendars. `null` for an event without any of them.
String? eventSourceKey(Map<String, dynamic> json) {
  int? id(String field) => switch (json[field]) {
    final int value when value > 0 => value,
    _ => null,
  };
  if (id('subscription_id') case final sub?) return 'sub:$sub';
  final connected = id('source_calendar_ref_id') ?? id('calendar_ref_id');
  if (connected != null) return 'cal:$connected';
  if (id('local_calendar_id') case final local?) return 'local:$local';
  return null;
}

/// One row of the answer; `null` for a row the app cannot place: without an
/// id, or with a start it cannot read.
CalendarEventRow? eventFromJson(Map<String, dynamic> json) {
  final id = json['id'];
  final start = json['start_datetime'];
  if (id is! int || start is! String) return null;
  final end = _text(json['end_datetime']);
  final allDay = _flag(json['all_day']);
  if (eventSpan(start: start, end: end, allDay: allDay) == null) return null;

  final assigned = json['assigned_users'];
  bool primary(Object? person) =>
      person is Map && person['id'] == json['assigned_to'];
  return CalendarEventRow(
    eventId: id,
    occurrence: _text(json['recurrence_id']) ?? '',
    seriesId: json['series_id'] is int ? json['series_id'] as int : null,
    title: json['title'] is String ? json['title'] as String : '',
    description: _text(json['description']),
    location: _text(json['location']),
    startsAt: start,
    endsAt: end,
    allDay: allDay,
    color: _text(json['color']),
    sourceColor: _text(json['cal_color']),
    sourceName: _text(json['cal_name']),
    localCalendarColor: _text(json['local_calendar_color']),
    localCalendarName: _text(json['local_calendar_name']),
    icon: _text(json['icon']),
    countdown: _flag(json['countdown']),
    isMarker: _flag(json['is_marker']),
    visibility: _text(json['visibility']) ?? 'all',
    recurrenceRule: _text(json['recurrence_rule']),
    createdBy: json['created_by'] is int ? json['created_by'] as int : null,
    externalSource: _text(json['external_source']) ?? 'local',
    providerStatus: _text(json['provider_status']),
    birthdayName: _text(json['birthday_name']),
    birthdayDate: _text(json['birthday_date']),
    birthdayKind: _text(json['birthday_event_kind']),
    nameDay: _text(json['name_day']),
    birthdayPeople: switch (json['birthday_person_ids']) {
      final List<dynamic> ids => jsonEncode(ids.whereType<int>().toList()),
      _ => null,
    },
    attachmentName: _text(json['attachment_name']),
    attachmentDocumentId: json['attachment_document_id'] is int
        ? json['attachment_document_id'] as int
        : null,
    canOverrideOccurrence: json['can_override_occurrence'] is bool
        ? json['can_override_occurrence'] as bool
        : null,
    syncTarget: _syncTargetFields.any((field) => json[field] != null),
    sourceKey: eventSourceKey(json),
    hasReminder: switch (json['has_reminder']) {
      final bool flag => flag,
      final int flag => flag == 1,
      _ => null,
    },
    userModified: switch (json['user_modified']) {
      final int flag => flag == 1,
      final bool flag => flag,
      _ => null,
    },
    // Pictures of the people (`avatar_data`) stay on the server.
    assignees: jsonEncode([
      if (assigned is List)
        // The server names them in no order; the primary one gives the
        // appointment its colour and stands first.
        for (final person in [
          ...assigned.where(primary),
          ...assigned.whereNot(primary),
        ])
          if (person is Map<String, dynamic> && person['id'] is int)
            {
              'id': person['id'],
              'name': person['display_name'] is String
                  ? person['display_name']
                  : '',
              'color': _text(person['color']),
            },
    ]),
  );
}

/// Whether [row] can stand on a day of [window] on some device.
///
/// The server lists every single event without an end that starts before
/// the end of the window, however long before its start; those do not
/// belong here. The days are taken as the server wrote them and the window
/// is one day wider on both sides, because a device in another time zone
/// shows an appointment near midnight on the neighbouring day.
bool touchesWindow(CalendarEventRow row, CalendarWindow window) {
  final first = row.startsAt.substring(0, 10);
  final end = row.endsAt;
  final last = end != null && end.length >= 10 && end.compareTo(first) > 0
      ? end.substring(0, 10)
      : first;
  return first.compareTo(shiftDay(window.to, 1)) <= 0 &&
      last.compareTo(shiftDay(window.from, -1)) >= 0;
}

/// The rows of an answer of `GET /calendar` that belong to [window], each
/// occurrence once.
List<CalendarEventRow> eventsOfAnswer(Object? answer, CalendarWindow window) {
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  if (data is! List) throw const ApiException(ApiErrorKind.protocol);
  final seen = <(int, String)>{};
  return [
    for (final json in data)
      if (json is Map<String, dynamic>)
        if (eventFromJson(json) case final row?)
          if (touchesWindow(row, window) &&
              seen.add((row.eventId, row.occurrence)))
            row,
  ];
}

/// Reads the appointments of one month for a person who turned to a month
/// the device does not keep. Like a sync it asks a day more on both sides.
/// Nothing of it is stored.
Future<List<CalendarEventRow>> loadMonth(
  ApiClient api,
  int year,
  int month,
) async {
  final window = monthWindow(year, month);
  final answer = await api.get(
    '/calendar',
    query: {'from': shiftDay(window.from, -1), 'to': shiftDay(window.to, 1)},
  );
  return eventsOfAnswer(answer, window);
}
