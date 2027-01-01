import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/budget/budget.dart';
import '../../core/budget/budget_writer.dart';
import '../../core/look/clock.dart';
import '../../core/widgets/common.dart';
import 'budget_providers.dart';

/// "Diese Serie endet am …": the last day the series of [entry] books on,
/// from any of its entries. Answers whether the server took it.
Future<bool> endBudgetSeries(BuildContext context, BudgetEntry entry) async =>
    await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => BudgetSeriesEndSheet(entry: entry),
    ) ??
    false;

class BudgetSeriesEndSheet extends ConsumerStatefulWidget {
  const BudgetSeriesEndSheet({super.key, required this.entry});

  final BudgetEntry entry;

  @override
  ConsumerState<BudgetSeriesEndSheet> createState() =>
      _BudgetSeriesEndSheetState();
}

class _BudgetSeriesEndSheetState extends ConsumerState<BudgetSeriesEndSheet> {
  /// The end the series has, else the day of the entry, never before the
  /// series begins.
  late String? _end = () {
    final from = widget.entry.seriesFrom;
    final day = widget.entry.seriesEnd ?? widget.entry.date;
    return from != null && day.compareTo(from) < 0 ? from : day;
  }();
  bool _saving = false;
  BudgetWriteFailure? _failure;

  Future<void> _pick() async {
    final from = widget.entry.seriesFrom;
    final day = DateTime.parse(_end ?? from ?? widget.entry.date);
    final picked = await showDatePicker(
      context: context,
      initialDate: day,
      firstDate: from == null ? DateTime(day.year - 30) : DateTime.parse(from),
      lastDate: DateTime(day.year + 30),
    );
    if (picked == null || !mounted) return;
    setState(() => _end = dayKey(picked));
  }

  Future<void> _save() async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final writer = ref.read(budgetWriterProvider);
    setState(() {
      _saving = true;
      _failure = null;
    });
    var running = true;
    final failure = writer == null
        ? BudgetWriteFailure.signedOut
        : await writer.update(
            widget.entry.id!,
            {'end_date': _end},
            series: true,
            answered: (answer) {
              final data = answer is Map<String, dynamic>
                  ? answer['data']
                  : null;
              // A series that was switched off has nothing to end.
              running = data is! Map || data['series'] != null;
            },
          );
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        _saving = false;
        _failure = failure;
      });
      return;
    }
    Navigator.of(context).pop(true);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            running ? l.budgetSeriesSaved : l.budgetSeriesEndNotRunning,
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final from = widget.entry.seriesFrom;
    final failure = _failure;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.budgetSeriesEndTitle, style: theme.textTheme.titleLarge),
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              child: Text(widget.entry.title),
            ),
            BudgetSeriesEndTile(
              end: _end,
              onPick: _saving ? null : _pick,
              onClear: _saving ? null : () => setState(() => _end = null),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                l.budgetSeriesEndOnHint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            if (failure != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  failure == BudgetWriteFailure.endBeforeStart && from != null
                      ? l.budgetSeriesEndEarlyDay(
                          numericDate(DateTime.parse(from)),
                        )
                      : budgetWriteFailureText(l, failure),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(l.save),
            ),
          ],
        ),
      ),
    );
  }
}

/// The last day of a series, to choose or to take away.
class BudgetSeriesEndTile extends StatelessWidget {
  const BudgetSeriesEndTile({
    super.key,
    required this.end,
    required this.onPick,
    required this.onClear,
  });

  /// `YYYY-MM-DD`; `null` without an end.
  final String? end;
  final VoidCallback? onPick;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final day = end;
    return ListTile(
      key: const ValueKey('budget series end'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.event_busy_outlined),
      title: Text(l.budgetSeriesEndsOn),
      subtitle: Text(
        day == null ? l.budgetSeriesEndNone : numericDate(DateTime.parse(day)),
      ),
      trailing: day == null
          ? const Icon(Icons.edit_calendar_outlined)
          : IconButton(
              tooltip: l.budgetSeriesEndClear,
              onPressed: onClear,
              icon: const Icon(Icons.close),
            ),
      onTap: onPick,
    );
  }
}
