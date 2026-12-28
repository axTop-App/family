import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/waste/waste_schedules.dart';
import '../../core/waste/waste_writer.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'waste_providers.dart';
import '../../core/look/clock.dart' show FormatsScope;

// A Monday, to name the weekdays from.
final _monday = DateTime.utc(2024, 1, 1);

/// The name of a weekday, 1 for Monday to 7: short ("Mo") or in full.
String wasteWeekdayName(AppLocalizations l, int weekday, {bool full = false}) {
  final day = _monday.add(Duration(days: weekday - 1));
  final name = (full ? DateFormat.EEEE : DateFormat.E)(l.localeName)
      .format(day);
  // Some languages end the short name with a full stop.
  return name.endsWith('.') ? name.substring(0, name.length - 1) : name;
}

/// What a rhythm says in a sentence: "Alle 2 Wochen: Mi", "Monatlich am
/// zweiten Dienstag".
String wasteScheduleText(AppLocalizations l, WasteScheduleDraft rhythm) {
  switch (rhythm.kind) {
    case WasteRecurrence.weekly:
      final days = rhythm.days.toList()..sort();
      return l.wasteRhythmWeekly(
        l.wasteEveryWeeks(rhythm.interval),
        [for (final day in days) wasteWeekdayName(l, day)].join(', '),
      );
    case WasteRecurrence.monthDay:
      final every = l.wasteEveryMonths(rhythm.interval);
      final day = rhythm.monthDayValue;
      return day == null || day == -1
          ? l.wasteRhythmMonthLast(every)
          : l.wasteRhythmMonthDay(every, day);
    case WasteRecurrence.monthWeekday:
      return l.wasteRhythmMonthWeekday(
        l.wasteEveryMonths(rhythm.interval),
        switch (rhythm.monthDayValue) {
          1 => 'first',
          2 => 'second',
          3 => 'third',
          4 => 'fourth',
          _ => 'last',
        },
        wasteWeekdayName(l, rhythm.anchor.weekday, full: true),
      );
  }
}

String wasteRecurrenceName(AppLocalizations l, WasteRecurrence kind) =>
    switch (kind) {
      WasteRecurrence.weekly => l.wasteRhythmKindWeekly,
      WasteRecurrence.monthDay => l.wasteRhythmKindMonthDay,
      WasteRecurrence.monthWeekday => l.wasteRhythmKindMonthWeekday,
    };

/// What became of a rhythm in its sheet.
enum WasteScheduleStep { saved, deleted }

/// One rhythm of a kind of waste: how it repeats, from when, until when,
/// and whether it is paused. Closes with what became of it.
class WasteScheduleSheet extends StatefulWidget {
  const WasteScheduleSheet({
    super.key,
    required this.typeName,
    required this.today,
    required this.save,
    this.schedule,
    this.delete,
  });

  /// What the kind of waste is called.
  final String typeName;

  /// The day in the household's calendar; UTC midnight.
  final DateTime today;

  /// The rhythm to change; `null` for a new one.
  final WasteSchedule? schedule;

  /// Sends the draft: for a rhythm that exists with what the sheet opened
  /// with, for a new one under a key that names the try. Answers `null`
  /// when it went through.
  final Future<WasteFailure?> Function(
    WasteScheduleDraft? before,
    WasteScheduleDraft draft,
    String key,
  )
  save;
  final Future<WasteFailure?> Function()? delete;

  @override
  State<WasteScheduleSheet> createState() => _WasteScheduleSheetState();
}

class _WasteScheduleSheetState extends State<WasteScheduleSheet> {
  /// What the sheet opened with; `null` for a new rhythm.
  late final WasteScheduleDraft? _before = switch (widget.schedule) {
    final schedule? => WasteScheduleDraft.of(schedule),
    null => null,
  };
  late WasteScheduleDraft _draft =
      _before ?? WasteScheduleDraft.starting(widget.today);

  /// Whether the person chose the weekdays of a new rhythm themselves:
  /// until then the day follows the first collection.
  late bool _daysChosen = widget.schedule != null;
  bool _busy = false;
  String? _error;

  // Names one try to file a rhythm: the same one sent again after an
  // answer got lost is filed once.
  String _key = const Uuid().v4();
  String? _sent;

  void _set(WasteScheduleDraft draft) => setState(() {
    _draft = draft;
    _error = null;
  });

  Future<void> _run(
    WasteScheduleStep step,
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
      Navigator.of(context).pop(step);
      return;
    }
    setState(() {
      _busy = false;
      _error = wasteFailureText(l, failure);
    });
  }

  Future<void> _save() async {
    final l = context.l10n;
    final draft = _draft;
    if (draft.weekdaysMissing) {
      setState(() => _error = l.wasteRhythmDaysMissing);
      return;
    }
    if (draft.endsBeforeStart) {
      setState(() => _error = l.wasteRhythmEndsEarly);
      return;
    }
    if (_sent != null && _sent != draft.print) _key = const Uuid().v4();
    _sent = draft.print;
    await _run(
      WasteScheduleStep.saved,
      () => widget.save(_before, draft, _key),
    );
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final delete = widget.delete;
    if (delete == null) return;
    final sure = await confirmAction(
      context,
      title: l.wasteRhythmDeleteTitle,
      detail: l.wasteRhythmDeleteBody,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _run(WasteScheduleStep.deleted, delete);
  }

  DateTime _local(DateTime day) => DateTime(day.year, day.month, day.day);

  Future<void> _pickFirst() async {
    final today = widget.today;
    final anchor = _draft.anchor;
    final earliest = today.subtract(const Duration(days: 366));
    final latest = DateTime.utc(today.year + 2, today.month, today.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _local(anchor),
      // A collection that was is a good place to count from. A rhythm of
      // the web app may start outside of what the app offers.
      firstDate: _local(anchor.isBefore(earliest) ? anchor : earliest),
      lastDate: _local(anchor.isAfter(latest) ? anchor : latest),
    );
    if (picked == null || !mounted) return;
    final day = DateTime.utc(picked.year, picked.month, picked.day);
    _set(
      _draft.copyWith(
        anchor: day,
        weekdays: _draft.kind == WasteRecurrence.weekly && !_daysChosen
            ? {day.weekday}
            : null,
      ),
    );
  }

  Future<void> _pickEnd() async {
    final anchor = _draft.anchor;
    final end = _draft.validUntil;
    final start = end != null && !end.isBefore(anchor) ? end : anchor;
    final latest = DateTime.utc(anchor.year + 10, anchor.month, anchor.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _local(start),
      firstDate: _local(anchor),
      lastDate: _local(start.isAfter(latest) ? start : latest),
    );
    if (picked == null || !mounted) return;
    final day = DateTime.utc(picked.year, picked.month, picked.day);
    _set(_draft.copyWith(validUntil: () => day));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final draft = _draft;
    final weekly = draft.kind == WasteRecurrence.weekly;
    final date = DateFormat.yMMMEd(l.localeName);
    final end = draft.validUntil;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: AbsorbPointer(
        absorbing: _busy,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.schedule == null ? l.wasteRhythmNew : l.wasteRhythmEdit,
              style: theme.textTheme.titleLarge,
            ),
            Text(
              widget.typeName,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<WasteRecurrence>(
              initialValue: draft.kind,
              decoration: InputDecoration(labelText: l.wasteRhythmKind),
              items: [
                for (final kind in WasteRecurrence.values)
                  DropdownMenuItem(
                    value: kind,
                    child: Text(wasteRecurrenceName(l, kind)),
                  ),
              ],
              onChanged: (kind) {
                if (kind != null) _set(draft.withKind(kind));
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.wasteRhythmInterval,
                        style: theme.textTheme.labelLarge,
                      ),
                      Text(
                        weekly
                            ? l.wasteEveryWeeks(draft.interval)
                            : l.wasteEveryMonths(draft.interval),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: l.wasteRhythmLess,
                  onPressed: draft.interval > 1
                      ? () => _set(draft.copyWith(interval: draft.interval - 1))
                      : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                IconButton(
                  tooltip: l.wasteRhythmMore,
                  onPressed: draft.interval < draft.kind.intervalMax
                      ? () => _set(draft.copyWith(interval: draft.interval + 1))
                      : null,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            if (weekly) ...[
              const SizedBox(height: 8),
              Text(l.wasteRhythmDays, style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                children: [
                  for (final day in FormatsScope.of(context).weekdays)
                    FilterChip(
                      label: Text(wasteWeekdayName(l, day)),
                      tooltip: wasteWeekdayName(l, day, full: true),
                      selected: draft.weekdays.contains(day),
                      showCheckmark: false,
                      onSelected: (on) {
                        _daysChosen = true;
                        _set(
                          draft.copyWith(
                            weekdays: on
                                ? {...draft.weekdays, day}
                                : draft.weekdays.difference({day}),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ],
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(l.wasteRhythmFirst),
              subtitle: Text(date.format(draft.anchor)),
              onTap: _pickFirst,
            ),
            if (draft.lastOffered)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: draft.last,
                title: Text(
                  draft.kind == WasteRecurrence.monthDay
                      ? l.wasteRhythmLastDay
                      : l.wasteRhythmLastWeekday(
                          wasteWeekdayName(l, draft.anchor.weekday, full: true),
                        ),
                ),
                onChanged: (on) => _set(draft.copyWith(last: on ?? false)),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_busy_outlined),
              title: Text(l.wasteRhythmEnd),
              subtitle: Text(
                end == null ? l.wasteRhythmNoEnd : date.format(end),
              ),
              trailing: end == null
                  ? null
                  : IconButton(
                      tooltip: l.wasteRhythmEndClear,
                      onPressed: () =>
                          _set(draft.copyWith(validUntil: () => null)),
                      icon: const Icon(Icons.clear),
                    ),
              onTap: _pickEnd,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: draft.active,
              title: Text(l.wasteRhythmActive),
              subtitle: draft.active ? null : Text(l.wasteRhythmActiveHint),
              onChanged: (on) => _set(draft.copyWith(active: on)),
            ),
            const SizedBox(height: 8),
            // What all of it comes to.
            if (!draft.weekdaysMissing)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  wasteScheduleText(l, draft),
                  key: const ValueKey('waste-rhythm-sentence'),
                  style: theme.textTheme.bodyLarge,
                ),
              ),
            if (!draft.weekdaysMissing && draft.active) ...[
              const SizedBox(height: 8),
              // What the rhythm comes to on the calendar.
              Text(
                switch (draft.upcoming(widget.today)) {
                  [] => l.wasteRhythmNextNone,
                  final days => l.wasteRhythmNext(
                    [for (final day in days) date.format(day)].join(', '),
                  ),
                },
                key: const ValueKey('waste-rhythm-next'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (draft.movesUpInShortMonths) ...[
              const SizedBox(height: 8),
              Text(
                l.wasteRhythmShortMonths,
                key: const ValueKey('waste-rhythm-short-months'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Text(error, style: TextStyle(color: scheme.error)),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                if (widget.delete != null)
                  TextButton(
                    onPressed: _delete,
                    style: TextButton.styleFrom(foregroundColor: scheme.error),
                    child: Text(l.delete),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l.cancel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _save,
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
      ),
    );
  }
}
