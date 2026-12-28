import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_exception.dart';
import '../../core/areas/area_providers.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/contacts/contact_card_out.dart';
import '../../core/contacts/contact_failure.dart';
import '../../core/contacts/contact_writer.dart';
import '../../core/contacts/phone_format.dart';
import '../../core/look/clock.dart' show householdRegionKey;
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../l10n/app_localizations.dart';
import '../documents/documents_providers.dart';

/// Changes contacts and categories on the server; `null` while nobody is
/// signed in.
final contactWriterProvider = Provider<ContactWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return ContactWriter(
    api: api,
    store: ref.watch(areaStoreProvider),
    refresh: () => ref.read(syncProvider.notifier).syncNow(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// Gives a contact out of the app as a vCard: to the share menu, or to the
/// app of the device that keeps contacts.
final contactCardOutProvider = Provider<ContactCardOut>(
  (ref) => DeviceContactCardOut(
    cache: ref.watch(documentDropCacheProvider),
    open: (path, mime) async => switch (await openFileOutside(path, mime)) {
      OpenOutcome.opened => CardOutcome.done,
      OpenOutcome.noApp => CardOutcome.noApp,
      OpenOutcome.failed => CardOutcome.failed,
    },
  ),
);

/// What the app says when a change to a contact or a category did not go
/// through.
String contactFailureText(AppLocalizations l, ContactFailure failure) =>
    switch (failure.kind) {
      ContactFailureKind.offline => l.noteFailOffline,
      ContactFailureKind.unanswered => l.noteFailUnanswered,
      ContactFailureKind.temporary => l.noteFailTemporary,
      ContactFailureKind.signedOut => l.noteFailSignedOut,
      ContactFailureKind.readOnly => l.contactFailReadOnly,
      ContactFailureKind.noAccess => l.contactFailNoAccess,
      ContactFailureKind.gone => l.contactGone,
      ContactFailureKind.categoryGone => l.contactFailCategoryGone,
      ContactFailureKind.categoryMissing => l.contactCategoryMissing,
      ContactFailureKind.memberContact => l.contactFailMember,
      ContactFailureKind.emailProtected => l.contactFailEmailProtected,
      ContactFailureKind.nameTaken => l.contactFailNameTaken,
      ContactFailureKind.inUse => switch (failure.count) {
        final count? => l.contactFailInUse(count),
        null => l.contactFailInUseSome,
      },
      ContactFailureKind.lastCategory => l.contactFailLastCategory,
      ContactFailureKind.invalid => l.contactFailInvalid,
      ContactFailureKind.refused => l.noteFailRefused,
    };

/// The birthday the server suggests linking to the contact with this id:
/// one of the same name, otherwise one of the same day with its own
/// [name]. Only the single contact carries it (`GET /contacts/:id`);
/// `null` where there is none. Without a connection it fails: whether one
/// is suggested is not known then.
final contactBirthdaySuggestionProvider = FutureProvider.autoDispose
    .family<({int id, String? name})?, int>((ref, contact) async {
      final api = ref.watch(apiClientProvider);
      if (api == null) throw ApiException(ApiErrorKind.network);
      final answer = await api.get('/contacts/$contact');
      final data = answer is Map ? answer['data'] : null;
      if (data is! Map || data['suggested_birthday_id'] is! int) return null;
      return (
        id: data['suggested_birthday_id'] as int,
        name: switch (data['suggested_birthday_name']) {
          final String name => name,
          _ => null,
        },
      );
    });

/// The country by whose way phone numbers are written: that of the region
/// the household chose, `null` without one. Then only numbers with a dial
/// code are rewritten, as in the web app.
final phoneCountryProvider = StreamProvider<String?>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(householdRegionKey)))
      .watchSingleOrNull()
      .map((row) => phoneCountryOf(row?.value))
      .distinct();
});
