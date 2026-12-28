import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/documents/document_types.dart';
import '../../core/documents/documents_held.dart';
import '../../core/share/shared_content.dart';
import '../../core/tasks/task_documents.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../documents/documents_providers.dart';
import '../documents/documents_screen.dart' show documentIcon;
import '../inventory/inventory_providers.dart' show receiptChoices;
import '../inventory/inventory_receipt_sheets.dart';

String taskDocumentErrorText(AppLocalizations l, TaskDocumentException e) =>
    switch (e.failure) {
      TaskDocumentFailure.offline => l.adminErrorOffline,
      TaskDocumentFailure.noDocuments => l.taskDocumentNoDocuments,
      TaskDocumentFailure.locked => l.taskDocumentLocked,
      TaskDocumentFailure.gone => l.taskGone,
      TaskDocumentFailure.ended => l.taskCommentSignedOut,
      TaskDocumentFailure.refused => e.detail ?? l.errorGeneric,
    };

/// The documents linked to a task the server knows: open one; where the
/// task may be changed, attach one that lies under "Documents", upload a
/// file or a photo into the folder "Tasks", or unlink one.
class TaskDocumentsSection extends ConsumerStatefulWidget {
  const TaskDocumentsSection({
    super.key,
    required this.task,
    required this.mayChange,
    required this.mayUpload,
  });

  final TaskRow task;

  /// Whether documents may be attached and unlinked.
  final bool mayChange;

  /// Whether a new file may be filed as a document.
  final bool mayUpload;

  @override
  ConsumerState<TaskDocumentsSection> createState() =>
      _TaskDocumentsSectionState();
}

class _TaskDocumentsSectionState extends ConsumerState<TaskDocumentsSection> {
  var _busy = false;

  int get _serverId => widget.task.serverId!;

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _change(
    Future<List<TaskDocument>> Function(TaskDocuments documents) change,
  ) async {
    final l = context.l10n;
    setState(() => _busy = true);
    try {
      await change(ref.read(taskDocumentsServiceProvider));
      if (mounted) ref.invalidate(taskDocumentsProvider(_serverId));
    } on TaskDocumentException catch (e) {
      if (mounted) _say(taskDocumentErrorText(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add(List<TaskDocument> linked) async {
    final source = await showReceiptSourceSheet(
      context,
      upload: widget.mayUpload,
    );
    if (source == null || !mounted) return;
    switch (source) {
      case ReceiptSource.existing:
        await _pick(linked);
      case ReceiptSource.file || ReceiptSource.photo:
        await _upload(photo: source == ReceiptSource.photo);
    }
  }

  Future<void> _pick(List<TaskDocument> linked) async {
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
          attached: {for (final d in linked) d.id},
          day: (day) => documentDay(l, day),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    await _change((documents) => documents.attach(_serverId, picked));
  }

  Future<void> _upload({required bool photo}) async {
    final l = context.l10n;
    final uploader = ref.read(documentUploaderProvider);
    if (uploader == null) return;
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
    final upload = TaskDocumentUpload(
      uploader: uploader,
      documents: ref.read(taskDocumentsServiceProvider),
      task: widget.task,
      file: file,
    );
    final folder = l.taskDocumentsFolder;
    try {
      await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => ReceiptUploadSheet(
          title: l.taskDocumentUploadTitle,
          hint: l.taskDocumentUploadHint(folder),
          category: 'other',
          fileLine: l.documentFileLine(file.name, fileSizeText(l, file.size)),
          name: _nameOf(file.name),
          folder: folder,
          send: (name, category, key) async {
            final outcome = await upload.run(
              name: name,
              category: category,
              folderName: folder,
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
                  taskDocumentErrorText(l, failure),
                ),
                filed: true,
              );
            }
            return null;
          },
        ),
      );
    } finally {
      // The file that was put down for the upload.
      await SharedContent.forget(got.files);
      if (mounted && upload.filed) {
        ref.invalidate(taskDocumentsProvider(_serverId));
      }
    }
  }

  /// The file's name without its ending, as the document is called.
  static String _nameOf(String fileName) {
    final dot = fileName.lastIndexOf('.');
    return dot > 0 ? fileName.substring(0, dot) : fileName;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final value = ref.watch(taskDocumentsProvider(_serverId));
    final linked = value.value;
    // What can be picked: watched, so that it is there when asked for.
    if (widget.mayChange) ref.watch(documentsHeldProvider);

    final children = <Widget>[];
    if (linked == null && value.hasError) {
      final error = value.error;
      // Without documents there is nothing to show here at all.
      if (error is TaskDocumentException &&
          error.failure == TaskDocumentFailure.noDocuments) {
        return const SizedBox.shrink();
      }
      children.add(
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.cloud_off_outlined, color: muted),
          title: Text(l.taskDocumentsLoadFailed),
          subtitle: error is TaskDocumentException
              ? Text(taskDocumentErrorText(l, error))
              : null,
          trailing: TextButton(
            onPressed: () => ref.invalidate(taskDocumentsProvider(_serverId)),
            child: Text(l.retry),
          ),
        ),
      );
    } else if (linked == null) {
      children.add(
        const Padding(
          padding: EdgeInsets.all(12),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    } else {
      if (linked.isEmpty) {
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              l.taskDocumentsEmpty,
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
          ),
        );
      }
      for (final document in linked) {
        children.add(
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(documentIcon(document.mimeType)),
            title: Text(document.name),
            subtitle: document.fileSize == null
                ? null
                : Text(fileSizeText(l, document.fileSize!)),
            onTap: () => context.push('/more/documents/${document.id}'),
            trailing: widget.mayChange
                ? IconButton(
                    tooltip: l.taskDocumentRemove(document.name),
                    icon: const Icon(Icons.link_off),
                    onPressed: _busy
                        ? null
                        : () => _change(
                            (documents) =>
                                documents.detach(_serverId, document.id),
                          ),
                  )
                : null,
          ),
        );
      }
      if (widget.mayChange) {
        children.add(
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy ? null : () => _add(linked),
              icon: const Icon(Icons.attach_file),
              label: Text(l.taskDocumentsAdd),
            ),
          ),
        );
      }
    }

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.attach_file, size: 18, color: muted),
              const SizedBox(width: 8),
              Text(
                l.taskDocumentsTitle,
                style: theme.textTheme.labelLarge?.copyWith(color: muted),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ...children,
        ],
      ),
    );
  }
}
