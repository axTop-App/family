import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/calendar/repeat.dart';
import '../../core/look/clock.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

/// The repetition in words, as the web app describes it (`describeRRule`):
/// "Alle 2 Wochen (Mo, Do) · 6 Termine".
String describeEventRepeat(AppLocalizations l, Repeat repeat) {
  switch (repeat) {
    case NoRepeat():
      return l.taskRepeatNone;
    case ForeignRepeat():
      return l.eventRepeats;
    case RuleRepeat(
      :final freq,
      :final interval,
      :final days,
      :final lastDay,
      :final nth,
      :final until,
      :final count,
    ):
      final parts = [
        interval > 1
            ? '${l.taskRepeatEvery} $interval '
                  '${l.taskRepeatUnit(freq.name, interval)}'
            : l.taskRepeatFreq(freq.name),
        if (freq == RepeatFreq.weekly && days.isNotEmpty)
          '(${days.map(l.taskRepeatDay).join(', ')})',
        if (freq == RepeatFreq.monthly && lastDay)
          '(${l.taskRepeatLastDay})'
        else if (freq == RepeatFreq.monthly && nth != null)
          '(${l.eventRepeatNth(nth.key)})',
      ];
      var text = parts.join(' ');
      final end = parseDay(until);
      if (count != null) {
        text += ' · ${l.eventRepeatSummaryCount(count)}';
      } else if (end != null) {
        text += ' · ${l.taskRepeatSummaryUntil(numericDate(end))}';
      }
      return text;
  }
}

enum _End { never, until, count }

/// Sets how an appointment repeats, with the fields of the web app's form
/// for the calendar: frequency, interval, weekdays, the month end and the
/// end on a day or after a number of occurrences. Hands back a [Repeat].
class EventRepeatSheet extends StatefulWidget {
  const EventRepeatSheet({
    super.key,
    required this.repeat,
    required this.startDay,
    String? ruleDay,
    this.offersMonthWeekday = false,
    this.offersNone = true,
  }) : ruleDay = ruleDay ?? startDay;

  /// What the appointment has now; a foreign rule is never handed in.
  final Repeat repeat;

  /// The first day of the series, `YYYY-MM-DD`: its weekday counts where
  /// none is chosen, and the end cannot lie before it.
  final String startDay;

  /// The day of the start on the clock of the household, `YYYY-MM-DD`:
  /// there the weekdays of the month are counted.
  final String ruleDay;

  /// Whether the server repeats on a weekday of the month.
  final bool offersMonthWeekday;

  /// Whether "Keine Wiederholung" may be chosen.
  final bool offersNone;

  @override
  State<EventRepeatSheet> createState() => _EventRepeatSheetState();
}

class _EventRepeatSheetState extends State<EventRepeatSheet> {
  late final RuleRepeat? _initial = switch (widget.repeat) {
    final RuleRepeat rule => rule,
    _ => null,
  };
  late RepeatFreq? _freq =
      _initial?.freq ?? (widget.offersNone ? null : RepeatFreq.weekly);
  late final _interval = TextEditingController(
    text: '${_initial?.interval ?? 1}',
  );
  late final _count = TextEditingController(text: '${_initial?.count ?? 10}');
  late List<String> _days = _initial?.days ?? const [];
  late bool _lastDay = _initial?.lastDay ?? false;
  late bool _onWeekday = _initial?.nth != null;
  late MonthWeekday _nth =
      _initial?.nth ??
      monthWeekdayOf(widget.ruleDay) ??
      const MonthWeekday(1, 'MO');
  late String? _until = _initial?.until;
  late _End _end = _initial?.count != null
      ? _End.count
      : (_initial?.until != null ? _End.until : _End.never);

  @override
  void dispose() {
    _interval.dispose();
    _count.dispose();
    super.dispose();
  }

  int? _number(TextEditingController field, int max) {
    final value = int.tryParse(field.text.trim());
    if (value == null || value < 1 || value > max) return null;
    return value;
  }

  int? get _every => _number(_interval, maxRepeatInterval);
  int? get _times => _number(_count, maxRepeatCount);

  bool get _ready =>
      _freq == null ||
      (_every != null &&
          (_end != _End.count || _times != null) &&
          (_end != _End.until || _until != null));

  Future<void> _pickUntil() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final first = parseDay(widget.startDay) ?? DateTime.now();
    final current = parseDay(_until);
    final picked = await showDatePicker(
      context: context,
      initialDate: current == null || current.isBefore(first) ? first : current,
      firstDate: first,
      lastDate: DateTime(first.year + 30),
    );
    if (picked != null) {
      setState(() {
        _until = dayKey(picked);
        _end = _End.until;
      });
    }
  }

  void _apply() {
    final freq = _freq;
    if (freq == null) {
      Navigator.of(context).pop<Repeat>(const NoRepeat());
      return;
    }
    if (!_ready) return;
    Navigator.of(context).pop<Repeat>(
      RuleRepeat(
        freq,
        interval: _every!,
        days: freq == RepeatFreq.weekly ? _days : const [],
        lastDay: freq == RepeatFreq.monthly && _lastDay,
        nth: freq == RepeatFreq.monthly && _onWeekday ? _nth : null,
        until: _end == _End.until ? _until : null,
        count: _end == _End.count ? _times : null,
      ),
    );
  }

  /// The choice of the weekday of the month, and the first appointment
  /// where that is not the day of the start.
  List<Widget> _monthWeekday(TextStyle? muted) {
    final l = context.l10n;
    // 1 January 2024 was a Monday.
    String dayName(String day) =>
        DateFormat.EEEE(l.localeName)
            .format(DateTime(2024, 1, 1 + repeatDays.indexOf(day)));
    final start = parseDay(widget.ruleDay);
    final first = firstMonthWeekday(widget.ruleDay, _nth, _every ?? 1);
    final begins = first == widget.ruleDay ? null : parseDay(first);
    return [
      SwitchListTile(
        key: const ValueKey('repeat month weekday'),
        contentPadding: EdgeInsets.zero,
        title: Text(l.eventRepeatNthLabel),
        value: _onWeekday,
        onChanged: (on) => setState(() {
          _onWeekday = on;
          if (on) _lastDay = false;
        }),
      ),
      if (_onWeekday) ...[
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: DropdownButtonFormField<int>(
                key: ValueKey('repeat ordinal ${_nth.day}'),
                initialValue: _nth.ordinal,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l.eventRepeatNthOrdinal,
                  border: const OutlineInputBorder(),
                ),
                items: [
                  for (final ordinal in monthOrdinals)
                    DropdownMenuItem(
                      value: ordinal,
                      child: Text(
                        l.eventRepeatNth(MonthWeekday(ordinal, _nth.day).key),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (ordinal) => setState(
                  () => _nth = MonthWeekday(ordinal ?? _nth.ordinal, _nth.day),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: DropdownButtonFormField<String>(
                key: const ValueKey('repeat weekday'),
                initialValue: _nth.day,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l.eventRepeatNthWeekday,
                  border: const OutlineInputBorder(),
                ),
                items: [
                  for (final day in repeatDays)
                    DropdownMenuItem(
                      value: day,
                      child: Text(
                        dayName(day),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (day) => setState(
                  () => _nth = MonthWeekday(_nth.ordinal, day ?? _nth.day),
                ),
              ),
            ),
          ],
        ),
        if (start != null && begins != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              l.eventRepeatNthFirst(numericDate(start), numericDate(begins)),
              key: const ValueKey('repeat first'),
              style: muted,
            ),
          ),
      ],
    ];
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
    final shown = shownRepeatDays(_days, widget.startDay);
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
              Text(l.eventRepeatLabel, style: theme.textTheme.titleLarge),
              const SizedBox(height: 16),
              DropdownButtonFormField<RepeatFreq?>(
                initialValue: freq,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l.taskRepeatFreqLabel,
                  border: const OutlineInputBorder(),
                ),
                items: [
                  if (widget.offersNone)
                    DropdownMenuItem(child: Text(l.taskRepeatNone)),
                  for (final each in RepeatFreq.values)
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
                if (freq == RepeatFreq.weekly) ...[
                  const SizedBox(height: 16),
                  Text(l.taskRepeatOnDays, style: theme.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final day in repeatDays)
                        FilterChip(
                          label: Text(l.taskRepeatDay(day)),
                          selected: shown.contains(day),
                          onSelected: (_) => setState(
                            () => _days = tappedRepeatDays(
                              _days,
                              widget.startDay,
                              day,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if (freq == RepeatFreq.monthly) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.taskRepeatLastDay),
                    subtitle: _lastDay
                        ? Text(l.eventRepeatLastDayHint, style: muted)
                        : null,
                    value: _lastDay,
                    onChanged: (on) => setState(() {
                      _lastDay = on;
                      if (on) _onWeekday = false;
                    }),
                  ),
                  if (widget.offersMonthWeekday) ..._monthWeekday(muted),
                ],
                const SizedBox(height: 16),
                Text(l.taskRepeatEnds, style: theme.textTheme.labelLarge),
                const SizedBox(height: 8),
                SegmentedButton<_End>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: _End.never,
                      label: Text(l.taskRepeatEndNever),
                    ),
                    ButtonSegment(
                      value: _End.until,
                      label: Text(l.taskRepeatEndOnDate),
                    ),
                    ButtonSegment(
                      value: _End.count,
                      label: Text(l.eventRepeatEndAfter),
                    ),
                  ],
                  selected: {_end},
                  onSelectionChanged: (chosen) {
                    if (chosen.single == _End.until && _until == null) {
                      _pickUntil();
                    } else {
                      setState(() => _end = chosen.single);
                    }
                  },
                ),
                if (_end == _End.until)
                  if (parseDay(_until) case final end?)
                    ListTile(
                      contentPadding: const EdgeInsets.only(left: 4),
                      leading: const Icon(Icons.event_outlined),
                      title: Text(l.taskRepeatUntil),
                      subtitle: Text(numericDate(end)),
                      onTap: _pickUntil,
                    ),
                if (_end == _End.count) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: 200,
                      child: TextField(
                        key: const ValueKey('repeat count'),
                        controller: _count,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(4),
                        ],
                        decoration: InputDecoration(
                          labelText: l.eventRepeatCount,
                          border: const OutlineInputBorder(),
                          errorText: _times == null
                              ? l.eventRepeatCountInvalid
                              : null,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _ready ? _apply : null,
                child: Text(l.taskRepeatApply),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
