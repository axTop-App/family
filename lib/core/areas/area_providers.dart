import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import 'area_store.dart';

final areaStoreProvider = Provider<AreaStore>(
  (ref) => AreaStore(ref.watch(databaseProvider)),
);

/// The rows the device holds of an area it only reads, in the order of the
/// server.
final areaRowsProvider =
    StreamProvider.family<List<Map<String, dynamic>>, String>(
      (ref, area) => ref.watch(areaStoreProvider).watch(area),
    );

/// Whether the area was read at least once.
final areaLoadedProvider = StreamProvider.family<bool, String>(
  (ref, area) => ref.watch(areaStoreProvider).watchLoaded(area),
);
