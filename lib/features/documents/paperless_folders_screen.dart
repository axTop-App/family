import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/documents/document_files.dart';
import '../../core/documents/document_opener.dart';
import '../../core/documents/documents.dart';
import '../../core/documents/paperless_folders.dart';
import '../../core/documents/pdf_pages.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/share/file_out.dart';
import '../../core/share/page_out.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'document_preview.dart';
import 'paperless_manage.dart';
import 'paperless_tags.dart';
import '../../core/documents/paperless_admin.dart';
import '../admin/account_action.dart';

/// Reads the Paperless folders; `null` while nobody is signed in.
final paperlessFoldersServiceProvider = Provider<PaperlessFolders?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return PaperlessFolders(
    api: api,
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// The Paperless folders this account sees, asked for when somebody
/// looks; `null` where the server has none to offer (before v2.98.0). Nothing is kept: without a connection there are none to show.
final paperlessFoldersProvider =
    FutureProvider.autoDispose<List<PaperlessFolder>?>((ref) async {
      final service = ref.watch(paperlessFoldersServiceProvider);
      if (service == null) return null;
      return service.folders();
    });

String paperlessFailureText(AppLocalizations l, PaperlessFailureKind kind) =>
    switch (kind) {
      PaperlessFailureKind.offline => l.noteFailOffline,
      PaperlessFailureKind.temporary => l.noteFailTemporary,
      PaperlessFailureKind.signedOut => l.noteFailSignedOut,
      PaperlessFailureKind.noAccess => l.paperlessErrForbidden,
      PaperlessFailureKind.tokenNeeded => l.paperlessErrToken,
      PaperlessFailureKind.dmsForbidden => l.paperlessErrDmsForbidden,
      PaperlessFailureKind.gone => l.paperlessErrGone,
      PaperlessFailureKind.changed => l.paperlessErrChanged,
      PaperlessFailureKind.unavailable => l.paperlessErrUnavailable,
      PaperlessFailureKind.unsupported => l.paperlessErrUnsupported,
      PaperlessFailureKind.noPreview => l.paperlessErrPreview,
      PaperlessFailureKind.shareUnconfirmed => l.paperlessErrShare,
      PaperlessFailureKind.invalid => l.paperlessErrInvalid,
      PaperlessFailureKind.tagsChanged => l.paperlessErrTagsChanged,
      PaperlessFailureKind.tagsRestricted => l.paperlessErrTagsRestricted,
      PaperlessFailureKind.tagNamesUnavailable => l.paperlessErrTagNames,
      PaperlessFailureKind.refused => l.documentFailRefused,
    };

/// The name of a field the household shows beside a document's name.
String paperlessFieldName(AppLocalizations l, String field) => switch (field) {
  'created' => l.paperlessFieldCreated,
  'added' => l.paperlessFieldAdded,
  'modified' => l.paperlessFieldModified,
  'correspondent' => l.paperlessFieldCorrespondent,
  'document_type' => l.paperlessFieldDocumentType,
  'tags' => l.paperlessFieldTags,
  'archive_serial_number' => l.paperlessFieldSerial,
  'filename' => l.paperlessFieldFilename,
  _ => field,
};

/// A day or an instant of Paperless as the household writes dates; what
/// is no date stays as it is.
String paperlessFieldValue(String field, String value) {
  if (field != 'created' && field != 'added' && field != 'modified') {
    return value;
  }
  final at = DateTime.tryParse(value);
  if (at == null) return value;
  // A bare day is that day everywhere; an instant is read on this device.
  return numericDate(value.length <= 10 ? at : at.toLocal());
}

/// The fields of [document] in the household's order, as "name: value".
List<String> paperlessFieldLines(
  AppLocalizations l,
  PaperlessDocument document,
  List<String> fields,
) => [
  for (final field in fields)
    if (document.display[field] case final value?)
      '${paperlessFieldName(l, field)}: ${paperlessFieldValue(field, value)}',
];

/// The Paperless folders of the household, under the documents.
class PaperlessFoldersScreen extends ConsumerWidget {
  const PaperlessFoldersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final folders = ref.watch(paperlessFoldersProvider);
    final user = ref.watch(authProvider).value?.account.user;
    final isAdmin = user?.isAdmin ?? false;
    void say(String text) => ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
    Future<void> form([PaperlessFolder? folder]) async {
      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (context) => PaperlessFolderFormScreen(folder: folder),
        ),
      );
      if (saved == true && context.mounted) say(l.paperlessFolderSaved);
    }

    Future<void> remove(PaperlessFolder folder) async {
      final sure = await confirmAction(
        context,
        title: l.paperlessRemove,
        detail: l.paperlessRemoveConfirm(folder.name),
        confirm: l.paperlessRemove,
        destructive: true,
      );
      if (!sure || !context.mounted) return;
      // Outlives the page: the documents below it hold on to the list, and
      // would show the old one to whoever left before the answer.
      final container = ProviderScope.containerOf(context, listen: false);
      try {
        await withAdministration(
          ref,
          l,
          () => ref.read(paperlessAdminProvider).remove(folder),
        );
        container.invalidate(paperlessFoldersProvider);
        if (!context.mounted) return;
        say(l.paperlessFolderRemoved);
      } catch (error) {
        if (!context.mounted) return;
        final text = paperlessManageError(ref, l, error);
        if (text == null) rethrow;
        say(text);
      }
    }

    return Scaffold(
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              key: const ValueKey('paperless add'),
              onPressed: () => unawaited(form()),
              icon: const Icon(Icons.add),
              label: Text(l.paperlessAdd),
            )
          : null,
      appBar: AppBar(
        title: Text(l.paperlessTitle),
        actions: [
          IconButton(
            key: const ValueKey('paperless settings'),
            tooltip: l.paperlessSettings,
            icon: const Icon(Icons.tune),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (context) => const PaperlessSettingsScreen(),
              ),
            ),
          ),
          IconButton(
            tooltip: l.paperlessRefresh,
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(paperlessFoldersProvider),
          ),
        ],
      ),
      body: folders.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.cloud_off_outlined,
          title: paperlessFailureText(
            l,
            error is PaperlessFailure
                ? error.kind
                : PaperlessFailureKind.refused,
          ),
          action: FilledButton.tonal(
            onPressed: () => ref.invalidate(paperlessFoldersProvider),
            child: Text(l.retry),
          ),
        ),
        data: (rows) => rows == null || rows.isEmpty
            ? EmptyState(
                icon: Icons.folder_off_outlined,
                title: l.paperlessNone,
              )
            : ListView(
                children: [
                  for (final folder in rows)
                    ListTile(
                      key: ValueKey('paperless folder ${folder.id}'),
                      leading: const Icon(Icons.folder_special_outlined),
                      title: Text(folder.name),
                      subtitle: Text(
                        folder.tagFilter == null
                            ? l.paperlessSourceView
                            : l.paperlessSourceTags,
                      ),
                      // Only the admin who made a folder changes it; the
                      // server says so again where that is not so.
                      trailing: isAdmin && folder.createdBy == user?.id
                          ? PopupMenuButton<String>(
                              key: ValueKey('paperless menu ${folder.id}'),
                              onSelected: (action) => unawaited(
                                action == 'edit'
                                    ? form(folder)
                                    : remove(folder),
                              ),
                              itemBuilder: (context) => [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text(l.paperlessEdit),
                                ),
                                PopupMenuItem(
                                  value: 'remove',
                                  child: Text(l.paperlessRemove),
                                ),
                              ],
                            )
                          : const Icon(Icons.chevron_right),
                      onTap: () => context.push(
                        '/more/documents/paperless/${folder.id}',
                        extra: folder,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      l.paperlessStays,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// The documents of one Paperless folder, page by page.
class PaperlessFolderScreen extends ConsumerStatefulWidget {
  const PaperlessFolderScreen({super.key, required this.folderId, this.folder});

  final int folderId;

  /// The folder as the list had it, for its name.
  final PaperlessFolder? folder;

  @override
  ConsumerState<PaperlessFolderScreen> createState() =>
      _PaperlessFolderScreenState();
}

class _PaperlessFolderScreenState extends ConsumerState<PaperlessFolderScreen> {
  final _documents = <PaperlessDocument>[];
  final _thumbs = <String, Future<Uint8List?>>{};
  List<String> _fields = const [];
  int _page = 0;
  int _count = 0;
  bool _more = false;
  bool _loading = false;
  PaperlessFailureKind? _failure;

  /// Whether the last page asked for was the first one: after a failure
  /// the same is asked again.
  bool _first = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load(first: true));
  }

  Future<void> _load({bool first = false}) async {
    final service = ref.read(paperlessFoldersServiceProvider);
    if (service == null || _loading) return;
    setState(() {
      _loading = true;
      _failure = null;
      _first = first;
    });
    try {
      final page = await service.documents(
        widget.folderId,
        page: first ? 1 : _page + 1,
      );
      if (!mounted) return;
      setState(() {
        if (first) {
          _documents.clear();
          _thumbs.clear();
        }
        // A document added in Paperless meanwhile moves the others on, and
        // the last ones of a page come again on the next.
        final known = {for (final document in _documents) document.id};
        _documents.addAll(page.documents.where((d) => known.add(d.id)));
        _fields = page.displayFields;
        _page = page.page;
        _count = page.count;
        _more = page.hasMore;
      });
    } on PaperlessFailure catch (failure) {
      if (mounted) setState(() => _failure = failure.kind);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// The small picture of a document, asked for once while this page
  /// stands; a document without one keeps its icon.
  Future<Uint8List?> _thumb(String documentId) =>
      _thumbs.putIfAbsent(documentId, () async {
        final service = ref.read(paperlessFoldersServiceProvider);
        if (service == null) return null;
        try {
          return await service.thumbnail(widget.folderId, documentId);
        } on PaperlessFailure {
          return null;
        }
      });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final failure = _failure;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.folder?.name ?? l.paperlessTitle),
        actions: [
          IconButton(
            tooltip: l.paperlessRefresh,
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : () => unawaited(_load(first: true)),
          ),
        ],
      ),
      body: _documents.isEmpty && _loading
          ? const Center(child: CircularProgressIndicator())
          : _documents.isEmpty && failure != null
          ? EmptyState(
              icon: Icons.cloud_off_outlined,
              title: paperlessFailureText(l, failure),
              action: FilledButton.tonal(
                onPressed: () => unawaited(_load(first: true)),
                child: Text(l.retry),
              ),
            )
          : _documents.isEmpty
          ? EmptyState(
              icon: Icons.folder_open_outlined,
              title: l.paperlessEmpty,
            )
          : ListView(
              key: const ValueKey('paperless documents'),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    l.paperlessTotal(_count),
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                for (final document in _documents)
                  ListTile(
                    key: ValueKey('paperless document ${document.id}'),
                    leading: SizedBox(
                      width: 44,
                      height: 56,
                      child: FutureBuilder<Uint8List?>(
                        future: _thumb(document.id),
                        builder: (context, snapshot) {
                          final bytes = snapshot.data;
                          return bytes == null
                              ? const Icon(Icons.description_outlined)
                              : ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: Image.memory(
                                    bytes,
                                    fit: BoxFit.cover,
                                    // A sheet of paper says most at its head.
                                    alignment: Alignment.topCenter,
                                    gaplessPlayback: true,
                                    excludeFromSemantics: true,
                                    errorBuilder: (context, error, stack) =>
                                        const Icon(Icons.description_outlined),
                                  ),
                                );
                        },
                      ),
                    ),
                    title: Text(document.title),
                    subtitle: switch (paperlessFieldLines(
                      l,
                      document,
                      _fields,
                    )) {
                      [] => null,
                      final lines => Text(lines.join('\n')),
                    },
                    isThreeLine:
                        paperlessFieldLines(l, document, _fields).length > 1,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (context) => PaperlessDocumentScreen(
                          folderId: widget.folderId,
                          document: document,
                          fields: _fields,
                          onChanged: () {
                            if (mounted) unawaited(_load(first: true));
                          },
                        ),
                      ),
                    ),
                  ),
                if (failure != null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      paperlessFailureText(l, failure),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (_more || failure != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    child: OutlinedButton(
                      key: const ValueKey('paperless more'),
                      onPressed: _loading
                          ? null
                          : () => unawaited(
                              _load(first: failure != null && _first),
                            ),
                      child: Text(
                        _loading
                            ? l.documentLoading
                            : failure != null
                            ? l.retry
                            : l.paperlessMore,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

DocumentFailure _documentFailure(PaperlessFailureKind kind) => switch (kind) {
  PaperlessFailureKind.offline => DocumentFailure.offline,
  PaperlessFailureKind.temporary => DocumentFailure.temporary,
  PaperlessFailureKind.signedOut => DocumentFailure.signedOut,
  PaperlessFailureKind.noAccess ||
  PaperlessFailureKind.tokenNeeded ||
  PaperlessFailureKind.dmsForbidden => DocumentFailure.noAccess,
  PaperlessFailureKind.gone => DocumentFailure.gone,
  PaperlessFailureKind.unavailable => DocumentFailure.storageDown,
  _ => DocumentFailure.refused,
};

/// One document of a Paperless folder: its preview, what the household
/// shows of it, and the ways out (hand the file on, open it in Paperless).
class PaperlessDocumentScreen extends ConsumerStatefulWidget {
  const PaperlessDocumentScreen({
    super.key,
    required this.folderId,
    required this.document,
    this.fields = const [],
    this.onChanged,
  });

  final int folderId;
  final PaperlessDocument document;
  final List<String> fields;

  /// After its tags changed: it may have left the folder with that.
  final VoidCallback? onChanged;

  @override
  ConsumerState<PaperlessDocumentScreen> createState() =>
      _PaperlessDocumentScreenState();
}

class _PaperlessDocumentScreenState
    extends ConsumerState<PaperlessDocumentScreen> {
  bool _sharing = false;

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _share() async {
    final service = ref.read(paperlessFoldersServiceProvider);
    if (service == null || _sharing) return;
    final l = context.l10n;
    final out = ref.read(fileOutProvider);
    final document = widget.document;
    setState(() => _sharing = true);
    try {
      final bytes = await service.download(widget.folderId, document.id);
      final outcome = await out.shareFile(
        safeFileName(document.filename),
        bytes,
        paperlessMimeOf(document.filename) ?? 'application/octet-stream',
      );
      if (!mounted) return;
      switch (outcome) {
        case OutOutcome.done:
          break;
        case OutOutcome.noApp:
          _say(l.documentShareNoApp);
        case OutOutcome.failed:
          _say(l.documentShareFailed);
      }
    } on PaperlessFailure catch (failure) {
      if (mounted) _say(paperlessFailureText(l, failure.kind));
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _openInPaperless(Uri address) async {
    final l = context.l10n;
    var opened = false;
    try {
      opened = await launchUrl(address, mode: LaunchMode.externalApplication);
    } catch (_) {
      // The system answers "nothing takes it" with an error as well.
    }
    if (!opened && mounted) _say(l.documentOpenFailed);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final document = widget.document;
    final service = ref.watch(paperlessFoldersServiceProvider);
    final address = webAddress(document.url);
    final lines = paperlessFieldLines(l, document, widget.fields);
    // The page of a document of the household draws the preview; it takes
    // this one as a document without a place on the device.
    final shown = HouseholdDocument(
      id: -1,
      name: document.title,
      originalName: document.filename,
      mimeType: paperlessMimeOf(document.filename) ?? 'application/pdf',
      backend: 'dms',
      dmsProvider: 'paperless',
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(document.title),
        actions: [
          if (_sharing)
            const Padding(
              padding: EdgeInsets.all(14),
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              key: const ValueKey('paperless share'),
              tooltip: l.documentShare,
              icon: const Icon(Icons.share_outlined),
              onPressed: service == null ? null : () => unawaited(_share()),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (service != null)
            DocumentPreviewBox(
              document: shown,
              held: false,
              onShare: () => unawaited(_share()),
              source: DocumentPreviewSource(
                pdf: ref.watch(pdfPagesProvider),
                files: ref.watch(previewFilesProvider),
                load: () async {
                  try {
                    return (
                      bytes: await service.preview(
                        widget.folderId,
                        document.id,
                      ),
                      file: null,
                      failure: null,
                    );
                  } on PaperlessFailure catch (failure) {
                    if (mounted) {
                      _say(paperlessFailureText(l, failure.kind));
                    }
                    return (
                      bytes: null,
                      file: null,
                      failure: _documentFailure(failure.kind),
                    );
                  }
                },
              ),
            ),
          ListTile(
            leading: const Icon(Icons.insert_drive_file_outlined),
            title: Text(document.filename),
          ),
          for (final line in lines) ListTile(dense: true, title: Text(line)),
          PaperlessTagsTile(
            target: PaperlessTagTarget.inFolder(widget.folderId, document.id),
            name: document.title,
            onChanged: widget.onChanged,
          ),
          if (address != null && address.hasScheme)
            ListTile(
              key: const ValueKey('paperless open'),
              leading: const Icon(Icons.open_in_new),
              title: Text(l.paperlessOpenExternal),
              onTap: () => unawaited(_openInPaperless(address)),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              l.paperlessStays,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
