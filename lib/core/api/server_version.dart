import 'api_client.dart';
import 'api_exception.dart';

/// Whether the server is at least version [major].[minor], as `GET
/// /version` tells a signed-in device. `false` where it does not say: what
/// depends on it is then not offered.
Future<bool> serverAtLeast(ApiClient api, int major, int minor) async {
  final Object? answer;
  try {
    answer = await api.get('/version');
  } on ApiException {
    return false;
  }
  final version = answer is Map<String, dynamic> ? answer['version'] : null;
  if (version is! String) return false;
  final parts = RegExp(r'^v?(\d+)\.(\d+)').firstMatch(version.trim());
  if (parts == null) return false;
  final held = (int.parse(parts[1]!), int.parse(parts[2]!));
  return held.$1 > major || (held.$1 == major && held.$2 >= minor);
}
