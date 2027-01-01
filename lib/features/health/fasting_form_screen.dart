import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/failure_to_top.dart';
import '../../core/health/fasting.dart';
import '../../core/health/health_failure.dart';
import '../../core/look/clock.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import 'fasting_pane.dart' show fastingClientProvider;
import 'fasting_parts.dart' show fastingGoalMaxHours;
import 'health_providers.dart';

/// The longest note the server takes.
const fastingNoteMax = 2000;

/// What the form is for: a fast begun earlier that runs on, one finished
/// that is recorded afterwards, a change, or the look back right after
/// finishing.
enum FastFormKind { earlier, backfill, edit, review }

class FastFormArgs {
  const FastFormArgs({
    required this.kind,
    required this.now,
    this.zone,
    this.fast,
    this.goalMinutes,
    this.acknowledge = false,
  });

  final FastFormKind kind;

  /// The server's clock: nothing may lie after it.
  final DateTime Function() now;

  /// The zone of the household, which a new fast takes.
  final String? zone;

  /// The fast to change; `null` for a new one.
  final Fast? fast;

  /// The goal a new fast starts with, in minutes.
  final int? goalMinutes;

  /// Whether a new fast confirms the safety notice with it.
  final bool acknowledge;
}

/// What became of the form: saved; finishing taken back (look back only);
/// to be deleted (the part deletes after its undo); changed elsewhere in
/// the meantime; or gone.
enum FastOutcome { saved, undo, delete, stale, gone }

/// The reasons after which the form no longer shows the server's fast.
const _stale = {
  'FASTING_REVISION_CONFLICT',
  'FASTING_ACTIVE_EXISTS',
  'FASTING_ALREADY_FINISHED',
  'FASTING_ACK_REQUIRED',
};

/// A wall clock reading cut to the minute.
DateTime _minute(DateTime wall) =>
    DateTime.utc(wall.year, wall.month, wall.day, wall.hour, wall.minute);

/// The moment a clock in [zone] shows [wall] (to the minute): [stored]
/// where that is the wall time it shows already, `null` where the clocks
/// skip it.
DateTime? fastWallInstant(DateTime wall, {DateTime? stored, String? zone}) {
  if (stored != null && _minute(wallClockAt(stored, zone: zone)) == wall) {
    return stored;
  }
  final at = wallTimeInstant(
    wall.year,
    wall.month,
    wall.day,
    hour: wall.hour,
    minute: wall.minute,
    zone: zone,
  );
  return _minute(wallClockAt(at, zone: zone)) == wall ? at : null;
}

/// Records a fast, changes one, or looks back at one just finished.
/// Answers a [FastOutcome] when something is to happen.
class FastingFormScreen extends ConsumerStatefulWidget {
  const FastingFormScreen({super.key, required this.args});

  final FastFormArgs args;

  @override
  ConsumerState<FastingFormScreen> createState() => _FastingFormState();
}

class _FastingFormState extends ConsumerState<FastingFormScreen> {
  Fast? get _before => widget.args.fast;

  /// Where the times are read: the fast's own zone, a new one's the
  /// household's.
  String? get _zone => _before?.startZone ?? widget.args.zone;

  bool get _finished =>
      widget.args.kind == FastFormKind.backfill || _before?.endAt != null;

  late DateTime _startWall;
  DateTime? _endWall;
  late final _goal = TextEditingController(
    text: switch (_before == null
        ? widget.args.goalMinutes
        : _before!.goalMinutes) {
      null => '',
      final int minutes => '${minutes ~/ 60}',
    },
  );
  late final _note = TextEditingController(text: _before?.note ?? '');
  late String? _visibility = _before?.visibility;
  late int? _rating = _before?.rating;
  var _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = widget.args.now();
    final before = _before;
    final start = before?.startAt ?? now.subtract(const Duration(hours: 1));
    final end =
        before?.endAt ??
        (widget.args.kind == FastFormKind.backfill ? now : null);
    _startWall = _minute(wallClockAt(start, zone: _zone));
    _endWall = end == null ? null : _minute(wallClockAt(end, zone: _zone));
  }

  @override
  void dispose() {
    _goal.dispose();
    _note.dispose();
    super.dispose();
  }

  void _dropKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  DateTime? _instant(DateTime wall, DateTime? stored) =>
      fastWallInstant(wall, stored: stored, zone: _zone);

  Future<void> _pickDay({required bool end}) async {
    _dropKeyboard();
    final current = end ? _endWall! : _startWall;
    final today = wallClockAt(widget.args.now(), zone: _zone);
    final shown = DateTime(current.year, current.month, current.day);
    var last = DateTime(today.year, today.month, today.day);
    if (shown.isAfter(last)) last = shown;
    final day = await showDatePicker(
      context: context,
      initialDate: shown,
      firstDate: DateTime(1900),
      lastDate: last,
    );
    if (day == null || !mounted) return;
    final chosen = DateTime.utc(
      day.year,
      day.month,
      day.day,
      current.hour,
      current.minute,
    );
    setState(() => end ? _endWall = chosen : _startWall = chosen);
  }

  Future<void> _pickTime({required bool end}) async {
    _dropKeyboard();
    final current = end ? _endWall! : _startWall;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current.hour, minute: current.minute),
    );
    if (time == null || !mounted) return;
    final chosen = DateTime.utc(
      current.year,
      current.month,
      current.day,
      time.hour,
      time.minute,
    );
    setState(() => end ? _endWall = chosen : _startWall = chosen);
  }

  Future<void> _save() async {
    final l = context.l10n;
    _dropKeyboard();
    final goalText = _goal.text.trim();
    int? hours;
    if (goalText.isNotEmpty) {
      hours = int.tryParse(goalText);
      if (hours == null || hours < 1 || hours > fastingGoalMaxHours) {
        setState(() => _error = l.fastingGoalInvalid);
        return;
      }
    }
    final start = _instant(_startWall, _before?.startAt);
    final endWall = _endWall;
    final end = endWall == null ? null : _instant(endWall, _before?.endAt);
    if (start == null || (endWall != null && end == null)) {
      setState(() => _error = l.fastingWallTimeError);
      return;
    }
    final now = widget.args.now();
    if (start.isAfter(now) ||
        (end != null && (!end.isAfter(start) || end.isAfter(now)))) {
      setState(() => _error = l.fastingRangeError);
      return;
    }
    final client = ref.read(fastingClientProvider);
    if (client == null) {
      setState(() => _error = healthFailureText(l, HealthFailure.signedOut));
      return;
    }
    final draft = FastDraft(
      startAt: start,
      endAt: end,
      goalMinutes: hours == null ? null : hours * 60,
      rating: _rating,
      note: _note.text,
      visibility: _visibility,
    );
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final before = _before;
      if (before == null) {
        await client.record(
          draft,
          zone: _zone ?? 'UTC',
          acknowledge: widget.args.acknowledge,
        );
      } else {
        await client.change(before, draft);
      }
      if (mounted) context.pop(FastOutcome.saved);
    } on FastingException catch (e) {
      if (!mounted) return;
      if (_stale.contains(e.reason)) {
        context.pop(FastOutcome.stale);
        return;
      }
      if (e.failure == HealthFailure.gone) {
        context.pop(FastOutcome.gone);
        return;
      }
      setState(
        () => _error = switch (e.reason) {
          'FASTING_OVERLAP' => l.fastingOverlap,
          'FASTING_FUTURE' || 'FASTING_RANGE_INVALID' => l.fastingRangeError,
          _ => switch (e.failure) {
            HealthFailure.refused ||
            HealthFailure.invalid ||
            HealthFailure.notYours => l.fastingSaveError,
            final failure => healthFailureText(l, failure),
          },
        },
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _when(
    BuildContext context, {
    required String label,
    required DateTime wall,
    required bool end,
  }) {
    final l = context.l10n;
    final name = end ? 'end' : 'start';
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: InkWell(
            key: ValueKey('fast $name day'),
            onTap: () => _pickDay(end: end),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: label,
                suffixIcon: const Icon(Icons.event_outlined),
              ),
              child: Text(numericDate(wall)),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: InkWell(
            key: ValueKey('fast $name time'),
            onTap: () => _pickTime(end: end),
            child: InputDecorator(
              decoration: const InputDecoration(
                suffixIcon: Icon(Icons.schedule),
              ),
              child: Text(clockText(wall, l.localeName)),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final kind = widget.args.kind;
    final error = _error;
    final endWall = _endWall;
    final rating = _rating;
    final zone = _zone;
    return UnsavedGuard(
      held: () => [
        _goal.text,
        _note.text,
        _startWall,
        _endWall,
        _visibility,
        _rating,
      ],
      fields: [_goal, _note],
      busy: _busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(switch (kind) {
            FastFormKind.earlier => l.fastingEarlier,
            FastFormKind.backfill => l.fastingBackfill,
            FastFormKind.edit => l.fastingEditTitle,
            FastFormKind.review => l.fastingFinishedTitle,
          }),
          actions: [
            if (kind == FastFormKind.edit && _before?.endAt != null)
              IconButton(
                key: const ValueKey('fast delete'),
                tooltip: l.delete,
                onPressed: _busy ? null : () => context.pop(FastOutcome.delete),
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
        body: AbsorbPointer(
          absorbing: _busy,
          child: FailureToTop(
            failure: error,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                if (kind == FastFormKind.review)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(l.fastingFinishedHint),
                  ),
                if (error != null)
                  Card(
                    color: scheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        error,
                        key: const ValueKey('fast error'),
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                  ),
                if (zone != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      l.fastingZoneLine(zone),
                      key: const ValueKey('fast zone'),
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
                _when(
                  context,
                  label: l.fastingStartDate,
                  wall: _startWall,
                  end: false,
                ),
                if (_finished && endWall != null) ...[
                  const SizedBox(height: 16),
                  _when(
                    context,
                    label: l.fastingEndDate,
                    wall: endWall,
                    end: true,
                  ),
                ],
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('fast goal'),
                  controller: _goal,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(3),
                  ],
                  decoration: InputDecoration(
                    labelText: l.fastingGoalHours,
                    helperText: l.fastingGoalHint,
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String?>(
                  key: const ValueKey('fast visibility'),
                  initialValue: _visibility,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l.healthMedVisibility),
                  items: [
                    if (_before == null)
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
                Text(l.fastingRating, style: theme.textTheme.titleSmall),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (var value = 1; value <= 5; value++)
                      IconButton(
                        key: ValueKey('fast star $value'),
                        tooltip: l.fastingStar(value),
                        onPressed: () => setState(() => _rating = value),
                        icon: Icon(
                          value <= (rating ?? 0)
                              ? Icons.star
                              : Icons.star_border,
                          color: scheme.tertiary,
                        ),
                      ),
                    if (rating != null)
                      TextButton(
                        key: const ValueKey('fast rating clear'),
                        onPressed: () => setState(() => _rating = null),
                        child: Text(l.fastingClearRating),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const ValueKey('fast note'),
                  controller: _note,
                  minLines: 2,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(fastingNoteMax),
                  ],
                  decoration: InputDecoration(labelText: l.fastingNote),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  key: const ValueKey('fast save'),
                  onPressed: _busy ? null : _save,
                  child: Text(_before == null ? l.add : l.save),
                ),
                if (kind == FastFormKind.review) ...[
                  const SizedBox(height: 8),
                  OutlinedButton(
                    key: const ValueKey('fast undo end'),
                    onPressed: _busy
                        ? null
                        : () => context.pop(FastOutcome.undo),
                    child: Text(l.fastingUndoEnd),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
