import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/waste/waste_held.dart';
import '../../core/waste/waste_mappings.dart';
import '../../core/waste/waste_profile_out.dart';
import '../../core/waste/waste_sources.dart';
import '../../core/waste/waste_types.dart';
import '../../core/waste/waste_writer.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../l10n/app_localizations.dart';
import '../documents/documents_providers.dart';
import 'waste_types_screen.dart' show wasteTypeChipMark;
import 'waste_providers.dart';

/// A profile file the person chose, or what to say where it is none.
typedef WastePickedProfile = ({Map<String, dynamic>? profile, String? message});

/// What the page of the mappings of one calendar can do.
class WasteMappingActions {
  const WasteMappingActions({
    required this.load,
    required this.save,
    required this.shareProfile,
    required this.pickProfile,
    required this.previewProfile,
    required this.commitProfile,
    this.reread,
  });

  /// Reads the mappings from the server.
  final Future<({List<WasteMapping>? mappings, WasteFailure? failure})>
  Function()
  load;

  /// Has a wording stand for other kinds.
  final Future<WasteFailure?> Function(int mappingId, Set<int> typeIds) save;

  /// Hands the mapping profile to the share menu. Answers what to say
  /// where that did not work.
  final Future<String?> Function() shareProfile;

  /// Lets the person choose a profile file; `null` where they gave up.
  final Future<WastePickedProfile?> Function() pickProfile;
  final Future<({WasteProfilePreview? preview, WasteFailure? failure})>
  Function(Map<String, dynamic> profile)
  previewProfile;
  final Future<({int? applied, WasteFailure? failure})> Function(
    Map<String, dynamic> profile,
    String digest,
  )
  commitProfile;

  /// Reads the area again: a mapping names a kind the device does not
  /// hold yet.
  final Future<void> Function()? reread;
}

String _statusText(AppLocalizations l, WasteProfileStatus status) =>
    switch (status) {
      WasteProfileStatus.applicable => l.wasteProfileStatusApplicable,
      WasteProfileStatus.unchanged => l.wasteProfileStatusUnchanged,
      WasteProfileStatus.unmatchedPattern =>
        l.wasteProfileStatusUnmatchedPattern,
      WasteProfileStatus.unmatchedType => l.wasteProfileStatusUnmatchedType,
      WasteProfileStatus.ambiguousType => l.wasteProfileStatusAmbiguous,
      WasteProfileStatus.other => l.wasteProfileStatusOther,
    };

/// What the wordings of one calendar stand for, to look at and to change,
/// and its mapping profile to share and to read in. [onDone] closes the
/// page and says whether something was saved.
class WasteMappingsView extends StatefulWidget {
  const WasteMappingsView({
    super.key,
    required this.sourceName,
    required this.types,
    required this.actions,
    required this.onDone,
  });

  final String sourceName;

  /// The kinds of waste the device holds, the archived ones too.
  final List<WasteType> types;
  final WasteMappingActions actions;
  final void Function(bool saved) onDone;

  @override
  State<WasteMappingsView> createState() => _WasteMappingsViewState();
}

class _WasteMappingsViewState extends State<WasteMappingsView> {
  WasteMappingsDraft? _draft;

  /// Why there is no list.
  WasteFailure? _failure;
  bool _busy = false;

  /// A change is on its way to the server.
  bool _writing = false;

  /// The person said that what they chose may go.
  bool _closing = false;
  String? _error;

  Set<int> get _known => {for (final type in widget.types) type.id};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(WasteMappingsView old) {
    super.didUpdateWidget(old);
    final draft = _draft;
    if (draft == null) return;
    final before = {for (final type in old.types) type.id};
    final known = _known;
    // A kind that was deleted meanwhile is no choice any more.
    if (!known.containsAll(before)) {
      _draft = draft.carriedTo(draft.mappings, known);
    }
  }

  void _say(String message) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));

  String _failureText(AppLocalizations l, WasteFailure failure) =>
      failure == WasteFailure.gone
      ? l.wasteImportSourceGone
      : wasteFailureText(l, failure);

  /// Reads the mappings: at first, and again after something changed on
  /// the server. What the person chose and is not saved stays; [note]
  /// says why they are asked to look again.
  Future<void> _load({String? note}) async {
    setState(() {
      _failure = null;
      _busy = true;
    });
    final read = await widget.actions.load();
    if (!mounted) return;
    final l = context.l10n;
    final fresh = read.mappings;
    setState(() {
      _busy = false;
      if (fresh != null) {
        _draft = _draft?.carriedTo(fresh, _known) ?? WasteMappingsDraft(fresh);
        _error = note;
        return;
      }
      final failure = read.failure ?? WasteFailure.unanswered;
      if (_draft == null || failure == WasteFailure.gone) {
        _draft = null;
        _failure = failure;
      } else {
        // What stood there stays, with the reason it was to be read again.
        _error = note ?? _failureText(l, failure);
      }
    });
    // Its chip stands there as soon as the device holds the kind.
    if (fresh != null &&
        fresh.any((mapping) => !_known.containsAll(mapping.typeIds))) {
      unawaited(widget.actions.reread?.call());
    }
  }

  void _toggle(int mappingId, int typeId) {
    final draft = _draft;
    if (draft == null || _busy) return;
    setState(() {
      _draft = draft.toggled(mappingId, typeId);
      _error = null;
    });
  }

  Future<void> _save() async {
    final draft = _draft;
    if (draft == null || _busy) return;
    final changes = draft.changes;
    // Only what changed since the page opened is sent.
    if (changes.isEmpty) {
      widget.onDone(false);
      return;
    }
    final l = context.l10n;
    setState(() {
      _busy = _writing = true;
      _error = null;
    });
    for (final change in changes) {
      final failure = await widget.actions.save(change.id, change.typeIds);
      if (!mounted) return;
      if (failure == null) continue;
      if (failure == WasteFailure.gone) {
        setState(() {
          _busy = _writing = false;
          _draft = null;
          _failure = failure;
        });
        return;
      }
      setState(() => _writing = false);
      // What is saved shows as saved, the rest stays as chosen.
      await _load(note: wasteFailureText(l, failure));
      return;
    }
    widget.onDone(true);
  }

  /// Asks before what was chosen and is not saved goes.
  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (!sure || !mounted) return;
    setState(() => _closing = true);
    widget.onDone(false);
  }

  Future<void> _share() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final problem = await widget.actions.shareProfile();
    if (!mounted) return;
    setState(() => _busy = false);
    if (problem != null) _say(problem);
  }

  Future<void> _readIn() async {
    if (_busy) return;
    final l = context.l10n;
    final picked = await widget.actions.pickProfile();
    if (picked == null || !mounted) return;
    final profile = picked.profile;
    if (profile == null) {
      _say(picked.message ?? l.wasteProfileInvalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final made = await widget.actions.previewProfile(profile);
    if (!mounted) return;
    setState(() => _busy = false);
    final preview = made.preview;
    if (preview == null) {
      final failure = made.failure ?? WasteFailure.unanswered;
      if (failure == WasteFailure.gone) {
        setState(() {
          _draft = null;
          _failure = failure;
        });
      } else {
        _say(wasteFailureText(l, failure));
      }
      return;
    }
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => WasteProfileDialog(preview: preview),
    );
    if (sure != true || !mounted) return;
    setState(() => _busy = _writing = true);
    final done = await widget.actions.commitProfile(profile, preview.digest);
    if (!mounted) return;
    setState(() => _writing = false);
    if (done.failure case final failure?) {
      if (failure == WasteFailure.gone) {
        setState(() {
          _busy = false;
          _draft = null;
          _failure = failure;
        });
      } else {
        await _load(note: wasteFailureText(l, failure));
      }
      return;
    }
    await _load();
    if (mounted) _say(l.wasteProfileApplied);
  }

  Widget _noList(AppLocalizations l, WasteFailure failure) {
    final again = switch (failure) {
      WasteFailure.offline ||
      WasteFailure.unanswered ||
      WasteFailure.temporary => true,
      _ => false,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_failureText(l, failure)),
        if (again) ...[
          const SizedBox(height: 12),
          FilledButton.tonal(onPressed: () => _load(), child: Text(l.retry)),
        ],
      ],
    );
  }

  Widget _mapping(
    BuildContext context,
    WasteMappingsDraft draft,
    WasteMapping mapping,
  ) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final chosen = draft.typesOf(mapping);
    return Padding(
      key: ValueKey('waste-mapping-${mapping.id}'),
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(mapping.label, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            children: [
              for (final type in widget.types)
                // An archived kind stands there only while it is chosen.
                if (!type.archived || chosen.contains(type.id))
                  FilterChip(
                    avatar: wasteTypeChipMark(context, type),
                    showCheckmark: false,
                    label: Text(type.name),
                    selected: chosen.contains(type.id),
                    onSelected: (_) => _toggle(mapping.id, type.id),
                  ),
            ],
          ),
          if (chosen.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l.wasteImportIgnored,
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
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
    final muted = TextStyle(color: scheme.onSurfaceVariant);
    final draft = _draft;
    return FormGuard(
      // While a change is on its way the page stays: what the server
      // answers belongs to it.
      canPop: !_writing && (_closing || !(draft?.changed ?? false)),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_writing) unawaited(_leave());
      },
      child: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Row(
              children: [
                Icon(Icons.event_note_outlined, color: scheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.sourceName,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_failure case final failure?)
              _noList(l, failure)
            else if (draft == null)
              const Padding(
                padding: EdgeInsets.only(top: 32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (draft.mappings.isEmpty)
              Text(l.wasteMappingsEmpty)
            else ...[
              Text(l.wasteMappingsNote, style: muted),
              for (final mapping in draft.mappings)
                _mapping(context, draft, mapping),
              if (_error case final error?) ...[
                const SizedBox(height: 16),
                Text(error, style: TextStyle(color: scheme.error)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _save,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l.save),
              ),
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 8),
              Text(l.wasteProfileTitle, style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(l.wasteProfileBody, style: muted),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  OutlinedButton.icon(
                    onPressed: _share,
                    icon: const Icon(Icons.share_outlined),
                    label: Text(l.wasteProfileShare),
                  ),
                  OutlinedButton.icon(
                    onPressed: _readIn,
                    icon: const Icon(Icons.upload_file_outlined),
                    label: Text(l.wasteProfileImport),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// What a mapping profile would change, to confirm before it is taken
/// over. Closes with `true` for "take it over".
class WasteProfileDialog extends StatelessWidget {
  const WasteProfileDialog({super.key, required this.preview});

  final WasteProfilePreview preview;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(l.wasteProfileReviewTitle),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView(
          shrinkWrap: true,
          children: [
            Text(l.wasteProfileApplicable(preview.applicable)),
            for (final entry in preview.entries)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.wasteProfileEntry(entry.label, entry.typeName)),
                    Text(
                      _statusText(l, entry.status),
                      style: TextStyle(
                        color: entry.status == WasteProfileStatus.applicable
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l.cancel),
        ),
        FilledButton(
          // Nothing to take over: nothing to confirm.
          onPressed: preview.applicable > 0
              ? () => Navigator.of(context).pop(true)
              : null,
          child: Text(l.wasteProfileApply),
        ),
      ],
    );
  }
}

/// The page of the mappings of one calendar. It closes with `true` where
/// something was saved.
class WasteMappingsScreen extends ConsumerWidget {
  const WasteMappingsScreen({super.key, required this.source});

  /// `null` where the page was opened without a calendar.
  final WasteSource? source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final source = this.source;
    final held = ref.watch(wasteHeldProvider);
    final writer = ref.watch(wasteWriterProvider);

    Future<String?> share(WasteWriter writer, WasteSource source) async {
      final made = await writer.exportProfile(source.id);
      final text = made.text;
      if (text == null) {
        final failure = made.failure ?? WasteFailure.unanswered;
        return failure == WasteFailure.gone
            ? l.wasteImportSourceGone
            : wasteFailureText(l, failure);
      }
      final outcome = await ref
          .read(wasteProfileOutProvider)
          .share(wasteProfileFileName(source.name), text);
      return switch (outcome) {
        ProfileOutcome.done => null,
        ProfileOutcome.noApp => l.wasteProfileNoApp,
        ProfileOutcome.failed => l.wasteProfileShareFailed,
      };
    }

    Future<WastePickedProfile?> pick() async {
      final got = await ref
          .read(documentSourceProvider)
          .pick(wasteProfileMimeTypes, max: 1);
      if (got.failure case final failure?) {
        return (profile: null, message: documentSourceFailureText(l, failure));
      }
      if (got.files.isEmpty) return null;
      final profile = await readWasteProfileFile(got.files.first.path);
      return (
        profile: profile,
        message: profile == null ? l.wasteProfileInvalid : null,
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l.wasteSourceMappings)),
      body: switch (null) {
        _ when source == null => Padding(
          padding: const EdgeInsets.all(16),
          child: Text(l.wasteImportSourceGone),
        ),
        _ when held == null => const Center(child: CircularProgressIndicator()),
        _ when writer == null => Padding(
          padding: const EdgeInsets.all(16),
          child: Text(l.noteFailSignedOut),
        ),
        _ => WasteMappingsView(
          sourceName: source.name,
          types: held.kinds,
          actions: WasteMappingActions(
            load: () => writer.readMappings(source.id),
            save: (id, types) => writer.saveMapping(source.id, id, types),
            shareProfile: () => share(writer, source),
            pickProfile: pick,
            previewProfile: (profile) =>
                writer.previewProfile(source.id, profile),
            commitProfile: (profile, digest) =>
                writer.commitProfile(source.id, profile, digest),
            reread: writer.readAgain,
          ),
          onDone: (saved) => context.pop(saved),
        ),
      },
    );
  }
}
