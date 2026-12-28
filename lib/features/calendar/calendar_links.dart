import 'package:url_launcher/url_launcher.dart';

import '../../core/calendar/event_time.dart';

// Where the calendar hands over: to the web app for what the app does not
// offer at an appointment, and to a maps app for a place.

/// The calendar of the web app with one appointment open. For an occurrence
/// of a series the id is that of its row, and the day says which one.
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

/// A place as a search for whatever maps app the device has. `geo:` is a
/// scheme of the system and needs no service of Google.
Uri placeUri(String location) {
  final oneLine = location
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .join(', ');
  return Uri.parse('geo:0,0?q=${Uri.encodeComponent(oneLine)}');
}

/// Opens an address outside the app; `false` when nothing on the device
/// takes it.
typedef UrlOpener = Future<bool> Function(Uri uri);

Future<bool> _openOutside(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Hands [location] to a maps app. `false` when the device has none; the
/// system answers that either with "no" or with an error.
Future<bool> openPlace(String location, {UrlOpener open = _openOutside}) async {
  try {
    return await open(placeUri(location));
  } catch (_) {
    return false;
  }
}
