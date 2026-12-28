import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/areas/area_held.dart';
import '../../core/budget/budget.dart';
import '../../core/documents/document_draft.dart' show documentNameMax;
import '../../core/documents/document_types.dart';
import '../../core/documents/documents.dart';
import '../../core/documents/documents_held.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../documents/documents_providers.dart';
import '../inventory/inventory_providers.dart' show receiptChoices;
import '../inventory/inventory_receipt_sheets.dart';
import 'budget_providers.dart';

/// [name] with [text] put in, [text] cut where the whole would be longer
/// than a document may be called.
String _fitted(String Function(String text) name, String text) {
  final room = documentNameMax - name('').length;
  final trimmed = text.trim();
  final whole = name(
    trimmed.length > room && room > 0
        ? trimmed.substring(0, room).trimRight()
        : trimmed,
  );
  return whole.length > documentNameMax
      ? whole.substring(0, documentNameMax)
      : whole;
}

/// What a receipt of an expense called [title] in [group] is called, as in
/// the web app: "Beleg: Pizza (WG)"; [file] where the title is empty.
String splitReceiptName(
  AppLocalizations l, {
  required String title,
  required String group,
  required String file,
}) => _fitted(
  (text) => l.splitReceiptDocumentName(text, group),
  title.trim().isEmpty ? file : title,
);

/// What the proof of a payment in [group] is called, as in the web app:
/// "Zahlungsnachweis WG: Überweisung.png".
String splitProofName(
  AppLocalizations l, {
  required String group,
  required String file,
}) => _fitted((text) => l.splitProofDocumentName(group, text), file);

/// What the account may do with receipts: [attach] documents it reads,
/// [upload] files and photos as new documents.
({bool attach, bool upload}) splitReceiptRights(WidgetRef ref) {
  final attach = ref.watch(budgetReadsDocumentsProvider);
  return (
    attach: attach,
    upload:
        attach &&
        ref.watch(budgetFilesDocumentsProvider) &&
        ref.watch(documentUploaderProvider) != null,
  );
}

/// Asks where a receipt comes from and gets it: a document the device
/// holds, not among [attached], or files or a photo to file on saving.
/// [say] tells what went wrong; [cache] learns where chosen files lie.
Future<({BudgetReceipt? document, List<SplitPendingFile> files})>
chooseSplitReceipt(
  BuildContext context,
  WidgetRef ref, {
  required bool upload,
  required Set<int> attached,
  required int max,
  required void Function(String text) say,
  required void Function(Future<Directory> Function() cache) cache,
}) async {
  const none = (document: null, files: <SplitPendingFile>[]);
  final l = context.l10n;
  final source = await showReceiptSourceSheet(context, upload: upload);
  if (source == null || !context.mounted) return none;
  if (source == ReceiptSource.existing) {
    // Nothing may have read the documents yet: wait for them.
    await areaRead(ref, documentsArea);
    final held = ref.read(documentsHeldProvider) ?? DocumentsHeld.empty;
    if (!context.mounted) return none;
    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => ReceiptPickerSheet(
        documents: receiptChoices(
          held,
          attached: attached,
          day: (day) => documentDay(l, day),
        ),
      ),
    );
    if (picked == null) return none;
    return (
      document: (documentId: picked, name: held.document(picked)?.name ?? ''),
      files: <SplitPendingFile>[],
    );
  }
  cache(ref.read(documentDropCacheProvider));
  final device = ref.read(documentSourceProvider);
  final got = source == ReceiptSource.photo
      ? await device.photo()
      : await device.pick(documentUploadTypes, max: max);
  if (got.failure case final failure?) {
    say(documentSourceFailureText(l, failure));
    return none;
  }
  return (
    document: null,
    files: [
      for (final file in got.files.take(max))
        (key: const Uuid().v4(), file: file),
    ],
  );
}

/// The receipts chosen in a form: the documents with "Entfernen", the
/// files that are filed on saving, and the button to add one where
/// [onAdd] is given. Keeps the documents of the device read while it
/// shows, for choosing among them.
class SplitReceiptsField extends ConsumerWidget {
  const SplitReceiptsField({
    super.key,
    required this.title,
    required this.hint,
    required this.pending,
    required this.addLabel,
    required this.receipts,
    required this.files,
    required this.onRemove,
    required this.onRemoveFile,
    this.onAdd,
    this.busy = false,
  });

  final String title;
  final String hint;

  /// Said under a file that is not filed yet.
  final String pending;
  final String addLabel;
  final List<BudgetReceipt> receipts;
  final List<SplitPendingFile> files;
  final void Function(int document) onRemove;
  final void Function(String key) onRemoveFile;
  final VoidCallback? onAdd;

  /// Saving: the buttons rest.
  final bool busy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(documentsHeldProvider);
    final l = context.l10n;
    final theme = Theme.of(context);
    final add = onAdd;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Text(
          hint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        for (final receipt in receipts)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.attach_file),
            title: Text(receipt.name.isEmpty ? '–' : receipt.name),
            trailing: IconButton(
              tooltip: l.splitReceiptRemove(receipt.name),
              icon: const Icon(Icons.close),
              onPressed: busy ? null : () => onRemove(receipt.documentId),
            ),
          ),
        for (final (:key, :file) in files)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.upload_file),
            title: Text(
              l.documentFileLine(file.name, fileSizeText(l, file.size)),
            ),
            subtitle: Text(pending),
            trailing: IconButton(
              tooltip: l.splitReceiptRemove(file.name),
              icon: const Icon(Icons.close),
              onPressed: busy ? null : () => onRemoveFile(key),
            ),
          ),
        if (add != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: busy ? null : add,
              icon: const Icon(Icons.add),
              label: Text(addLabel),
            ),
          ),
      ],
    );
  }
}

/// The receipts of an expense in its sheet, each by its name; one the
/// device holds opens on a tap.
class SplitReceiptsList extends ConsumerWidget {
  const SplitReceiptsList({super.key, required this.receipts});

  final List<BudgetReceipt> receipts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final documents = ref.watch(documentsHeldProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.splitReceipts, style: Theme.of(context).textTheme.titleSmall),
        for (final receipt in receipts)
          Builder(
            builder: (context) {
              final held = documents?.document(receipt.documentId) != null;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: const Icon(Icons.attach_file),
                title: Text(receipt.name.isEmpty ? '–' : receipt.name),
                trailing: held ? const Icon(Icons.chevron_right) : null,
                onTap: held
                    ? () {
                        final router = GoRouter.of(context);
                        Navigator.of(context).pop();
                        router.push('/more/documents/${receipt.documentId}');
                      }
                    : null,
              );
            },
          ),
      ],
    );
  }
}
