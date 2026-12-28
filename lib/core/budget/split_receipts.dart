import 'dart:io';

import '../documents/document_uploader.dart';
import '../share/shared_content.dart';
import 'budget_receipts.dart' show budgetReceiptCategory;

/// Names the folder the server keeps for the documents of the shared
/// expenses, as the web app files them.
const splitFolderKey = 'splitExpenses';

/// A file chosen as a receipt and not filed yet; [key] names the try to
/// file it, so the server files it once however often it is sent.
typedef SplitPendingFile = ({String key, SharedFile file});

/// What became of filing the chosen files: the documents they became, in
/// their order, or what went wrong with the largest file the server takes
/// where one was too large.
typedef SplitFilingOutcome = ({
  List<int> documents,
  DocumentUploadFailure? failure,
  int? maxSize,
});

/// Files chosen files as documents of the family in the folder of the
/// shared expenses, when the form they were chosen in is saved, as the
/// web app does: a form left unsaved leaves no document behind.
/// Remembers what it filed, so a second try files only what is left.
class SplitReceiptFiling {
  SplitReceiptFiling(this.uploader);

  final DocumentUploader uploader;
  final _filed = <String, int>{};

  /// Files [files]; [name] says what each document is called,
  /// [folderName] what the folder is called if this is its first one.
  Future<SplitFilingOutcome> file(
    List<SplitPendingFile> files, {
    required String Function(SharedFile file) name,
    required String folderName,
  }) async {
    final documents = <int>[];
    for (final (:key, :file) in files) {
      var document = _filed[key];
      if (document == null) {
        final outcome = await uploader.upload(
          File(file.path),
          name: name(file),
          fileName: file.name,
          mime: file.mime,
          fields: {
            'category': budgetReceiptCategory,
            'visibility': 'family',
            'folder_key': splitFolderKey,
            'folder_name': folderName,
          },
          key: key,
        );
        // Filed without a number in the answer: the same key asks again.
        final failure =
            outcome.failure ??
            (outcome.id == null ? DocumentUploadFailure.unanswered : null);
        if (failure != null) {
          return (
            documents: documents,
            failure: failure,
            maxSize: outcome.maxSize,
          );
        }
        document = _filed[key] = outcome.id!;
      }
      documents.add(document);
    }
    return (documents: documents, failure: null, maxSize: null);
  }
}
