import 'package:material_ui/material_ui.dart';

import '../../core/documents/document_uploader.dart';
import '../../core/documents/folder_upload.dart';
import '../../core/documents/folder_writer.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'document_folders_screen.dart' show folderFailureText;
import 'documents_providers.dart';
import 'documents_screen.dart' show documentIcon;

/// What uploading a folder of the device does, before and after it ran:
/// the folders and files with what becomes of each, the choices about what
/// is there already, and what cannot go.
class FolderUploadPreview extends StatelessWidget {
  const FolderUploadPreview({
    super.key,
    required this.plan,
    required this.onMerge,
    required this.onKeepBoth,
    this.onKeepBothFor,
    this.failed = const {},
    this.more = false,
    this.maxSize,
    this.keepBoth = false,
    this.sending,
  });

  final FolderUploadPlan plan;

  /// Uses the folder that is there for the one at this path, or files a
  /// new one next to it.
  final void Function(String key, bool merge) onMerge;

  /// Files a file next to a document of its file name, or leaves it out.
  final ValueChanged<bool> onKeepBoth;

  /// The same for the one file at this path; without it the files are not
  /// offered one by one.
  final void Function(String path, bool both)? onKeepBothFor;

  /// What the last run could not file, by its path.
  final Map<String, TreeFailure> failed;

  /// The folder holds more files than the app lists.
  final bool more;

  /// The largest file that goes, where known.
  final int? maxSize;
  final bool keepBoth;

  /// The path of what is being sent right now.
  final String? sending;

  String _failure(AppLocalizations l, TreeFailure failure) {
    if (failure.folder case final kind?) {
      return folderFailureText(l, FolderFailure(kind));
    }
    if (failure.file case final kind?) {
      return uploadFailureText(l, kind, maxSize: failure.maxSize);
    }
    return l.folderUploadParentFailed;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final uploads = plan.uploads.length;
    final creates = plan.creates.length;
    final skipped = plan.skipped.length;
    final rejected = plan.rejected;
    final conflicts = plan.folderConflicts;

    final rows =
        <
            ({
              String path,
              bool folder,
              int depth,
              IconData icon,
              String label,
              String status,
              bool wrong,
            })
          >[
            for (final folder in plan.folders)
              (
                path: folder.key,
                folder: true,
                depth: folder.depth,
                icon: folder.create
                    ? Icons.create_new_folder_outlined
                    : Icons.folder_outlined,
                label: folder.name,
                status: switch (failed[folder.key]) {
                  final failure? => _failure(l, failure),
                  null =>
                    folder.create
                        ? l.folderUploadWillCreate
                        : l.folderUploadWillMerge,
                },
                wrong: failed.containsKey(folder.key),
              ),
            for (final file in plan.files)
              if (file.action != TreeFileAction.reject)
                (
                  path: file.path,
                  folder: false,
                  depth: file.depth,
                  icon: switch (file.action) {
                    TreeFileAction.done => Icons.check_circle_outline,
                    TreeFileAction.skip => Icons.do_not_disturb_alt_outlined,
                    _ => documentIcon(
                      uploadTypeOf(file.fileName, file.file.mime),
                    ),
                  },
                  label: file.fileName,
                  status: switch (failed[file.path]) {
                    final failure? => _failure(l, failure),
                    null => switch (file.action) {
                      TreeFileAction.done => l.folderUploadIsDone,
                      TreeFileAction.skip => l.folderUploadWillSkip,
                      _ => l.folderUploadWillUpload,
                    },
                  },
                  wrong: failed.containsKey(file.path),
                ),
          ]
          ..sort((a, b) {
            final byPath = a.path.toLowerCase().compareTo(b.path.toLowerCase());
            if (byPath != 0) return byPath;
            return a.folder == b.folder ? 0 : (a.folder ? -1 : 1);
          });

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Text(text, style: theme.textTheme.titleSmall),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            l.folderUploadTitle(plan.rootName),
            style: theme.textTheme.titleSmall,
          ),
        ),
        Text(
          [
            l.documentFilesTitle(uploads),
            if (creates > 0) l.folderUploadCountFolders(creates),
            if (skipped > 0) l.folderUploadCountSkipped(skipped),
            if (rejected.isNotEmpty)
              l.folderUploadCountRejected(rejected.length),
          ].join(' · '),
          style: quiet,
        ),
        if (more)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(l.folderUploadMore(treeFileMax), style: quiet),
          ),
        for (final row in rows)
          Padding(
            padding: EdgeInsets.only(left: 16.0 * (row.depth - 1).clamp(0, 4)),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: row.path == sending
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(row.icon),
              title: Text(row.label),
              subtitle: Text(
                row.status,
                style: row.wrong ? TextStyle(color: scheme.error) : null,
              ),
            ),
          ),
        if (conflicts.isNotEmpty) ...[
          heading(l.folderUploadExistingFolders),
          for (final folder in conflicts)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(folder.key.replaceAll('/', ' · ')),
              subtitle: Text(
                folder.create
                    ? l.folderUploadMergeOff(folder.name)
                    : l.folderUploadMerge,
              ),
              value: !folder.create,
              onChanged: (merge) => onMerge(folder.key, merge),
            ),
        ],
        if (plan.fileConflicts > 0)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.folderUploadSkipExisting),
            subtitle: Text(l.folderUploadSkipExistingHint(plan.fileConflicts)),
            value: !keepBoth,
            onChanged: (skip) => onKeepBoth(!skip),
          ),
        // One by one where there is more than one to decide about.
        if (onKeepBothFor != null && plan.fileConflicts > 1) ...[
          heading(l.folderUploadEachFile),
          for (final file in plan.conflictFiles)
            SwitchListTile(
              key: ValueKey('folder upload both ${file.path}'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(file.path.replaceAll('/', ' · ')),
              subtitle: Text(
                file.action == TreeFileAction.skip
                    ? l.folderUploadFileSkip
                    : l.folderUploadFileBoth(file.fileName),
              ),
              value: file.action != TreeFileAction.skip,
              onChanged: (both) => onKeepBothFor!(file.path, both),
            ),
        ],
        if (rejected.isNotEmpty) ...[
          heading(l.folderUploadRejectedTitle(rejected.length)),
          for (final file in rejected)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.error_outline),
              title: Text(file.path),
              subtitle: Text(l.folderUploadReject(file.reason?.name ?? '')),
            ),
        ],
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(switch (maxSize) {
            null => l.folderUploadHintNoLimit,
            final size => l.folderUploadHint(fileSizeText(l, size)),
          }, style: quiet),
        ),
      ],
    );
  }
}
