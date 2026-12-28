import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/areas/area_held.dart';
import '../../core/areas/area_providers.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/notes/note_failure.dart';
import '../../core/notes/note_writer.dart';
import '../../core/notes/notes.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../l10n/app_localizations.dart';

/// The notes the device holds, in the order the list shows them; `null`
/// while they are being read from the device.
final notesProvider = areaHeldProvider(notesArea, notesOf);

/// What the signed-in account may do with [note].
final noteRightsProvider = Provider.family<NoteRights, Note>((ref, note) {
  final session = ref.watch(authProvider).value;
  if (session == null) return const NoteRights();
  return noteRights(
    note,
    userId: session.account.user.id,
    access: session.moduleAccess(notesArea),
    editOthers: session.mayEditOthers(notesArea),
  );
});

/// The categories the account sees, in the order of the server; `null`
/// while they are being read from the device.
final noteCategoriesProvider = areaHeldProvider(notesArea, noteCategoriesOf);

/// Whether the account may manage the categories of the household.
final noteHouseholdCategoriesProvider = Provider<bool>(
  (ref) => ref.watch(_noteHouseholdProvider) ?? false,
);
final _noteHouseholdProvider = areaHeldProvider(
  notesArea,
  canManageHouseholdCategories,
);

/// Changes notes on the server; `null` while nobody is signed in.
final noteWriterProvider = Provider<NoteWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return NoteWriter(
    api: api,
    store: ref.watch(areaStoreProvider),
    refresh: () => ref.read(syncProvider.notifier).syncNow(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// What the app says when a change to a note did not go through.
String noteFailureText(AppLocalizations l, NoteFailure failure) =>
    switch (failure) {
      NoteFailure.offline => l.noteFailOffline,
      NoteFailure.unanswered => l.noteFailUnanswered,
      NoteFailure.temporary => l.noteFailTemporary,
      NoteFailure.signedOut => l.noteFailSignedOut,
      NoteFailure.readOnly => l.noteFailReadOnly,
      NoteFailure.noAccess => l.noteFailNoAccess,
      NoteFailure.notOwner => l.noteFailNotOwner,
      NoteFailure.locked => l.noteFailLocked,
      NoteFailure.gone => l.noteFailGone,
      NoteFailure.changed => l.noteFailChanged,
      NoteFailure.invalid => l.noteFailInvalid,
      NoteFailure.nameTaken => l.noteFailNameTaken,
      NoteFailure.categoryGone => l.noteFailCategoryGone,
      NoteFailure.categoryMissing => l.noteFailCategoryMissing,
      NoteFailure.householdRefused => l.noteFailHouseholdRefused,
      NoteFailure.refused => l.noteFailRefused,
    };
