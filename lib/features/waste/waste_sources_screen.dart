import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/share/shared_content.dart';
import '../../core/waste/waste_held.dart';
import '../../core/waste/waste_import.dart';
import '../../core/waste/waste_pickups.dart';
import '../../core/waste/waste_sources.dart';
import '../../core/waste/waste_writer.dart';
import '../../core/widgets/common.dart';
import '../documents/documents_providers.dart';
import 'waste_providers.dart';
import 'waste_url_source_sheet.dart';
import '../../core/look/clock.dart';

/// What the page that reads in a calendar is opened with: a file, or a
/// calendar the server fetches from its address.
class WasteImportRequest {
  const WasteImportRequest({this.file, this.source})
    : assert(file != null || source != null);

  /// The file the person chose, in the cache of the app; `null` for a
  /// calendar with an address.
  final SharedFile? file;

  /// The calendar whose days are replaced; `null` for a new one.
  final WasteSource? source;
}

/// What the page of calendars can do for an account that may write.
class WasteSourceActions {
  const WasteSourceActions({
    required this.pick,
    required this.rename,
    required this.delete,
    required this.subscribe,
    required this.refresh,
    required this.review,
    required this.mappings,
  });

  /// Lets the person choose a calendar file and read it in: as a new
  /// calendar, or again for [source]. Answers what came of it; `null`
  /// where nothing was read in.
  final Future<WasteImportResult?> Function(WasteSource? source) pick;
  final Future<WasteFailure?> Function(int id, String name) rename;
  final Future<WasteFailure?> Function(int id) delete;

  /// Subscribes to a calendar at an address.
  final WasteSubscribe subscribe;

  /// Has the server fetch the address of a calendar now.
  final Future<({WasteRefresh? done, WasteFailure? failure})> Function(int id)
  refresh;

  /// Lets the person decide about the wordings the address of [source]
  /// names, and reads it in. Answers what came of it; `null` where
  /// nothing was read in.
  final Future<WasteImportResult?> Function(WasteSource source) review;

  /// Opens what the wordings of [source] stand for. Answers whether
  /// something was saved there.
  final Future<bool?> Function(WasteSource source) mappings;
}

/// The collection calendars the household has read in.
class WasteSourcesScreen extends ConsumerWidget {
  const WasteSourcesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final held = ref.watch(wasteHeldProvider);
    final writer = ref.watch(wasteWriterProvider);
    final mayWrite =
        ref.watch(authProvider).value?.canWrite(wasteArea) ?? false;

    Future<WasteImportResult?> pick(WasteSource? source) async {
      final messenger = ScaffoldMessenger.of(context);
      final router = GoRouter.of(context);
      final got = await ref
          .read(documentSourceProvider)
          .pick(calendarMimeTypes, max: 1);
      if (got.failure case final failure?) {
        messenger
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(content: Text(documentSourceFailureText(l, failure))),
          );
        return null;
      }
      if (got.files.isEmpty) return null;
      return router.push<WasteImportResult>(
        '/more/waste/import',
        extra: WasteImportRequest(file: got.files.first, source: source),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l.wasteSourcesTitle)),
      body: held == null
          ? const Center(child: CircularProgressIndicator())
          : WasteSourcesPage(
              sources: held.sources,
              read: () async => ref.read(wasteWriterProvider)?.readAgain(),
              // Only who may write the area may change its calendars.
              actions: !mayWrite || writer == null
                  ? null
                  : WasteSourceActions(
                      pick: pick,
                      rename: writer.renameSource,
                      delete: writer.deleteSource,
                      subscribe: (draft, key) =>
                          writer.addUrlSource(draft, key: key),
                      refresh: writer.refreshSource,
                      review: (source) => GoRouter.of(context)
                          .push<WasteImportResult>(
                            '/more/waste/import',
                            extra: WasteImportRequest(source: source),
                          ),
                      mappings: (source) => GoRouter.of(context)
                          .push<bool>('/more/waste/mappings', extra: source),
                    ),
            ),
    );
  }
}

/// The calendars as the device holds them, read again when the page opens
/// and by pulling down. Until the first read is through, the page does
/// not say that there are none.
class WasteSourcesPage extends StatefulWidget {
  const WasteSourcesPage({
    super.key,
    required this.sources,
    required this.read,
    this.actions,
  });

  final List<WasteSource> sources;

  /// Reads the area again.
  final Future<void> Function() read;
  final WasteSourceActions? actions;

  @override
  State<WasteSourcesPage> createState() => _WasteSourcesPageState();
}

class _WasteSourcesPageState extends State<WasteSourcesPage> {
  bool _reading = true;

  @override
  void initState() {
    super.initState();
    _readOnce();
  }

  Future<void> _readOnce() async {
    await widget.read();
    if (mounted) setState(() => _reading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.sources.isEmpty && _reading) {
      return const Center(child: CircularProgressIndicator());
    }
    return RefreshIndicator(
      onRefresh: widget.read,
      child: WasteSourcesView(sources: widget.sources, actions: widget.actions),
    );
  }
}

/// What became of a calendar in its sheet: it has another name, it is
/// gone, a new file is to be read in for it, its wordings are to be
/// decided about, its address was fetched, or what its wordings stand
/// for is to be looked at.
enum WasteSourceStep { renamed, deleted, again, review, refreshed, mappings }

/// What the sheet of a calendar closes with. [refresh] is what fetching
/// its address came to.
typedef WasteSourceDone = ({WasteSourceStep step, WasteRefresh? refresh});

/// The calendars, each to tap for an account that may write, and the way
/// to read in a file.
class WasteSourcesView extends StatefulWidget {
  const WasteSourcesView({super.key, required this.sources, this.actions});

  final List<WasteSource> sources;
  final WasteSourceActions? actions;

  @override
  State<WasteSourcesView> createState() => _WasteSourcesViewState();
}

class _WasteSourcesViewState extends State<WasteSourcesView> {
  void _say(String message) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));

  void _sayRead(WasteImportResult result) => _say(
    context.l10n.wasteImportDone(
      result.sourceName,
      result.added,
      result.changed,
      result.removed,
    ),
  );

  /// Lets a file be chosen and read in, and says what came of it.
  Future<void> _readIn([WasteSource? source]) async {
    final actions = widget.actions;
    if (actions == null) return;
    final result = await actions.pick(source);
    if (result == null || !mounted) return;
    _sayRead(result);
  }

  /// Lets the wordings of a calendar with an address be decided about.
  Future<void> _review(WasteSource source) async {
    final actions = widget.actions;
    if (actions == null) return;
    final result = await actions.review(source);
    if (result == null || !mounted) return;
    _sayRead(result);
  }

  /// Says what fetching an address came to, or goes on to the wordings
  /// that wait for a decision. [first] is the fetch that comes with
  /// subscribing.
  Future<void> _fetched(WasteRefresh done, {bool first = false}) async {
    final l = context.l10n;
    final source = done.source;
    switch (done.outcome) {
      case WasteRefreshOutcome.needsMapping:
        await _review(source);
      case WasteRefreshOutcome.committed:
        _say(
          l.wasteImportDone(
            source.name,
            done.added,
            done.changed,
            done.removed,
          ),
        );
      case WasteRefreshOutcome.unchanged:
        _say(l.wasteSourceUnchanged(source.name));
      case WasteRefreshOutcome.failed:
        final reason = wasteFetchProblemText(
          l,
          done.problem ?? WasteFetchProblem.other,
          status: source.failedStatus,
        );
        _say(
          first
              ? l.wasteUrlSubscribedFailed(source.name, reason)
              : l.wasteSourceRefreshFailed(reason),
        );
    }
  }

  Future<void> _subscribe() async {
    final actions = widget.actions;
    if (actions == null) return;
    final done = await showModalBottomSheet<WasteRefresh>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => WasteUrlSourceSheet(subscribe: actions.subscribe),
    );
    if (done == null || !mounted) return;
    await _fetched(done, first: true);
  }

  Future<void> _open(WasteSource source) async {
    final actions = widget.actions;
    if (actions == null) return;
    final l = context.l10n;
    final done = await showModalBottomSheet<WasteSourceDone>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => WasteSourceSheet(source: source, actions: actions),
    );
    if (done == null || !mounted) return;
    switch (done.step) {
      case WasteSourceStep.renamed:
        _say(l.wasteSourceRenamed);
      case WasteSourceStep.deleted:
        _say(l.wasteSourceDeleted);
      case WasteSourceStep.again:
        await _readIn(source);
      case WasteSourceStep.review:
        await _review(source);
      case WasteSourceStep.refreshed:
        if (done.refresh case final refresh?) await _fetched(refresh);
      case WasteSourceStep.mappings:
        final saved = await actions.mappings(source);
        if (saved == true && mounted) _say(l.wasteMappingsSaved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final canWrite = widget.actions != null;
    final date = DateFormat.yMMMd(l.localeName);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        if (canWrite)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton.tonalIcon(
                  onPressed: _readIn,
                  icon: const Icon(Icons.upload_file_outlined),
                  label: Text(l.wasteSourceImport),
                ),
                FilledButton.tonalIcon(
                  onPressed: _subscribe,
                  icon: const Icon(Icons.link),
                  label: Text(l.wasteSourceSubscribe),
                ),
              ],
            ),
          ),
        if (widget.sources.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 48),
            child: EmptyState(
              icon: Icons.event_note_outlined,
              title: l.wasteSourcesEmptyTitle,
              description: canWrite ? l.wasteSourcesEmptyBody : null,
            ),
          ),
        for (final source in widget.sources)
          ListTile(
            leading: Icon(
              source.fromUrl ? Icons.link : Icons.insert_drive_file_outlined,
            ),
            title: Text(source.name),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    source.fromUrl ? l.wasteSourceUrl : l.wasteSourceFile,
                    if ((source.coverageStart, source.coverageEnd) case (
                      final from?,
                      final to?,
                    ))
                      l.wasteSourceCoverage(date.format(from), date.format(to))
                    else if (!source.everRead)
                      l.wasteSourceNeverRead,
                  ].join(' · '),
                ),
                if (source.lastImport case final last?)
                  Text(l.wasteSourceLastImport(date.format(last.toLocal()))),
                // An address nothing came from yet has not run out.
                if (source.needsRefresh && source.everRead)
                  Text(
                    l.wasteSourceNeedsRefresh,
                    style: TextStyle(color: scheme.error),
                  ),
                if (source.needsMapping)
                  Text(
                    l.wasteSourceMappingOpen,
                    style: TextStyle(color: scheme.error),
                  ),
                if (source.fetchProblem != null)
                  Text(
                    l.wasteSourceFetchFailed,
                    style: TextStyle(color: scheme.error),
                  ),
              ],
            ),
            onTap: canWrite ? () => _open(source) : null,
          ),
      ],
    );
  }
}

/// One calendar: its name, the way to read it in again, and deleting it.
/// Of a calendar with an address also where the server fetches it, how
/// often, how the last fetch went, and the way to fetch it now or to
/// decide about what it names. Closes with what became of it.
class WasteSourceSheet extends StatefulWidget {
  const WasteSourceSheet({
    super.key,
    required this.source,
    required this.actions,
  });

  final WasteSource source;
  final WasteSourceActions actions;

  @override
  State<WasteSourceSheet> createState() => _WasteSourceSheetState();
}

class _WasteSourceSheetState extends State<WasteSourceSheet> {
  late final _name = TextEditingController(text: widget.source.name);
  bool _busy = false;

  /// The name the server holds.
  late String _known = widget.source.name.trim();

  /// The server is fetching the address.
  bool _fetching = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _run(
    WasteSourceStep step,
    Future<WasteFailure?> Function() change,
  ) async {
    if (_busy) return;
    final l = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    final failure = await change();
    if (!mounted) return;
    if (failure == null) {
      _close(step);
      return;
    }
    setState(() {
      _busy = false;
      _error = wasteFailureText(l, failure);
    });
  }

  void _close(WasteSourceStep step, [WasteRefresh? refresh]) =>
      Navigator.of(context)
          .pop<WasteSourceDone>((step: step, refresh: refresh));

  /// Files the name where it was changed, before the sheet goes on to
  /// something else; says whether it may.
  Future<bool> _keepName() async {
    final name = _name.text.trim();
    if (name.isEmpty || name == _known) return true;
    final l = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    final failure = await widget.actions.rename(widget.source.id, name);
    if (!mounted) return false;
    setState(() {
      _busy = false;
      if (failure == null) {
        _known = name;
      } else {
        _error = wasteFailureText(l, failure);
      }
    });
    return failure == null;
  }

  Future<void> _go(WasteSourceStep step) async {
    if (!_busy && await _keepName()) _close(step);
  }

  Future<void> _refresh() async {
    if (_busy || !await _keepName() || !mounted) return;
    final l = context.l10n;
    setState(() {
      _busy = _fetching = true;
      _error = null;
    });
    final made = await widget.actions.refresh(widget.source.id);
    if (!mounted) return;
    if (made.done case final done?) {
      _close(WasteSourceStep.refreshed, done);
      return;
    }
    setState(() {
      _busy = _fetching = false;
      _error = wasteFailureText(l, made.failure ?? WasteFailure.unanswered);
    });
  }

  Future<void> _save() async {
    final l = context.l10n;
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = l.wasteSourceNameMissing);
      return;
    }
    // Only a name that changed since the sheet opened is sent.
    if (name == _known) {
      Navigator.of(context).pop();
      return;
    }
    await _run(
      WasteSourceStep.renamed,
      () => widget.actions.rename(widget.source.id, name),
    );
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.wasteSourceDeleteTitle(widget.source.name),
      detail: l.wasteSourceDeleteBody,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _run(
      WasteSourceStep.deleted,
      () => widget.actions.delete(widget.source.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final source = widget.source;
    final muted = TextStyle(color: scheme.onSurfaceVariant);
    final wrong = TextStyle(color: scheme.error);
    return SingleChildScrollView(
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
            Text(l.wasteSourceEdit, style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              readOnly: _busy,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [
                LengthLimitingTextInputFormatter(wasteSourceNameMax),
              ],
              decoration: InputDecoration(labelText: l.wasteSourceName),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 8),
            if (source.fromUrl) ...[
              if (source.url case final url?) ...[
                const SizedBox(height: 4),
                Text(l.wasteUrlAddress, style: theme.textTheme.labelMedium),
                SelectableText(url, key: const ValueKey('waste-source-url')),
              ],
              if (source.refreshMinutes case final minutes?)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    l.wasteSourceFetched(wasteRefreshText(l, minutes)),
                    style: muted,
                  ),
                ),
              if (source.needsMapping)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(l.wasteSourceMappingOpenBody, style: wrong),
                ),
              if (source.fetchProblem case final problem?) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    wasteFetchProblemText(
                      l,
                      problem,
                      status: source.failedStatus,
                    ),
                    style: wrong,
                  ),
                ),
                if (source.nextAttempt case final next?)
                  Text(
                    l.wasteSourceNextAttempt(
                      dayAndClock(
                        DateFormat.yMMMd(l.localeName),
                        next.toLocal(),
                        l.localeName,
                      ),
                    ),
                    style: muted,
                  ),
              ],
              // What it names is decided first; until then a fetch only
              // says the same again.
              if (source.needsMapping)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.rule),
                  title: Text(l.wasteSourceReview),
                  onTap: () => _go(WasteSourceStep.review),
                )
              else
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.refresh),
                  title: Text(l.wasteSourceRefreshNow),
                  trailing: _fetching
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                  onTap: _refresh,
                ),
              Text(l.wasteSourceFixed, style: muted),
            ] else
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.upload_file_outlined),
                title: Text(l.wasteSourceReimport),
                subtitle: Text(l.wasteSourceReimportHint),
                onTap: () => _go(WasteSourceStep.again),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.label_outline),
              title: Text(l.wasteSourceMappings),
              subtitle: Text(l.wasteSourceMappingsHint),
              onTap: () => _go(WasteSourceStep.mappings),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 8),
              Text(error, style: TextStyle(color: scheme.error)),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                TextButton(
                  onPressed: _delete,
                  style: TextButton.styleFrom(foregroundColor: scheme.error),
                  child: Text(l.delete),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l.cancel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _save,
                  child: _busy && !_fetching
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(l.save),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
