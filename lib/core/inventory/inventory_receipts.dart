import 'dart:io';

import '../documents/document_uploader.dart';
import '../share/shared_content.dart';
import 'inventory_failure.dart';
import 'inventory_writer.dart';

/// Names the folder the server keeps for the documents of the inventory.
const inventoryFolderKey = 'inventory';

/// The category a receipt is filed under unless the person says otherwise.
const receiptCategory = 'warranty';

/// What became of filing a receipt: nothing wrong; the file did not become
/// a document ([upload], with the largest file the server takes where it is
/// too large); or it did and is not attached to the thing ([attach]).
typedef ReceiptUploadOutcome = ({
  DocumentUploadFailure? upload,
  int? maxSize,
  InventoryFailure? attach,
});

/// Files a file as a document of the family in the folder of the
/// inventory and attaches it to a thing. Remembers the document once it is
/// filed: a second try attaches it and files nothing.
class ReceiptUpload {
  ReceiptUpload({
    required this.uploader,
    required this.writer,
    required this.item,
    required this.file,
  });

  final DocumentUploader uploader;
  final InventoryWriter writer;

  /// The thing the receipt is for.
  final int item;
  final SharedFile file;

  int? _filed;

  /// The file is a document already; what is left is attaching it.
  bool get filed => _filed != null;

  /// [key] names the try to file the document: sent again with the same
  /// [name] and [category], the server files it once. [folderName] is what
  /// the folder of the inventory is called if this is its first document.
  Future<ReceiptUploadOutcome> run({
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
          'folder_key': inventoryFolderKey,
          'folder_name': folderName,
        },
        key: key,
      );
      // Filed without a number in the answer: the same key asks again.
      final failure =
          outcome.failure ??
          (outcome.id == null ? DocumentUploadFailure.unanswered : null);
      if (failure != null) {
        return (upload: failure, maxSize: outcome.maxSize, attach: null);
      }
      document = _filed = outcome.id;
    }
    final failure = await writer.changeReceipts(item, attach: document);
    return (upload: null, maxSize: null, attach: failure);
  }
}
