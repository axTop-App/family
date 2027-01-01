import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/failure_to_top.dart';
import '../../core/health/activities.dart';
import '../../core/health/health_failure.dart';
import '../../core/look/clock.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../l10n/app_localizations.dart';
import 'activity_pane.dart';
import 'health_providers.dart';

/// Files an activity, or changes or deletes one, as the web app's dialog
/// does. Answers an [ActivityFormResult] when something changed.
class ActivityFormScreen extends ConsumerStatefulWidget {
  const ActivityFormScreen({super.key, required this.args});

  final ActivityFormArgs args;

  @override
  ConsumerState<ActivityFormScreen> createState() => _ActivityFormState();
}

/// The choice "Eigene…" in the list of kinds.
const _custom = '';

/// The longest note the web app's form takes.
const _noteMax = 2000;

class _ActivityFormState extends ConsumerState<ActivityFormScreen> {
  Activity? get _activity => widget.args.activity;

  late String? _type = switch (_activity?.type) {
    null => null,
    final String type when activityTypes.contains(type) => type,
    _ => _custom,
  };
  late final _customType = TextEditingController(
    text: _type == _custom ? _activity?.type ?? '' : '',
  );
  late DateTime _at = _activity?.performedAt ?? widget.args.now;
  late final _duration = TextEditingController(
    text: _plain(_activity?.durationMin),
  );
  late final _distance = TextEditingController(
    text: _plain(_activity?.distanceKm),
  );
  late final _calories = TextEditingController(
    text: _plain(_activity?.calories),
  );
  late String _intensity = switch (_activity?.intensity) {
    null => '',
    final String value
        when const ['low', 'moderate', 'high'].contains(value.toLowerCase()) =>
      value.toLowerCase(),
    final String value => value,
  };
  late String? _visibility = _activity?.visibility;
  late final _note = TextEditingController(text: _activity?.note ?? '');

  var _tried = false;
  var _busy = false;
  HealthFailure? _failure;

  static String _plain(num? value) => switch (value) {
    null => '',
    final num v when v == v.roundToDouble() => '${v.round()}',
    final num v => '$v'.replaceAll('.', ','),
  };

  @override
  void dispose() {
    for (final controller in [
      _customType,
      _duration,
      _distance,
      _calories,
      _note,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// A number in [text], `null` when it is empty, and `-1` when it is none
  /// or below zero.
  static num? _number(String text, {required bool whole}) {
    final trimmed = text.trim().replaceAll(',', '.');
    if (trimmed.isEmpty) return null;
    final value = whole ? int.tryParse(trimmed) : double.tryParse(trimmed);
    return value == null || value < 0 || !value.isFinite ? -1 : value;
  }

  String? _typeFault(AppLocalizations l) =>
      _type == null ? l.preventionRecRequired : null;

  String? _customFault(AppLocalizations l) =>
      _type == _custom && _customType.text.trim().isEmpty
      ? l.preventionRecRequired
      : null;

  String? _wholeFault(AppLocalizations l, TextEditingController field) =>
      _number(field.text, whole: true) == -1 ? l.healthActWholeInvalid : null;

  String? _distanceFault(AppLocalizations l) =>
      _number(_distance.text, whole: false) == -1
      ? l.healthActNumberInvalid
      : null;

  void _dropKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  Future<void> _pickWhen() async {
    _dropKeyboard();
    final chosen = await pickDayAndTime(
      context,
      at: _at,
      firstDate: DateTime(1990),
      lastDate: DateTime(widget.args.now.year + 1, 12, 31),
    );
    if (chosen == null || !mounted) return;
    setState(() => _at = chosen);
  }

  Future<void> _save() async {
    final l = context.l10n;
    setState(() => _tried = true);
    final type = _type;
    if (type == null ||
        _customFault(l) != null ||
        _wholeFault(l, _duration) != null ||
        _wholeFault(l, _calories) != null ||
        _distanceFault(l) != null) {
      return;
    }
    final draft = ActivityDraft(
      type: type == _custom ? _customType.text : type,
      performedAt: _at,
      durationMin: _number(_duration.text, whole: true)?.toInt(),
      distanceKm: _number(_distance.text, whole: false)?.toDouble(),
      intensity: _intensity,
      calories: _number(_calories.text, whole: true)?.toInt(),
      note: _note.text,
      visibility: _visibility,
    );
    final id = _activity?.id;
    await _run(
      (client) => client.save(draft, id: id, forUser: widget.args.forUser),
      ActivityFormResult(ActivityOutcome.saved, day: id == null ? _at : null),
    );
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final activity = _activity;
    if (activity == null) return;
    final sure = await confirmAction(
      context,
      title: l.healthActDeleteTitle,
      detail:
          '${activityTypeLabel(l, activity.type)}, '
          '${activityWhen(l, activity, widget.args.now)}',
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _run(
      (client) => client.delete(activity.id),
      const ActivityFormResult(ActivityOutcome.deleted),
    );
  }

  Future<void> _run(
    Future<void> Function(ActivityClient client) change,
    ActivityFormResult result,
  ) async {
    final client = ref.read(activityClientProvider);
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
      if (mounted) context.pop(result);
    } on ActivityException catch (e) {
      if (!mounted) return;
      if (e.failure == HealthFailure.gone) {
        context.pop(const ActivityFormResult(ActivityOutcome.gone));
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
    final scheme = Theme.of(context).colorScheme;
    final failure = _failure;
    final editing = _activity != null;
    final intensities = [
      ('', l.healthActIntensityNone),
      ('low', l.healthActIntensityLow),
      ('moderate', l.healthActIntensityModerate),
      ('high', l.healthActIntensityHigh),
      if (!const ['', 'low', 'moderate', 'high'].contains(_intensity))
        (_intensity, _intensity),
    ];
    final number = [FilteringTextInputFormatter.digitsOnly];
    return UnsavedGuard(
      held: () => [
        _customType.text,
        _duration.text,
        _distance.text,
        _calories.text,
        _note.text,
        _type,
        _at,
        _intensity,
        _visibility,
      ],
      fields: [_customType, _duration, _distance, _calories, _note],
      busy: _busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(editing ? l.healthActEdit : l.healthActAdd),
          actions: [
            if (editing)
              IconButton(
                key: const ValueKey('activity delete'),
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
                        key: const ValueKey('activity failure'),
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  key: const ValueKey('activity type'),
                  initialValue: _type,
                  isExpanded: true,
                  hint: Text(l.healthActTypePlaceholder),
                  decoration: InputDecoration(
                    labelText: '${l.healthActFieldType} *',
                    errorText: _tried ? _typeFault(l) : null,
                  ),
                  items: [
                    for (final type in activityTypes)
                      DropdownMenuItem(
                        value: type,
                        child: Text(activityTypeLabel(l, type)),
                      ),
                    DropdownMenuItem(
                      value: _custom,
                      child: Text(l.healthActTypeCustom),
                    ),
                  ],
                  onChanged: (type) => setState(() => _type = type),
                ),
                if (_type == _custom) ...[
                  const SizedBox(height: 16),
                  TextField(
                    key: const ValueKey('activity custom type'),
                    controller: _customType,
                    autofocus: !editing,
                    textCapitalization: TextCapitalization.sentences,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(activityTypeMax),
                    ],
                    decoration: InputDecoration(
                      labelText: '${l.healthActFieldCustomType} *',
                      errorText: _tried ? _customFault(l) : null,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ],
                const SizedBox(height: 16),
                InkWell(
                  key: const ValueKey('activity when'),
                  onTap: _pickWhen,
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: l.healthActFieldPerformedAt,
                      suffixIcon: const Icon(Icons.event_outlined),
                    ),
                    child: Text(
                      '${numericDate(_at)} · ${clockText(_at, l.localeName)}',
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('activity duration'),
                  controller: _duration,
                  keyboardType: TextInputType.number,
                  inputFormatters: number,
                  decoration: InputDecoration(
                    labelText: l.healthActFieldDuration,
                    errorText: _tried ? _wholeFault(l, _duration) : null,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('activity distance'),
                  controller: _distance,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  decoration: InputDecoration(
                    labelText: l.healthActFieldDistance,
                    errorText: _tried ? _distanceFault(l) : null,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('activity calories'),
                  controller: _calories,
                  keyboardType: TextInputType.number,
                  inputFormatters: number,
                  decoration: InputDecoration(
                    labelText: l.healthActFieldCalories,
                    errorText: _tried ? _wholeFault(l, _calories) : null,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: const ValueKey('activity intensity'),
                  initialValue: _intensity,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: l.healthActFieldIntensity,
                  ),
                  items: [
                    for (final (value, label) in intensities)
                      DropdownMenuItem(value: value, child: Text(label)),
                  ],
                  onChanged: (value) =>
                      setState(() => _intensity = value ?? ''),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String?>(
                  key: const ValueKey('activity visibility'),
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
                  key: const ValueKey('activity note'),
                  controller: _note,
                  minLines: 2,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: [LengthLimitingTextInputFormatter(_noteMax)],
                  decoration: InputDecoration(labelText: l.healthActFieldNote),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  key: const ValueKey('activity save'),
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
