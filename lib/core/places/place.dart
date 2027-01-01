import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

// An address as free text: shown, handed to a maps app, or copied, by the
// rules of the web app.

final _link = RegExp(r'://|\bwww\.', caseSensitive: false);

/// [raw] in one line, without the escapes of iCalendar that a subscribed
/// calendar may bring along.
String placeText(String? raw) => (raw ?? '')
    .replaceAll(RegExp(r'\\[Nn]'), '\n')
    .replaceAll(r'\,', ',')
    .replaceAll(r'\;', ';')
    .replaceAll(r'\\', r'\')
    .replaceAll(RegExp(r'[\n\r;]+'), ', ')
    .replaceAll(RegExp(r'\s*,\s*'), ', ')
    .replaceAll(RegExp(r'(?:,\s*){2,}'), ', ')
    .replaceAll(RegExp(' {2,}'), ' ')
    .replaceAll(RegExp(r'^[,\s]+|[,\s]+$'), '');

/// Whether the text holds a link, as stored or as shown.
bool _carriesLink(String raw) =>
    _link.hasMatch(raw) || _link.hasMatch(placeText(raw));

/// [raw] as a search for the maps app of the device; `null` where there is
/// nothing to look for. Neither is a text with a link in it: that is a room
/// on the web, and what its address gives access to is no business of a
/// maps service. `geo:` is a scheme of Android for whatever app the person
/// uses; Apple's devices know none and take the address of Apple Maps.
Uri? placeUri(String? raw) {
  final text = placeText(raw);
  if (text.isEmpty || _carriesLink(raw!)) return null;
  final query = Uri.encodeComponent(text);
  return Uri.parse(
    defaultTargetPlatform == TargetPlatform.iOS
        ? 'https://maps.apple.com/?q=$query'
        : 'geo:0,0?q=$query',
  );
}

/// What copying hands out: the line as shown. A text with a link only loses
/// its escapes, as tidying would change the link.
String placeToCopy(String raw) => _carriesLink(raw)
    ? raw
          .replaceAllMapped(
            RegExp(r'\\([Nn,;\\])'),
            (m) => m[1]!.toLowerCase() == 'n' ? '\n' : m[1]!,
          )
          .trim()
    : placeText(raw);

/// Opens an address outside the app; `false` when nothing on the device
/// takes it.
typedef UrlOpener = Future<bool> Function(Uri uri);

Future<bool> _openOutside(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Hands [uri] to a maps app. `false` when the device has none; the system
/// answers that either with "no" or with an error.
Future<bool> openPlace(Uri uri, {UrlOpener open = _openOutside}) async {
  try {
    return await open(uri);
  } catch (_) {
    return false;
  }
}
