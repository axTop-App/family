import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/inventory/inventory.dart';
import '../../core/inventory/inventory_failure.dart';
import '../../core/widgets/common.dart';
import 'inventory_providers.dart';

/// Asks when something was done to a thing and what belongs to it, and
/// files it: a date that was done, or an entry of the service log. Closes
/// with `true` once the server took it.
class ServiceLogSheet extends StatefulWidget {
  const ServiceLogSheet({
    super.key,
    required this.title,
    required this.today,
    required this.save,
    this.odometerUnit,
    this.withLabel = false,
    this.entry,
    this.onDelete,
  });

  final String title;
  final DateTime today;

  /// `km` or `mi` where things of the category have a reading, else `null`.
  final String? odometerUnit;

  /// Whether the sheet asks what was done. A date that was done names it
  /// itself.
  final bool withLabel;

  /// The entry that is changed; `null` for a new one.
  final HistoryLog? entry;

  /// Files what was entered; answers `null` when it went through. The key
  /// names the try of a new entry.
  final Future<InventoryFailure?> Function(CompletionDraft draft, String key)
  save;

  /// Deletes [entry]; `null` where there is nothing to delete.
  final Future<InventoryFailure?> Function()? onDelete;

  @override
  State<ServiceLogSheet> createState() => _ServiceLogSheetState();
}

class _ServiceLogSheetState extends State<ServiceLogSheet> {
  late final CompletionDraft? _before = switch (widget.entry) {
    final entry? => CompletionDraft.ofLog(entry, today: widget.today),
    null => null,
  };
  late final _label = TextEditingController(text: _before?.label);
  late final _odometer = TextEditingController(text: _before?.odometer);
  late final _vendor = TextEditingController(text: _before?.vendor);
  late final _note = TextEditingController(text: _before?.note);
  late DateTime _day = _before?.performedOn ?? widget.today;
  var _busy = false;
  String? _error;

  // Names the try. A second try of the same entry carries the same key, so
  // the server files it once; a changed entry is a new one.
  String _key = const Uuid().v4();
  String? _sent;

  // It is open whether the server took the entry. Until that is known it
  // stays as it was sent: a changed one would count as a second.
  var _open = false;

  // A reading the entry carries stays to be seen, also where things of the
  // category have none: changing the entry would take it away otherwise.
  String? get _unit =>
      widget.odometerUnit ?? (widget.entry?.odometer == null ? null : 'km');

  @override
  void dispose() {
    _label.dispose();
    _odometer.dispose();
    _vendor.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final today = widget.today;
    final first = _day.year < today.year - 30 ? _day.year : today.year - 30;
    final last = _day.year > today.year + 1 ? _day.year : today.year + 1;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(_day.year, _day.month, _day.day),
      firstDate: DateTime(first),
      lastDate: DateTime(last, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() => _day = DateTime.utc(picked.year, picked.month, picked.day));
  }

  Future<void> _save() async {
    if (_busy) return;
    final l = context.l10n;
    final draft = CompletionDraft(
      performedOn: _day,
      label: widget.withLabel ? _label.text : null,
      odometer: _unit == null ? '' : _odometer.text,
      vendor: _vendor.text,
      note: _note.text,
    );
    final fault = draft.fault;
    if (fault != null) {
      setState(
        () => _error = switch (fault) {
          CompletionFault.labelMissing => l.inventoryFaultDateLabel,
          CompletionFault.odometer => l.inventoryFaultOdometer,
          CompletionFault.labelTooLong ||
          CompletionFault.vendorTooLong ||
          CompletionFault.noteTooLong => l.inventoryFaultTooLong,
        },
      );
      return;
    }
    final print = '${draft.toBody()}';
    // Nothing was changed: there is nothing to send.
    if (_before != null && print == '${_before.toBody()}') {
      Navigator.of(context).pop();
      return;
    }
    if (_sent != null && _sent != print) _key = const Uuid().v4();
    _sent = print;
    await _run(() => widget.save(draft, _key));
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final delete = widget.onDelete;
    final entry = widget.entry;
    if (_busy || delete == null || entry == null) return;
    final sure = await confirmAction(
      context,
      title: l.inventoryLogDeleteTitle(entry.label),
      detail: l.inventoryLogDeleteBody,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _run(delete);
  }

  Future<void> _run(Future<InventoryFailure?> Function() send) async {
    final l = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    final failure = await send();
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      // A change that is sent twice does no harm: only a new entry waits.
      _open = failure == InventoryFailure.unanswered && widget.entry == null;
      _error = inventoryFailureText(l, failure);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final unit = _unit;
    final error = _error;
    final fixed = _busy || _open;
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
          Text(widget.title, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          if (widget.withLabel)
            TextField(
              controller: _label,
              enabled: !fixed,
              autofocus: widget.entry == null,
              maxLength: serviceLogLabelMax,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: l.inventoryDateLabel),
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: Text(l.inventoryDoneOn),
            subtitle: Text(inventoryDay(l, _day)),
            onTap: fixed ? null : _pickDay,
          ),
          if (unit != null) ...[
            TextField(
              controller: _odometer,
              enabled: !fixed,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: l.inventoryDoneOdometer(unit),
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _vendor,
            enabled: !fixed,
            maxLength: inventoryVendorMax,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: l.inventoryDoneVendor),
          ),
          TextField(
            controller: _note,
            enabled: !fixed,
            minLines: 1,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: l.inventoryDoneNote),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(error, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              if (widget.onDelete != null)
                TextButton(
                  onPressed: _busy ? null : _delete,
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                  child: Text(l.delete),
                ),
              const Spacer(),
              TextButton(
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                child: Text(l.cancel),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _busy ? null : _save,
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
