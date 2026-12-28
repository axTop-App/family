import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'area_providers.dart';

/// What the device holds of an area, read once: the base of the classes the
/// pages take what they show from. A class reads each list when it is first
/// asked for and keeps it; a change of the rows makes a new one.
abstract class AreaHeld {
  const AreaHeld(this.rows);

  /// The rows as the server sent them: for the code of the core that reads
  /// them. A page takes what a subclass has read.
  final List<Map<String, dynamic>> rows;
}

/// What the device holds of [area], read from its rows by [read] once for
/// every change of them; `null` until the device has read the rows.
///
/// Pages ask a provider made here for what they show. The rows as the
/// server sent them stay with the code that reads them.
Provider<T?> areaHeldProvider<T>(
  String area,
  T Function(List<Map<String, dynamic>> rows) read,
) => Provider<T?>((ref) {
  final rows = ref.watch(areaRowsProvider(area)).value;
  return rows == null ? null : read(rows);
});

/// Waits until the device has read the rows of [area]: for what needs
/// them where nothing may have opened the area yet.
Future<void> areaRead(WidgetRef ref, String area) async {
  await ref.read(areaRowsProvider(area).future);
}
