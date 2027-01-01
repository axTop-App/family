import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/waste/waste_held.dart';
import '../../core/waste/waste_import.dart';
import '../../core/waste/waste_sources.dart';
import '../../core/waste/waste_types.dart';
import '../../core/waste/waste_writer.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../l10n/app_localizations.dart';
import 'waste_types_screen.dart' show wasteTypeChipMark;
import 'waste_providers.dart';
import 'waste_sources_screen.dart';

/// Asks the server what it makes of the file.
typedef WastePreviewRun =
    Future<({WasteImportPreview? preview, WasteFailure? failure})> Function();

/// Reads the file in as the draft decides, under a key that names the try.
typedef WasteCommitRun =
    Future<({WasteImportResult? result, WasteFailure? failure})> Function(
      WasteImportDraft draft,
      String key,
    );

String _noteText(AppLocalizations l, WasteImportNote note) =>
    switch (note.code) {
      'cancelled_excluded' => l.wasteImportNoteCancelled(note.count),
      'skipped_unparsable' => l.wasteImportNoteUnparsable(note.count),
      'missing_uid_fallback' => l.wasteImportNoteNoUid(note.count),
      'duplicate_instance' => l.wasteImportNoteDuplicate(note.count),
      _ => l.wasteImportNoteOther,
    };

String _blockText(AppLocalizations l, WasteImportBlock block) =>
    switch (block.code) {
      'unbounded_recurrence' => l.wasteImportBlockEndless(block.name),
      'unsupported_rdate' => l.wasteImportBlockRdate(block.name),
      _ => l.wasteImportBlockOther(block.name),
    };

String _problemText(AppLocalizations l, WasteImportProblem problem) =>
    switch (problem) {
      WasteImportProblem.nameMissing => l.wasteSourceNameMissing,
      WasteImportProblem.kindNameMissing => l.wasteImportKindNameMissing,
      WasteImportProblem.nameTooLong ||
      WasteImportProblem.kindNameTooLong => l.wasteImportNameTooLong,
      WasteImportProblem.blockedNotSkipped => l.wasteImportNeedSkip,
    };

/// A calendar file before it is read in: what the server makes of it, and
/// for every wording the kinds of waste it stands for. Nothing is filed
/// before the person says so.
class WasteImportView extends StatefulWidget {
  const WasteImportView({
    super.key,
    required this.fileName,
    required this.types,
    required this.preview,
    required this.commit,
    required this.onDone,
    this.source,
    this.reread,
  });

  /// What the chosen file is called; empty for a calendar the server
  /// fetches from its address.
  final String fileName;

  /// The calendar whose days are replaced; `null` for a new one.
  final WasteSource? source;

  /// The kinds of waste as the device holds them now.
  final List<WasteType> types;
  final WastePreviewRun preview;
  final WasteCommitRun commit;

  /// The calendar is read in.
  final void Function(WasteImportResult result) onDone;

  /// Reads the kinds of waste again: the server named one for the file
  /// that the device does not hold.
  final Future<void> Function()? reread;

  @override
  State<WasteImportView> createState() => _WasteImportViewState();
}

class _WasteImportViewState extends State<WasteImportView> {
  WasteImportDraft? _draft;

  /// Why there is no preview.
  WasteFailure? _failure;
  bool _busy = false;

  /// The calendar is on its way to the server.
  bool _writing = false;
  String? _error;

  /// Whether leaving loses what the person decided.
  bool get _changed {
    final draft = _draft;
    return draft != null &&
        draft.print !=
            WasteImportDraft.starting(
              draft.preview,
              _known,
              name: calendarNameOf(widget.fileName),
            ).print;
  }

  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (sure && mounted) Navigator.of(context).pop();
  }

  late final _name = TextEditingController(
    text: calendarNameOf(widget.fileName),
  );

  /// The names of the new kinds, by wording.
  final _kindNames = <String, TextEditingController>{};

  // Names one try to read the file in: the same one sent again after an
  // answer got lost is read in once.
  String _key = const Uuid().v4();
  String? _sent;

  Set<int> get _known => {for (final type in widget.types) type.id};

  @override
  void initState() {
    super.initState();
    _look();
  }

  @override
  void didUpdateWidget(WasteImportView old) {
    super.didUpdateWidget(old);
    final draft = _draft;
    if (draft == null) return;
    final before = {for (final type in old.types) type.id};
    final known = _known;
    // A kind that was deleted meanwhile is no choice any more, and one
    // the device learns of only now is chosen where nobody chose yet.
    if (before.length != known.length || !before.containsAll(known)) {
      _draft = draft.among(known, before: before);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    for (final controller in _kindNames.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _kindName(String key, WasteLabelChoice choice) =>
      _kindNames.putIfAbsent(
        key,
        () => TextEditingController(text: choice.newName),
      );

  /// Fetches the preview: at first, and again where the server says that
  /// the one the person decided about no longer holds. What they decided
  /// stays; [note] says why they are asked to look again.
  Future<void> _look({String? note}) async {
    setState(() {
      _failure = null;
      _busy = true;
    });
    final made = await widget.preview();
    if (!mounted) return;
    final preview = made.preview;
    setState(() {
      _busy = false;
      if (preview == null) {
        _failure = made.failure ?? WasteFailure.unanswered;
        return;
      }
      _draft =
          _draft?.carriedTo(preview, _known) ??
          WasteImportDraft.starting(preview, _known, name: _name.text);
      _error = note;
    });
    // Without that kind the wording would start as a new kind of the
    // same name. It is chosen as soon as the device holds it.
    if (preview != null && preview.kinds.difference(_known).isNotEmpty) {
      unawaited(widget.reread?.call());
    }
  }

  /// Changes the draft as it stands now, not as the page last drew it:
  /// two changes may come within one frame.
  void _change(WasteImportDraft Function(WasteImportDraft draft) change) {
    final draft = _draft;
    if (draft == null) return;
    setState(() {
      _draft = change(draft);
      _error = null;
    });
  }

  Future<void> _run() async {
    final draft = _draft;
    if (draft == null || _busy) return;
    final l = context.l10n;
    final problems = draft.problems;
    if (problems.isNotEmpty) {
      setState(() => _error = _problemText(l, problems.first));
      return;
    }
    if (_sent != null && _sent != draft.print) _key = const Uuid().v4();
    _sent = draft.print;
    setState(() {
      _busy = _writing = true;
      _error = null;
    });
    final done = await widget.commit(draft, _key);
    if (!mounted) return;
    _writing = false;
    if (done.result case final result?) {
      widget.onDone(result);
      return;
    }
    final failure = done.failure ?? WasteFailure.unanswered;
    switch (failure) {
      case WasteFailure.stale || WasteFailure.kindGone:
        // What the person decided stays; the server looks again.
        await _look(note: wasteFailureText(l, failure));
      case WasteFailure.gone || WasteFailure.nothingNew:
        // There is nothing left to decide about.
        setState(() {
          _busy = false;
          _draft = null;
          _failure = failure;
        });
      default:
        setState(() {
          _busy = false;
          _error = wasteFailureText(l, failure);
        });
    }
  }

  Widget _noPreview(AppLocalizations l, WasteFailure failure) {
    final again = switch (failure) {
      WasteFailure.offline ||
      WasteFailure.unanswered ||
      WasteFailure.temporary ||
      WasteFailure.stale ||
      // What an address gives can be another thing the next time.
      WasteFailure.fetchUnreachable ||
      WasteFailure.fetchBlocked ||
      WasteFailure.fetchStatus ||
      WasteFailure.fetchTooLarge ||
      WasteFailure.fetchNoEvents ||
      WasteFailure.busy => true,
      _ => false,
    };
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          failure == WasteFailure.gone
              ? l.wasteImportSourceGone
              : wasteFailureText(l, failure),
        ),
        if (again) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonal(
              onPressed: () => _look(),
              child: Text(l.retry),
            ),
          ),
        ],
      ],
    );
  }

  Widget _label(
    BuildContext context,
    WasteImportDraft draft,
    WasteImportLabel label,
  ) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final choice = draft.choiceOf(label);
    void choose(WasteLabelChoice Function(WasteLabelChoice choice) change) =>
        _change(
          (draft) => draft.withChoice(label.key, change(draft.choiceOf(label))),
        );
    return Padding(
      key: ValueKey('waste-label-${label.key}'),
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.label, style: theme.textTheme.titleMedium),
          Text(
            l.wasteImportLabelCount(label.count),
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            children: [
              for (final type in widget.types)
                // An archived kind stands there only while it is chosen.
                if (!type.archived || choice.typeIds.contains(type.id))
                  FilterChip(
                    avatar: wasteTypeChipMark(context, type),
                    showCheckmark: false,
                    label: Text(type.name),
                    selected: choice.typeIds.contains(type.id),
                    onSelected: (on) => choose(
                      (choice) => choice.copyWith(
                        typeIds: on
                            ? {...choice.typeIds, type.id}
                            : choice.typeIds.difference({type.id}),
                      ),
                    ),
                  ),
              FilterChip(
                avatar: choice.createNew ? null : const Icon(Icons.add),
                label: Text(l.wasteImportNewKind),
                selected: choice.createNew,
                onSelected: (on) =>
                    choose((choice) => choice.copyWith(createNew: on)),
              ),
            ],
          ),
          if (choice.createNew)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: TextField(
                controller: _kindName(label.key, choice),
                // Nothing changes while the page sends what it shows.
                readOnly: _busy,
                textCapitalization: TextCapitalization.sentences,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(wasteTypeNameMax),
                ],
                decoration: InputDecoration(
                  labelText: l.wasteImportNewKindName,
                ),
                onChanged: (text) =>
                    choose((choice) => choice.copyWith(newName: text)),
              ),
            ),
          if (choice.ignored)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(l.wasteImportIgnored, style: TextStyle(color: muted)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final draft = _draft;
    if (_failure case final failure?) return _noPreview(l, failure);
    if (draft == null) return const Center(child: CircularProgressIndicator());
    final preview = draft.preview;
    final date = DateFormat.yMMMd(l.localeName);
    // The server fetches the calendar from its address: there is no file.
    final fromUrl = widget.source?.fromUrl ?? false;
    return FormGuard(
      // While the calendar is on its way the page stays: what the server
      // answers belongs to it.
      canPop: !_writing && !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_writing) unawaited(_leave());
      },
      child: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            32 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          children: [
            Row(
              children: [
                Icon(
                  fromUrl ? Icons.link : Icons.insert_drive_file_outlined,
                  color: muted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(switch (widget.source) {
                    final source? when fromUrl => source.name,
                    _ when widget.fileName.isEmpty => l.wasteSourceFile,
                    _ => widget.fileName,
                  }, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            if (widget.source case final source? when !fromUrl)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  l.wasteImportFor(source.name),
                  style: TextStyle(color: muted),
                ),
              ),
            const SizedBox(height: 12),
            Text(
              switch ((preview.coverageStart, preview.coverageEnd)) {
                (final from?, final to?) when preview.pickups > 0 =>
                  l.wasteImportSummary(
                    preview.pickups,
                    date.format(from),
                    date.format(to),
                  ),
                _ => l.wasteImportSummaryNone,
              },
              key: const ValueKey('waste-import-summary'),
              style: theme.textTheme.bodyLarge,
            ),
            for (final note in preview.notes)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(_noteText(l, note), style: TextStyle(color: muted)),
              ),
            if (preview.blocking.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Material(
                  color: scheme.errorContainer,
                  textStyle: TextStyle(color: scheme.onErrorContainer),
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.wasteImportBlockedTitle),
                        for (final block in preview.blocking)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(_blockText(l, block)),
                          ),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: draft.skipBlocked,
                          title: Text(
                            l.wasteImportSkipBlocked,
                            style: TextStyle(color: scheme.onErrorContainer),
                          ),
                          onChanged: (on) => _change(
                            (draft) => draft.copyWith(skipBlocked: on ?? false),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (preview.labels.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(l.wasteImportLabels, style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(l.wasteImportLabelsHint, style: TextStyle(color: muted)),
              for (final label in preview.labels) _label(context, draft, label),
            ],
            if (!draft.again) ...[
              const SizedBox(height: 24),
              TextField(
                controller: _name,
                readOnly: _busy,
                textCapitalization: TextCapitalization.sentences,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(wasteSourceNameMax),
                ],
                decoration: InputDecoration(labelText: l.wasteSourceName),
                onChanged: (text) =>
                    _change((draft) => draft.copyWith(name: text)),
              ),
            ],
            if (_error case final error?) ...[
              const SizedBox(height: 16),
              Text(error, style: TextStyle(color: scheme.error)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _run,
              child: _busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(l.wasteImportRun),
            ),
          ],
        ),
      ),
    );
  }
}

/// The page a chosen calendar file opens on. It closes with what reading
/// it in came to.
class WasteImportScreen extends ConsumerStatefulWidget {
  const WasteImportScreen({super.key, required this.request});

  /// `null` where the page was opened without a file.
  final WasteImportRequest? request;

  @override
  ConsumerState<WasteImportScreen> createState() => _WasteImportScreenState();
}

class _WasteImportScreenState extends ConsumerState<WasteImportScreen> {
  String? _ics;
  bool _read = false;

  @override
  void initState() {
    super.initState();
    final path = widget.request?.file?.path;
    if (path == null) {
      _read = true;
    } else {
      readCalendarFile(path).then((text) {
        if (!mounted) return;
        setState(() {
          _ics = text;
          _read = true;
        });
      });
    }
  }

  Widget _says(String text) =>
      Padding(padding: const EdgeInsets.all(16), child: Text(text));

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final request = widget.request;
    final held = ref.watch(wasteHeldProvider);
    final writer = ref.watch(wasteWriterProvider);
    final ics = _ics;
    // A calendar with an address comes without a file.
    final fromUrl =
        request?.file == null && (request?.source?.fromUrl ?? false);
    return Scaffold(
      appBar: AppBar(
        title: Text(fromUrl ? l.wasteSourceReview : l.wasteImportTitle),
      ),
      body: switch (null) {
        _ when request == null || (!fromUrl && _read && ics == null) => _says(
          l.documentSourceUnreadable,
        ),
        _ when (!fromUrl && ics == null) || held == null => const Center(
          child: CircularProgressIndicator(),
        ),
        _ when writer == null => _says(l.noteFailSignedOut),
        _ => WasteImportView(
          fileName: request.file?.name ?? '',
          source: request.source,
          types: held.kinds,
          preview: () =>
              writer.previewImport(ics, sourceId: request.source?.id),
          commit: (draft, key) => writer.commitImport(ics, draft, key: key),
          reread: writer.readAgain,
          onDone: (result) => context.pop(result),
        ),
      },
    );
  }
}
