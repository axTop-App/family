import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/failure_to_top.dart';
import '../../core/areas/day_keys.dart' show parseDayKey;
import '../../core/health/health_failure.dart';
import '../../core/health/prevention.dart';
import '../../core/health/prevention_types.dart';
import '../../core/look/clock.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../l10n/app_localizations.dart';
import 'health_providers.dart';
import 'prevention_pane.dart';

/// Files a vaccination or check-up, or changes or deletes one, as the web
/// app's dialog does. Answers a [PreventionOutcome] when something changed.
class PreventionFormScreen extends ConsumerStatefulWidget {
  const PreventionFormScreen({super.key, required this.args, this.today});

  final PreventionFormArgs args;

  /// The day a new entry starts at; today by default.
  final DateTime? today;

  @override
  ConsumerState<PreventionFormScreen> createState() =>
      _PreventionFormScreenState();
}

class _PreventionFormScreenState extends ConsumerState<PreventionFormScreen> {
  PreventionRecord? get _record => widget.args.record;

  late var _types = widget.args.types;
  late int? _typeId = _types.any((t) => t.id == _record?.typeId)
      ? _record?.typeId
      : null;
  late final _name = TextEditingController(text: _record?.name ?? '');
  late DateTime _givenOn =
      parseDayKey(_record?.givenOn) ?? _day(widget.today ?? DateTime.now());
  late final _dose = TextEditingController(
    text: _record?.doseNumber?.toString() ?? '',
  );
  late final _provider = TextEditingController(text: _record?.provider ?? '');
  late final _batch = TextEditingController(text: _record?.batch ?? '');
  late final _note = TextEditingController(text: _record?.note ?? '');
  late final _start = intervalInput(_record?.intervalMonths);
  late final _interval = TextEditingController(
    text: _start?.value.toString() ?? '',
  );
  late bool _years = _start?.years ?? false;
  late DateTime? _nextDue = parseDayKey(_record?.nextDueOn);
  late final _offset = TextEditingController(
    text: _record?.reminderOffsetDays?.toString() ?? '',
  );
  late String? _visibility = _record?.visibility;

  var _tried = false;
  var _busy = false;
  HealthFailure? _failure;

  static DateTime _day(DateTime time) =>
      DateTime(time.year, time.month, time.day);

  @override
  void dispose() {
    for (final controller in [
      _name,
      _dose,
      _provider,
      _batch,
      _note,
      _interval,
      _offset,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// A whole number in [text], `null` when it is empty, and `-1` when it is
  /// none.
  static int? _whole(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    return int.tryParse(trimmed) ?? -1;
  }

  String? _nameFault(AppLocalizations l) =>
      _typeId == null && _name.text.trim().isEmpty
      ? l.preventionRecRequired
      : null;

  String? _doseFault(AppLocalizations l) {
    final dose = _whole(_dose.text);
    return dose != null && dose < 1 ? l.preventionRecDoseInvalid : null;
  }

  int? get _months {
    final value = _whole(_interval.text);
    if (value == null) return null;
    return value < 0 ? -1 : (_years ? value * 12 : value);
  }

  String? _intervalFault(AppLocalizations l) {
    final months = _months;
    return months != null && (months < 1 || months > maxIntervalMonths)
        ? l.preventionIntervalInvalid
        : null;
  }

  String? _offsetFault(AppLocalizations l) {
    final days = _whole(_offset.text);
    return days != null && (days < 0 || days > preventionOffsetMax)
        ? l.preventionRecOffsetInvalid
        : null;
  }

  /// Puts the keyboard away, so that it does not come back over the form
  /// when a picker closes.
  void _dropKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  Future<DateTime?> _pick(DateTime? initial) {
    _dropKeyboard();
    return showDatePicker(
      context: context,
      initialDate: initial ?? _givenOn,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
    );
  }

  Future<void> _save() async {
    final l = context.l10n;
    setState(() => _tried = true);
    if (_nameFault(l) != null ||
        _doseFault(l) != null ||
        _intervalFault(l) != null ||
        _offsetFault(l) != null) {
      return;
    }
    final next = _nextDue;
    final draft = PreventionDraft(
      typeId: _typeId,
      name: _name.text,
      givenOn: dayKey(_givenOn),
      doseNumber: _whole(_dose.text),
      provider: _provider.text,
      batch: _batch.text,
      note: _note.text,
      intervalMonths: _months,
      nextDueOn: next == null ? null : dayKey(next),
      reminderOffsetDays: _whole(_offset.text),
      visibility: _visibility,
    );
    await _run(
      (client) =>
          client.save(draft, id: _record?.id, forUser: widget.args.forUser),
      PreventionOutcome.saved,
    );
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final record = _record;
    if (record == null) return;
    final sure = await confirmAction(
      context,
      title: l.preventionRecDeleteTitle,
      detail:
          '${record.label({for (final t in _types) t.id: t})}, '
          '${numericDate(parseDayKey(record.givenOn) ?? _givenOn)}',
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _run((client) => client.delete(record.id), PreventionOutcome.deleted);
  }

  Future<void> _run(
    Future<void> Function(PreventionClient client) change,
    PreventionOutcome outcome,
  ) async {
    final client = ref.read(preventionClientProvider);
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
      return;
    } on PreventionException catch (e) {
      if (!mounted) return;
      switch (e.failure) {
        case HealthFailure.gone:
          context.pop(PreventionOutcome.gone);
          return;
        case HealthFailure.typeGone:
          await _typeGone(client);
        default:
          break;
      }
      if (mounted) setState(() => _failure = e.failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The kind chosen was deleted meanwhile: the form goes on with a free
  /// name, that of the kind, and with the kinds there are now.
  Future<void> _typeGone(PreventionClient client) async {
    final gone = _types.where((t) => t.id == _typeId).firstOrNull;
    try {
      _types = await client.readTypes();
    } on PreventionException {
      _types = [
        for (final type in _types)
          if (type.id != _typeId) type,
      ];
    }
    if (!mounted) return;
    setState(() {
      _typeId = null;
      if (_name.text.trim().isEmpty) _name.text = gone?.name ?? '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final failure = _failure;
    final editing = _record != null;
    final next = _nextDue;
    final more =
        _record?.intervalMonths != null ||
        _record?.nextDueOn != null ||
        _record?.reminderOffsetDays != null;
    return UnsavedGuard(
      held: () => [
        _name.text,
        _dose.text,
        _provider.text,
        _batch.text,
        _note.text,
        _interval.text,
        _offset.text,
        _typeId,
        _givenOn,
        _years,
        _nextDue,
        _visibility,
      ],
      fields: [_name, _dose, _provider, _batch, _note, _interval, _offset],
      busy: _busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(editing ? l.preventionRecEdit : l.preventionRecAdd),
          actions: [
            if (editing)
              IconButton(
                key: const ValueKey('prevention delete'),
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
                        key: const ValueKey('prevention failure'),
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int?>(
                  key: ValueKey('prevention type $_typeId ${_types.length}'),
                  initialValue: _typeId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: l.preventionRecFieldType,
                  ),
                  items: [
                    DropdownMenuItem(child: Text(l.preventionRecNoType)),
                    for (final type in _types)
                      DropdownMenuItem(value: type.id, child: Text(type.name)),
                  ],
                  onChanged: (id) => setState(() => _typeId = id),
                ),
                if (_typeId == null) ...[
                  const SizedBox(height: 16),
                  TextField(
                    key: const ValueKey('prevention name'),
                    controller: _name,
                    textCapitalization: TextCapitalization.sentences,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(preventionNameMax),
                    ],
                    decoration: InputDecoration(
                      labelText: '${l.preventionRecFieldName} *',
                      errorText: _tried ? _nameFault(l) : null,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ],
                ..._detailFields(editing: editing),
                ..._moreTile(more: more, muted: muted, next: next),
                const SizedBox(height: 24),
                FilledButton(
                  key: const ValueKey('prevention save'),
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

  /// Day, doctor, place and result.
  List<Widget> _detailFields({required bool editing}) {
    final l = context.l10n;
    return [
      const SizedBox(height: 16),
      _DateField(
        key: const ValueKey('prevention given on'),
        label: l.preventionRecFieldGivenOn,
        day: _givenOn,
        onTap: () async {
          final day = await _pick(_givenOn);
          if (day != null && mounted) setState(() => _givenOn = day);
        },
      ),
      const SizedBox(height: 16),
      TextField(
        key: const ValueKey('prevention dose'),
        controller: _dose,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: l.preventionRecFieldDose,
          errorText: _tried ? _doseFault(l) : null,
        ),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 16),
      TextField(
        key: const ValueKey('prevention provider'),
        controller: _provider,
        textCapitalization: TextCapitalization.sentences,
        inputFormatters: [LengthLimitingTextInputFormatter(preventionShortMax)],
        decoration: InputDecoration(labelText: l.preventionRecFieldProvider),
      ),
      const SizedBox(height: 16),
      TextField(
        key: const ValueKey('prevention batch'),
        controller: _batch,
        inputFormatters: [LengthLimitingTextInputFormatter(preventionShortMax)],
        decoration: InputDecoration(labelText: l.preventionRecFieldBatch),
      ),
      const SizedBox(height: 16),
      TextField(
        key: const ValueKey('prevention note'),
        controller: _note,
        minLines: 2,
        maxLines: 5,
        textCapitalization: TextCapitalization.sentences,
        inputFormatters: [LengthLimitingTextInputFormatter(preventionNoteMax)],
        decoration: InputDecoration(labelText: l.preventionRecFieldNote),
      ),
      const SizedBox(height: 16),
      DropdownButtonFormField<String?>(
        key: const ValueKey('prevention visibility'),
        initialValue: _visibility,
        isExpanded: true,
        decoration: InputDecoration(labelText: l.healthMedVisibility),
        items: [
          if (!editing) DropdownMenuItem(child: Text(l.healthVisibilityAuto)),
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
      const SizedBox(height: 8),
    ];
  }

  /// What an appointment may carry besides.
  List<Widget> _moreTile({
    required bool more,
    required TextStyle? muted,
    required DateTime? next,
  }) {
    final l = context.l10n;
    return [
      ExpansionTile(
        key: const ValueKey('prevention more'),
        title: Text(l.preventionRecMoreDetails),
        initiallyExpanded: more,
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('prevention interval'),
                  controller: _interval,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: l.preventionRecFieldInterval,
                    errorText: _tried ? _intervalFault(l) : null,
                    errorMaxLines: 2,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<bool>(
                  key: const ValueKey('prevention unit'),
                  initialValue: _years,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l.preventionUnit),
                  items: [
                    DropdownMenuItem(
                      value: false,
                      child: Text(l.preventionMonths),
                    ),
                    DropdownMenuItem(
                      value: true,
                      child: Text(l.preventionYears),
                    ),
                  ],
                  onChanged: (years) => setState(() => _years = years ?? false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(l.preventionRecIntervalHint, style: muted),
          const SizedBox(height: 16),
          _DateField(
            key: const ValueKey('prevention next due'),
            label: l.preventionRecFieldNextDue,
            day: next,
            onTap: () async {
              final day = await _pick(next);
              if (day != null && mounted) {
                setState(() => _nextDue = day);
              }
            },
            onClear: next == null
                ? null
                : () => setState(() => _nextDue = null),
            clearLabel: l.preventionRecClearNextDue,
          ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('prevention offset'),
            controller: _offset,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: l.preventionRecFieldOffset,
              hintText: '30',
              helperText: l.preventionRecOffsetHint,
              errorText: _tried ? _offsetFault(l) : null,
              errorMaxLines: 2,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    ];
  }
}

/// A day to tap on, with the date picker behind it.
class _DateField extends StatelessWidget {
  const _DateField({
    super.key,
    required this.label,
    required this.day,
    required this.onTap,
    this.onClear,
    this.clearLabel,
  });

  final String label;
  final DateTime? day;
  final VoidCallback onTap;
  final VoidCallback? onClear;
  final String? clearLabel;

  @override
  Widget build(BuildContext context) {
    final shown = day;
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        isEmpty: shown == null,
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: onClear == null
              ? const Icon(Icons.event_outlined)
              : IconButton(
                  tooltip: clearLabel,
                  onPressed: onClear,
                  icon: const Icon(Icons.close),
                ),
        ),
        child: Text(shown == null ? '' : numericDate(shown)),
      ),
    );
  }
}
