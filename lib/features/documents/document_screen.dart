import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/documents/documents_held.dart';
import '../../core/widgets/pull_to_sync.dart';
import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/documents/document_files.dart';
import '../../core/documents/document_opener.dart';
import '../../core/documents/document_preview.dart';
import '../../core/documents/dms_accounts.dart';
import '../../core/documents/document_writer.dart';
import '../../core/documents/documents.dart';
import '../../core/documents/pdf_pages.dart';
import '../../core/providers.dart';
import '../../core/share/file_out.dart';
import '../../core/share/page_out.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../admin/account_action.dart';
import '../admin/dms_accounts_screen.dart';
import 'document_preview.dart';
import 'documents_providers.dart';
import 'documents_screen.dart';
import 'paperless_tags.dart';
import '../../core/documents/paperless_folders.dart' show PaperlessTagTarget;

/// One document of the household, and what the account may do with it.
class DocumentScreen extends ConsumerStatefulWidget {
  const DocumentScreen({super.key, required this.documentId});

  final int documentId;

  @override
  ConsumerState<DocumentScreen> createState() => _DocumentScreenState();
}

class _DocumentScreenState extends ConsumerState<DocumentScreen> {
  bool _busy = false;

  /// Whether the page is closing because the person deleted the document
  /// here; then it says nothing more about it.
  bool _deleted = false;

  /// Runs one change and says why where it did not go through.
  Future<void> _run(Future<DocumentWriteFailure?> Function() change) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    setState(() => _busy = true);
    final failure = await change();
    if (mounted) setState(() => _busy = false);
    if (failure == null) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(documentWriteFailureText(l, failure))),
      );
  }

  Future<void> _delete(HouseholdDocument document) async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.documentDeleteTitle,
      detail: l.documentDeleteBody,
      confirm: l.delete,
      destructive: true,
    );
    final writer = ref.read(documentWriterProvider);
    if (!sure || writer == null) return;
    await _run(() async {
      _deleted = true;
      final failure = await writer.delete(document);
      // A document that was gone already is said like any other.
      if (failure != null) _deleted = false;
      return failure;
    });
    ref.invalidate(heldDocumentsProvider);
  }

  /// Hands the file to a DMS of the household; with more than one the
  /// person picks. Needs the administration, like the DMS accounts.
  Future<void> _push(HouseholdDocument document) async {
    if (_busy) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final service = ref.read(dmsAccountsProvider);
    void say(String text) => messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
    setState(() => _busy = true);
    try {
      final accounts = await withAdministration(ref, l, service.accounts);
      if (!mounted) return;
      if (accounts.isEmpty) {
        say(l.dmsNone);
        return;
      }
      var account = accounts.first;
      if (accounts.length > 1) {
        final chosen = await showDialog<DmsAccount>(
          context: context,
          builder: (context) => SimpleDialog(
            title: Text(l.dmsPushWhere),
            children: [
              for (final a in accounts)
                SimpleDialogOption(
                  onPressed: () => Navigator.of(context).pop(a),
                  child: Text(a.name),
                ),
            ],
          ),
        );
        if (chosen == null || !mounted) return;
        account = chosen;
      }
      await withAdministration(
        ref,
        l,
        () => service.push(account, document.id),
      );
      say(l.dmsPushed);
    } on DmsException catch (e) {
      say(dmsErrorText(l, e));
    } on AccountException catch (e) {
      say(
        adminErrorText(
          l,
          e,
          ref.read(adminUnlockProvider).stage,
          signedOut: l.dmsNeedsAdmin,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final documentId = widget.documentId;
    final documents = ref.watch(documentsHeldProvider);
    final session = ref.watch(authProvider).value;
    final zone = ref.watch(householdZoneProvider).value;
    final held = ref.watch(heldDocumentsProvider).value ?? const <int>{};
    final opener = ref.watch(documentOpenerProvider);
    final writer = ref.watch(documentWriterProvider);
    final document = documents?.document(documentId);
    final manageable =
        document != null &&
        writer != null &&
        session != null &&
        mayManageDocument(
          document,
          userId: session.account.user.id,
          access: session.moduleAccess(documentsArea),
        );
    // Outlives the page: a download may end after the person has left it.
    final container = ProviderScope.containerOf(context);

    // The document is gone from the device: the page closes and says why.
    ref.listen(documentsHeldProvider, (previous, now) {
      if (now == null || now.document(documentId) != null) return;
      // Under a form the page waits: the form says it itself.
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      if (!_deleted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(l.documentFailGone)));
      }
      // A menu open over the page goes first, or it would go instead.
      Navigator.of(
        context,
        rootNavigator: true,
      ).popUntil((route) => route is! PopupRoute);
      if (context.canPop()) context.pop();
    });

    final pushable =
        document != null &&
        document.dms == DmsLink.none &&
        (session?.account.user.isAdmin ?? false);

    return Scaffold(
      appBar: AppBar(
        title: Text(l.moduleDocuments),
        actions: [
          if (manageable)
            IconButton(
              tooltip: l.documentEdit,
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => context.push('/more/documents/$documentId/edit'),
            ),
          if (manageable || pushable)
            PopupMenuButton<String>(
              tooltip: l.more,
              onSelected: (choice) {
                if (writer != null) {
                  if (choice == 'archive') {
                    _run(
                      () => writer.setArchived(document, !document.archived),
                    );
                    return;
                  }
                  if (choice == 'delete') {
                    _delete(document);
                    return;
                  }
                  if (choice == 'dms') {
                    unawaited(_push(document));
                  }
                }
              },
              itemBuilder: (context) => [
                if (manageable) ...[
                  PopupMenuItem(
                    value: 'archive',
                    child: Text(
                      document.archived ? l.documentRestore : l.documentArchive,
                    ),
                  ),
                  PopupMenuItem(value: 'delete', child: Text(l.delete)),
                ],
                if (pushable)
                  PopupMenuItem(value: 'dms', child: Text(l.dmsPush)),
              ],
            ),
        ],
      ),
      body: documents == null
          ? const Center(child: CircularProgressIndicator())
          : document == null
          ? EmptyState(
              icon: Icons.folder_open_outlined,
              title: l.documentFailGone,
            )
          : PullToSync(
              child: DocumentView(
                document: document,
                folderPath: folderPaths(documents.folders)[document.folderId],
                today: householdToday(zone),
                onDevice: held.contains(document.id),
                fetch: opener == null
                    ? null
                    : () async {
                        final fetched = await opener.fetch(document);
                        container.invalidate(heldDocumentsProvider);
                        return fetched;
                      },
                removeFile: () async {
                  await container
                      .read(documentFilesProvider)
                      .remove(document.id);
                  container.invalidate(heldDocumentsProvider);
                },
                preview: opener == null
                    ? null
                    : DocumentPreviewSource(
                        load: () => opener.preview(document),
                        pdf: ref.watch(pdfPagesProvider),
                        files: ref.watch(previewFilesProvider),
                      ),
                share: opener == null
                    ? null
                    : () async {
                        final got = await opener.bytes(document);
                        final bytes = got.bytes;
                        if (bytes == null) {
                          return (
                            outcome: null,
                            failure: got.failure ?? DocumentFailure.refused,
                          );
                        }
                        final outcome = await container
                            .read(fileOutProvider)
                            .shareFile(
                              safeFileName(document.originalName),
                              bytes,
                              document.mimeType ?? 'application/octet-stream',
                            );
                        return (outcome: outcome, failure: null);
                      },
              ),
            ),
    );
  }
}

/// Opens an address outside the app; `false` when nothing on the device
/// takes it.
typedef OpenLink = Future<bool> Function(Uri address);

/// The way out of the app every page starts with; a test puts its own.
Future<bool> openInBrowser(Uri address) =>
    launchUrl(address, mode: LaunchMode.externalApplication);

/// How handing a file on went: what the share menu said, or why the file
/// could not be had.
typedef DocumentShared = ({OutOutcome? outcome, DocumentFailure? failure});

/// What the app knows of a document, with the way to its file; fields
/// without content are left out.
class DocumentView extends StatefulWidget {
  const DocumentView({
    super.key,
    required this.document,
    required this.today,
    required this.onDevice,
    required this.fetch,
    required this.removeFile,
    this.folderPath,
    this.open = openFileOutside,
    this.preview,
    this.share,
    this.openLink = openInBrowser,
  });

  final HouseholdDocument document;
  final String? folderPath;

  /// The day of the household.
  final DateTime today;

  /// Whether the device holds the file.
  final bool onDevice;

  /// Gets the file, from the device or the server; `null` while nobody is
  /// signed in.
  final Future<FetchedDocument> Function()? fetch;
  final Future<void> Function() removeFile;
  final OpenFile open;

  /// Shows the file on the page; `null` where there is nothing to load
  /// with.
  final DocumentPreviewSource? preview;

  /// Hands the file to the share menu of the system; `null` while nobody
  /// is signed in.
  final Future<DocumentShared> Function()? share;

  /// Opens the page of the document in its DMS.
  final OpenLink openLink;

  @override
  State<DocumentView> createState() => _DocumentViewState();
}

class _DocumentViewState extends State<DocumentView> {
  var _busy = false;
  var _sharing = false;

  void _say(ScaffoldMessengerState messenger, String text) => messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _open() async {
    final fetch = widget.fetch;
    if (_busy || fetch == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    setState(() => _busy = true);
    final fetched = await fetch();
    // The person has left the page: the file is kept, nothing opens.
    if (!mounted) return;
    setState(() => _busy = false);
    final file = fetched.file;
    if (file == null) {
      _say(
        messenger,
        documentFailureText(l, fetched.failure ?? DocumentFailure.refused),
      );
      return;
    }
    var outcome = OpenOutcome.failed;
    try {
      outcome = await widget.open(file.path, widget.document.mimeType);
    } catch (_) {
      // Nothing took the file.
    }
    if (outcome == OpenOutcome.opened) return;
    _say(
      messenger,
      outcome == OpenOutcome.noApp ? l.documentNoApp : l.documentOpenFailed,
    );
  }

  Future<void> _share() async {
    final share = widget.share;
    if (_busy || _sharing || share == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    setState(() => _sharing = true);
    final shared = await share();
    if (!mounted) return;
    setState(() => _sharing = false);
    final failure = shared.failure;
    if (failure != null) {
      _say(messenger, documentFailureText(l, failure));
      return;
    }
    switch (shared.outcome) {
      case OutOutcome.done:
        break;
      case OutOutcome.noApp:
        _say(messenger, l.documentShareNoApp);
      case OutOutcome.failed || null:
        _say(messenger, l.documentShareFailed);
    }
  }

  Future<void> _openInDms(Uri address) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    var opened = false;
    try {
      opened = await widget.openLink(address);
    } catch (_) {
      // The system answers "nothing takes it" with an error as well.
    }
    if (!opened) _say(messenger, l.noteLinkNoApp);
  }

  Future<void> _remove() async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    await widget.removeFile();
    _say(messenger, l.documentFileRemoved);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final document = widget.document;
    final expiry = document.archived ? null : expiryOf(document, widget.today);
    final expires = document.expiresAt;
    // The server keeps no size for a document linked from a DMS: 0.
    final size = document.dms != DmsLink.none && document.fileSize == 0
        ? null
        : document.fileSize;
    final creator = document.creatorName;
    final created = document.createdAt;
    final preview = widget.preview;
    // Without its connection only what the device holds can still be had.
    final reachable = document.dms != DmsLink.accountGone || widget.onDevice;

    Widget field(String label, String value, {Color? color}) => ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      title: Text(label, style: TextStyle(color: muted)),
      subtitle: Text(
        value,
        style: theme.textTheme.bodyLarge?.copyWith(color: color),
      ),
    );

    final uploaded = [
      ?creator,
      if (created != null) documentDay(l, created.toLocal()),
    ];
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Text(document.name, style: theme.textTheme.headlineSmall),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
          child: Text(
            documentCategoryName(l, document.category),
            style: TextStyle(color: muted),
          ),
        ),
        if (document.dms != DmsLink.none)
          ListTile(
            contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            leading: Icon(
              document.dms == DmsLink.linked
                  ? Icons.archive_outlined
                  : Icons.link_off_outlined,
            ),
            title: Text(
              document.dms == DmsLink.linked ? l.dmsBadge : l.dmsBadgeGone,
            ),
            subtitle: Text(
              document.dms == DmsLink.linked
                  ? l.dmsBadgeBody
                  : l.dmsBadgeGoneBody,
            ),
          ),
        if (document.archived)
          ListTile(
            contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            leading: const Icon(Icons.inventory_2_outlined),
            title: Text(l.documentArchived),
            subtitle: Text(l.documentArchivedBody),
          ),
        if (reachable &&
            preview != null &&
            previewKindOf(document.mimeType) != null)
          DocumentPreviewBox(
            document: document,
            held: widget.onDevice,
            source: preview,
            onShare: widget.share == null ? null : () => unawaited(_share()),
          ),
        if (reachable)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy || widget.fetch == null ? null : _open,
                    icon: _busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(documentIcon(document.mimeType)),
                    label: Text(_busy ? l.documentLoading : l.documentOpen),
                  ),
                ),
                if (widget.share != null) ...[
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    key: const ValueKey('document share'),
                    onPressed: _busy || _sharing
                        ? null
                        : () => unawaited(_share()),
                    icon: _sharing
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.share_outlined),
                    label: Text(l.documentShare),
                  ),
                ],
              ],
            ),
          ),
        if (document.externalUrl case final address?)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                key: const ValueKey('document dms open'),
                onPressed: () => unawaited(_openInDms(address)),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: Text(l.documentDmsOpen),
              ),
            ),
          ),
        if (hasDmsThumb(document))
          PaperlessTagsTile(
            key: ValueKey('paperless tags of ${document.id}'),
            target: PaperlessTagTarget.linked(document.id),
            name: document.name,
          ),
        if (widget.onDevice)
          ListTile(
            contentPadding: const EdgeInsets.fromLTRB(20, 4, 12, 0),
            leading: const Icon(Icons.offline_pin_outlined),
            title: Text(l.documentOnDevice),
            subtitle: Text(l.documentOnDeviceBody),
            trailing: IconButton(
              tooltip: l.documentRemoveFile,
              icon: const Icon(Icons.delete_outline),
              onPressed: _busy ? null : _remove,
            ),
          ),
        const SizedBox(height: 8),
        field(
          l.documentFile,
          size == null
              ? document.originalName
              : l.documentFileLine(
                  document.originalName,
                  fileSizeText(l, size),
                ),
        ),
        if (widget.folderPath case final path?) field(l.documentFolder, path),
        if (document.subjectName case final subject?)
          field(l.documentSubject, subject),
        field(
          l.documentVisibility,
          documentVisibilityName(l, document.visibility),
        ),
        if (expires != null)
          field(
            l.documentExpires,
            documentDay(l, expires),
            color: expiry == null ? null : expiryColor(context, expiry.state),
          ),
        if (uploaded.isNotEmpty)
          field(
            l.documentUploaded,
            creator != null && created != null
                ? l.documentUploadedBy(
                    creator,
                    documentDay(l, created.toLocal()),
                  )
                : uploaded.single,
          ),
        if (document.description case final description?) ...[
          SectionHeader(l.documentDescription),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SelectableText(description),
          ),
        ],
      ],
    );
  }
}
