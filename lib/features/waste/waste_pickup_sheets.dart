import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/waste/waste_pickups.dart';
import '../../core/waste/waste_writer.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'waste_providers.dart';

/// What the sheets of a collection can ask the server for. Every call
/// answers `null` when it went through.
class WasteActions {
  const WasteActions({
    required this.move,
    required this.skip,
    required this.reset,
    required this.addPickup,
    required this.loadPickup,
    required this.updatePickup,
    required this.deletePickup,
  });

  final Future<WasteFailure?> Function(WasteOrigin origin, DateTime to) move;
  final Future<WasteFailure?> Function(WasteOrigin origin) skip;
  final Future<WasteFailure?> Function(int scheduleId, DateTime originalDay)
  reset;

  /// Enters a collection for one day under a key that names the try.
  final Future<WasteFailure?> Function(PickupDraft draft, String key) addPickup;
  final Future<({PickupDraft? pickup, WasteFailure? failure})> Function(int id)
  loadPickup;
  final Future<WasteFailure?> Function(
    int id,
    PickupDraft before,
    PickupDraft draft,
  )
  updatePickup;
  final Future<WasteFailure?> Function(int id) deletePickup;
}

/// What became of a collection in its sheet.
enum PickupStep { moved, skipped, reset, deleted, edit }

/// What the sheet of a collection closes with: the step, and the origin
/// it was taken on.
typedef PickupDone = ({PickupStep step, WasteOrigin origin});

String _dayText(AppLocalizations l, DateTime day) =>
    DateFormat.MMMEd(l.localeName).format(day);

/// One collection, and what can be done with it: a collection of a rhythm
/// is moved, skipped or put back, one entered for a day changed or
/// deleted, one from a calendar that was read in left alone.
class WastePickupSheet extends StatefulWidget {
  const WastePickupSheet({
    super.key,
    required this.pickup,
    required this.today,
    required this.actions,
  });

  final WastePickupDay pickup;

  /// The day in the household's calendar; UTC midnight.
  final DateTime today;
  final WasteActions actions;

  @override
  State<WastePickupSheet> createState() => _WastePickupSheetState();
}

class _WastePickupSheetState extends State<WastePickupSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _run(
    PickupStep step,
    WasteOrigin origin,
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
      Navigator.of(context).pop<PickupDone>((step: step, origin: origin));
      return;
    }
    setState(() {
      _busy = false;
      _error = wasteFailureText(l, failure);
    });
  }

  Future<void> _move(WasteOrigin origin) async {
    final today = widget.today;
    final held = widget.pickup.day;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(held.year, held.month, held.day),
      // Nothing is collected in the days that are over.
      firstDate: DateTime(today.year, today.month, today.day),
      lastDate: DateTime(today.year + 2, today.month, today.day),
    );
    if (picked == null || !mounted) return;
    final to = DateTime.utc(picked.year, picked.month, picked.day);
    // The day it stands on, or the day of its rhythm: nothing to move.
    if (to == held || to == origin.originalDay) {
      if (to == origin.originalDay && origin.moved) {
        await _run(
          PickupStep.reset,
          origin,
          () => widget.actions.reset(origin.scheduleId!, origin.originalDay!),
        );
      }
      return;
    }
    await _run(PickupStep.moved, origin, () => widget.actions.move(origin, to));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final pickup = widget.pickup;
    Widget step(IconData icon, String label, VoidCallback onTap) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(label),
      enabled: !_busy,
      onTap: onTap,
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(pickup.name, style: theme.textTheme.titleLarge),
          Text(_dayText(l, pickup.day), style: TextStyle(color: muted)),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                error,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          for (final origin in pickup.origins) ...[
            const SizedBox(height: 16),
            switch (origin.kind) {
              WasteOriginKind.schedule => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.wasteOriginSchedule,
                    style: theme.textTheme.titleSmall,
                  ),
                  step(Icons.event_outlined, l.wasteMove, () => _move(origin)),
                  step(
                    Icons.event_busy_outlined,
                    l.wasteSkip,
                    () => _run(
                      PickupStep.skipped,
                      origin,
                      () => widget.actions.skip(origin),
                    ),
                  ),
                  if (origin.moved)
                    step(
                      Icons.undo,
                      l.wasteResetTo(_dayText(l, origin.originalDay!)),
                      () => _run(
                        PickupStep.reset,
                        origin,
                        () => widget.actions.reset(
                          origin.scheduleId!,
                          origin.originalDay!,
                        ),
                      ),
                    ),
                ],
              ),
              WasteOriginKind.oneOff => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.wasteOriginOneOff, style: theme.textTheme.titleSmall),
                  step(
                    Icons.edit_outlined,
                    l.wasteChange,
                    () => Navigator.of(
                      context,
                    ).pop<PickupDone>((step: PickupStep.edit, origin: origin)),
                  ),
                  step(
                    Icons.delete_outline,
                    l.delete,
                    () => _run(
                      PickupStep.deleted,
                      origin,
                      () => widget.actions.deletePickup(origin.pickupId!),
                    ),
                  ),
                ],
              ),
              WasteOriginKind.import => Text(switch (origin.sourceName) {
                final name? => l.wasteOriginImportNamed(name),
                null => l.wasteOriginImport,
              }, style: TextStyle(color: muted)),
            },
          ],
        ],
      ),
    );
  }
}

/// A kind of waste a collection can be entered for.
typedef WasteType = ({int id, String name});

/// A collection for one day: a new one for a kind of waste, or the one
/// named [editing], whose day and note are read from the server first.
/// Closes with `true` once the server took it.
class OneOffPickupSheet extends StatefulWidget {
  const OneOffPickupSheet({
    super.key,
    required this.types,
    required this.today,
    required this.actions,
    this.editing,
    this.editingName,
  });

  /// The kinds to choose from; at least one for a new collection.
  final List<WasteType> types;
  final DateTime today;
  final WasteActions actions;

  /// The id of the collection that is changed; `null` for a new one.
  final int? editing;

  /// What the kind of that collection is called.
  final String? editingName;

  @override
  State<OneOffPickupSheet> createState() => _OneOffPickupSheetState();
}

class _OneOffPickupSheetState extends State<OneOffPickupSheet> {
  final _note = TextEditingController();
  late int? _type = widget.types.isEmpty ? null : widget.types.first.id;
  late DateTime _day = widget.today;

  /// What the sheet opened with, once it is read; `null` for a new one.
  PickupDraft? _before;
  late bool _loading = widget.editing != null;
  bool _busy = false;
  String? _error;

  // Names one try to enter a collection: the same one sent again after an
  // answer got lost is entered once.
  String _key = const Uuid().v4();
  String? _sent;

  @override
  void initState() {
    super.initState();
    if (widget.editing case final id?) _load(id);
  }

  Future<void> _load(int id) async {
    final loaded = await widget.actions.loadPickup(id);
    if (!mounted) return;
    final pickup = loaded.pickup;
    setState(() {
      _loading = false;
      if (pickup == null) {
        _error = wasteFailureText(
          context.l10n,
          loaded.failure ?? WasteFailure.refused,
        );
      } else {
        _before = pickup;
        _type = pickup.typeId;
        _day = pickup.day;
        _note.text = pickup.note;
      }
    });
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final today = widget.today;
    final first = _day.isBefore(today) ? _day : today;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(_day.year, _day.month, _day.day),
      firstDate: DateTime(first.year, first.month, first.day),
      lastDate: DateTime(today.year + 2, today.month, today.day),
    );
    if (picked == null || !mounted) return;
    setState(() => _day = DateTime.utc(picked.year, picked.month, picked.day));
  }

  Future<void> _save() async {
    final type = _type;
    if (_busy || type == null) return;
    final l = context.l10n;
    final draft = PickupDraft(typeId: type, day: _day, note: _note.text);
    if (draft.noteTooLong) {
      setState(() => _error = l.inventoryFaultTooLong);
      return;
    }
    final content = '$type ${_day.toIso8601String()} ${_note.text.trim()}';
    if (_sent != null && _sent != content) _key = const Uuid().v4();
    _sent = content;
    setState(() {
      _busy = true;
      _error = null;
    });
    final before = _before;
    final id = widget.editing;
    final failure = id != null && before != null
        ? await widget.actions.updatePickup(id, before, draft)
        : await widget.actions.addPickup(draft, _key);
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _error = wasteFailureText(l, failure);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final editing = widget.editing != null;
    // A collection that could not be read has nothing to save.
    final ready = !_loading && (!editing || _before != null);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            editing ? l.wasteOneOffEdit : l.wastePickupAdd,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (ready) ...[
            // The kind of a collection stays what it is.
            if (editing)
              Text(widget.editingName ?? '', style: theme.textTheme.titleMedium)
            else
              DropdownButtonFormField<int>(
                initialValue: _type,
                decoration: InputDecoration(labelText: l.wasteOneOffType),
                items: [
                  for (final type in widget.types)
                    DropdownMenuItem(value: type.id, child: Text(type.name)),
                ],
                onChanged: _busy
                    ? null
                    : (type) => setState(() => _type = type),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(l.wasteOneOffDay),
              subtitle: Text(_dayText(l, _day)),
              onTap: _busy ? null : _pickDay,
            ),
            TextField(
              controller: _note,
              enabled: !_busy,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [
                // One more than the server takes, so that too much is said
                // instead of swallowed.
                LengthLimitingTextInputFormatter(wastePickupNoteMax + 1),
              ],
              decoration: InputDecoration(labelText: l.wasteOneOffNote),
            ),
          ],
          if (_error case final error?) ...[
            const SizedBox(height: 12),
            Text(error, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                child: Text(l.cancel),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _busy || !ready ? null : _save,
                child: _busy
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
    );
  }
}
