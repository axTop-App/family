import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/documents/documents_held.dart';
import '../../core/widgets/failure_to_top.dart';
import '../../core/api/api_exception.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/db/database.dart';
import '../../core/documents/document_draft.dart';
import '../../core/documents/document_source.dart';
import '../../core/documents/document_uploader.dart';
import '../../core/documents/document_writer.dart';
import '../../core/documents/documents.dart';
import '../../core/documents/folder_upload.dart';
import '../../core/providers.dart';
import '../../core/share/shared_content.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../tasks/tasks_screen.dart' show membersProvider;
import 'documents_providers.dart';
import 'documents_screen.dart';
import 'folder_upload_preview.dart';

/// The files the person chose, or a photo they took, on their way to
/// becoming documents.
class NewDocument {
  const NewDocument({
    required this.files,
    this.photo = false,
    this.skipped = 0,
    this.leftOut = 0,
  }) : tree = null;

  /// A whole folder of the device with what lies in it.
  const NewDocument.tree(SourcedTree this.tree)
    : files = const [],
      photo = false,
      skipped = 0,
      leftOut = 0;

  /// At least one, unless it is a folder.
  final List<SharedFile> files;

  /// The folder the person chose, where it is one.
  final SourcedTree? tree;

  /// Taken with the camera just now; its file name says nothing.
  final bool photo;

  /// How many chosen files are missing: too large for the app, or not
  /// readable.
  final int skipped;

  /// How many came on top of the most the app takes at once.
  final int leftOut;

  SharedFile get file => files.first;
}

/// A file as the form shows it.
class DocumentFormFile {
  const DocumentFormFile({
    required this.icon,
    required this.line,
    this.problem,
    this.sending = false,
  });

  final IconData icon;

  /// Its name and size.
  final String line;

  /// Why it was not filed.
  final String? problem;

  /// It is on its way to the server right now.
  final bool sending;
}

/// What the form is told when saving did not go through.
class DocumentFormFailure {
  const DocumentFormFailure(
    this.text, {
    this.atFolder = false,
    this.gone = false,
  });

  final String text;

  /// The folder that was chosen is the reason.
  final bool atFolder;

  /// The document is gone: the form has nothing left to change.
  final bool gone;
}

/// Files [upload] as a new document, or changes the document [documentId].
class DocumentFormScreen extends ConsumerStatefulWidget {
  const DocumentFormScreen({super.key, this.upload, this.documentId});

  final NewDocument? upload;
  final int? documentId;

  @override
  ConsumerState<DocumentFormScreen> createState() => _DocumentFormScreenState();
}

class _DocumentFormScreenState extends ConsumerState<DocumentFormScreen> {
  /// The document and the draft as they were when the form opened.
  HouseholdDocument? _document;
  DocumentDraft? _initial;

  // Names one try to file a document: the same one sent again is filed
  // once.
  String _key = const Uuid().v4();
  String? _sent;

  /// Several files on their way, each with what became of it; `null` for
  /// one file and for a document that is changed.
  List<UploadItem>? _items;

  /// The one that is being sent.
  UploadItem? _sending;

  // A folder on its way: what the server takes, what the person chose
  // about what is there already, and what became of the last run.
  DocumentLimits? _limits;

  /// In the household's time, so that a name says the same on every device.
  String get _stamp =>
      folderUploadStamp(_opened, zone: ref.read(householdZoneProvider).value);
  final _opened = DateTime.now();
  final _duplicate = <String>{};
  bool _keepBoth = false;

  /// What was chosen for single files of the folder, by their path.
  final _keepBothFor = <String, bool>{};
  final _done = <String>{};
  final _own = <int>{};
  Map<String, TreeFailure> _failed = const {};
  bool _cancel = false;
  String? _treeProgress;
  String? _treeSending;

  /// The plan that is being carried out. While it runs the preview shows
  /// it and not a new one: what it files would stand there as being there
  /// already.
  FolderUploadPlan? _running;

  @override
  void initState() {
    super.initState();
    if (widget.upload?.tree != null) unawaited(_readLimits());
  }

  /// What the server takes, for the preview of a folder. Without a
  /// connection the preview does without.
  Future<void> _readLimits() async {
    try {
      final limits = await ref.read(documentUploaderProvider)?.limits();
      if (mounted) setState(() => _limits = limits);
    } on ApiException {
      // Sending says what is wrong.
    }
  }

  /// The largest file of a folder that goes: what the server takes, and
  /// never more than the app copies.
  int get _treeMaxSize => switch (_limits?.maxSize) {
    final max? when max < documentAppMaxSize => max,
    _ => documentAppMaxSize,
  };

  FolderUploadPlan _plan(SourcedTree tree, DocumentsHeld held, int? target) =>
      planFolderUpload(
        tree.files,
        folders: held.folders,
        documents: held.all,
        targetFolderId: target,
        maxSize: _treeMaxSize,
        types: _limits?.types,
        stamp: _stamp,
        duplicate: _duplicate,
        keepBoth: _keepBoth,
        keepBothFor: _keepBothFor,
        done: _done,
        own: _own,
      );

  /// Files the folder as the preview shows it and says how far it got.
  Future<DocumentFormFailure?> _saveTree(
    DocumentDraft draft,
    SourcedTree tree,
  ) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final uploader = ref.read(documentUploaderProvider);
    final source = ref.read(documentSourceProvider);
    if (uploader == null) return DocumentFormFailure(l.noteFailSignedOut);
    DocumentsHeld held() =>
        ref.read(documentsHeldProvider) ?? DocumentsHeld.empty;
    final plan = _plan(tree, held(), draft.folderId);
    if (!plan.hasWork) return DocumentFormFailure(l.folderUploadNothing);
    _cancel = false;
    setState(() {
      _failed = const {};
      _running = plan;
    });
    final result = await uploader.uploadTree(
      plan,
      fields: documentUploadFields(draft),
      limits: _limits,
      fetch: (file) async {
        final got = await source.fetch(file);
        return (
          file: got.file,
          failure: switch (got.failure) {
            null => null,
            DocumentSourceFailure.tooLarge => DocumentUploadFailure.tooLarge,
            _ => DocumentUploadFailure.unreadable,
          },
        );
      },
      onProgress: (step, total, path) {
        if (!mounted) return;
        setState(() {
          _treeProgress = l.folderUploadProgress(step, total);
          _treeSending = path;
        });
      },
      cancelled: () => _cancel,
    );
    _done.addAll(result.uploaded);
    _own.addAll(result.created.values);
    // The page opened without a connection: now it can say what the
    // server takes.
    if (_limits == null && result.stopped == null) await _readLimits();
    if (mounted) {
      setState(() {
        _failed = result.failed;
        _treeProgress = null;
        _treeSending = null;
        _running = null;
      });
    }
    final uploaded = result.uploaded.length;
    final stopped = result.stopped;
    if (stopped == null && !result.cancelled && result.failed.isEmpty) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              uploaded == 0
                  ? l.folderUploadFoldersOnly
                  : l.documentsUploaded(uploaded),
            ),
          ),
        );
      return null;
    }
    // The folder the whole upload was to go into is gone.
    final targetGone =
        result.replan &&
        draft.folderId != null &&
        !held().folders.any((f) => f.id == draft.folderId);
    if (targetGone) {
      return DocumentFormFailure(l.documentFailFolderMissing, atFolder: true);
    }
    return DocumentFormFailure(
      [
        l.folderUploadPartial(uploaded, plan.uploads.length),
        if (result.cancelled) l.folderUploadCancelled,
        if (result.replan)
          l.folderUploadReplan
        else if (stopped != null)
          uploadFailureText(l, stopped),
      ].join(' '),
    );
  }

  /// Files several files one after another and says how far it got.
  Future<DocumentFormFailure?> _saveAll(
    DocumentDraft draft,
    List<UploadItem> items,
  ) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final cache = ref.read(documentDropCacheProvider);
    final uploader = ref.read(documentUploaderProvider);
    if (uploader == null) return DocumentFormFailure(l.noteFailSignedOut);
    final stopped = await uploader.uploadAll(
      items,
      fields: documentUploadFields(draft),
      onProgress: (item) {
        if (mounted) setState(() => _sending = item);
      },
    );
    if (mounted) setState(() => _sending = null);
    final done = items.where((item) => item.done).length;
    if (done == items.length) {
      await SharedContent.discard(await cache());
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(l.documentsUploaded(done))));
      return null;
    }
    final reason = stopped == null ? null : uploadFailureText(l, stopped);
    return DocumentFormFailure(
      [
        if (done > 0 || reason == null)
          l.documentFilesPartial(done, items.length),
        ?reason,
      ].join(' '),
      atFolder: done == 0 && stopped == DocumentUploadFailure.folderMissing,
    );
  }

  Future<DocumentFormFailure?> _save(DocumentDraft draft) async {
    final l = context.l10n;
    final cache = ref.read(documentDropCacheProvider);
    if (widget.upload?.tree case final tree?) return _saveTree(draft, tree);
    if (_items case final items?) return _saveAll(draft, items);
    final document = _document;
    if (document != null) {
      final writer = ref.read(documentWriterProvider);
      final failure = writer == null
          ? DocumentWriteFailure.signedOut
          : await writer.update(document, draft);
      return failure == null
          ? null
          : DocumentFormFailure(
              documentWriteFailureText(l, failure),
              atFolder: failure == DocumentWriteFailure.folderMissing,
              gone: failure == DocumentWriteFailure.gone,
            );
    }
    final upload = widget.upload;
    final uploader = ref.read(documentUploaderProvider);
    if (upload == null || uploader == null) {
      return DocumentFormFailure(l.noteFailSignedOut);
    }
    if (_sent != null && _sent != draft.print) _key = const Uuid().v4();
    _sent = draft.print;
    final outcome = await uploader.upload(
      File(upload.file.path),
      name: draft.name,
      fileName: upload.file.name,
      mime: upload.file.mime,
      fields: documentUploadFields(draft),
      key: _key,
    );
    final failure = outcome.failure;
    if (failure == null) {
      await SharedContent.discard(await cache());
      return null;
    }
    return DocumentFormFailure(
      uploadFailureText(l, failure, maxSize: outcome.maxSize),
      atFolder: failure == DocumentUploadFailure.folderMissing,
    );
  }

  /// Removes the file that was put down for a new document.
  Future<void> _discard() async {
    // Of a folder nothing was put down.
    if (widget.upload == null || widget.upload?.tree != null) return;
    await SharedContent.discard(await ref.read(documentDropCacheProvider)());
  }

  void _close() {
    if (context.canPop()) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    // For the name of a folder that is there already.
    ref.watch(householdZoneProvider);
    final l = context.l10n;
    final upload = widget.upload;
    final id = widget.documentId;
    final title = id == null ? l.documentNew : l.documentEdit;
    final held = ref.watch(documentsHeldProvider);
    if (held == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    var initial = _initial;
    if (initial == null) {
      final document = id == null ? null : held.document(id);
      if ((id != null && document == null) || (id == null && upload == null)) {
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: EmptyState(
            icon: Icons.folder_open_outlined,
            title: l.documentFailGone,
          ),
        );
      }
      _document = document;
      if (document != null) {
        initial = DocumentDraft.of(document);
      } else if (upload!.tree != null) {
        initial = const DocumentDraft();
      } else if (upload.files.length > 1) {
        // Each is called what its file is called.
        _items = [
          for (final file in upload.files)
            UploadItem(
              file: file,
              name: switch (documentNameOf(file.name)) {
                '' => l.documentNew,
                final name => name,
              },
            ),
        ];
        initial = const DocumentDraft();
      } else {
        final zone = ref.read(householdZoneProvider).value;
        initial = DocumentDraft(
          name: upload.photo
              ? l.documentPhotoName(documentDay(l, householdToday(zone)))
              : documentNameOf(upload.file.name),
        );
      }
      _initial = initial;
    }
    final items = _items;
    final tree = upload?.tree;
    DocumentFormFile shown(SharedFile file, [UploadItem? item]) =>
        DocumentFormFile(
          icon: documentIcon(uploadTypeOf(file.name, file.mime)),
          line: l.documentFileLine(file.name, fileSizeText(l, file.size)),
          problem: switch (item?.failure) {
            null => null,
            final failure => uploadFailureText(
              l,
              failure,
              maxSize: item?.maxSize,
            ),
          },
          sending: item != null && identical(item, _sending),
        );
    final paths = held.paths;
    final folders = [
      for (final MapEntry(key: id, value: path) in paths.entries)
        (id: id, path: path),
    ]..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
    final self = ref.watch(authProvider).value?.account.user.id;
    final members = [
      for (final member
          in ref.watch(membersProvider).value ?? const <MemberRow>[])
        (id: member.id, name: member.displayName),
    ];
    return DocumentForm(
      title: title,
      saveLabel: id == null ? l.documentUpload : l.save,
      // Not yet filed: leaving the form asks, whatever was typed.
      unsaved: upload != null,
      initial: initial,
      // What is filed is no longer the form's to show.
      files: items != null
          ? [
              for (final item in items)
                if (!item.done) shown(item.file, item),
            ]
          : [if (upload != null && tree == null) shown(upload.file)],
      named: items == null && tree == null,
      progress:
          _treeProgress ??
          switch (_sending) {
            null => null,
            final item => l.documentFilesProgress(
              items!.indexOf(item) + 1,
              items.length,
            ),
          },
      preview: tree == null
          ? null
          : (context, draft) => FolderUploadPreview(
              plan: _running ?? _plan(tree, held, draft.folderId),
              failed: _failed,
              more: tree.more,
              maxSize: _limits == null ? null : _treeMaxSize,
              keepBoth: _keepBoth,
              sending: _treeSending,
              onMerge: (key, merge) => setState(
                () => merge ? _duplicate.remove(key) : _duplicate.add(key),
              ),
              // The choice about all takes the single ones back.
              onKeepBoth: (both) => setState(() {
                _keepBoth = both;
                _keepBothFor.clear();
              }),
              onKeepBothFor: (path, both) =>
                  setState(() => _keepBothFor[path] = both),
            ),
      onCancel: tree == null ? null : () => _cancel = true,
      folderLabel: tree == null ? null : l.folderLiesIn,
      notes: [
        if (upload != null && upload.leftOut > 0)
          l.documentFilesLeftOut(upload.leftOut, documentPickMax),
        if (upload != null && upload.skipped > 0)
          l.documentFilesSkipped(upload.skipped),
      ],
      folders: folders,
      members: members,
      selfId: self,
      onSave: _save,
      onSaved: _close,
      onDiscarded: () {
        unawaited(_discard());
        _close();
      },
    );
  }
}

/// The form of a document: its name and what else there is to say about
/// it.
class DocumentForm extends StatefulWidget {
  const DocumentForm({
    super.key,
    required this.title,
    required this.saveLabel,
    required this.initial,
    required this.folders,
    required this.members,
    required this.onSave,
    required this.onSaved,
    VoidCallback? onDiscarded,
    this.files = const [],
    this.named = true,
    this.progress,
    this.preview,
    this.onCancel,
    this.folderLabel,
    this.notes = const [],
    this.selfId,
    this.unsaved = false,
  }) : onDiscarded = onDiscarded ?? onSaved;

  final String title;
  final String saveLabel;
  final DocumentDraft initial;

  /// The files that become documents, where the form files new ones.
  final List<DocumentFormFile> files;

  /// Whether the form asks for the name. Several files have none in
  /// common: each is called what its file is called.
  final bool named;

  /// How far saving has got, while it runs.
  final String? progress;

  /// What stands in the place of the files: what uploading a folder would
  /// do with the draft as it is, since the folder chosen in the form says
  /// where it goes.
  final Widget Function(BuildContext context, DocumentDraft draft)? preview;

  /// Ends saving after the step that runs; without it saving cannot be
  /// ended.
  final VoidCallback? onCancel;

  /// What the choice of the folder is called, where it is not the folder
  /// of one document.
  final String? folderLabel;

  /// What there is to say about the files that did not make it into the
  /// form.
  final List<String> notes;

  /// The folders to choose from, each with its path.
  final List<({int id, String path})> folders;

  /// The members of the household.
  final List<({int id, String name})> members;

  /// The signed-in person, who sees their own documents anyway.
  final int? selfId;

  /// Whether leaving loses something even where nothing was typed.
  final bool unsaved;

  /// Sends the draft; `null` when it went through.
  final Future<DocumentFormFailure?> Function(DocumentDraft draft) onSave;
  final VoidCallback onSaved;

  /// The person left without saving.
  final VoidCallback onDiscarded;

  @override
  State<DocumentForm> createState() => _DocumentFormState();
}

class _DocumentFormState extends State<DocumentForm> {
  late final _name = TextEditingController(text: widget.initial.name);
  late final _description = TextEditingController(
    text: widget.initial.description,
  );
  late String _category = widget.initial.category;
  late int? _folder = widget.initial.folderId;
  late int? _subject = widget.initial.subjectId;
  late String _visibility = widget.initial.visibility;
  late final Set<int> _members = {...widget.initial.memberIds};
  late DateTime? _expires = widget.initial.expiresAt;
  late int? _reminder = widget.initial.sentReminder;
  bool _saving = false;
  bool _closing = false;
  bool _showFault = false;
  DocumentFormFailure? _failure;

  DocumentDraft get _draft => DocumentDraft(
    name: _name.text,
    description: _description.text,
    category: _category,
    folderId: _folder,
    subjectId: _subject,
    visibility: _visibility,
    memberIds: _members.toList(),
    expiresAt: _expires,
    reminderDays: _reminder,
  );

  bool get _dirty => widget.unsaved || _draft.print != widget.initial.print;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final draft = _draft;
    if ((widget.named ? draft.fault : draft.sharedFault) != null) {
      setState(() => _showFault = true);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _failure = null;
    });
    final failure = await widget.onSave(draft);
    if (!mounted) return;
    final gone = failure?.gone ?? false;
    if (failure != null && gone) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(failure.text)));
    }
    setState(() {
      _saving = false;
      _failure = gone ? null : failure;
      _closing = failure == null || gone;
    });
    if (failure == null || gone) widget.onSaved();
  }

  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (!sure || !mounted) return;
    setState(() => _closing = true);
    widget.onDiscarded();
  }

  Future<void> _pickExpiry() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final now = DateTime.now();
    final held = _expires;
    final picked = await showDatePicker(
      context: context,
      initialDate: held == null
          ? now
          : DateTime(held.year, held.month, held.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 50),
    );
    if (picked == null || !mounted) return;
    setState(
      () => _expires = DateTime.utc(picked.year, picked.month, picked.day),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fault = !_showFault
        ? null
        : widget.named
        ? _draft.fault
        : _draft.sharedFault;
    final failure = _failure;
    final expires = _expires;
    final others = [
      for (final member in widget.members)
        if (member.id != widget.selfId) member,
    ];
    // A number of days the web app set stays on offer, whatever is chosen.
    final reminders = [
      ...documentReminderChoices,
      for (final days in {_reminder, widget.initial.reminderDays})
        if (days != null && !documentReminderChoices.contains(days)) days,
    ]..sort();
    const gap = SizedBox(height: 12);

    return FormGuard(
      // While saving the form stays: what the server answers belongs to it.
      canPop: !_saving && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.progress ?? widget.title),
          actions: [
            if (_saving)
              if (widget.onCancel case final cancel?)
                TextButton(onPressed: cancel, child: Text(l.cancel)),
            if (_saving)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              TextButton(onPressed: _save, child: Text(widget.saveLabel)),
          ],
        ),
        body: AbsorbPointer(
          absorbing: _saving,
          child: FailureToTop(
            failure: failure,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                // A folder that is gone is said at the folder.
                if (failure != null && !failure.atFolder)
                  Card(
                    color: scheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        failure.text,
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                  ),
                ..._fileFields(fault: fault, gap: gap),
                ..._sortingFields(gap: gap, failure: failure),
                ..._visibilityFields(gap: gap, others: others, fault: fault),
                ..._expiryAndNotes(
                  expires: expires,
                  reminders: reminders,
                  gap: gap,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The files that go up, and their name.
  List<Widget> _fileFields({
    required DocumentDraftFault? fault,
    required SizedBox gap,
  }) {
    final theme = Theme.of(context);
    final scheme = Theme.of(context).colorScheme;
    final l = context.l10n;
    return [
      for (final note in widget.notes)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(
            note,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      if (widget.preview case final preview?) preview(context, _draft),
      if (!widget.named && widget.preview == null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            l.documentFilesTitle(widget.files.length),
            style: theme.textTheme.titleSmall,
          ),
        ),
      for (final file in widget.files)
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: !widget.named,
          leading: file.sending
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(file.icon),
          title: Text(file.line),
          subtitle: switch (file.problem) {
            null => null,
            final problem => Text(
              problem,
              style: TextStyle(color: scheme.error),
            ),
          },
        ),
      if (widget.named) ...[
        TextField(
          controller: _name,
          onChanged: (_) => setState(() {}),
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(documentNameMax)],
          decoration: InputDecoration(
            labelText: l.documentName,
            errorText: switch (fault) {
              DocumentDraftFault.nameMissing => l.documentNameMissing,
              DocumentDraftFault.nameTooLong => l.documentNameTooLong,
              _ => null,
            },
          ),
        ),
        gap,
      ] else
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            l.documentFilesNames,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
    ];
  }

  /// Category, folder and the member the document belongs to.
  List<Widget> _sortingFields({
    required SizedBox gap,
    required DocumentFormFailure? failure,
  }) {
    final l = context.l10n;
    return [
      DropdownButtonFormField<String>(
        key: ValueKey('category $_category'),
        initialValue: _category,
        isExpanded: true,
        decoration: InputDecoration(labelText: l.documentCategory),
        items: [
          for (final category in {...documentCategories, _category})
            DropdownMenuItem(
              value: category,
              child: Text(documentCategoryName(l, category)),
            ),
        ],
        onChanged: (category) {
          if (category != null) setState(() => _category = category);
        },
      ),
      gap,
      DropdownButtonFormField<int>(
        key: ValueKey('folder $_folder ${widget.folders.length}'),
        initialValue: _folder ?? 0,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: widget.folderLabel ?? l.documentFolder,
          errorText: failure != null && failure.atFolder ? failure.text : null,
          errorMaxLines: 2,
        ),
        items: [
          DropdownMenuItem(value: 0, child: Text(l.documentsNoFolder)),
          for (final folder in widget.folders)
            DropdownMenuItem(value: folder.id, child: Text(folder.path)),
          // A folder the device does not know stays chosen.
          if (_folder case final id?
              when !widget.folders.any((f) => f.id == id))
            DropdownMenuItem(value: id, child: const Text('…')),
        ],
        onChanged: (id) =>
            setState(() => _folder = id == null || id == 0 ? null : id),
      ),
      gap,
      DropdownButtonFormField<int>(
        key: ValueKey('subject $_subject ${widget.members.length}'),
        initialValue: _subject ?? 0,
        isExpanded: true,
        decoration: InputDecoration(labelText: l.documentSubject),
        items: [
          DropdownMenuItem(value: 0, child: Text(l.documentSubjectNone)),
          for (final member in widget.members)
            DropdownMenuItem(value: member.id, child: Text(member.name)),
          if (_subject case final id?
              when !widget.members.any((m) => m.id == id))
            DropdownMenuItem(value: id, child: const Text('…')),
        ],
        onChanged: (id) =>
            setState(() => _subject = id == null || id == 0 ? null : id),
      ),
    ];
  }

  /// Who sees the document.
  List<Widget> _visibilityFields({
    required SizedBox gap,
    required List<({int id, String name})> others,
    required DocumentDraftFault? fault,
  }) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = Theme.of(context).colorScheme;
    return [
      gap,
      DropdownButtonFormField<String>(
        key: ValueKey('visibility $_visibility'),
        initialValue: _visibility,
        isExpanded: true,
        decoration: InputDecoration(labelText: l.documentVisibility),
        items: [
          for (final visibility in const ['family', 'restricted', 'private'])
            DropdownMenuItem(
              value: visibility,
              child: Text(documentVisibilityName(l, visibility)),
            ),
        ],
        onChanged: (visibility) {
          if (visibility != null) {
            setState(() => _visibility = visibility);
          }
        },
      ),
      if (_visibility == 'restricted') ...[
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final member in others)
              FilterChip(
                label: Text(member.name),
                selected: _members.contains(member.id),
                onSelected: (on) => setState(
                  () =>
                      on ? _members.add(member.id) : _members.remove(member.id),
                ),
              ),
          ],
        ),
        if (fault == DocumentDraftFault.nobodyChosen)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              l.documentNobodyChosen,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ),
      ],
    ];
  }

  /// Until when the document holds, and its notes.
  List<Widget> _expiryAndNotes({
    required DateTime? expires,
    required List<int> reminders,
    required SizedBox gap,
  }) {
    final l = context.l10n;
    return [
      const SizedBox(height: 4),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.event_busy_outlined),
        title: Text(l.documentExpires),
        subtitle: Text(
          expires == null ? l.documentExpiryNone : documentDay(l, expires),
        ),
        trailing: expires == null
            ? null
            : IconButton(
                tooltip: l.documentExpiryClear,
                icon: const Icon(Icons.clear),
                onPressed: () => setState(() {
                  _expires = null;
                  _reminder = null;
                }),
              ),
        onTap: _pickExpiry,
      ),
      if (expires != null) ...[
        DropdownButtonFormField<int>(
          key: ValueKey('reminder $_reminder'),
          initialValue: _reminder ?? -1,
          isExpanded: true,
          decoration: InputDecoration(labelText: l.documentReminder),
          items: [
            DropdownMenuItem(value: -1, child: Text(l.documentReminderNone)),
            for (final days in reminders)
              DropdownMenuItem(
                value: days,
                child: Text(
                  days == 0
                      ? l.documentReminderOnDay
                      : l.documentReminderDays(days),
                ),
              ),
          ],
          onChanged: (days) => setState(
            () => _reminder = days == null || days < 0 ? null : days,
          ),
        ),
        gap,
      ],
      TextField(
        controller: _description,
        onChanged: (_) => setState(() {}),
        textCapitalization: TextCapitalization.sentences,
        keyboardType: TextInputType.multiline,
        minLines: 3,
        maxLines: null,
        inputFormatters: [
          LengthLimitingTextInputFormatter(documentDescriptionMax),
        ],
        decoration: InputDecoration(
          labelText: l.documentDescription,
          alignLabelWithHint: true,
        ),
      ),
    ];
  }
}
