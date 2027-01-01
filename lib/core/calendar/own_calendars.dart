// The household's own calendars, as the web app manages them under
// "Kalender verwalten": read and written only with a connection.

import 'dart:async';

import 'package:collection/collection.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/server_version.dart';

/// The longest name the server takes for a calendar.
const ownCalendarNameMax = 80;

/// The colour the web app gives a new calendar (`USER_COLOR_DEFAULT`).
const ownCalendarColorDefault = '#0891B2';

/// What a new appointment in a calendar starts with: its people and who
/// sees it. It changes nothing about those there are.
class NewEventPresets {
  const NewEventPresets({this.people = const [], this.visibility = 'all'});

  /// Ids of household members, in the order they were chosen.
  final List<int> people;

  /// `all`, `assignees` or `private`.
  final String visibility;

  static NewEventPresets? of(Map<String, dynamic> row) {
    final visibility = row['default_visibility'];
    if (visibility is! String) return null;
    final people = row['default_assignee_user_ids'];
    return NewEventPresets(
      people: [if (people is List) ...people.whereType<int>()],
      visibility: visibility,
    );
  }

  /// Without people who are not among [members].
  NewEventPresets among(Set<int> members) => NewEventPresets(
    people: [
      for (final id in people)
        if (members.contains(id)) id,
    ],
    visibility: visibility,
  );

  /// What a change from [shown] to this sends. Compared is with what the
  /// person saw: somebody no longer in the household does not fall out by
  /// a change of the name.
  Map<String, Object> changeFrom(NewEventPresets shown) => {
    if (!const SetEquality<int>().equals(people.toSet(), shown.people.toSet()))
      'default_assignee_user_ids': people,
    if (visibility != shown.visibility) 'default_visibility': visibility,
  };
}

/// One of the household's own calendars.
class OwnCalendar {
  const OwnCalendar({
    required this.id,
    required this.name,
    required this.color,
    this.isDefault = false,
    this.eventCount = 0,
    this.newEvents,
  });

  final int id;
  final String name;

  /// `#RRGGBB`.
  final String color;

  /// The calendar every appointment without one stands in; it cannot be
  /// deleted.
  final bool isDefault;

  /// How many appointments stand in it, a series once.
  final int eventCount;

  /// What new appointments in it start with; `null` where the server keeps
  /// none (before v2.104.0).
  final NewEventPresets? newEvents;

  static OwnCalendar? of(Object? row) {
    if (row is! Map<String, dynamic>) return null;
    final id = row['id'];
    final name = row['name'];
    if (id is! int || name is! String) return null;
    final color = row['color'];
    final count = row['event_count'];
    return OwnCalendar(
      id: id,
      name: name,
      color: color is String ? color : '#007AFF',
      isDefault: row['is_default'] == true || row['is_default'] == 1,
      eventCount: count is int ? count : 0,
      newEvents: NewEventPresets.of(row),
    );
  }
}

/// The calendars of an answer of `GET /calendar/calendars`, in the order
/// of the server.
List<OwnCalendar> ownCalendarsOf(Object? answer) {
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  if (data is! List) throw const ApiException(ApiErrorKind.protocol);
  return [for (final row in data) ?OwnCalendar.of(row)];
}

/// Reads the household's own calendars.
Future<List<OwnCalendar>> readOwnCalendars(ApiClient api) async =>
    ownCalendarsOf(await api.get('/calendar/calendars'));

/// What becomes of the appointments of a calendar that is deleted.
sealed class CalendarEventsChoice {
  const CalendarEventsChoice();
}

/// They move to the calendar [target].
class MoveCalendarEvents extends CalendarEventsChoice {
  const MoveCalendarEvents(this.target);

  final int target;
}

/// They are deleted with it, as far as the person may delete them.
class DeleteCalendarEvents extends CalendarEventsChoice {
  const DeleteCalendarEvents();
}

/// Why a change of the calendars did not go through.
enum OwnCalendarFailure {
  /// No connection to the server.
  offline,

  /// No name, or one longer than [ownCalendarNameMax].
  nameInvalid,

  /// The calendar is gone; somebody deleted it meanwhile.
  gone,

  /// Somebody changed the calendars meanwhile; the order no longer fits.
  orderChanged,

  /// The calendar is exported; only an admin may delete it.
  feedAdminOnly,

  /// The account may no longer write the calendar.
  notAllowed,

  /// Anything else the server refused or failed at.
  failed,
}

/// Writes the household's own calendars, each change at once to the
/// server.
class OwnCalendarWriter {
  OwnCalendarWriter({
    required this.api,
    required this.refresh,
    required this.refreshRights,
    required this.sessionEnded,
  });

  final ApiClient api;

  /// Reads the appointments again: they carry the name and colour of
  /// their calendar. Started after each change, not awaited.
  final Future<void> Function() refresh;

  /// Reads again what the account may do.
  final Future<void> Function() refreshRights;

  /// The server no longer accepts the sign-in.
  final Future<void> Function() sessionEnded;

  /// Files a new calendar. [key] names the try: sent again, the server
  /// files it once.
  Future<OwnCalendarFailure?> create(
    String name,
    String color, {
    required String key,
    NewEventPresets newEvents = const NewEventPresets(),
  }) => _send(
    () => api.post(
      '/calendar/calendars',
      body: {
        'name': name.trim(),
        'color': color,
        ...newEvents.changeFrom(const NewEventPresets()),
      },
      idempotencyKey: key,
    ),
  );

  /// Gives [calendar] another [name] or [color], and new appointments what
  /// [newEvents] says; sends only what changed,
  /// and nothing where nothing did.
  Future<OwnCalendarFailure?> change(
    OwnCalendar calendar, {
    required String name,
    required String color,
    Map<String, Object> newEvents = const {},
  }) async {
    final body = {
      if (name.trim() != calendar.name) 'name': name.trim(),
      if (color.toUpperCase() != calendar.color.toUpperCase()) 'color': color,
      ...newEvents,
    };
    if (body.isEmpty) return null;
    return _send(
      () => api.put('/calendar/calendars/${calendar.id}', body: body),
    );
  }

  /// Whether the server lets the person choose what becomes of the
  /// appointments of a deleted calendar (since v2.99.0). An older one moves
  /// them to the default calendar whatever it is told.
  Future<bool> offersDeleteChoice() => serverAtLeast(api, 2, 99);

  /// Deletes [calendar]. Its appointments move to the default calendar, or
  /// as [events] says. One somebody deleted already is gone as asked.
  Future<OwnCalendarFailure?> delete(
    OwnCalendar calendar, {
    CalendarEventsChoice? events,
  }) async {
    final failure = await _send(
      () => api.delete(
        '/calendar/calendars/${calendar.id}',
        body: switch (events) {
          null => null,
          DeleteCalendarEvents() => {'mode': 'delete'},
          MoveCalendarEvents(:final target) => {
            'mode': 'move',
            'target_calendar_id': target,
          },
        },
      ),
    );
    if (failure == OwnCalendarFailure.gone) {
      unawaited(refresh());
      return null;
    }
    return failure;
  }

  /// Puts all calendars into [order].
  Future<OwnCalendarFailure?> reorder(List<int> order) => _send(
    () => api.patch('/calendar/calendars/reorder', body: {'order': order}),
  );

  Future<OwnCalendarFailure?> _send(Future<Object?> Function() request) async {
    try {
      await request();
    } on ApiException catch (error) {
      final failure = ownCalendarFailureOf(error);
      if (error.kind == ApiErrorKind.unauthorized) await sessionEnded();
      if (failure == OwnCalendarFailure.notAllowed) await refreshRights();
      return failure;
    }
    // The page does not wait for the calendar to be read again.
    unawaited(refresh());
    return null;
  }
}

/// What [error] means to the page of the calendars.
OwnCalendarFailure ownCalendarFailureOf(ApiException error) {
  switch (error.reason) {
    case 'calendar_name_invalid':
      return OwnCalendarFailure.nameInvalid;
    case 'calendar_calendar_not_found':
      return OwnCalendarFailure.gone;
    case 'calendar_order_changed':
      return OwnCalendarFailure.orderChanged;
    case 'calendar_feed_admin_only':
      return OwnCalendarFailure.feedAdminOnly;
    case 'module_read_only' || 'cross_module_access' || 'module_access_denied':
      return OwnCalendarFailure.notAllowed;
  }
  return switch (error.kind) {
    ApiErrorKind.network => OwnCalendarFailure.offline,
    ApiErrorKind.forbidden => OwnCalendarFailure.notAllowed,
    _ => OwnCalendarFailure.failed,
  };
}
