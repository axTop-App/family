import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/look/clock.dart';
import '../../core/tasks/task_repeat.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

/// What the sheet hands back: the repetition and whether it counts from the
/// day the task is ticked off.
typedef TaskRepeatChoice = ({TaskRepeat repeat, bool fromCompletion});

/// The repetition in words, as the web app describes it
/// (`describeRRule`): "Wöchentlich (Mo, Do) · bis 01.03.2027".
String describeTaskRepeat(
  AppLocalizations l,
  TaskRepeat repeat, {
  bool fromCompletion = false,
}) {
  switch (repeat) {
    case NoTaskRepeat():
      return l.taskRepeatNone;
    case ForeignTaskRule():
      return l.taskRepeatForeign;
    case TaskRule(
      :final freq,
      :final interval,
      :final days,
      :final lastDay,
      :final until,
    ):
      final parts = [
        interval > 1
            ? '${l.taskRepeatEvery} $interval '
                  '${l.taskRepeatUnit(freq.name, interval)}'
            : l.taskRepeatFreq(freq.name),
        if (freq == TaskRepeatFreq.weekly && days.isNotEmpty)
          '(${days.map(l.taskRepeatDay).join(', ')})',
        if (freq == TaskRepeatFreq.monthly && lastDay)
          '(${l.taskRepeatLastDay})',
      ];
      var text = parts.join(' ');
      if (fromCompletion) text += ' · ${l.taskRepeatSummaryFromCompletion}';
      final end = parseDay(until);
      if (end != null) {
        text += ' · ${l.taskRepeatSummaryUntil(numericDate(end))}';
      }
      return text;
  }
}

/// Sets how a task repeats, with the fields of the web app's form for tasks:
/// frequency, interval, weekdays, the month end, the end and the anchor.
class TaskRepeatSheet extends StatefulWidget {
  const TaskRepeatSheet({
    super.key,
    required this.repeat,
    required this.fromCompletion,
    this.dueDate,
    this.routine = false,
  });

  /// What the task has now; a foreign rule is never handed in.
  final TaskRepeat repeat;
  final bool fromCompletion;

  /// The due date of the form, `YYYY-MM-DD`, where the end starts from.
  final String? dueDate;

  /// The interval of a routine decides itself where the next turn counts
  /// from.
  final bool routine;

  @override
  State<TaskRepeatSheet> createState() => _TaskRepeatSheetState();
}

class _TaskRepeatSheetState extends State<TaskRepeatSheet> {
  late final TaskRule? _initial = switch (widget.repeat) {
    final TaskRule rule => rule,
    _ => null,
  };
  late TaskRepeatFreq? _freq = _initial?.freq;
  late final _interval = TextEditingController(
    text: '${_initial?.interval ?? 1}',
  );
  late List<String> _days = _initial?.days ?? const [];
  late bool _lastDay = _initial?.lastDay ?? false;
  late String? _until = _initial?.until;
  late bool _fromCompletion = widget.fromCompletion;

  @override
  void dispose() {
    _interval.dispose();
    super.dispose();
  }

  int? get _every {
    final value = int.tryParse(_interval.text.trim());
    if (value == null || value < 1 || value > maxTaskRepeatInterval) {
      return null;
    }
    return value;
  }

  Future<void> _pickUntil() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: parseDay(_until) ?? parseDay(widget.dueDate) ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 30),
    );
    if (picked != null) setState(() => _until = dayKey(picked));
  }

  void _apply() {
    final freq = _freq;
    if (freq == null) {
      Navigator.of(context).pop<TaskRepeatChoice>((
        repeat: const NoTaskRepeat(),
        fromCompletion: false,
      ));
      return;
    }
    final every = _every;
    if (every == null) return;
    Navigator.of(context).pop<TaskRepeatChoice>((
      repeat: TaskRule(
        freq,
        interval: every,
        days: freq == TaskRepeatFreq.weekly ? _days : const [],
        lastDay: freq == TaskRepeatFreq.monthly && _lastDay,
        until: _until,
      ),
      fromCompletion: _fromCompletion,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final freq = _freq;
    final every = _every;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.taskRepeatLabel, style: theme.textTheme.titleLarge),
              const SizedBox(height: 16),
              DropdownButtonFormField<TaskRepeatFreq?>(
                initialValue: freq,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l.taskRepeatFreqLabel,
                  border: const OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem(child: Text(l.taskRepeatNone)),
                  for (final each in TaskRepeatFreq.values)
                    DropdownMenuItem(
                      value: each,
                      child: Text(l.taskRepeatFreq(each.name)),
                    ),
                ],
                onChanged: (value) => setState(() => _freq = value),
              ),
              if (freq != null) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Text(l.taskRepeatEvery),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 88,
                      child: TextField(
                        key: const ValueKey('repeat interval'),
                        controller: _interval,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(2),
                        ],
                        decoration: InputDecoration(
                          border: const OutlineInputBorder(),
                          errorText: every == null
                              ? l.taskRepeatIntervalInvalid
                              : null,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(l.taskRepeatUnit(freq.name, every ?? 2)),
                    ),
                  ],
                ),
                if (freq == TaskRepeatFreq.weekly) ...[
                  const SizedBox(height: 16),
                  Text(l.taskRepeatOnDays, style: theme.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final day in taskRepeatDays)
                        FilterChip(
                          label: Text(l.taskRepeatDay(day)),
                          selected: _days.contains(day),
                          onSelected: (on) => setState(
                            () => _days = [
                              for (final each in taskRepeatDays)
                                if (each == day ? on : _days.contains(each))
                                  each,
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
                if (freq == TaskRepeatFreq.monthly)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.taskRepeatLastDay),
                    subtitle: _lastDay ? Text(l.taskRepeatLastDayHint) : null,
                    value: _lastDay,
                    onChanged: (on) => setState(() => _lastDay = on),
                  ),
                const SizedBox(height: 16),
                Text(l.taskRepeatEnds, style: theme.textTheme.labelLarge),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: false,
                      label: Text(l.taskRepeatEndNever),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text(l.taskRepeatEndOnDate),
                    ),
                  ],
                  selected: {_until != null},
                  onSelectionChanged: (chosen) {
                    if (chosen.single) {
                      _pickUntil();
                    } else {
                      setState(() => _until = null);
                    }
                  },
                ),
                if (parseDay(_until) case final end?)
                  ListTile(
                    contentPadding: const EdgeInsets.only(left: 4),
                    leading: const Icon(Icons.event_outlined),
                    title: Text(l.taskRepeatUntil),
                    subtitle: Text(numericDate(end)),
                    onTap: _pickUntil,
                  ),
                if (!widget.routine) ...[
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.taskRepeatFromCompletion),
                    subtitle: Text(
                      l.taskRepeatFromCompletionHint,
                      style: muted,
                    ),
                    value: _fromCompletion,
                    onChanged: (on) => setState(() => _fromCompletion = on),
                  ),
                ],
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: freq != null && every == null ? null : _apply,
                child: Text(l.taskRepeatApply),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
