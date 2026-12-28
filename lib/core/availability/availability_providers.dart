import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../areas/area_providers.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';
import '../time/clock.dart';
import 'availability.dart';

/// Whether the server keeps statuses at all: its list was read at least
/// once. A server before v2.98.0 has no such route.
final availabilityKnownProvider = Provider<bool>(
  (ref) => ref.watch(areaLoadedProvider(availabilityArea)).value ?? false,
);

/// The statuses that have not run out, by member. Follows the clock, so
/// one that runs out goes without a sync.
final activeAvailabilityProvider = Provider<Map<int, Availability>>((ref) {
  final rows = ref.watch(areaRowsProvider(availabilityArea)).value;
  if (rows == null || rows.isEmpty) return const {};
  return activeAvailability(rows, ref.watch(clockProvider));
});

/// Whether the signed-in account can set a status: a person at a server
/// that keeps them. A wall display is nobody.
final canSetAvailabilityProvider = Provider<bool>(
  (ref) =>
      ref.watch(availabilityKnownProvider) &&
      !ref.watch(isDisplayProvider) &&
      ref.watch(authProvider).value != null,
);

final availabilityWriterProvider = Provider<AvailabilityWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  final me = ref.watch(authProvider).value?.account.user.id;
  if (api == null || me == null) return null;
  return AvailabilityWriter(
    api: api,
    db: ref.watch(databaseProvider),
    me: me,
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});
