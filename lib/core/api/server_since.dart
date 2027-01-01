import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import 'server_version.dart';

/// Whether the server is at least the version (major, minor) asked for;
/// asked anew each time a page needs it. `false` where it does not say.
final serverSinceProvider = FutureProvider.autoDispose.family<bool, (int, int)>(
  (ref, version) async {
    final api = ref.watch(apiClientProvider);
    return api != null && await serverAtLeast(api, version.$1, version.$2);
  },
);
