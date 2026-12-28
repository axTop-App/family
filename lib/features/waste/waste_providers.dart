import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/areas/area_providers.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/waste/waste_profile_out.dart';
import '../../core/waste/waste_sources.dart';
import '../../core/waste/waste_writer.dart';
import '../../l10n/app_localizations.dart';
import '../documents/documents_providers.dart';

/// Moves, skips and enters collections; `null` while nobody is signed in.
final wasteWriterProvider = Provider<WasteWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return WasteWriter(
    api: api,
    store: ref.watch(areaStoreProvider),
    clock: DateTime.now,
    refresh: () => ref.read(syncProvider.notifier).syncNow(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// Gives the mapping profile of a calendar out of the app, to the share
/// menu of the system.
final wasteProfileOutProvider = Provider<WasteProfileOut>(
  (ref) => DeviceWasteProfileOut(cache: ref.watch(documentDropCacheProvider)),
);

/// What the app says when a change to a collection did not go through.
String wasteFailureText(AppLocalizations l, WasteFailure failure) =>
    switch (failure) {
      WasteFailure.offline => l.noteFailOffline,
      WasteFailure.unanswered => l.noteFailUnanswered,
      WasteFailure.temporary => l.noteFailTemporary,
      WasteFailure.signedOut => l.noteFailSignedOut,
      WasteFailure.readOnly => l.wasteFailReadOnly,
      WasteFailure.noAccess => l.wasteFailNoAccess,
      WasteFailure.gone => l.wasteFailGone,
      WasteFailure.exists => l.wasteFailExists,
      WasteFailure.inUse => l.wasteFailInUse,
      WasteFailure.stale => l.wasteFailStale,
      WasteFailure.kindGone => l.wasteFailKindGone,
      WasteFailure.noEvents => l.wasteFailNoEvents,
      WasteFailure.tooLarge => l.wasteFailTooLarge,
      WasteFailure.tooMany => l.wasteFailTooMany,
      WasteFailure.fetchUnreachable => l.wasteFailFetchUnreachable,
      WasteFailure.fetchBlocked => l.wasteFailFetchBlocked,
      WasteFailure.fetchStatus => l.wasteFailFetchStatus,
      WasteFailure.fetchTooLarge => l.wasteFailFetchTooLarge,
      WasteFailure.fetchNoEvents => l.wasteFailFetchNoEvents,
      WasteFailure.nothingNew => l.wasteFailNothingNew,
      WasteFailure.urlInvalid => l.wasteFailUrlInvalid,
      WasteFailure.urlNotHttps => l.wasteFailUrlNotHttps,
      WasteFailure.busy => l.wasteFailBusy,
      WasteFailure.profileInvalid => l.wasteProfileInvalid,
      WasteFailure.invalid => l.inventoryFailInvalid,
      WasteFailure.refused => l.noteFailRefused,
    };

/// Why the server could not fetch a calendar from its address, in the
/// app's own words. [status] is what the other side answered, where the
/// server names it.
String wasteFetchProblemText(
  AppLocalizations l,
  WasteFetchProblem problem, {
  int? status,
}) => switch (problem) {
  WasteFetchProblem.unreachable => l.wasteFailFetchUnreachable,
  WasteFetchProblem.blocked => l.wasteFailFetchBlocked,
  WasteFetchProblem.status =>
    status == null ? l.wasteFailFetchStatus : l.wasteFetchStatusNumber(status),
  WasteFetchProblem.tooLarge => l.wasteFailFetchTooLarge,
  WasteFetchProblem.noEvents => l.wasteFailFetchNoEvents,
  WasteFetchProblem.other => l.wasteFetchOther,
};

/// How often the server fetches an address, said in the largest unit
/// that fits.
String wasteRefreshText(AppLocalizations l, int minutes) => switch (minutes) {
  60 => l.wasteUrlHourly,
  1440 => l.wasteUrlDaily,
  10080 => l.wasteUrlWeekly,
  _ when minutes % 1440 == 0 => l.wasteUrlEveryDays(minutes ~/ 1440),
  _ when minutes % 60 == 0 => l.wasteUrlEveryHours(minutes ~/ 60),
  _ => l.wasteUrlEveryMinutes(minutes),
};
