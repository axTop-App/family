import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/documents/document_filters.dart';
import '../../core/documents/document_preview.dart';
import '../../core/documents/document_thumbs.dart';
import '../../core/documents/document_uploader.dart';
import '../../core/documents/documents.dart';
import '../../core/documents/documents_held.dart';
import '../../core/providers.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/area_scaffold.dart';
import '../../core/widgets/common.dart';
import 'document_form_screen.dart';
import 'document_selection.dart';
import 'documents_providers.dart';
import 'paperless_folders_screen.dart';
import '../../core/widgets/search_field.dart';

/// Where new documents come from.
enum DocumentSourceKind { file, photo, folder }

/// Asks where new documents come from; `null` where the person gave up.
Future<DocumentSourceKind?> showDocumentSourceSheet(BuildContext context) =>
    showModalBottomSheet<DocumentSourceKind>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.upload_file_outlined),
              title: Text(context.l10n.documentPickFile),
              onTap: () => Navigator.of(context).pop(DocumentSourceKind.file),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(context.l10n.documentTakePhoto),
              onTap: () => Navigator.of(context).pop(DocumentSourceKind.photo),
            ),
            ListTile(
              leading: const Icon(Icons.drive_folder_upload_outlined),
              title: Text(context.l10n.documentPickFolder),
              onTap: () => Navigator.of(context).pop(DocumentSourceKind.folder),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

/// The documents of the household, or those among them that were put
/// aside ([archive]).
class DocumentsScreen extends ConsumerStatefulWidget {
  const DocumentsScreen({super.key, this.archive = false});

  final bool archive;

  @override
  ConsumerState<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends ConsumerState<DocumentsScreen> {
  final _selection = DocumentSelection();
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _selection.addListener(_selectionChanged);
  }

  @override
  void dispose() {
    _selection
      ..removeListener(_selectionChanged)
      ..dispose();
    super.dispose();
  }

  void _selectionChanged() => setState(() {});

  /// The documents of the page as the device holds them right now.
  List<HouseholdDocument> _documents() {
    final held = ref.read(documentsHeldProvider) ?? DocumentsHeld.empty;
    return widget.archive ? held.archived : held.current;
  }

  /// The ids among [documents] the account may change.
  Set<int> _manageable(List<HouseholdDocument> documents) {
    final session = ref.read(authProvider).value;
    if (session == null || ref.read(documentWriterProvider) == null) {
      return const {};
    }
    return {
      for (final document in documents)
        if (mayManageDocument(
          document,
          userId: session.account.user.id,
          access: session.moduleAccess(documentsArea),
        ))
          document.id,
    };
  }

  /// Gets files, a photo or a folder from the person and opens the form
  /// for them.
  Future<void> _upload() async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final source = ref.read(documentSourceProvider);
    final kind = await showDocumentSourceSheet(context);
    if (kind == null) return;
    void say(String text) => messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
    if (kind == DocumentSourceKind.folder) {
      final tree = await source.tree();
      if (tree == null) return;
      if (tree.failure case final failure?) {
        say(documentSourceFailureText(l, failure));
      } else if (tree.files.isEmpty) {
        say(l.folderUploadEmpty);
      } else {
        unawaited(
          router.push('/more/documents/new', extra: NewDocument.tree(tree)),
        );
      }
      return;
    }
    final photo = kind == DocumentSourceKind.photo;
    final got = photo
        ? await source.photo()
        : await source.pick(documentUploadTypes);
    if (got.failure case final failure?) {
      say(documentSourceFailureText(l, failure));
      return;
    }
    if (got.files.isEmpty) return;
    unawaited(
      router.push(
        '/more/documents/new',
        extra: NewDocument(
          files: got.files,
          photo: photo,
          skipped: got.skipped,
          leftOut: got.leftOut,
        ),
      ),
    );
  }

  Future<void> _sort() => showDocumentOrderSheet(
    context,
    order: ref.read(documentOrderProvider).value ?? const DocumentOrder(),
    onChanged: (order) =>
        unawaited(ref.read(documentOrderProvider.notifier).set(order)),
  );

  /// Does [action] to the chosen documents, after asking what it has to
  /// ask, and says what came of it.
  Future<void> _run(BulkAction action) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final writer = ref.read(documentWriterProvider);
    if (writer == null || _busy || _selection.ids.isEmpty) return;
    int? folder;
    if (action == BulkAction.move) {
      final paths =
          (ref.read(documentsHeldProvider) ?? DocumentsHeld.empty).paths;
      final folders = [
        for (final MapEntry(key: id, value: path) in paths.entries)
          (id: id, path: path),
      ]..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
      final answer = await askDocumentFolder(context, folders);
      if (answer == null) return;
      folder = answer.folderId;
    } else if (action == BulkAction.delete) {
      final sure = await confirmAction(
        context,
        title: l.documentsDeleteTitle(_selection.ids.length),
        detail: l.documentsDeleteBody,
        confirm: l.delete,
        destructive: true,
      );
      if (!sure) return;
    }
    if (!mounted || _busy) return;
    // What is still there and still the account's to change: a sync may
    // have run while the person was asked.
    final documents = _documents();
    final manageable = _manageable(documents);
    final chosen = [
      for (final document in documents)
        if (_selection.has(document.id) && manageable.contains(document.id))
          document,
    ];
    if (chosen.isEmpty) {
      _selection.stop();
      return;
    }
    setState(() => _busy = true);
    final outcome = await switch (action) {
      BulkAction.move => writer.moveAll(chosen, folder),
      BulkAction.archive => writer.setArchivedAll(chosen, true),
      BulkAction.restore => writer.setArchivedAll(chosen, false),
      BulkAction.delete => writer.deleteAll(chosen),
    };
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(bulkOutcomeText(l, action, outcome))),
      );
    if (!mounted) return;
    setState(() => _busy = false);
    // Where nothing went through, the choice stands for another try.
    if (outcome.done > 0 || outcome.failure == null) _selection.stop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final archive = widget.archive;
    final zone = ref.watch(householdZoneProvider).value;
    final held = ref.watch(heldDocumentsProvider).value ?? const <int>{};
    final order = ref.watch(documentOrderProvider).value;
    final grid = ref.watch(documentGridProvider).value ?? false;
    final canWrite =
        (ref.watch(authProvider).value?.canWrite(documentsArea) ?? false) &&
        ref.watch(documentUploaderProvider) != null;
    ref.watch(documentWriterProvider);
    final docs = ref.watch(documentsHeldProvider) ?? DocumentsHeld.empty;
    final manageable = _manageable(_documents());
    final selecting = _selection.active;
    // The DMS is the administration's: the server lets only admins at it.
    final admin = ref.watch(authProvider).value?.account.user.isAdmin ?? false;
    // The Paperless folders, where the server has such and there is a
    // connection: asked when the documents open, kept nowhere.
    final paperless = ref.watch(paperlessFoldersProvider).value;
    final chosen = _selection.ids.intersection(manageable).length;
    void upload() => unawaited(_upload());
    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) _selection.stop();
      },
      child: AreaScaffold(
        module: documentsArea,
        title: archive ? l.documentsArchive : l.moduleDocuments,
        appBar: selecting
            ? DocumentSelectionBar(
                count: chosen,
                allChosen: _selection.all,
                archive: archive,
                busy: _busy,
                onAction: (action) => unawaited(_run(action)),
                onAll: _selection.toggleAll,
                onClose: _selection.stop,
              )
            : null,
        menu: [
          (label: l.documentsSort, onTap: () => unawaited(_sort())),
          (
            label: grid ? l.documentsViewList : l.documentsViewGrid,
            onTap: () =>
                unawaited(ref.read(documentGridProvider.notifier).set(!grid)),
          ),
          if (manageable.isNotEmpty)
            (label: l.documentsSelect, onTap: _selection.start),
          if (!archive) ...[
            (
              label: l.documentsFolders,
              onTap: () => context.push('/more/documents/folders'),
            ),
            (
              label: l.documentsArchive,
              onTap: () => context.push('/more/documents/archive'),
            ),
            if (paperless != null && (paperless.isNotEmpty || admin))
              (
                label: l.paperlessTitle,
                onTap: () => context.push('/more/documents/paperless'),
              ),
            if (admin)
              (
                label: l.dmsLinkTitle,
                onTap: () => context.push('/more/documents/dms'),
              ),
          ],
        ],
        floatingActionButton: canWrite && !archive && !selecting
            ? FloatingActionButton.extended(
                onPressed: upload,
                icon: const Icon(Icons.upload_outlined),
                label: Text(l.documentUpload),
              )
            : null,
        builder: (context) => AbsorbPointer(
          absorbing: _busy,
          child: DocumentsList(
            documents: archive ? docs.archived : docs.current,
            folders: docs.folders,
            today: householdToday(zone),
            onDevice: held,
            archive: archive,
            order: order ?? const DocumentOrder(),
            selection: manageable.isEmpty && !selecting ? null : _selection,
            manageable: manageable,
            onOpen: (document) =>
                context.push('/more/documents/${document.id}'),
            onUpload: canWrite && !archive ? upload : null,
            grid: grid,
            thumbs: ref.watch(documentThumbsProvider),
          ),
        ),
      ),
    );
  }
}

/// The documents that were put aside.
class DocumentArchiveScreen extends StatelessWidget {
  const DocumentArchiveScreen({super.key});

  @override
  Widget build(BuildContext context) => const DocumentsScreen(archive: true);
}

/// The sign of a file by what it is.
IconData documentIcon(String? mimeType) {
  final type = mimeType ?? '';
  if (type == 'application/pdf') return Icons.picture_as_pdf_outlined;
  if (type.startsWith('image/')) return Icons.image_outlined;
  if (type.startsWith('text/')) return Icons.article_outlined;
  if (type.contains('sheet') || type.contains('excel')) {
    return Icons.table_chart_outlined;
  }
  if (type.contains('presentation')) return Icons.slideshow_outlined;
  return Icons.insert_drive_file_outlined;
}

/// The colour that says a document has run out or does so soon.
Color expiryColor(BuildContext context, ExpiryState state) {
  final scheme = Theme.of(context).colorScheme;
  return state == ExpiryState.expired ? scheme.error : scheme.tertiary;
}

/// What a list without choosing listens to: it never changes.
final _noSelection = DocumentSelection();

/// The content of the page: a search, the filters and the documents by
/// folder, to open or to choose.
class DocumentsList extends StatefulWidget {
  const DocumentsList({
    super.key,
    required this.documents,
    required this.folders,
    required this.today,
    required this.onOpen,
    this.onDevice = const {},
    this.onUpload,
    this.archive = false,
    this.order = const DocumentOrder(),
    this.selection,
    this.manageable = const {},
    this.grid = false,
    this.thumbs,
  });

  final List<HouseholdDocument> documents;
  final List<DocumentFolder> folders;

  /// Cards with thumbnails instead of rows.
  final bool grid;

  /// Makes the thumbnails of the cards; without it a card shows the sign
  /// of its kind of file.
  final ThumbSource? thumbs;

  /// The day of the household.
  final DateTime today;

  /// The documents whose file the device holds.
  final Set<int> onDevice;
  final void Function(HouseholdDocument document) onOpen;

  /// Starts an upload; `null` for an account that may only read, and in
  /// the archive.
  final VoidCallback? onUpload;

  /// The list of what was put aside: what runs out says nothing there.
  final bool archive;

  /// The order within a folder.
  final DocumentOrder order;

  /// Choosing several; `null` where there is nothing the account may
  /// change.
  final DocumentSelection? selection;

  /// The documents the account may change: those can be chosen.
  final Set<int> manageable;

  @override
  State<DocumentsList> createState() => _DocumentsListState();
}

class _DocumentsListState extends State<DocumentsList> {
  final _search = TextEditingController();
  var _onlyExpiring = false;
  String? _category;
  int? _person;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pickCategory(List<CategoryChoice> choices) async {
    final l = context.l10n;
    final answer = await askDocumentFilter<String>(
      context,
      title: l.documentCategory,
      chosen: _category,
      options: [
        for (final choice in choices)
          (
            value: choice.category,
            label: documentCategoryName(l, choice.category),
            count: choice.count,
          ),
      ],
    );
    if (answer != null && mounted) setState(() => _category = answer.value);
  }

  Future<void> _pickPerson(List<PersonChoice> choices) async {
    final answer = await askDocumentFilter<int>(
      context,
      title: context.l10n.documentSubject,
      chosen: _person,
      options: [
        for (final choice in choices)
          (value: choice.id, label: choice.name, count: choice.count),
      ],
    );
    if (answer != null && mounted) setState(() => _person = answer.value);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.selection ?? _noSelection,
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final l = context.l10n;
    if (widget.documents.isEmpty) {
      return ScrollableFill(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            EmptyState(
              icon: widget.archive
                  ? Icons.inventory_2_outlined
                  : Icons.folder_open_outlined,
              title: widget.archive
                  ? l.documentsArchiveEmpty
                  : l.documentsEmptyTitle,
            ),
            if (widget.onUpload case final upload?)
              FilledButton.icon(
                onPressed: upload,
                icon: const Icon(Icons.upload_outlined),
                label: Text(l.documentUpload),
              ),
          ],
        ),
      );
    }
    final paths = folderPaths(widget.folders);
    final expiries = {
      if (!widget.archive)
        for (final document in widget.documents)
          document.id: ?expiryOf(document, widget.today),
    };
    final expiring = expiries.keys.toSet();
    final filter = DocumentFilter(
      query: _search.text,
      category: _category,
      personId: _person,
      onlyExpiring: _onlyExpiring,
    );
    final found = widget.order.apply(
      filter.apply(widget.documents, paths, expiring),
    );
    final categories = categoryChoices(
      widget.documents,
      paths,
      expiring,
      filter,
    );
    final persons = personChoices(widget.documents, paths, expiring, filter);
    final selection = widget.selection;
    final selecting = selection != null && selection.active;
    selection?.onOffer = [
      for (final document in found)
        if (widget.manageable.contains(document.id)) document.id,
    ];
    final onlyWhatRunsOut =
        _onlyExpiring &&
        _search.text.trim().isEmpty &&
        _category == null &&
        _person == null;

    Widget choice(String label, bool chosen, VoidCallback onTap) => FilterChip(
      showCheckmark: false,
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [Text(label), const Icon(Icons.arrow_drop_down, size: 18)],
      ),
      selected: chosen,
      onSelected: (_) => onTap(),
    );
    final chips = [
      if (expiries.isNotEmpty || _onlyExpiring)
        FilterChip(
          avatar: _onlyExpiring
              ? null
              : const Icon(Icons.event_busy_outlined, size: 18),
          label: Text(l.documentsExpiring(expiries.length)),
          selected: _onlyExpiring,
          onSelected: (on) => setState(() => _onlyExpiring = on),
        ),
      // One category alone is nothing to filter by.
      if (categories.length > 1 || _category != null)
        choice(
          switch (_category) {
            null => l.documentCategory,
            final category => documentCategoryName(l, category),
          },
          _category != null,
          () => unawaited(_pickCategory(categories)),
        ),
      if (persons.isNotEmpty)
        choice(
          switch (_person) {
            null => l.documentSubject,
            final id => persons.firstWhere((p) => p.id == id).name,
          },
          _person != null,
          () => unawaited(_pickPerson(persons)),
        ),
    ];
    final top = <Widget>[
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          textInputAction: TextInputAction.search,
          decoration: searchDecoration(
            context,
            hint: l.documentsSearch,
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: MaterialLocalizations.of(context)
                        .deleteButtonTooltip,
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(_search.clear),
                  ),
          ),
        ),
      ),
      if (chips.isNotEmpty)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
          child: Row(
            children: [
              for (final chip in chips)
                Padding(padding: const EdgeInsets.only(right: 8), child: chip),
            ],
          ),
        ),
      if (found.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 32),
          child: EmptyState(
            icon: onlyWhatRunsOut
                ? Icons.event_available_outlined
                : Icons.search_off,
            title: onlyWhatRunsOut
                ? l.documentsExpiringNone
                : l.documentsNothingFound,
          ),
        ),
    ];
    final groups = documentGroups(found, paths);
    VoidCallback tapOn(HouseholdDocument document) => selecting
        ? () => selection.toggle(document.id)
        : () => widget.onOpen(document);
    VoidCallback? pressOn(HouseholdDocument document) =>
        selection == null || selecting
        ? null
        : () => selection.start(document.id);
    if (widget.grid) {
      // Slivers, so that only the cards in view are built: a card asks for
      // its thumbnail when it appears.
      final scaler = MediaQuery.textScalerOf(context);
      return CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.only(top: 12),
            sliver: SliverList.list(children: top),
          ),
          // Named, so that a folder keeps its cards when one before it
          // comes or goes.
          for (final group in groups) ...[
            SliverToBoxAdapter(
              key: ValueKey('folder head ${group.path}'),
              child: SectionHeader(group.path ?? l.documentsNoFolder),
            ),
            SliverPadding(
              key: ValueKey('folder cards ${group.path}'),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 240,
                  // The picture, then two lines of name and two below.
                  mainAxisExtent: 170 + scaler.scale(76),
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: group.documents.length,
                itemBuilder: (context, index) {
                  final document = group.documents[index];
                  return _DocumentCard(
                    key: ValueKey('document card ${document.id}'),
                    document: document,
                    thumbs: widget.thumbs,
                    expiry: expiries[document.id],
                    onDevice: widget.onDevice.contains(document.id),
                    choosing: selecting,
                    chosen: selecting && selection.has(document.id),
                    canChoose: widget.manageable.contains(document.id),
                    onTap: tapOn(document),
                    onLongPress: pressOn(document),
                  );
                },
              ),
            ),
          ],
          // Room for the button over the last document.
          const SliverPadding(padding: EdgeInsets.only(bottom: 96)),
        ],
      );
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      // Room for the button over the last document.
      padding: const EdgeInsets.only(top: 12, bottom: 96),
      children: [
        ...top,
        for (final group in groups) ...[
          SectionHeader(group.path ?? l.documentsNoFolder),
          for (final document in group.documents)
            _DocumentTile(
              document: document,
              expiry: expiries[document.id],
              onDevice: widget.onDevice.contains(document.id),
              choosing: selecting,
              chosen: selecting && selection.has(document.id),
              canChoose: widget.manageable.contains(document.id),
              onTap: tapOn(document),
              onLongPress: pressOn(document),
            ),
        ],
      ],
    );
  }
}

class _DocumentTile extends StatelessWidget {
  const _DocumentTile({
    required this.document,
    required this.onDevice,
    required this.onTap,
    this.expiry,
    this.choosing = false,
    this.chosen = false,
    this.canChoose = false,
    this.onLongPress,
  });

  final HouseholdDocument document;
  final Expiry? expiry;
  final bool onDevice;
  final VoidCallback onTap;

  /// The person is choosing documents: a tap chooses instead of opening.
  final bool choosing;
  final bool chosen;

  /// Whether this one can be chosen; otherwise it only stands there while
  /// the person chooses.
  final bool canChoose;

  /// Begins to choose with this document.
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final runsOut = expiry;
    final below = [
      documentCategoryName(l, document.category),
      ?document.subjectName,
    ].join(' · ');
    Widget sign(IconData icon, String label) => Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Icon(icon, size: 18, color: muted, semanticLabel: label),
    );
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      enabled: !choosing || canChoose,
      selected: chosen,
      leading: choosing && canChoose
          ? Icon(chosen ? Icons.check_circle : Icons.radio_button_unchecked)
          : Icon(documentIcon(document.mimeType)),
      title: Text(document.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(below, style: TextStyle(color: muted)),
          if (runsOut != null)
            Text(
              expiryText(l, runsOut),
              style: TextStyle(
                color: expiryColor(context, runsOut.state),
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (document.visibility != 'family')
            sign(
              document.visibility == 'private'
                  ? Icons.visibility_off
                  : Icons.group_outlined,
              documentVisibilityName(l, document.visibility),
            ),
          if (onDevice) sign(Icons.offline_pin_outlined, l.documentOnDevice),
          if (!choosing) const Icon(Icons.chevron_right),
        ],
      ),
      onTap: onTap,
      onLongPress: canChoose ? onLongPress : null,
    );
  }
}

/// A document as a card of the grid: its thumbnail, or the sign of its
/// kind of file, over its name.
class _DocumentCard extends StatelessWidget {
  const _DocumentCard({
    super.key,
    required this.document,
    required this.onDevice,
    required this.onTap,
    this.thumbs,
    this.expiry,
    this.choosing = false,
    this.chosen = false,
    this.canChoose = false,
    this.onLongPress,
  });

  final HouseholdDocument document;
  final ThumbSource? thumbs;
  final Expiry? expiry;
  final bool onDevice;
  final VoidCallback onTap;
  final bool choosing;
  final bool chosen;
  final bool canChoose;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final runsOut = expiry;
    final enabled = !choosing || canChoose;
    final below = [
      documentCategoryName(l, document.category),
      ?document.subjectName,
    ].join(' · ');
    Widget sign(IconData icon, String label) => Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Icon(icon, size: 16, color: muted, semanticLabel: label),
    );
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: chosen ? scheme.secondaryContainer : null,
      child: InkWell(
        onTap: enabled ? onTap : null,
        onLongPress: canChoose ? onLongPress : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(
                      color: scheme.surfaceContainerHighest,
                      child: _DocumentThumb(document: document, thumbs: thumbs),
                    ),
                    if (choosing && canChoose)
                      Positioned(
                        top: 8,
                        left: 8,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: scheme.surface,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            chosen
                                ? Icons.check_circle
                                : Icons.radio_button_unchecked,
                            color: chosen ? scheme.primary : muted,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      document.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            below,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: muted,
                            ),
                          ),
                        ),
                        if (document.visibility != 'family')
                          sign(
                            document.visibility == 'private'
                                ? Icons.visibility_off
                                : Icons.group_outlined,
                            documentVisibilityName(l, document.visibility),
                          ),
                        if (onDevice)
                          sign(Icons.offline_pin_outlined, l.documentOnDevice),
                      ],
                    ),
                    if (runsOut != null)
                      Text(
                        expiryText(l, runsOut),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: expiryColor(context, runsOut.state),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The picture of a card: asked for when the card appears, the sign of
/// the kind of file until it is there and where there is none.
class _DocumentThumb extends StatefulWidget {
  const _DocumentThumb({required this.document, required this.thumbs});

  final HouseholdDocument document;
  final ThumbSource? thumbs;

  @override
  State<_DocumentThumb> createState() => _DocumentThumbState();
}

class _DocumentThumbState extends State<_DocumentThumb> {
  Uint8List? _picture;

  @override
  void initState() {
    super.initState();
    _ask();
  }

  @override
  void didUpdateWidget(_DocumentThumb old) {
    super.didUpdateWidget(old);
    if (old.thumbs == widget.thumbs &&
        thumbKeyOf(old.document) == thumbKeyOf(widget.document)) {
      return;
    }
    if (hasThumb(old.document)) old.thumbs?.release(old.document);
    _picture = null;
    _ask();
  }

  @override
  void dispose() {
    if (hasThumb(widget.document)) widget.thumbs?.release(widget.document);
    super.dispose();
  }

  void _ask() {
    final thumbs = widget.thumbs;
    final document = widget.document;
    if (thumbs == null || !hasThumb(document)) return;
    if (thumbs.knows(document)) {
      _picture = thumbs.peek(document);
      return;
    }
    final key = thumbKeyOf(document);
    unawaited(
      thumbs.load(document).then((picture) {
        if (!mounted || thumbKeyOf(widget.document) != key) return;
        setState(() => _picture = picture);
      }, onError: (Object _) {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sign = Center(
      child: Icon(
        documentIcon(widget.document.mimeType),
        size: 40,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
    final picture = _picture;
    if (picture == null) return sign;
    return Image.memory(
      picture,
      key: ValueKey('document thumb ${widget.document.id}'),
      fit: BoxFit.cover,
      // A sheet of paper says most at its head.
      alignment: Alignment.topCenter,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      errorBuilder: (context, error, stack) => sign,
    );
  }
}
