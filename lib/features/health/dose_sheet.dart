import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/health/health.dart';
import '../../core/health/health_failure.dart';
import '../../core/health/medication_draft.dart';
import '../../core/widgets/common.dart';
import 'health_providers.dart';

/// Lets the person choose a day and a time, neither later than [now] nor
/// earlier than [first]; `null` where they gave up.
Future<DateTime?> pickPastTime(
  BuildContext context, {
  required DateTime at,
  required DateTime now,
  required DateTime first,
}) async {
  final day = await showDatePicker(
    context: context,
    initialDate: DateTime(at.year, at.month, at.day),
    firstDate: DateTime(first.year, first.month, first.day),
    lastDate: DateTime(now.year, now.month, now.day),
  );
  if (day == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: at.hour, minute: at.minute),
  );
  if (time == null) return null;
  final picked = DateTime.utc(
    day.year,
    day.month,
    day.day,
    time.hour,
    time.minute,
  );
  // Nothing is taken in the time to come.
  return picked.isAfter(now) ? now : picked;
}

/// What was filed of one dose, to set right: taken at a time, skipped, or
/// open again. An entry outside the plan can only be taken, or deleted.
class DoseSheet extends StatefulWidget {
  const DoseSheet({
    super.key,
    required this.medication,
    required this.log,
    required this.now,
    required this.save,
  });

  final Medication medication;
  final DoseLog log;

  /// What the clock of the household shows.
  final DateTime now;

  /// Files [status] (`taken` at [takenAt], `skipped` or `pending`); `null`
  /// when it went through. An entry outside the plan is removed by
  /// `pending`.
  final Future<HealthFailure?> Function(String status, DateTime? takenAt) save;

  @override
  State<DoseSheet> createState() => _DoseSheetState();
}

class _DoseSheetState extends State<DoseSheet> {
  late String _status = widget.log.status;
  late DateTime _at = _start();
  bool _busy = false;
  String? _error;

  bool get _planned => widget.log.scheduleId != null;

  DateTime _start() {
    final at = widget.log.takenAt ?? widget.log.scheduledAt ?? widget.now;
    return at.isAfter(widget.now) ? widget.now : at;
  }

  Future<void> _pickWhen() async {
    final earliest = widget.now.subtract(const Duration(days: 365));
    final picked = await pickPastTime(
      context,
      at: _at,
      now: widget.now,
      first: _at.isBefore(earliest) ? _at : earliest,
    );
    if (picked != null && mounted) setState(() => _at = picked);
  }

  Future<void> _run(String status) async {
    if (_busy) return;
    final l = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    final failure = await widget.save(status, status == 'taken' ? _at : null);
    if (!mounted) return;
    if (failure == null) {
      // What became of the entry: changed, or gone.
      Navigator.of(context).pop(!_planned && status != 'taken' ? 'gone' : 'ok');
      return;
    }
    setState(() {
      _busy = false;
      _error = healthFailureText(l, failure);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    // An entry outside the plan is a dose that was taken.
    final status = _planned ? _status : 'taken';
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: AbsorbPointer(
        absorbing: _busy,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.healthLogEditTitle, style: theme.textTheme.titleMedium),
            Text(widget.medication.name, style: TextStyle(color: muted)),
            const SizedBox(height: 12),
            if (_planned)
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'taken', label: Text(l.healthTake)),
                  ButtonSegment(
                    value: 'skipped',
                    label: Text(l.healthLogStatusSkipped),
                  ),
                  ButtonSegment(
                    value: 'pending',
                    label: Text(l.healthLogStatusPending),
                  ),
                ],
                selected: {status},
                showSelectedIcon: false,
                onSelectionChanged: (chosen) =>
                    setState(() => _status = chosen.first),
              ),
            // A time belongs to a dose that was taken, to no other.
            if (status == 'taken')
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule),
                title: Text(l.healthLogWhen),
                subtitle: Text(vitalWhenText(l, _at, widget.now)),
                onTap: _pickWhen,
              ),
            Text(
              _planned ? l.healthLogPlannedHint : l.healthLogAdhocHint,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  error,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (!_planned)
                  TextButton(
                    onPressed: () => _run('pending'),
                    child: Text(
                      l.delete,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l.cancel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => _run(status),
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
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

/// A dose that was taken earlier and not filed: of which medication, when,
/// and how much.
class AddDoseSheet extends StatefulWidget {
  const AddDoseSheet({
    super.key,
    required this.medications,
    required this.now,
    required this.save,
  });

  /// Those the account may file doses of; at least one.
  final List<Medication> medications;
  final DateTime now;

  /// Files the dose; `key` names the try, the same for as long as what is
  /// filed stays the same.
  final Future<HealthFailure?> Function(
    Medication medication,
    DateTime takenAt,
    num? qty,
    String key,
  )
  save;

  @override
  State<AddDoseSheet> createState() => _AddDoseSheetState();
}

class _AddDoseSheetState extends State<AddDoseSheet> {
  late Medication _medication = widget.medications.first;
  late DateTime _at = widget.now;
  late final _qty = TextEditingController(
    text: amountText(usualDoseOf(_medication)),
  );
  bool _busy = false;
  String? _error;

  // Names one try to file the dose: the same dose sent again after an
  // answer got lost is filed once.
  String _key = const Uuid().v4();
  String? _sent;

  @override
  void dispose() {
    _qty.dispose();
    super.dispose();
  }

  Future<void> _pickWhen() async {
    final picked = await pickPastTime(
      context,
      at: _at,
      now: widget.now,
      // What the device holds of doses does not reach further back.
      first: widget.now.subtract(const Duration(days: healthDoseDays - 1)),
    );
    if (picked != null && mounted) setState(() => _at = picked);
  }

  Future<void> _save() async {
    if (_busy) return;
    final l = context.l10n;
    final typed = _qty.text.trim();
    final qty = typed.isEmpty ? null : parseAmount(typed);
    if (typed.isNotEmpty && (qty == null || qty < 0)) {
      setState(
        () =>
            _error = qty == null ? l.healthFaultNumber : l.healthFaultNegative,
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final content = '${_medication.id} ${wallTimeText(_at)} $qty';
    if (_sent != null && _sent != content) _key = const Uuid().v4();
    _sent = content;
    final failure = await widget.save(_medication, _at, qty, _key);
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _error = healthFailureText(l, failure);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: AbsorbPointer(
        absorbing: _busy,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.healthLogAdd, style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _medication.id,
              decoration: InputDecoration(labelText: l.healthLogAddMedication),
              items: [
                for (final medication in widget.medications)
                  DropdownMenuItem(
                    value: medication.id,
                    child: Text(medication.name),
                  ),
              ],
              onChanged: (id) => setState(() {
                _medication = widget.medications.firstWhere((m) => m.id == id);
                _qty.text = amountText(usualDoseOf(_medication));
              }),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule),
              title: Text(l.healthLogWhen),
              subtitle: Text(vitalWhenText(l, _at, widget.now)),
              onTap: _pickWhen,
            ),
            TextField(
              controller: _qty,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: l.healthScheduleDose,
                helperText: l.healthMedPrnDoseHint,
                errorText: _error,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l.cancel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _save,
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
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
