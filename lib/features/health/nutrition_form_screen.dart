import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/failure_to_top.dart';
import '../../core/health/health_failure.dart';
import '../../core/health/nutrition.dart';
import '../../core/look/clock.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../l10n/app_localizations.dart';
import 'health_providers.dart';
import 'nutrition_pane.dart';

/// The most a nutrient may be (`MAX_NUTRIENT` of the server).
const nutrientMax = 100000;

/// The longest name and note the web app's form takes.
const nutritionTitleMax = 200;
const _noteMax = 5000;

/// [text] as the nutrient [key]: `null` when empty or not a number.
num? nutrientValue(String key, String text) {
  final value = double.tryParse(text.trim().replaceAll(',', '.'));
  if (value == null) return null;
  return nutrientDigits(key) == 0 ? value.round() : value;
}

/// What is wrong with [text] as the nutrient [key], as the web app's form
/// says it; `null` when nothing is.
String? nutrientFault(AppLocalizations l, String key, String text) {
  final trimmed = text.trim().replaceAll(',', '.');
  if (trimmed.isEmpty) return null;
  final digits = nutrientDigits(key);
  final value = double.tryParse(trimmed);
  if (value == null || !value.isFinite || value < 0) {
    return digits == 0 ? l.healthActWholeInvalid : l.healthActNumberInvalid;
  }
  if (value > nutrientMax) {
    return l.nutritionFieldMax(nutritionNumber(l, nutrientMax));
  }
  final scaled = value * math.pow(10, digits);
  if ((scaled - scaled.round()).abs() > 1e-6) {
    if (digits == 0) return l.healthActWholeInvalid;
    return l.nutritionFieldStep(
      NumberFormat(
        '0.${'0' * digits}',
        l.localeName,
      ).format(1 / math.pow(10, digits)),
    );
  }
  return null;
}

/// A value as the field shows it.
String nutrientText(num? value) => switch (value) {
  null => '',
  final num v when v == v.roundToDouble() => '${v.round()}',
  final num v => '$v'.replaceAll('.', ','),
};

/// A field for the nutrient [key].
class NutrientField extends StatelessWidget {
  const NutrientField({
    super.key,
    required this.nutrient,
    required this.controller,
    required this.tried,
    required this.onChanged,
  });

  final String nutrient;
  final TextEditingController controller;
  final bool tried;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final whole = nutrientDigits(nutrient) == 0;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: TextField(
        key: ValueKey('nutrition field $nutrient'),
        controller: controller,
        keyboardType: TextInputType.numberWithOptions(decimal: !whole),
        inputFormatters: [
          FilteringTextInputFormatter.allow(
            whole ? RegExp('[0-9]') : RegExp(r'[0-9.,]'),
          ),
        ],
        decoration: InputDecoration(
          labelText: nutrientLabel(l, nutrient),
          suffixText: nutrientUnit(l, nutrient),
          errorText: tried ? nutrientFault(l, nutrient, controller.text) : null,
          errorMaxLines: 2,
        ),
        onChanged: (_) => onChanged(),
      ),
    );
  }
}

/// Files what someone ate, or changes or deletes it, as the web app's
/// dialog does. Answers a [NutritionOutcome] when something changed.
class NutritionFormScreen extends ConsumerStatefulWidget {
  const NutritionFormScreen({super.key, required this.args});

  final NutritionFormArgs args;

  @override
  ConsumerState<NutritionFormScreen> createState() => _NutritionFormState();
}

class _NutritionFormState extends ConsumerState<NutritionFormScreen> {
  NutritionEntry? get _entry => widget.args.entry;

  late final _title = TextEditingController(text: _entry?.title ?? '');
  late DateTime _at = _entry?.consumedAt ?? widget.args.now;
  late String? _meal = switch (_entry?.mealType) {
    final String meal when nutritionMeals.contains(meal) => meal,
    _ => null,
  };
  late final _values = {
    for (final key in nutrients)
      key: TextEditingController(text: nutrientText(_entry?.values[key])),
  };
  late final _note = TextEditingController(text: _entry?.note ?? '');
  late String? _visibility = _entry?.visibility;

  /// "Weitere Angaben" is open when editing an entry with something there.
  late var _more =
      _entry != null &&
      (_entry!.note != null ||
          nutrients.skip(1).any((key) => _entry!.values[key] != null));

  var _tried = false;
  var _busy = false;
  HealthFailure? _failure;

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    for (final controller in _values.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _titleFault(AppLocalizations l) =>
      _title.text.trim().isEmpty ? l.preventionRecRequired : null;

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
    final faulty = [
      for (final key in nutrients)
        if (nutrientFault(l, key, _values[key]!.text) != null) key,
    ];
    // A fault behind "Weitere Angaben" is shown.
    if (faulty.any((key) => key != nutrients.first)) {
      setState(() => _more = true);
    }
    if (_titleFault(l) != null || faulty.isNotEmpty) return;
    final draft = NutritionDraft(
      title: _title.text,
      consumedAt: _at,
      mealType: _meal,
      values: {
        for (final key in nutrients)
          key: nutrientValue(key, _values[key]!.text),
      },
      note: _note.text,
      visibility: _visibility,
    );
    await _run(
      (client) =>
          client.save(draft, id: _entry?.id, forUser: widget.args.forUser),
      NutritionOutcome.saved,
    );
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final entry = _entry;
    if (entry == null) return;
    final sure = await confirmAction(
      context,
      title: l.nutritionDeleteTitle,
      detail:
          '${entry.title}, '
          '${nutritionWhen(l, entry.consumedAt, widget.args.now)}',
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _run((client) => client.delete(entry.id), NutritionOutcome.deleted);
  }

  Future<void> _run(
    Future<void> Function(NutritionClient client) change,
    NutritionOutcome result,
  ) async {
    final client = ref.read(nutritionClientProvider);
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
    } on NutritionException catch (e) {
      if (!mounted) return;
      if (e.failure == HealthFailure.gone) {
        context.pop(NutritionOutcome.gone);
        return;
      }
      setState(() => _failure = e.failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _nutrient(String key) => NutrientField(
    nutrient: key,
    controller: _values[key]!,
    tried: _tried,
    onChanged: () => setState(() {}),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final failure = _failure;
    final editing = _entry != null;
    return UnsavedGuard(
      held: () => [
        _title.text,
        _note.text,
        for (final field in _values.values) field.text,
        _at,
        _meal,
        _visibility,
      ],
      fields: [_title, _note, ..._values.values],
      busy: _busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(editing ? l.nutritionEdit : l.nutritionAdd),
          actions: [
            if (editing)
              IconButton(
                key: const ValueKey('nutrition delete'),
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
                        key: const ValueKey('nutrition failure'),
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                TextField(
                  key: const ValueKey('nutrition title'),
                  controller: _title,
                  autofocus: !editing,
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(nutritionTitleMax),
                  ],
                  decoration: InputDecoration(
                    labelText: '${l.nutritionFieldTitle} *',
                    errorText: _tried ? _titleFault(l) : null,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 16),
                InkWell(
                  key: const ValueKey('nutrition when'),
                  onTap: _pickWhen,
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: l.nutritionFieldConsumedAt,
                      suffixIcon: const Icon(Icons.event_outlined),
                    ),
                    child: Text(
                      '${numericDate(_at)} · ${clockText(_at, l.localeName)}',
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String?>(
                  key: const ValueKey('nutrition meal'),
                  initialValue: _meal,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: l.nutritionFieldMealType,
                  ),
                  items: [
                    DropdownMenuItem(child: Text(l.nutritionFieldNoMealType)),
                    for (final meal in nutritionMeals)
                      DropdownMenuItem(
                        value: meal,
                        child: Text(nutritionMealLabel(l, meal)),
                      ),
                  ],
                  onChanged: (meal) => setState(() => _meal = meal),
                ),
                _nutrient(nutrients.first),
                const SizedBox(height: 8),
                ListTile(
                  key: const ValueKey('nutrition more'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(l.nutritionMoreDetails),
                  subtitle: Text(l.nutritionMoreDetailsHint),
                  trailing: Icon(_more ? Icons.expand_less : Icons.expand_more),
                  onTap: () => setState(() => _more = !_more),
                ),
                if (_more) ...[
                  for (final key in nutrients.skip(1)) _nutrient(key),
                  const SizedBox(height: 16),
                  TextField(
                    key: const ValueKey('nutrition note'),
                    controller: _note,
                    minLines: 2,
                    maxLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(_noteMax),
                    ],
                    decoration: InputDecoration(
                      labelText: l.nutritionFieldNote,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                DropdownButtonFormField<String?>(
                  key: const ValueKey('nutrition visibility'),
                  initialValue: _visibility,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l.healthMedVisibility),
                  items: [
                    if (!editing)
                      DropdownMenuItem(child: Text(l.healthVisibilityAuto)),
                    DropdownMenuItem(
                      value: 'private',
                      child: Text(l.nutritionVisibilityPrivate),
                    ),
                    DropdownMenuItem(
                      value: 'all',
                      child: Text(l.nutritionVisibilityAll),
                    ),
                  ],
                  onChanged: (value) => setState(() => _visibility = value),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  key: const ValueKey('nutrition save'),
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

/// Sets the daily target: all eight values at once, an empty one is no
/// target and a 0 is one.
class NutritionTargetScreen extends ConsumerStatefulWidget {
  const NutritionTargetScreen({super.key, required this.args});

  final NutritionTargetArgs args;

  @override
  ConsumerState<NutritionTargetScreen> createState() => _TargetState();
}

class _TargetState extends ConsumerState<NutritionTargetScreen> {
  late final _values = {
    for (final key in nutrients)
      key: TextEditingController(text: nutrientText(widget.args.target?[key])),
  };
  var _tried = false;
  var _busy = false;
  HealthFailure? _failure;

  @override
  void dispose() {
    for (final controller in _values.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final l = context.l10n;
    setState(() => _tried = true);
    if (nutrients.any(
      (key) => nutrientFault(l, key, _values[key]!.text) != null,
    )) {
      return;
    }
    final client = ref.read(nutritionClientProvider);
    if (client == null) {
      setState(() => _failure = HealthFailure.signedOut);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await client.saveTarget({
        for (final key in nutrients)
          key: nutrientValue(key, _values[key]!.text),
      }, forUser: widget.args.forUser);
      if (mounted) context.pop(NutritionOutcome.targetSaved);
    } on NutritionException catch (e) {
      if (mounted) setState(() => _failure = e.failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final failure = _failure;
    return Scaffold(
      appBar: AppBar(title: Text(l.nutritionTargetTitle)),
      body: AbsorbPointer(
        absorbing: _busy,
        child: FailureToTop(
          failure: failure,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (failure != null)
                Card(
                  color: theme.colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      healthFailureText(l, failure),
                      key: const ValueKey('nutrition target failure'),
                      style: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ),
              Text(
                l.nutritionTargetHint,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              for (final key in nutrients)
                NutrientField(
                  nutrient: key,
                  controller: _values[key]!,
                  tried: _tried,
                  onChanged: () => setState(() {}),
                ),
              const SizedBox(height: 24),
              FilledButton(
                key: const ValueKey('nutrition target save'),
                onPressed: _busy ? null : _save,
                child: Text(l.save),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
