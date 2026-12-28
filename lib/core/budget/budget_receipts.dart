import 'dart:io';

import '../documents/document_uploader.dart';
import '../share/shared_content.dart';
import 'budget.dart';
import 'budget_writer.dart';

/// Names the folder the server keeps for the documents of the budget.
const budgetFolderKey = 'budget';

/// The category a receipt of the budget is filed under unless the person
/// says otherwise, as in the web app.
const budgetReceiptCategory = 'finance';

/// What became of filing a receipt: nothing wrong, with the receipts the
/// entry has now; the file did not become a document ([upload], with the
/// largest file the server takes where it is too large); or it did and is
/// not attached to the entry ([attach]).
typedef BudgetReceiptOutcome = ({
  DocumentUploadFailure? upload,
  int? maxSize,
  BudgetWriteFailure? attach,
  List<BudgetReceipt>? receipts,
});

/// Files a file as a document of the family in the folder of the budget
/// and attaches it to an entry. Remembers the document once it is filed:
/// a second try attaches it and files nothing.
class BudgetReceiptUpload {
  BudgetReceiptUpload({
    required this.uploader,
    required this.writer,
    required this.entry,
    required this.held,
    required this.file,
  });

  final DocumentUploader uploader;
  final BudgetWriter writer;

  /// The entry the receipt is for.
  final int entry;

  /// The documents that hang at it already.
  final List<int> held;
  final SharedFile file;

  int? _filed;

  /// The file is a document already; what is left is attaching it.
  bool get filed => _filed != null;

  /// [key] names the try to file the document: sent again with the same
  /// [name] and [category], the server files it once. [folderName] is what
  /// the folder of the budget is called if this is its first document.
  Future<BudgetReceiptOutcome> run({
    required String name,
    required String category,
    required String folderName,
    required String key,
  }) async {
    var document = _filed;
    if (document == null) {
      final outcome = await uploader.upload(
        File(file.path),
        name: name,
        fileName: file.name,
        mime: file.mime,
        fields: {
          'category': category,
          'visibility': 'family',
          'folder_key': budgetFolderKey,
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
          upload: failure,
          maxSize: outcome.maxSize,
          attach: null,
          receipts: null,
        );
      }
      document = _filed = outcome.id;
    }
    final answer = await writer.setReceipts(entry, [...held, document!]);
    return (
      upload: null,
      maxSize: null,
      attach: answer.failure,
      receipts: answer.receipts,
    );
  }
}
