import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/health/cycle.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import 'cycle_parts.dart';
import 'cycle_period_form.dart';
import 'health_providers.dart';

/// What the form for a day gets.
class CycleDayArgs {
  const CycleDayArgs({
    required this.date,
    required this.defaultVisibility,
    this.day,
  });

  /// `YYYY-MM-DD`.
  final String date;
  final String defaultVisibility;

  /// What was logged for the day; `null` for nothing yet.
  final CycleDay? day;
}

/// "Tag protokollieren": bleeding, symptoms, feelings and the rest of a
/// day. Saving sends the whole day.
class CycleDayForm extends ConsumerStatefulWidget {
  const CycleDayForm({super.key, required this.args});

  final CycleDayArgs args;

  @override
  ConsumerState<CycleDayForm> createState() => _CycleDayFormState();
}

class _CycleDayFormState extends ConsumerState<CycleDayForm> {
  String? _flow;
  late Map<String, int?> _symptoms;
  late List<String> _feelings;
  late String _visibility;
  late final TextEditingController _note;
  late final TextEditingController _temp;
  late String _unit;
  String? _mucus;
  String? _lh;
  String? _pregnancy;
  String? _intimacy;
  var _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final day = widget.args.day;
    _flow = day?.flow;
    _symptoms = {...?day?.symptoms};
    _feelings = [...?day?.feelings];
    _visibility = day?.visibility ?? widget.args.defaultVisibility;
    _note = TextEditingController(text: day?.note ?? '');
    _unit = day?.basalTempUnit ?? 'c';
    _temp = TextEditingController();
    _mucus = day?.cervixMucus;
    _lh = day?.lhTest;
    _pregnancy = day?.pregnancyTest;
    _intimacy = day?.intimacy;
  }

  var _tempShown = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final temp = widget.args.day?.basalTemp;
    // In the person's own way of writing numbers, once the locale is known.
    if (_tempShown || temp == null) return;
    _tempShown = true;
    _temp.text = NumberFormat.decimalPatternDigits(
      locale: context.l10n.localeName,
      decimalDigits: 2,
    ).format(temp);
  }

  @override
  void dispose() {
    _note.dispose();
    _temp.dispose();
    super.dispose();
  }

  /// Off, mild, moderate, severe, off again.
  void _step(String symptom) => setState(() {
    if (!_symptoms.containsKey(symptom)) {
      _symptoms[symptom] = 1;
    } else {
      final now = _symptoms[symptom] ?? 0;
      if (now >= 3) {
        _symptoms.remove(symptom);
      } else {
        _symptoms[symptom] = now + 1;
      }
    }
  });

  Future<void> _save() async {
    if (_busy) return;
    final l = context.l10n;
    final text = _temp.text.trim().replaceAll(',', '.');
    double? temp;
    if (text.isNotEmpty) {
      temp = double.tryParse(text);
      final (low, high) = cycleTempRange[_unit]!;
      if (temp == null || temp < low || temp > high) {
        final number = NumberFormat.decimalPattern(l.localeName);
        setState(
          () => _error = l.cycleTempRange(
            number.format(low),
            number.format(high),
            _unit == 'f' ? l.cycleBbtFahrenheit : l.cycleBbtCelsius,
          ),
        );
        return;
      }
    }
    final client = ref.read(cycleClientProvider);
    if (client == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await client.saveDay(
        CycleDayDraft(
          date: widget.args.date,
          flow: _flow,
          symptoms: _symptoms,
          feelings: _feelings,
          note: _note.text,
          visibility: _visibility,
          basalTemp: temp,
          basalTempUnit: _unit,
          cervixMucus: _mucus,
          lhTest: _lh,
          pregnancyTest: _pregnancy,
          intimacy: _intimacy,
        ),
      );
      if (mounted) context.pop(CycleOutcome.saved);
    } on CycleException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = healthFailureText(l, e.failure);
      });
    }
  }

  Widget _label(String text, {String? hint}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: theme.textTheme.titleSmall),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                hint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// One of [values] or none, as chips.
  Widget _one({
    required String name,
    required String? value,
    required List<String?> values,
    required String Function(String?) text,
    required ValueChanged<String?> onChanged,
  }) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final choice in values)
        ChoiceChip(
          key: ValueKey('cycle $name ${choice ?? 'none'}'),
          label: Text(text(choice)),
          selected: value == choice,
          showCheckmark: false,
          onSelected: _busy ? null : (_) => onChanged(choice),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final day = widget.args.day;
    final more =
        day?.basalTemp != null ||
        day?.cervixMucus != null ||
        day?.lhTest != null ||
        day?.pregnancyTest != null ||
        day?.intimacy != null;
    return UnsavedGuard(
      held: () => [
        _note.text,
        _temp.text,
        _flow,
        '$_symptoms',
        '$_feelings',
        _visibility,
        _unit,
        _mucus,
        _lh,
        _pregnancy,
        _intimacy,
      ],
      fields: [_note, _temp],
      busy: _busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            l.cycleDayFormTitle(numericDateOfKey(widget.args.date)),
            maxLines: 2,
          ),
          actions: [
            if (day != null)
              IconButton(
                key: const ValueKey('cycle day delete'),
                tooltip: l.delete,
                onPressed: _busy
                    ? null
                    : () => context.pop(CycleOutcome.delete),
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              _label(l.cycleFlowLabel),
              _one(
                name: 'flow',
                value: _flow,
                values: [null, ...cycleFlows],
                text: (flow) => cycleFlowText(l, flow),
                onChanged: (flow) => setState(() => _flow = flow),
              ),
              _label(l.cycleSymptomLabel),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final symptom in cycleSymptoms)
                    FilterChip(
                      key: ValueKey('cycle symptom $symptom'),
                      label: Text(switch (_symptoms[symptom]) {
                        final int strength => l.cycleSymptomWith(
                          cycleSymptomText(l, symptom),
                          cycleStrengthText(l, strength),
                        ),
                        null => cycleSymptomText(l, symptom),
                      }),
                      selected: _symptoms.containsKey(symptom),
                      showCheckmark: false,
                      onSelected: _busy ? null : (_) => _step(symptom),
                    ),
                ],
              ),
              _label(l.cycleFeelingsLabel),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final feeling in cycleFeelings)
                    FilterChip(
                      key: ValueKey('cycle feeling $feeling'),
                      label: Text(cycleFeelingText(l, feeling)),
                      selected: _feelings.contains(feeling),
                      onSelected: _busy
                          ? null
                          : (on) => setState(() {
                              _feelings.remove(feeling);
                              if (on) _feelings.add(feeling);
                            }),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              CycleVisibilityField(
                value: _visibility,
                onChanged: (value) => setState(() => _visibility = value),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('cycle day note'),
                controller: _note,
                minLines: 2,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(cycleNoteMax),
                ],
                decoration: InputDecoration(labelText: l.cycleFieldNote),
              ),
              const SizedBox(height: 8),
              ExpansionTile(
                key: const ValueKey('cycle more'),
                initiallyExpanded: more,
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                title: Text(l.cycleMoreDetails),
                subtitle: Text(l.cycleMoreDetailsHint),
                children: [
                  _label(l.cycleBbtLabel, hint: l.cycleBbtHint),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('cycle temp'),
                          controller: _temp,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            hintText: l.cycleBbtPlaceholder,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      SegmentedButton<String>(
                        key: const ValueKey('cycle temp unit'),
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(
                            value: 'c',
                            label: Text(l.cycleBbtCelsius),
                          ),
                          ButtonSegment(
                            value: 'f',
                            label: Text(l.cycleBbtFahrenheit),
                          ),
                        ],
                        selected: {_unit},
                        onSelectionChanged: _busy
                            ? null
                            : (chosen) => setState(() => _unit = chosen.first),
                      ),
                    ],
                  ),
                  _label(l.cycleMucusLabel, hint: l.cycleMucusHint),
                  _one(
                    name: 'mucus',
                    value: _mucus,
                    values: [null, ...cycleMucus],
                    text: (value) => cycleMucusText(l, value),
                    onChanged: (value) => setState(() => _mucus = value),
                  ),
                  _label(l.cycleTestLhLabel),
                  _one(
                    name: 'lh',
                    value: _lh,
                    values: [null, ...cycleTests],
                    text: (value) => cycleTestText(l, value),
                    onChanged: (value) => setState(() => _lh = value),
                  ),
                  _label(l.cycleTestPregnancyLabel),
                  _one(
                    name: 'pregnancy',
                    value: _pregnancy,
                    values: [null, ...cycleTests],
                    text: (value) => cycleTestText(l, value),
                    onChanged: (value) => setState(() => _pregnancy = value),
                  ),
                  _label(l.cycleIntimacyLabel, hint: l.cycleIntimacyHint),
                  _one(
                    name: 'intimacy',
                    value: _intimacy,
                    values: [null, ...cycleIntimacy],
                    text: (value) => cycleIntimacyText(l, value),
                    onChanged: (value) => setState(() => _intimacy = value),
                  ),
                ],
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    _error!,
                    key: const ValueKey('cycle day error'),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              const SizedBox(height: 24),
              FilledButton(
                key: const ValueKey('cycle day save'),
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
