import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/budget/budget.dart';
import '../../core/budget/budget_receipts.dart';
import '../../core/budget/budget_writer.dart' show BudgetWriteFailure;
import '../../core/documents/document_draft.dart' show documentNameMax;
import '../../core/documents/document_types.dart';
import '../../core/documents/documents_held.dart';
import '../../core/inventory/inventory.dart' show InventoryReceipt;
import '../../core/look/clock.dart';
import '../../core/share/shared_content.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../documents/documents_providers.dart';
import '../inventory/inventory_history.dart' show InventoryReceipts;
import '../inventory/inventory_providers.dart' show receiptChoices;
import '../inventory/inventory_receipt_sheets.dart';
import 'budget_providers.dart';

/// What a receipt of [entry] is called unless the person says otherwise,
/// as in the web app: "Beleg: Semmeln (13.12.2026)". The title is cut where
/// the name would be longer than a document may be called.
String budgetReceiptName(AppLocalizations l, BudgetEntry entry) {
  final date = numericDate(DateTime.parse(entry.date));
  final room = documentNameMax - l.budgetReceiptName('', date).length;
  final title = entry.title.trim();
  return l.budgetReceiptName(
    title.length > room ? title.substring(0, room).trimRight() : title,
    date,
  );
}

/// The receipts of an entry, each by its name; one the device holds opens.
/// Where [mayAttach] says the account may attach receipts, the section also
/// stands empty, with the button to attach one, and each can be detached.
class BudgetReceiptsSection extends ConsumerStatefulWidget {
  const BudgetReceiptsSection({
    super.key,
    required this.entry,
    required this.receipts,
    this.mayAttach = false,
  });

  final BudgetEntry entry;
  final List<BudgetReceipt> receipts;
  final bool mayAttach;

  @override
  ConsumerState<BudgetReceiptsSection> createState() =>
      _BudgetReceiptsSectionState();
}

class _BudgetReceiptsSectionState extends ConsumerState<BudgetReceiptsSection> {
  /// What hangs at the entry now: the server's answer to the last change.
  late var _receipts = widget.receipts;
  var _busy = false;

  List<int> get _held => [for (final r in _receipts) r.documentId];

  /// What went wrong last, shown under the receipts: the section sits in a
  /// sheet, and a snack bar of the page would stay hidden behind it.
  String? _message;

  void _say(String? text) => setState(() => _message = text);

  /// Sets the receipts to [documents]; says what went wrong.
  Future<void> _set(List<int> documents) async {
    final writer = ref.read(budgetWriterProvider);
    final id = widget.entry.id;
    if (writer == null || id == null || _busy) return;
    final l = context.l10n;
    setState(() {
      _busy = true;
      _message = null;
    });
    final answer = await writer.setReceipts(id, documents);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (answer.receipts case final receipts?) _receipts = receipts;
    });
    if (answer.failure case final failure?) {
      _say(
        failure == BudgetWriteFailure.offline
            ? l.budgetReceiptsOffline
            : budgetWriteFailureText(l, failure),
      );
    }
  }

  Future<void> _detach(InventoryReceipt receipt) async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.inventoryReceiptDetachTitle(receipt.name),
      detail: l.inventoryReceiptDetachBody,
      confirm: l.inventoryReceiptDetachConfirm,
    );
    if (!sure || !mounted) return;
    await _set([
      for (final id in _held)
        if (id != receipt.documentId) id,
    ]);
  }

  /// Asks where the receipt comes from and goes on from there.
  Future<void> _add({required bool upload}) async {
    _say(null);
    final source = await showReceiptSourceSheet(context, upload: upload);
    if (source == null || !mounted) return;
    switch (source) {
      case ReceiptSource.existing:
        await _pick();
      case ReceiptSource.file || ReceiptSource.photo:
        await _upload(photo: source == ReceiptSource.photo);
    }
  }

  /// Lets the person choose a document the device holds.
  Future<void> _pick() async {
    final l = context.l10n;
    final held = ref.read(documentsHeldProvider) ?? DocumentsHeld.empty;
    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => ReceiptPickerSheet(
        documents: receiptChoices(
          held,
          attached: _held.toSet(),
          day: (day) => documentDay(l, day),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    await _set([..._held, picked]);
  }

  /// Gets a file or a photo from the person and files it as a receipt.
  Future<void> _upload({required bool photo}) async {
    final l = context.l10n;
    final uploader = ref.read(documentUploaderProvider);
    final writer = ref.read(budgetWriterProvider);
    final id = widget.entry.id;
    if (uploader == null || writer == null || id == null) return;
    final source = ref.read(documentSourceProvider);
    final got = photo
        ? await source.photo()
        : await source.pick(documentUploadTypes, max: 1);
    if (!mounted) return;
    if (got.failure case final failure?) {
      _say(documentSourceFailureText(l, failure));
      return;
    }
    if (got.files.isEmpty) return;
    final file = got.files.first;
    final upload = BudgetReceiptUpload(
      uploader: uploader,
      writer: writer,
      entry: id,
      held: _held,
      file: file,
    );
    try {
      await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => ReceiptUploadSheet(
          fileLine: l.documentFileLine(file.name, fileSizeText(l, file.size)),
          name: budgetReceiptName(l, widget.entry),
          folder: l.budgetReceiptFolder,
          category: budgetReceiptCategory,
          send: (name, category, key) async {
            final outcome = await upload.run(
              name: name,
              category: category,
              folderName: l.budgetReceiptFolder,
              key: key,
            );
            if (outcome.upload case final failure?) {
              return (
                text: uploadFailureText(l, failure, maxSize: outcome.maxSize),
                filed: false,
              );
            }
            if (outcome.attach case final failure?) {
              return (
                text: l.inventoryReceiptFiledNotAttached(
                  budgetWriteFailureText(l, failure),
                ),
                filed: true,
              );
            }
            if (mounted && outcome.receipts != null) {
              setState(() => _receipts = outcome.receipts!);
            }
            return null;
          },
        ),
      );
    } finally {
      // The file that was put down for the upload.
      await SharedContent.forget(got.files);
    }
  }

  @override
  Widget build(BuildContext context) {
    final documents = ref.watch(documentsHeldProvider);
    final readsDocuments = ref.watch(budgetReadsDocumentsProvider);
    // Attaching takes the right to read the documents, filing a new one
    // the right to write them.
    final mayAttach = widget.mayAttach && readsDocuments;
    final mayUpload =
        mayAttach &&
        ref.watch(budgetFilesDocumentsProvider) &&
        ref.watch(documentUploaderProvider) != null;
    final open = readsDocuments && documents != null;
    final theme = Theme.of(context);
    final receipts = InventoryReceipts(
      receipts: [
        for (final receipt in _receipts)
          InventoryReceipt(documentId: receipt.documentId, name: receipt.name),
      ],
      hint: context.l10n.budgetReceiptsHint,
      held: {
        if (open)
          for (final receipt in _receipts)
            if (documents.document(receipt.documentId) != null)
              receipt.documentId,
      },
      onOpen: open
          ? (document) {
              final router = GoRouter.of(context);
              Navigator.of(context).pop();
              router.push('/more/documents/$document');
            }
          : null,
      onAdd: mayAttach ? () => unawaited(_add(upload: mayUpload)) : null,
      onDetach: mayAttach ? (receipt) => unawaited(_detach(receipt)) : null,
      busy: _busy,
    );
    final message = _message;
    if (message == null) return receipts;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        receipts,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            message,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
      ],
    );
  }
}
