import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../../core/budget/budget.dart';
import '../../core/budget/budget_draft.dart';
import '../../core/budget/budget_writer.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/share/file_out.dart';
import '../../core/share/page_out.dart' show OutOutcome;
import '../../core/time/clock.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'budget_providers.dart';

/// For an entry of a series: this one alone, or the series.
enum BudgetScopeChoice { entry, series }

/// Asks what a change to an entry of a series is for, as the web app does.
/// [note] stands above the choices; `null` where the person cancels.
Future<BudgetScopeChoice?> askBudgetScope(
  BuildContext context, {
  required String title,
  required String series,
  String? note,
  bool danger = false,
}) => showModalBottomSheet<BudgetScopeChoice>(
  context: context,
  showDragHandle: true,
  builder: (context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: theme.textTheme.titleLarge),
            if (note != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  note,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: () =>
                  Navigator.of(context).pop(BudgetScopeChoice.entry),
              child: Text(l.budgetScopeEntry),
            ),
            const SizedBox(height: 8),
            FilledButton.tonal(
              style: danger
                  ? FilledButton.styleFrom(
                      backgroundColor: scheme.errorContainer,
                      foregroundColor: scheme.onErrorContainer,
                    )
                  : null,
              onPressed: () =>
                  Navigator.of(context).pop(BudgetScopeChoice.series),
              child: Text(series),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
            ),
          ],
        ),
      ),
    );
  },
);

/// Deletes [entry] after asking; for an entry of a series after asking
/// whether alone or with its series. Answers whether it is gone.
Future<bool> deleteBudgetEntry(
  BuildContext context,
  WidgetRef ref,
  BudgetEntry entry,
) async {
  final l = context.l10n;
  var series = false;
  if (entry.series) {
    final scope = await askBudgetScope(
      context,
      title: l.budgetScopeDelete,
      series: l.budgetScopeWhole,
      // Deleting the first entry alone ends the series (#1544 of the web
      // app): what it made stays as entries of their own.
      note: entry.seriesStart ? l.budgetDeleteFirstHint : null,
      danger: true,
    );
    if (scope == null) return false;
    series = scope == BudgetScopeChoice.series;
  } else {
    final sure = await confirmAction(
      context,
      // The payment of a loan goes with its entry.
      title: entry.transfer
          ? l.budgetTransferDeleteTitle
          : entry.loan
          ? l.budgetLoanPaymentDeleteConfirm
          : l.budgetDeleteTitle,
      detail: entry.transfer ? l.budgetTransferDeleteDetail : null,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure) return false;
  }
  final writer = ref.read(budgetWriterProvider);
  final failure = writer == null
      ? BudgetWriteFailure.signedOut
      : await writer.delete(entry.id!, series: series);
  if (!context.mounted) return failure == null;
  if (failure != null) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(budgetActionFailureText(l, failure))),
    );
    return false;
  }
  return true;
}

/// Opens the form of the transfer [entry] is a side of. As the web app
/// does, it reads the transfer first: the form shows the side that leaves,
/// whichever was tapped, and knows the rhythm of its series. Call it once
/// the sheet that offered it is closed: what it says shows on the page.
Future<void> editBudgetTransfer(
  GoRouter router,
  ScaffoldMessengerState messenger,
  ProviderContainer container,
  AppLocalizations l,
  BudgetEntry entry,
) async {
  final reader = container.read(budgetReaderProvider);
  BudgetTransferRead? read;
  var failure = reader == null ? BudgetWriteFailure.signedOut : null;
  if (reader != null) {
    try {
      read = await reader.transfer(entry.id!);
    } on Object catch (error) {
      failure = budgetWriteFailureOf(error);
    }
  }
  if (failure != null) {
    // What the month shows is not what the server holds.
    if (failure == BudgetWriteFailure.gone) {
      unawaited(container.read(budgetRefreshProvider)());
    }
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(budgetActionFailureText(l, failure))),
      );
    return;
  }
  unawaited(router.push('/more/budget/edit', extra: read));
}

/// Books the expected [entry]: with the amount and day the person gives.
/// Answers whether it went through.
Future<bool> bookBudgetEntry(BuildContext context, BudgetEntry entry) async =>
    await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => BudgetBookSheet(entry: entry),
    ) ??
    false;

class BudgetBookSheet extends ConsumerStatefulWidget {
  const BudgetBookSheet({super.key, required this.entry});

  final BudgetEntry entry;

  @override
  ConsumerState<BudgetBookSheet> createState() => _BudgetBookSheetState();
}

class _BudgetBookSheetState extends ConsumerState<BudgetBookSheet> {
  late final _amount = TextEditingController(
    text: budgetCentsText(widget.entry.cents),
  );
  late String _date = widget.entry.date;
  bool _saving = false;
  bool _showFault = false;
  BudgetWriteFailure? _failure;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final day = DateTime.parse(_date);
    final picked = await showDatePicker(
      context: context,
      initialDate: day,
      firstDate: DateTime(day.year - 30),
      lastDate: DateTime(day.year + 30),
    );
    if (picked == null || !mounted) return;
    setState(() => _date = dayKey(picked));
  }

  Future<void> _book() async {
    final cents = budgetCentsOf(_amount.text);
    if (cents == null || cents <= 0) {
      setState(() => _showFault = true);
      return;
    }
    final writer = ref.read(budgetWriterProvider);
    if (writer == null) {
      setState(() => _failure = BudgetWriteFailure.signedOut);
      return;
    }
    setState(() {
      _saving = true;
      _failure = null;
    });
    final sign = widget.entry.income ? 1 : -1;
    final failure = await writer.confirm(
      widget.entry.id!,
      amount: sign * cents / 100,
      date: _date,
    );
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _saving = false;
      _failure = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final currency = ref.watch(householdCurrencyProvider).value ?? 'EUR';
    final failure = _failure;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.budgetBookTitle, style: theme.textTheme.titleLarge),
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 16),
              child: Text(widget.entry.title),
            ),
            TextField(
              controller: _amount,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: InputDecoration(
                labelText: l.budgetAmount,
                suffixText: NumberFormat.simpleCurrency(
                  locale: l.localeName,
                  name: currency,
                ).currencySymbol,
                border: const OutlineInputBorder(),
                errorText: _showFault ? l.budgetFaultAmount : null,
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(l.budgetDetailDate),
              subtitle: Text(numericDate(DateTime.parse(_date))),
              trailing: const Icon(Icons.edit_calendar_outlined),
              onTap: _saving ? null : _pickDate,
            ),
            if (failure != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  budgetWriteFailureText(l, failure),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            FilledButton(
              onPressed: _saving ? null : _book,
              child: Text(l.budgetBook),
            ),
          ],
        ),
      ),
    );
  }
}

/// Whether a month is being exported: a second tap waits.
var _exporting = false;

/// The month the budget page shows.
String _shownMonth(WidgetRef ref) =>
    ref.read(budgetShownMonthProvider) ??
    ref.read(budgetHeldProvider).month?.month ??
    budgetMonthOf(ref.read(clockProvider));

/// Reads the month the budget page shows as the CSV file of the server, in
/// the view chosen, and hands it to the share menu of the system.
Future<void> exportBudgetMonth(BuildContext context, WidgetRef ref) =>
    _exportBudget(context, ref, month: _shownMonth(ref));

/// Asks for a first and a last day, the shown month to begin with, and
/// hands the CSV file of these days to the share menu.
Future<void> exportBudgetRange(BuildContext context, WidgetRef ref) async {
  final month = _shownMonth(ref);
  final first = DateTime(
    int.parse(month.substring(0, 4)),
    int.parse(month.substring(5, 7)),
  );
  final now = ref.read(clockProvider);
  final range = await showDateRangePicker(
    context: context,
    firstDate: DateTime(2000),
    lastDate: DateTime(now.year + 5, 12, 31),
    initialDateRange: DateTimeRange(
      start: first,
      end: DateTime(first.year, first.month + 1, 0),
    ),
  );
  if (range == null || !context.mounted) return;
  String day(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
  await _exportBudget(
    context,
    ref,
    range: (from: day(range.start), to: day(range.end)),
  );
}

Future<void> _exportBudget(
  BuildContext context,
  WidgetRef ref, {
  String? month,
  ({String from, String to})? range,
}) async {
  final reader = ref.read(budgetReaderProvider);
  if (reader == null || _exporting) return;
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final scope = ref.read(budgetScopeProvider);
  final out = ref.read(fileOutProvider);
  void say(String text) => messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));
  _exporting = true;
  try {
    final List<int> bytes;
    try {
      bytes = range != null
          ? await reader.exportRange(range.from, range.to, scope)
          : await reader.export(month!, scope);
    } on Object catch (error) {
      say(
        budgetFailureOf(error) == BudgetFailure.offline
            ? l.budgetExportOffline
            : budgetFailureText(l, error),
      );
      return;
    }
    // The names the server gives its files.
    final name = range != null
        ? 'budget-${range.from}_${range.to}.csv'
        : 'budget-$month.csv';
    final outcome = await out.shareFile(name, bytes, 'text/csv');
    if (outcome == OutOutcome.done) return;
    say(
      outcome == OutOutcome.noApp ? l.budgetExportNoApp : l.budgetExportFailed,
    );
  } finally {
    _exporting = false;
  }
}
