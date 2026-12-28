import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/areas/area_providers.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/documents/document_filters.dart';
import '../../core/documents/document_opener.dart';
import '../../core/documents/document_source.dart';
import '../../core/documents/document_thumbs.dart';
import '../../core/documents/document_uploader.dart';
import '../../core/documents/document_writer.dart';
import '../../core/documents/documents.dart';
import '../../core/documents/documents_held.dart';
import '../../core/documents/folder_writer.dart';
import '../../core/documents/pdf_pages.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../core/look/clock.dart' show numberLocale;

/// The documents whose file the device holds. Looked up again whenever the
/// documents on the device change, and when asked to.
final heldDocumentsProvider = FutureProvider<Set<int>>((ref) {
  ref.watch(documentsHeldProvider);
  return ref.watch(documentFilesProvider).heldIds();
});

/// Under which name the device keeps the order of the documents.
const documentsOrderKey = 'documents_order';

/// The order of the documents within their folders, as the person last
/// chose it on this device.
class DocumentOrderChoice extends AsyncNotifier<DocumentOrder> {
  @override
  Future<DocumentOrder> build() async {
    // It goes with the account: signing out wipes it, so it is read anew
    // for whoever signs in next.
    ref.watch(connectionProvider);
    return DocumentOrder.parse(
      await ref.watch(databaseProvider).readMeta(documentsOrderKey),
    );
  }

  Future<void> set(DocumentOrder order) async {
    state = AsyncData(order);
    await ref.read(databaseProvider).writeMeta(documentsOrderKey, order.text);
  }
}

final documentOrderProvider =
    AsyncNotifierProvider<DocumentOrderChoice, DocumentOrder>(
      DocumentOrderChoice.new,
    );

/// Under which name the device keeps how the documents are laid out.
const documentsViewKey = 'documents_view';

/// Whether the documents stand as a grid of cards with thumbnails rather
/// than as a list, as the person last chose it on this device. The list
/// is where it starts, as in the web app.
class DocumentGridChoice extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    // It goes with the account, like the order.
    ref.watch(connectionProvider);
    return await ref.watch(databaseProvider).readMeta(documentsViewKey) ==
        'grid';
  }

  Future<void> set(bool grid) async {
    state = AsyncData(grid);
    await ref
        .read(databaseProvider)
        .writeMeta(documentsViewKey, grid ? 'grid' : 'list');
  }
}

final documentGridProvider = AsyncNotifierProvider<DocumentGridChoice, bool>(
  DocumentGridChoice.new,
);

/// The thumbnails of the documents, kept while the account is signed in;
/// `null` while nobody is.
final documentThumbsProvider = Provider<DocumentThumbs?>((ref) {
  final opener = ref.watch(documentOpenerProvider);
  if (opener == null) return null;
  final jpeg = ref.watch(jpegEncoderProvider);
  return DocumentThumbs(
    opener: opener,
    pdf: ref.watch(pdfPagesProvider),
    files: ref.watch(previewFilesProvider),
    shrink: (bytes, width) => shrinkImage(bytes, width, jpeg: jpeg),
  );
});

/// Gets files of documents; `null` while nobody is signed in.
final documentOpenerProvider = Provider<DocumentOpener?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return DocumentOpener(
    api: api,
    files: ref.watch(documentFilesProvider),
    store: ref.watch(areaStoreProvider),
    refresh: () => ref.read(syncProvider.notifier).syncNow(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// Changes documents on the server; `null` while nobody is signed in.
final documentWriterProvider = Provider<DocumentWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return DocumentWriter(
    api: api,
    store: ref.watch(areaStoreProvider),
    files: ref.watch(documentFilesProvider),
    refresh: () => ref.read(syncProvider.notifier).syncNow(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// Changes the folders of the documents on the server; `null` while nobody
/// is signed in.
final folderWriterProvider = Provider<FolderWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return FolderWriter(
    api: api,
    store: ref.watch(areaStoreProvider),
    files: ref.watch(documentFilesProvider),
    refresh: () => ref.read(syncProvider.notifier).syncNow(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// The cache of the app, where the Android side puts down a file that was
/// chosen or a photo that was taken.
final documentDropCacheProvider = Provider<Future<Directory> Function()>(
  (ref) => getTemporaryDirectory,
);

/// Where a new document comes from: the file chooser of the system and
/// the camera app.
final documentSourceProvider = Provider<DocumentSource>(
  (ref) => DeviceDocumentSource(cache: ref.watch(documentDropCacheProvider)),
);

/// Uploads files as documents; `null` while nobody is signed in.
final documentUploaderProvider = Provider<DocumentUploader?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return DocumentUploader(
    api: api,
    store: ref.watch(areaStoreProvider),
    refresh: () => ref.read(syncProvider.notifier).syncNow(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// What the app says when a change to a document did not go through.
String documentWriteFailureText(
  AppLocalizations l,
  DocumentWriteFailure failure,
) => switch (failure) {
  DocumentWriteFailure.offline => l.noteFailOffline,
  DocumentWriteFailure.unanswered => l.noteFailUnanswered,
  DocumentWriteFailure.temporary => l.noteFailTemporary,
  DocumentWriteFailure.signedOut => l.noteFailSignedOut,
  DocumentWriteFailure.readOnly => l.uploadFailReadOnly,
  DocumentWriteFailure.noAccess => l.documentFailNoAccess,
  DocumentWriteFailure.notOwner => l.documentFailNotOwner,
  DocumentWriteFailure.gone => l.documentFailGone,
  DocumentWriteFailure.folderMissing => l.documentFailFolderMissing,
  DocumentWriteFailure.invalid => l.uploadFailInvalid,
  DocumentWriteFailure.refused => l.noteFailRefused,
};

/// What the app says when a file did not become a document.
String uploadFailureText(
  AppLocalizations l,
  DocumentUploadFailure failure, {
  int? maxSize,
}) => switch (failure) {
  DocumentUploadFailure.offline => l.uploadFailOffline,
  DocumentUploadFailure.unanswered => l.uploadFailUnanswered,
  DocumentUploadFailure.temporary => l.noteFailTemporary,
  DocumentUploadFailure.signedOut => l.noteFailSignedOut,
  DocumentUploadFailure.readOnly => l.uploadFailReadOnly,
  DocumentUploadFailure.noAccess => l.documentFailNoAccess,
  DocumentUploadFailure.tooLarge =>
    maxSize == null
        ? l.uploadFailTooLargeUnknown
        : l.uploadFailTooLarge(fileSizeText(l, maxSize)),
  DocumentUploadFailure.tooLargeInBetween => l.uploadFailTooLargeInBetween,
  DocumentUploadFailure.storageChanged => l.uploadFailStorageChanged,
  DocumentUploadFailure.typeNotAllowed => l.uploadFailType,
  DocumentUploadFailure.empty => l.uploadFailEmpty,
  DocumentUploadFailure.unreadable => l.uploadFailUnreadable,
  DocumentUploadFailure.folderMissing => l.documentFailFolderMissing,
  DocumentUploadFailure.invalid => l.uploadFailInvalid,
  DocumentUploadFailure.refused => l.uploadFailRefused,
};

/// What the app says when there is no file although one was asked for.
String documentSourceFailureText(
  AppLocalizations l,
  DocumentSourceFailure failure,
) => switch (failure) {
  DocumentSourceFailure.noApp => l.documentSourceNoApp,
  DocumentSourceFailure.denied => l.cameraDenied,
  DocumentSourceFailure.tooLarge => l.documentSourceTooLarge,
  DocumentSourceFailure.unreadable => l.documentSourceUnreadable,
};

/// What became of handing a file to another app.
enum OpenOutcome { opened, noApp, failed }

/// Hands the file at a path, of a MIME type, to an app that shows it.
typedef OpenFile = Future<OpenOutcome> Function(String path, String? mimeType);

Future<OpenOutcome> openFileOutside(String path, String? mimeType) async {
  final result = await OpenFilex.open(path, type: mimeType);
  return switch (result.type) {
    ResultType.done => OpenOutcome.opened,
    ResultType.noAppToOpen => OpenOutcome.noApp,
    _ => OpenOutcome.failed,
  };
}

/// What the app says when the file of a document could not be had.
String documentFailureText(AppLocalizations l, DocumentFailure failure) =>
    switch (failure) {
      DocumentFailure.offline => l.documentFailOffline,
      DocumentFailure.temporary => l.noteFailTemporary,
      DocumentFailure.signedOut => l.noteFailSignedOut,
      DocumentFailure.noAccess => l.documentFailNoAccess,
      DocumentFailure.gone => l.documentFailGone,
      DocumentFailure.dmsGone => l.dmsBadgeGoneBody,
      DocumentFailure.storageDown => l.documentFailStorageDown,
      DocumentFailure.noSpace => l.documentFailNoSpace,
      DocumentFailure.refused => l.documentFailRefused,
    };

String documentCategoryName(AppLocalizations l, String category) =>
    switch (category) {
      'medical' => l.documentCategoryMedical,
      'school' => l.documentCategorySchool,
      'identity' => l.documentCategoryIdentity,
      'insurance' => l.documentCategoryInsurance,
      'finance' => l.documentCategoryFinance,
      'home' => l.documentCategoryHome,
      'vehicle' => l.documentCategoryVehicle,
      'legal' => l.documentCategoryLegal,
      'travel' => l.documentCategoryTravel,
      'pets' => l.documentCategoryPets,
      'warranty' => l.documentCategoryWarranty,
      'taxes' => l.documentCategoryTaxes,
      'work' => l.documentCategoryWork,
      'other' => l.documentCategoryOther,
      _ => category,
    };

String documentVisibilityName(AppLocalizations l, String visibility) =>
    switch (visibility) {
      'family' => l.documentVisibilityFamily,
      'restricted' => l.documentVisibilityRestricted,
      'private' => l.documentVisibilityPrivate,
      _ => visibility,
    };

/// A day of a document in the app's language, always with its year.
String documentDay(AppLocalizations l, DateTime day) =>
    DateFormat.yMMMd(l.localeName).format(day);

/// What a line says about a document that has run out or does so soon.
String expiryText(AppLocalizations l, Expiry expiry) => switch (expiry.days) {
  < 0 => l.documentExpired(documentDay(l, expiry.day)),
  0 => l.documentExpiresToday,
  1 => l.documentExpiresTomorrow,
  _ => l.documentExpiresInDays(expiry.days),
};

/// The size of a file as a person reads it: "193 B", "1,4 MB".
String fileSizeText(AppLocalizations l, int bytes) {
  final number = NumberFormat.decimalPatternDigits(
    locale: numberLocale(l.localeName),
    decimalDigits: 1,
  );
  // The signs of the units are texts: a language may write them its way.
  if (bytes < 1024) return l.fileSizeBytes('$bytes');
  if (bytes < 1024 * 1024) return l.fileSizeKilo(number.format(bytes / 1024));
  return l.fileSizeMega(number.format(bytes / (1024 * 1024)));
}
