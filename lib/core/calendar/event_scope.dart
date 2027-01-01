import '../db/database.dart';

// How far a change to an appointment reaches, and which route of the server
// carries it. The server has a route for every reach and carries it out in
// one step, so the app never takes a series apart itself.

/// What a change or a deletion applies to.
enum EventScope {
  /// An appointment that does not repeat.
  single,

  /// One occurrence of a series; the others stay.
  thisOnly,

  /// One occurrence and every later one; the earlier ones stay.
  following,

  /// Every occurrence of the series.
  all,
}

/// The appointment a request is about, by the names the server knows it by.
class EventTarget {
  const EventTarget({
    required this.eventId,
    this.seriesId,
    this.occurrence = '',
  });

  factory EventTarget.of(CalendarEventRow row) => EventTarget(
    eventId: row.eventId,
    seriesId: row.seriesId,
    occurrence: row.occurrence,
  );

  /// The id of the row. An occurrence nobody changed has that of its
  /// series, a changed one an id of its own.
  final int eventId;
  final int? seriesId;

  /// `recurrence_id` as the server named it; empty for a single appointment.
  final String occurrence;

  /// Whether this is an occurrence of a series, so that a change has to say
  /// how far it reaches.
  bool get inSeries => seriesId != null && occurrence.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is EventTarget &&
      other.eventId == eventId &&
      other.seriesId == seriesId &&
      other.occurrence == occurrence;

  @override
  int get hashCode => Object.hash(eventId, seriesId, occurrence);

  @override
  String toString() => 'EventTarget($eventId, $seriesId, $occurrence)';
}

/// Whether [row] is an occurrence of a series.
bool isOccurrence(CalendarEventRow row) => EventTarget.of(row).inSeries;

typedef EventRoute = ({String method, String path});

/// The path of [target] in [scope]. A changed occurrence is reached through
/// its series and its `recurrence_id`, never through its own id: the server
/// refuses that (`calendar_occurrence_route_required`). The `recurrence_id`
/// goes back as it came.
String _pathOf(EventTarget target, EventScope scope) {
  if (scope == EventScope.single) return '/calendar/${target.eventId}';
  final series = target.seriesId;
  if (series == null || target.occurrence.isEmpty) {
    throw ArgumentError('$target is no occurrence of a series');
  }
  final occurrence =
      '/calendar/$series/occurrences/'
      '${Uri.encodeComponent(target.occurrence)}';
  return switch (scope) {
    EventScope.thisOnly => occurrence,
    EventScope.following => '$occurrence/following',
    _ => '/calendar/$series',
  };
}

/// How to save an appointment: a new one where there is no [target] yet.
EventRoute changeRoute(EventTarget? target, EventScope scope) => target == null
    ? (method: 'POST', path: '/calendar')
    : (method: 'PUT', path: _pathOf(target, scope));

EventRoute deleteRoute(EventTarget target, EventScope scope) =>
    (method: 'DELETE', path: _pathOf(target, scope));

/// The ids under which the server may keep reminders of [target]: its own
/// and that of its series. A plan entry of any of them is out of date once
/// the appointment was moved or deleted here.
Set<int> reminderOwners(EventTarget target) => {
  target.eventId,
  ?target.seriesId,
};

/// Where the form for a new appointment lives in the app, opened at [day]
/// (`YYYY-MM-DD`). [people] are who it is for from the start, an empty list
/// for nobody in particular; without them the own defaults decide.
String newEventRoute(String day, {List<int>? people}) => Uri(
  path: '/calendar/new',
  queryParameters: {'day': day, if (people != null) 'for': people.join(',')},
).toString();

/// The people a [newEventRoute] names; `null` where it names none.
List<int>? peopleOfRoute(String? value) => value == null
    ? null
    : [for (final part in value.split(',')) ?int.tryParse(part)];

/// Where the form for a copy of [event] lives.
String copyEventRoute(CalendarEventRow event) => Uri(
  path: '/calendar/new',
  queryParameters: {
    'copy': '${event.eventId}',
    if (event.occurrence.isNotEmpty) 'occ': event.occurrence,
  },
).toString();

/// Where the form that changes [event] in [scope] lives.
String editEventRoute(CalendarEventRow event, EventScope scope) => Uri(
  path: '/calendar/event/${event.eventId}/edit',
  queryParameters: {
    if (event.occurrence.isNotEmpty) 'occ': event.occurrence,
    'scope': scope.name,
  },
).toString();
