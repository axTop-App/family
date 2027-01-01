import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/widgets/failure_to_top.dart';
import '../../core/areas/day_keys.dart' show parseDayKey;
import '../../core/health/health_failure.dart';
import '../../core/health/labs.dart';
import '../../core/look/clock.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../l10n/app_localizations.dart';
import 'health_providers.dart';
import 'lab_pane.dart';

/// The longest note the web app's form takes.
const _noteMax = 5000;

/// Files a lab report with its values, or changes or deletes one. Answers
/// a [LabOutcome] when something changed.
class LabFormScreen extends ConsumerStatefulWidget {
  const LabFormScreen({super.key, required this.args});

  final LabFormArgs args;

  @override
  ConsumerState<LabFormScreen> createState() => _LabFormState();
}

String _plain(num? value) => switch (value) {
  null => '',
  final num v when v == v.roundToDouble() => '${v.round()}',
  final num v => '$v'.replaceAll('.', ','),
};

/// A number in [text]: `null` when empty, [double.nan] when it is none.
num? _number(String text) {
  final trimmed = text.trim().replaceAll(',', '.');
  if (trimmed.isEmpty) return null;
  final value = double.tryParse(trimmed);
  if (value == null || !value.isFinite) return double.nan;
  return value == value.roundToDouble() ? value.round() : value;
}

class _LabFormState extends ConsumerState<LabFormScreen> {
  /// The report as the server holds it, kept up to date while saving.
  late LabReport? _before = widget.args.report;

  late DateTime _day =
      parseDayKey(widget.args.report?.reportDate ?? '') ?? widget.args.today;
  late final _labName = TextEditingController(
    text: widget.args.report?.labName ?? '',
  );
  late final _note = TextEditingController(
    text: widget.args.report?.note ?? '',
  );
  late String? _visibility = widget.args.report?.visibility;
  late List<LabResultDraft> _results = [
    for (final result in widget.args.report?.results ?? const <LabResult>[])
      LabResultDraft.of(result),
  ];

  /// Names this form to the server, see [LabClient.create].
  final _key = const Uuid().v4();

  var _busy = false;
  HealthFailure? _failure;

  @override
  void dispose() {
    _labName.dispose();
    _note.dispose();
    super.dispose();
  }

  void _dropKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  Future<void> _pickDay() async {
    _dropKeyboard();
    final day = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(1900),
      lastDate: DateTime(widget.args.today.year + 1, 12, 31),
    );
    if (day != null && mounted) setState(() => _day = day);
  }

  /// Opens the sheet for the value at [index], or for a new one.
  Future<void> _editResult([int? index]) async {
    _dropKeyboard();
    final current = index == null ? null : _results[index];
    final stored = current?.id == null
        ? null
        : _before?.results.where((r) => r.id == current!.id).firstOrNull;
    final draft = await showModalBottomSheet<LabResultDraft>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _ResultSheet(
        draft: current,
        valueNeeded: current == null || stored?.value != null,
      ),
    );
    if (draft == null || !mounted) return;
    setState(() {
      _results = [..._results];
      if (index == null) {
        _results.add(draft);
      } else {
        _results[index] = draft;
      }
    });
  }

  LabReportDraft get _draft => LabReportDraft(
    reportDate: dayKey(_day),
    labName: _labName.text,
    note: _note.text,
    visibility: _visibility,
    results: _results,
  );

  Future<void> _save() async {
    final before = _before;
    await _run((client) async {
      if (before == null) {
        await client.create(_draft, forUser: widget.args.forUser, key: _key);
        return;
      }
      await client.change(
        before,
        _draft,
        key: _key,
        filed: widget.args.onFiled,
        removed: (id) => _before = _before?.withResults([
          for (final result in _before!.results)
            if (result.id != id) result,
        ]),
        created: (index, row) {
          _before = _before?.withResults([..._before!.results, row]);
          _results = [..._results]..[index] = _results[index].withId(row.id);
        },
        changed: (row) => _before = _before?.withResults([
          for (final result in _before!.results)
            result.id == row.id ? row : result,
        ]),
      );
    }, LabOutcome.saved);
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final report = _before;
    if (report == null) return;
    final sure = await confirmAction(
      context,
      title: l.healthLabDeleteConfirm,
      detail: l.healthLabDeleteConfirmDetail,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _run((client) => client.delete(report.id), LabOutcome.deleted);
  }

  Future<void> _run(
    Future<void> Function(LabClient client) change,
    LabOutcome outcome,
  ) async {
    final client = ref.read(labClientProvider);
    if (client == null) {
      setState(() => _failure = HealthFailure.signedOut);
      return;
    }
    _dropKeyboard();
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await change(client);
      if (mounted) context.pop(outcome);
    } on LabException catch (e) {
      if (!mounted) return;
      if (e.failure == HealthFailure.gone) {
        context.pop(LabOutcome.gone);
        return;
      }
      setState(() => _failure = e.failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final failure = _failure;
    final editing = widget.args.report != null;
    return UnsavedGuard(
      held: () => [
        _labName.text,
        _note.text,
        _day,
        _visibility,
        for (final result in _results) ...result.held,
      ],
      fields: [_labName, _note],
      busy: _busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(editing ? l.healthLabEdit : l.healthLabAdd),
          actions: [
            if (editing)
              IconButton(
                key: const ValueKey('lab delete'),
                tooltip: l.delete,
                onPressed: _busy ? null : _delete,
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
        body: AbsorbPointer(
          absorbing: _busy,
          child: FailureToTop(
            failure: failure,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                if (failure != null)
                  Card(
                    color: scheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        healthFailureText(l, failure),
                        key: const ValueKey('lab failure'),
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                InkWell(
                  key: const ValueKey('lab date'),
                  onTap: _pickDay,
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: l.healthLabFieldReportDate,
                      suffixIcon: const Icon(Icons.event_outlined),
                    ),
                    child: Text(numericDate(_day)),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('lab name'),
                  controller: _labName,
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(labNameMax),
                  ],
                  decoration: InputDecoration(
                    labelText: l.healthLabFieldLabName,
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String?>(
                  key: const ValueKey('lab visibility'),
                  initialValue: _visibility,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l.healthMedVisibility),
                  items: [
                    if (!editing)
                      DropdownMenuItem(child: Text(l.healthVisibilityAuto)),
                    DropdownMenuItem(
                      value: 'private',
                      child: Text(l.healthVisibilityPrivate),
                    ),
                    DropdownMenuItem(
                      value: 'family',
                      child: Text(l.healthVisibilityFamily),
                    ),
                  ],
                  onChanged: (value) => setState(() => _visibility = value),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('lab note'),
                  controller: _note,
                  minLines: 2,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: [LengthLimitingTextInputFormatter(_noteMax)],
                  decoration: InputDecoration(labelText: l.healthLabFieldNote),
                ),
                const SizedBox(height: 24),
                Text(
                  l.healthLabResultsTitle,
                  style: theme.textTheme.titleMedium,
                ),
                if (_results.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      l.healthLabResultsNone,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
                for (final (index, result) in _results.indexed)
                  ListTile(
                    key: ValueKey('lab draft $index'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(result.analyte),
                    subtitle: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          labValueText(
                            l,
                            result.value,
                            result.unit.trim().isEmpty
                                ? null
                                : result.unit.trim(),
                          ),
                        ),
                        LabFlag(
                          flag: labFlag(
                            result.value,
                            result.refLow,
                            result.refHigh,
                          ),
                        ),
                      ],
                    ),
                    trailing: IconButton(
                      key: ValueKey('lab draft remove $index'),
                      tooltip: l.healthLabResultRemove(result.analyte),
                      onPressed: () => setState(
                        () => _results = [..._results]..removeAt(index),
                      ),
                      icon: const Icon(Icons.delete_outline),
                    ),
                    onTap: () => _editResult(index),
                  ),
                if (_results.length < labResultsMax)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const ValueKey('lab result add'),
                      onPressed: () => _editResult(),
                      icon: const Icon(Icons.add),
                      label: Text(l.healthLabResultAdd),
                    ),
                  ),
                const SizedBox(height: 16),
                Text(
                  l.healthDisclaimer,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  key: const ValueKey('lab save'),
                  onPressed: _busy ? null : _save,
                  child: Text(editing ? l.save : l.add),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One value: analyte, value, unit and the reference, with the flag the
/// server will derive.
class _ResultSheet extends StatefulWidget {
  const _ResultSheet({this.draft, required this.valueNeeded});

  final LabResultDraft? draft;

  /// A new value needs one, and one saved cannot be cleared.
  final bool valueNeeded;

  @override
  State<_ResultSheet> createState() => _ResultSheetState();
}

class _ResultSheetState extends State<_ResultSheet> {
  late final _analyte = TextEditingController(
    text: widget.draft?.analyte ?? '',
  );
  late final _value = TextEditingController(text: _plain(widget.draft?.value));
  late final _unit = TextEditingController(text: widget.draft?.unit ?? '');
  late final _low = TextEditingController(text: _plain(widget.draft?.refLow));
  late final _high = TextEditingController(text: _plain(widget.draft?.refHigh));
  var _tried = false;

  @override
  void dispose() {
    for (final controller in [_analyte, _value, _unit, _low, _high]) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _analyteFault(AppLocalizations l) =>
      _analyte.text.trim().isEmpty ? l.healthLabResultAnalyteRequired : null;

  String? _valueFault(AppLocalizations l) {
    final value = _number(_value.text);
    if (value == null) {
      return widget.valueNeeded ? l.healthLabResultValueRequired : null;
    }
    return value.isNaN ? l.healthLabResultValueRequired : null;
  }

  String? _refFault(AppLocalizations l, TextEditingController field) =>
      _number(field.text)?.isNaN ?? false ? l.healthLabNumberInvalid : null;

  void _done() {
    final l = context.l10n;
    setState(() => _tried = true);
    if (_analyteFault(l) != null ||
        _valueFault(l) != null ||
        _refFault(l, _low) != null ||
        _refFault(l, _high) != null) {
      return;
    }
    Navigator.of(context).pop(
      LabResultDraft(
        id: widget.draft?.id,
        analyte: _analyte.text.trim(),
        value: _number(_value.text),
        unit: _unit.text.trim(),
        refLow: _number(_low.text),
        refHigh: _number(_high.text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final value = _number(_value.text);
    final low = _number(_low.text);
    final high = _number(_high.text);
    final flag = [value, low, high].any((n) => n?.isNaN ?? false)
        ? null
        : labFlag(value, low, high);
    final number = [FilteringTextInputFormatter.allow(RegExp('[-0-9.,]'))];
    const keyboard = TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    );
    InputDecoration field(String label, String? fault) =>
        InputDecoration(labelText: label, errorText: _tried ? fault : null);
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('lab analyte'),
              controller: _analyte,
              autofocus: widget.draft == null,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [
                LengthLimitingTextInputFormatter(labAnalyteMax),
              ],
              decoration: field(l.healthLabResultAnalyte, _analyteFault(l)),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('lab value'),
                    controller: _value,
                    keyboardType: keyboard,
                    inputFormatters: number,
                    decoration: field(l.healthLabResultValue, _valueFault(l)),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const ValueKey('lab unit'),
                    controller: _unit,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(labUnitMax),
                    ],
                    decoration: field(l.healthLabResultUnit, null),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('lab ref low'),
                    controller: _low,
                    keyboardType: keyboard,
                    inputFormatters: number,
                    decoration: field(
                      l.healthLabResultRefLow,
                      _refFault(l, _low),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const ValueKey('lab ref high'),
                    controller: _high,
                    keyboardType: keyboard,
                    inputFormatters: number,
                    decoration: field(
                      l.healthLabResultRefHigh,
                      _refFault(l, _high),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            if (flag != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  key: const ValueKey('lab flag preview'),
                  children: [
                    Text(l.healthLabResultFlagPreview),
                    const SizedBox(width: 8),
                    LabFlag(flag: flag),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const ValueKey('lab result done'),
              onPressed: _done,
              icon: Icon(widget.draft == null ? Icons.add : Icons.check),
              label: Text(
                widget.draft == null
                    ? l.healthLabResultAdd
                    : l.healthLabResultUpdate,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
