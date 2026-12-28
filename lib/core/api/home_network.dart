import 'dart:io';

/// Names that only exist inside a home network, and the names Tailscale and
/// NetBird give the devices of a household.
const _homeSuffixes = [
  'local',
  'localdomain',
  'lan',
  'home',
  'home.arpa',
  'internal',
  'intranet',
  'fritz.box',
  'ts.net',
  'netbird.cloud',
  'netbird.selfhosted',
];

/// Whether [server] may be spoken to without encryption: the device itself,
/// an address of a home network, or one inside Tailscale or NetBird, which
/// encrypt the way on their own.
///
/// The address decides, not what its name resolves to. A name can lead into
/// the home network at home and into the internet elsewhere, and there the
/// credential would travel in the open.
bool inHomeNetwork(Uri server) {
  var host = server.host.toLowerCase();
  if (host.endsWith('.')) host = host.substring(0, host.length - 1);
  if (host.isEmpty) return false;
  final address = InternetAddress.tryParse(host);
  if (address != null) return _isPrivate(address);
  final labels = host.split('.');
  // "http://134744072" and "http://0x8.8.8" are addresses in another
  // spelling, not names.
  if (RegExp(r'^(0x[0-9a-f]*|[0-9]+)$').hasMatch(labels.last)) return false;
  if (labels.length == 1) return !host.contains(':');
  return _homeSuffixes.any((suffix) => host.endsWith('.$suffix'));
}

bool _isPrivate(InternetAddress address) {
  if (address.isLoopback) return true;
  final raw = address.rawAddress;
  if (address.type == InternetAddressType.IPv4) {
    return switch ((raw[0], raw[1])) {
      (10, _) || (192, 168) || (169, 254) => true,
      (172, final second) => second >= 16 && second < 32,
      // Shared address space: Tailscale and NetBird.
      (100, final second) => second >= 64 && second < 128,
      _ => false,
    };
  }
  // fc00::/7 and fe80::/10.
  return raw[0] & 0xfe == 0xfc || raw[0] == 0xfe && raw[1] & 0xc0 == 0x80;
}
