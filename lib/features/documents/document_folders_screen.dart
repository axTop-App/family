import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/documents/document_folders.dart';
import '../../core/documents/documents.dart';
import '../../core/documents/documents_held.dart';
import '../../core/documents/folder_writer.dart';
import '../../core/widgets/area_scaffold.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'documents_providers.dart';

/// What asking the server about a deletion came to.
typedef FolderImpactAnswer = ({
  FolderDeleteImpact? impact,
  FolderFailure? failure,
});

/// The folders of the documents: the tree, and for an account that may
/// write the way to file, change and delete them.
class DocumentFoldersScreen extends ConsumerWidget {
  const DocumentFoldersScreen({super.key});

  Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    List<DocumentFolder> folders, [
    DocumentFolder? folder,
  ]) {
    // Names one try to file a folder: the same one sent again is filed
    // once.
    var key = const Uuid().v4();
    String? sent;
    const signedOut = FolderFailure(FolderFailureKind.signedOut);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => FolderSheet(
        folder: folder,
        folders: folders,
        onSave: (name, parentId) async {
          final writer = ref.read(folderWriterProvider);
          if (writer == null) return signedOut;
          if (folder != null) {
            return writer.change(folder, name: name, parentId: parentId);
          }
          final print = '$name\u0000$parentId';
          if (sent != null && sent != print) key = const Uuid().v4();
          sent = print;
          return writer.create(name, parentId: parentId, key: key);
        },
        onImpact: folder == null
            ? null
            : () async {
                final writer = ref.read(folderWriterProvider);
                return writer == null
                    ? (impact: null, failure: signedOut)
                    : writer.impact(folder);
              },
        onDelete: folder == null
            ? null
            : (impact, withDocuments) async {
                final writer = ref.read(folderWriterProvider);
                return writer == null
                    ? signedOut
                    : writer.delete(
                        folder,
                        impact,
                        withDocuments: withDocuments,
                      );
              },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final canWrite =
        (ref.watch(authProvider).value?.canWrite(documentsArea) ?? false) &&
        ref.watch(folderWriterProvider) != null;
    final held = ref.watch(documentsHeldProvider);
    void create() => _open(context, ref, held?.folders ?? const []);
    return AreaScaffold(
      module: documentsArea,
      title: l.documentsFolders,
      floatingActionButton: canWrite && held != null
          ? FloatingActionButton.extended(
              onPressed: create,
              icon: const Icon(Icons.create_new_folder_outlined),
              label: Text(l.folderNew),
            )
          : null,
      builder: (context) {
        final folders = held?.folders ?? const <DocumentFolder>[];
        return DocumentFoldersView(
          tree: folderTree(folders),
          counts: folderDocumentCounts(held?.current ?? const []),
          onOpen: canWrite
              ? (folder) => _open(context, ref, folders, folder)
              : null,
          onNew: canWrite ? create : null,
        );
      },
    );
  }
}

/// The folders as a tree, each with the number of its documents.
class DocumentFoldersView extends StatelessWidget {
  const DocumentFoldersView({
    super.key,
    required this.tree,
    required this.counts,
    this.onOpen,
    this.onNew,
  });

  final List<FolderNode> tree;

  /// How many documents lie directly in each folder, by its id.
  final Map<int, int> counts;

  /// Opens a folder to change it; `null` for an account that may only
  /// read.
  final void Function(DocumentFolder folder)? onOpen;

  /// Files the first folder; `null` for an account that may only read.
  final VoidCallback? onNew;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    if (tree.isEmpty) {
      return ScrollableFill(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            EmptyState(
              icon: Icons.folder_off_outlined,
              title: l.foldersEmptyTitle,
            ),
            if (onNew case final create?)
              FilledButton.icon(
                onPressed: create,
                icon: const Icon(Icons.create_new_folder_outlined),
                label: Text(l.folderNew),
              ),
          ],
        ),
      );
    }
    final open = onOpen;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      // Room for the button over the last folder.
      padding: const EdgeInsets.only(top: 8, bottom: 96),
      children: [
        for (final node in tree)
          ListTile(
            contentPadding: EdgeInsets.only(
              left: 20 + 28.0 * node.depth,
              right: 20,
            ),
            leading: const Icon(Icons.folder_outlined),
            title: Text(node.folder.name),
            subtitle: Text(
              l.folderDocuments(counts[node.folder.id] ?? 0),
              style: TextStyle(color: muted),
            ),
            trailing: open == null ? null : const Icon(Icons.chevron_right),
            onTap: open == null ? null : () => open(node.folder),
          ),
      ],
    );
  }
}

/// What the app says when a change to a folder did not go through.
String folderFailureText(AppLocalizations l, FolderFailure failure) =>
    switch (failure.kind) {
      FolderFailureKind.offline => l.noteFailOffline,
      FolderFailureKind.unanswered => l.noteFailUnanswered,
      FolderFailureKind.temporary => l.noteFailTemporary,
      FolderFailureKind.signedOut => l.noteFailSignedOut,
      FolderFailureKind.readOnly => l.uploadFailReadOnly,
      FolderFailureKind.noAccess => l.documentFailNoAccess,
      FolderFailureKind.gone => l.folderFailGone,
      FolderFailureKind.parentMissing => l.documentFailFolderMissing,
      FolderFailureKind.tooDeep => l.folderFailTooDeep,
      FolderFailureKind.nameTaken => l.folderFailNameTaken,
      FolderFailureKind.contentChanged => l.folderFailContentChanged,
      FolderFailureKind.notManageable => l.folderFailNotManageable,
      FolderFailureKind.busy => l.folderFailBusy,
      FolderFailureKind.partial => l.folderFailPartial(
        failure.deleted,
        failure.failed,
      ),
      FolderFailureKind.invalid => l.uploadFailInvalid,
      FolderFailureKind.refused => l.noteFailRefused,
    };

/// The name of a module whose records hang on documents, by its key in the
/// preview of a deletion.
String folderLinkedName(AppLocalizations l, String module) => switch (module) {
  'calendar' => l.moduleCalendar,
  'tasks' => l.navTasks,
  'budget' => l.moduleBudget,
  'split_expenses' => l.moduleSplitExpenses,
  'inventory' => l.moduleInventory,
  'housekeeping' => l.moduleHousekeeping,
  _ => module,
};

/// Asks what becomes of the documents of a folder that is deleted: `false`
/// to keep them, `true` to delete them along, `null` where the person gave
/// up.
class FolderDeleteDialog extends StatelessWidget {
  const FolderDeleteDialog({
    super.key,
    required this.name,
    required this.impact,
  });

  final String name;
  final FolderDeleteImpact impact;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(l.folderDeleteTitle(name)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              [
                l.folderDeleteDocuments(impact.documents),
                if (impact.subfolders > 0)
                  l.folderDeleteSubfolders(impact.subfolders),
              ].join(' '),
            ),
            if (impact.linked.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(l.folderDeleteLinked),
              Text(
                [
                  for (final entry in impact.linked.entries)
                    '${folderLinkedName(l, entry.key)}: ${entry.value}',
                ].join(' · '),
              ),
            ],
            if (!impact.canDeleteDocuments) ...[
              const SizedBox(height: 12),
              Text(l.folderDeleteNotAllowed),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l.folderDeleteKeep, textAlign: TextAlign.center),
            ),
            const SizedBox(height: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.error,
                foregroundColor: scheme.onError,
              ),
              onPressed: impact.canDeleteDocuments
                  ? () => Navigator.of(context).pop(true)
                  : null,
              child: Text(l.folderDeleteAll, textAlign: TextAlign.center),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l.cancel),
            ),
          ],
        ),
      ),
    );
  }
}

/// Name and place of one folder, to file it or to change it, and the way
/// to delete it.
class FolderSheet extends StatefulWidget {
  const FolderSheet({
    super.key,
    required this.folder,
    required this.folders,
    required this.onSave,
    this.onImpact,
    this.onDelete,
  });

  /// The folder to change; `null` for a new one.
  final DocumentFolder? folder;

  /// All folders, to choose where this one lies.
  final List<DocumentFolder> folders;

  /// Sends the name and the folder it lies in, `null` for the top. Answers
  /// `null` when it went through.
  final Future<FolderFailure?> Function(String name, int? parentId) onSave;

  /// Asks the server what goes along when the folder is deleted.
  final Future<FolderImpactAnswer> Function()? onImpact;

  /// Deletes the folder as [onImpact] showed it, the documents in it along
  /// or not.
  final Future<FolderFailure?> Function(
    FolderDeleteImpact impact,
    bool withDocuments,
  )?
  onDelete;

  @override
  State<FolderSheet> createState() => _FolderSheetState();
}

class _FolderSheetState extends State<FolderSheet> {
  late final _name = TextEditingController(text: widget.folder?.name ?? '');
  late int? _parent = widget.folder?.parentId;
  bool _busy = false;
  bool _nameMissing = false;
  FolderFailure? _failure;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _run(Future<FolderFailure?> Function() change) async {
    setState(() {
      _busy = true;
      _failure = null;
    });
    final failure = await change();
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _failure = failure;
    });
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameMissing = true);
      return;
    }
    await _run(() => widget.onSave(name, _parent));
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final folder = widget.folder;
    final ask = widget.onImpact;
    final delete = widget.onDelete;
    if (folder == null || ask == null || delete == null) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    final asked = await ask();
    if (!mounted) return;
    final impact = asked.impact;
    setState(() {
      _busy = false;
      _failure = impact == null
          ? asked.failure ?? const FolderFailure(FolderFailureKind.refused)
          : null;
    });
    if (impact == null) return;
    // Without documents there is nothing to choose.
    final bool? withDocuments;
    if (impact.documents == 0) {
      final sure = await confirmAction(
        context,
        title: l.folderDeleteTitle(folder.name),
        detail: impact.subfolders > 0
            ? l.folderDeleteSubfolders(impact.subfolders)
            : null,
        confirm: l.delete,
        destructive: true,
      );
      withDocuments = sure ? false : null;
    } else {
      withDocuments = await showDialog<bool>(
        context: context,
        builder: (context) =>
            FolderDeleteDialog(name: folder.name, impact: impact),
      );
    }
    if (withDocuments == null || !mounted) return;
    final along = withDocuments;
    await _run(() => delete(impact, along));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final failure = _failure;
    final atName = failure?.kind == FolderFailureKind.nameTaken;
    final atPlace =
        failure?.kind == FolderFailureKind.parentMissing ||
        failure?.kind == FolderFailureKind.tooDeep;
    final paths = folderPaths(widget.folders);
    final targets = folderTargets(widget.folders, moving: widget.folder?.id);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: AbsorbPointer(
        absorbing: _busy,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.folder == null ? l.folderNew : l.folderEdit,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              autofocus: widget.folder == null,
              onChanged: (_) => setState(() => _nameMissing = false),
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [
                LengthLimitingTextInputFormatter(folderNameMax),
              ],
              decoration: InputDecoration(
                labelText: l.folderName,
                errorText: _nameMissing
                    ? l.folderNameMissing
                    : atName && failure != null
                    ? folderFailureText(l, failure)
                    : null,
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              key: ValueKey('place $_parent'),
              initialValue: _parent ?? 0,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: l.folderLiesIn,
                errorText: atPlace && failure != null
                    ? folderFailureText(l, failure)
                    : null,
                errorMaxLines: 3,
              ),
              items: [
                DropdownMenuItem(value: 0, child: Text(l.folderTop)),
                for (final target in targets)
                  DropdownMenuItem(
                    value: target.id,
                    child: Text(
                      paths[target.id] ?? target.name,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                // Where the folder lies stays chosen, whatever the rules
                // say about it.
                if (_parent case final id?
                    when !targets.any((target) => target.id == id))
                  DropdownMenuItem(
                    value: id,
                    child: Text(
                      paths[id] ?? l.documentFolder,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (id) =>
                  setState(() => _parent = id == null || id == 0 ? null : id),
            ),
            if (failure != null && !atName && !atPlace) ...[
              const SizedBox(height: 12),
              Text(
                folderFailureText(l, failure),
                style: TextStyle(color: scheme.error),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                if (widget.onDelete != null)
                  TextButton(
                    onPressed: _delete,
                    style: TextButton.styleFrom(foregroundColor: scheme.error),
                    child: Text(l.delete),
                  ),
                const Spacer(),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else
                  FilledButton(onPressed: _save, child: Text(l.save)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
