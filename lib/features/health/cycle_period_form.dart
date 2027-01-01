import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/health/cycle.dart';
import '../../core/health/health_failure.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import 'cycle_parts.dart';
import 'health_providers.dart';

/// What came of a cycle form.
enum CycleOutcome {
  saved,

  /// The person asked to delete; the part deletes after a time to undo.
  delete,

  /// It was gone on the server.
  gone,
}

/// What the form for a period gets.
class CyclePeriodArgs {
  const CyclePeriodArgs({
    required this.today,
    required this.periods,
    required this.defaultVisibility,
    this.period,
  });

  /// The household's today, `YYYY-MM-DD`.
  final String today;

  /// The person's periods, for the warning about overlaps.
  final List<CyclePeriod> periods;
  final String defaultVisibility;

  /// The period to change; `null` for a new one.
  final CyclePeriod? period;
}

/// Records a past period or changes one.
class CyclePeriodForm extends ConsumerStatefulWidget {
  const CyclePeriodForm({super.key, required this.args});

  final CyclePeriodArgs args;

  @override
  ConsumerState<CyclePeriodForm> createState() => _CyclePeriodFormState();
}

class _CyclePeriodFormState extends ConsumerState<CyclePeriodForm> {
  late String _start;
  String? _end;
  late String _visibility;
  late final TextEditingController _note;
  var _busy = false;
  String? _error;

  CyclePeriod? get _before => widget.args.period;

  @override
  void initState() {
    super.initState();
    final before = _before;
    _start = before?.start ?? widget.args.today;
    _end = before?.end;
    _visibility = before?.visibility ?? widget.args.defaultVisibility;
    _note = TextEditingController(text: before?.note ?? '');
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  bool get _endBeforeStart => _end != null && _end!.compareTo(_start) < 0;

  Future<String?> _pick(String? current, {String? from}) async {
    FocusScope.of(context).unfocus();
    final today = cycleDay(widget.args.today)!;
    final at = cycleDay(current ?? from ?? widget.args.today)!;
    final day = await showDatePicker(
      context: context,
      initialDate: DateTime(at.year, at.month, at.day),
      firstDate: DateTime(1900),
      lastDate: DateTime(today.year + 1, 12, 31),
    );
    return day == null
        ? null
        : cycleKey(DateTime.utc(day.year, day.month, day.day));
  }

  Future<void> _save() async {
    if (_busy || _endBeforeStart) return;
    final client = ref.read(cycleClientProvider);
    if (client == null) return;
    final l = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final before = _before;
      if (before == null) {
        await client.addPeriod(
          start: _start,
          end: _end,
          note: _note.text,
          visibility: _visibility,
        );
      } else {
        // The whole period, as the web app sends it: an end taken away
        // lets the period run again.
        await client.changePeriod(before, {
          'start_date': _start,
          'end_date': _end,
          'note': _note.text.trim().isEmpty ? null : _note.text.trim(),
          'visibility': _visibility,
        });
      }
      if (mounted) context.pop(CycleOutcome.saved);
    } on CycleException catch (e) {
      if (!mounted) return;
      if (e.failure == HealthFailure.gone) {
        context.pop(CycleOutcome.gone);
        return;
      }
      setState(() {
        _busy = false;
        _error = healthFailureText(l, e.failure);
      });
    }
  }

  Widget _date({
    required String keyName,
    required String label,
    required String? value,
    required VoidCallback onTap,
    Widget? clear,
  }) => InkWell(
    key: ValueKey(keyName),
    onTap: _busy ? null : onTap,
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: clear ?? const Icon(Icons.event_outlined),
      ),
      child: Text(value == null ? '' : numericDateOfKey(value)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final before = _before;
    final warnings = [
      if (_start.compareTo(widget.args.today) > 0) l.cyclePeriodWarningFuture,
      if (!_endBeforeStart &&
          cycleOverlaps(_start, _end, widget.args.periods, except: before?.id))
        l.cyclePeriodWarningOverlap,
    ];
    return UnsavedGuard(
      held: () => [_note.text, _start, _end, _visibility],
      fields: [_note],
      busy: _busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(before == null ? l.cyclePeriodAdd : l.cyclePeriodEdit),
          actions: [
            if (before != null)
              IconButton(
                key: const ValueKey('cycle period delete'),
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
            padding: const EdgeInsets.all(16),
            children: [
              _date(
                keyName: 'cycle period start',
                label: l.cycleFieldStartDate,
                value: _start,
                onTap: () async {
                  final day = await _pick(_start);
                  if (day != null && mounted) setState(() => _start = day);
                },
              ),
              const SizedBox(height: 16),
              _date(
                keyName: 'cycle period end',
                label: l.cycleFieldEndDate,
                value: _end,
                onTap: () async {
                  final day = await _pick(_end, from: _start);
                  if (day != null && mounted) setState(() => _end = day);
                },
                clear: _end == null
                    ? null
                    : IconButton(
                        key: const ValueKey('cycle period end clear'),
                        tooltip: l.eventRemoveEnd,
                        onPressed: () => setState(() => _end = null),
                        icon: const Icon(Icons.clear),
                      ),
              ),
              if (_endBeforeStart)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    l.cycleEndBeforeStart,
                    key: const ValueKey('cycle period error'),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              for (final warning in warnings)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    key: const ValueKey('cycle period warning'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(warning)),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              CycleVisibilityField(
                value: _visibility,
                onChanged: (value) => setState(() => _visibility = value),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('cycle period note'),
                controller: _note,
                minLines: 2,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(cycleNoteMax),
                ],
                decoration: InputDecoration(labelText: l.cycleFieldNote),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    _error!,
                    key: const ValueKey('cycle period failed'),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              const SizedBox(height: 24),
              FilledButton(
                key: const ValueKey('cycle period save'),
                onPressed: _busy || _endBeforeStart ? null : _save,
                child: Text(before == null ? l.add : l.save),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Sichtbarkeit": private or the family.
class CycleVisibilityField extends StatelessWidget {
  const CycleVisibilityField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
  });

  final String value;
  final ValueChanged<String> onChanged;

  /// Instead of "Sichtbarkeit".
  final String? label;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return DropdownButtonFormField<String>(
      key: const ValueKey('cycle visibility'),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label ?? l.healthMedVisibility),
      items: [
        DropdownMenuItem(
          value: 'private',
          child: Text(l.healthVisibilityPrivate),
        ),
        DropdownMenuItem(
          value: 'family',
          child: Text(l.healthVisibilityFamily),
        ),
      ],
      onChanged: (chosen) {
        if (chosen != null) onChanged(chosen);
      },
    );
  }
}
