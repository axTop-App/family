import '../../core/calendar/event_time.dart';

/// The calendar of the web app, for what the app does not offer, with one
/// appointment open. For an occurrence of a series the id is that of its
/// row, and the day says which one.
///
/// This address is a link of the web app, not part of the API. Should Yuvomi
/// change it, the calendar page still opens.
Uri webCalendarEvent(Uri server, PlacedEvent event) =>
    Uri.parse('$server/calendar').replace(
      queryParameters: {
        'open': '${event.event.eventId}',
        'date': event.span.firstDay,
      },
    );
