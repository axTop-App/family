import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../../core/budget/budget.dart';
import '../../core/budget/budget_draft.dart' show budgetCentsOf;
import '../../core/budget/budget_writer.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import 'budget_conversion_note.dart';
import 'budget_providers.dart';
import 'budget_screen.dart' show BudgetMonthBar;

/// The plan of the budget: the savings goal and the budget of each
/// category for a month, read with a connection only. Who may change the
/// budget sets, changes and removes them.
class BudgetPlanScreen extends ConsumerStatefulWidget {
  const BudgetPlanScreen({super.key});

  @override
  ConsumerState<BudgetPlanScreen> createState() => _BudgetPlanScreenState();
}

class _BudgetPlanScreenState extends ConsumerState<BudgetPlanScreen> {
  /// The month shown, `YYYY-MM`; `null` for the running one. Starts with
  /// the one the budget page shows.
  late String? _month = ref.read(budgetShownMonthProvider);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final held = ref.watch(budgetHeldProvider);
    final current =
        held.month?.month ??
        budgetMonthOf(ref.watch(budgetTodayProvider), held.startDay);
    final month = _month ?? current;
    final key = (month, ref.watch(budgetScopeProvider));
    final shown = ref.watch(budgetPlanProvider(key));
    final mayWrite = ref.watch(budgetMayWriteProvider);
    final plan = shown.value;

    void go(String to) => setState(() => _month = to == current ? null : to);

    return Scaffold(
      appBar: AppBar(title: Text(l.budgetPlan)),
      floatingActionButton: mayWrite && plan != null
          ? FloatingActionButton(
              tooltip: l.budgetPlanAdd,
              onPressed: () => _add(plan),
              child: const Icon(Icons.add),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          BudgetMonthBar(
            month: month,
            startDay: held.startDay,
            onPrevious: () => go(budgetMonthShift(month, -1)),
            onNext: () => go(budgetMonthShift(month, 1)),
            onCurrent: month == current ? null : () => go(current),
          ),
          ...switch (shown) {
            AsyncData(:final value) => _parts(context, value, mayWrite),
            AsyncError(:final error) => [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Text(
                      budgetFailureOf(error) == BudgetFailure.offline
                          ? l.budgetPlanOffline
                          : budgetFailureText(l, error),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => ref.invalidate(budgetPlanProvider(key)),
                      child: Text(l.retry),
                    ),
                  ],
                ),
              ),
            ],
            _ => [
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
          },
        ],
      ),
    );
  }

  List<Widget> _parts(BuildContext context, BudgetPlan plan, bool mayWrite) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final categories = ref.watch(budgetHeldProvider).categories;
    final savings = plan.savings;
    final prompt = savings == null && mayWrite
        ? Card(
            margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: ListTile(
              leading: const Icon(Icons.savings_outlined),
              title: Text(l.budgetPlanSavingsSet),
              subtitle: Text(l.budgetPlanSavingsSetHint),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _edit(budgetSavingsKey, null),
            ),
          )
        : null;
    return [
      if (!plan.current)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.budgetPlanHistoric,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      if (savings != null)
        _SavingsCard(
          savings: savings,
          onTap: mayWrite
              ? () => _edit(budgetSavingsKey, savings.planned)
              : null,
        ),
      BudgetConversionNote(
        budgetConversionText(l, plan.conversion),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      ),
      SectionHeader(l.budgetPlanCategories),
      if (plan.rows.isEmpty)
        EmptyState(
          icon: Icons.track_changes_outlined,
          title: l.budgetPlanEmpty,
          description: mayWrite ? l.budgetPlanEmptyHint : null,
        ),
      for (final row in plan.rows)
        _PlanRowTile(
          row: row,
          label: budgetCategoryLabel(l, categories, row.category),
          onTap: mayWrite ? () => _edit(row.category, row.planned) : null,
        ),
      ?prompt,
    ];
  }

  /// Sets a budget for a category that has none.
  Future<void> _add(BudgetPlan plan) async {
    final l = context.l10n;
    final planned = {for (final row in plan.rows) row.category};
    final free = [
      for (final category in ref.read(budgetHeldProvider).categories.values)
        if (!category.income && !planned.contains(category.key)) category,
    ];
    if (free.isEmpty) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(l.budgetPlanAllSet)));
      return;
    }
    await _sheet(category: null, planned: null, choices: free);
  }

  /// Changes or removes the budget of [category] (or the savings goal).
  Future<void> _edit(String category, int? planned) =>
      _sheet(category: category, planned: planned, choices: const []);

  Future<void> _sheet({
    required String? category,
    required int? planned,
    required List<BudgetCategory> choices,
  }) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await showModalBottomSheet<_PlanOutcome>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) =>
          _PlanSheet(category: category, planned: planned, choices: choices),
    );
    if (outcome == null || !mounted) return;
    // What was written is read again at once.
    ref.invalidate(budgetPlanProvider);
    messenger.clearSnackBars();
    switch (outcome) {
      case _PlanSaved():
        messenger.showSnackBar(SnackBar(content: Text(l.budgetPlanSaved)));
      case _PlanRemoved(:final category, :final planned):
        messenger.showSnackBar(
          SnackBar(
            content: Text(l.budgetPlanRemoved),
            action: SnackBarAction(
              label: l.undo,
              onPressed: () async {
                final writer = ref.read(budgetWriterProvider);
                final failure = writer == null
                    ? BudgetWriteFailure.signedOut
                    : await writer.setPlan(category, planned);
                if (mounted) ref.invalidate(budgetPlanProvider);
                if (failure != null) {
                  messenger.showSnackBar(
                    SnackBar(content: Text(budgetWriteFailureText(l, failure))),
                  );
                }
              },
            ),
          ),
        );
    }
  }
}

/// How far a part of the plan has come, as a bar; red beyond the plan.
class _Progress extends StatelessWidget {
  const _Progress({required this.ratio, this.alarm = false});

  final double ratio;
  final bool alarm;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // The amounts stand beside it in words; read once.
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: ratio.clamp(0, 1).toDouble(),
          minHeight: 8,
          color: alarm ? scheme.error : null,
        ),
      ),
    );
  }
}

/// Says that a tap changes what it stands beside.
class _Editable extends StatelessWidget {
  const _Editable();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 8),
    child: Icon(
      Icons.edit_outlined,
      size: 18,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}

class _SavingsCard extends ConsumerWidget {
  const _SavingsCard({required this.savings, this.onTap});

  final BudgetSavings savings;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final currency = ref.watch(householdCurrencyProvider).value ?? 'EUR';
    String money(int cents) => budgetAmountText(cents, currency, l.localeName);
    final status = switch (savings.met) {
      null => null,
      true => l.budgetPlanSavingsMet,
      false when savings.actual < 0 => l.budgetPlanSavingsNegative,
      false => l.budgetPlanSavingsShort(
        money(savings.remaining < 0 ? 0 : savings.remaining),
      ),
    };
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l.budgetPlanSavings,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  Text(
                    // The same minus as the amounts.
                    '${(savings.ratio * 100).round()} %'.replaceAll('-', '−'),
                    style: theme.textTheme.titleMedium,
                  ),
                  if (onTap != null) const _Editable(),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                l.budgetPlanOf(money(savings.actual), money(savings.planned)),
              ),
              const SizedBox(height: 8),
              _Progress(
                ratio: savings.ratio,
                alarm: savings.met == false && savings.actual < 0,
              ),
              if (status != null) ...[
                const SizedBox(height: 8),
                Text(
                  status,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: savings.met == true
                        ? theme.colorScheme.primary
                        : savings.actual < 0
                        ? theme.colorScheme.error
                        : null,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanRowTile extends ConsumerWidget {
  const _PlanRowTile({required this.row, required this.label, this.onTap});

  final BudgetPlanRow row;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final currency = ref.watch(householdCurrencyProvider).value ?? 'EUR';
    String money(int cents) => budgetAmountText(cents, currency, l.localeName);
    final over = row.over;
    final foot = switch (over) {
      null => null,
      true => l.budgetPlanOverBy(money(-row.remaining)),
      false => l.budgetPlanLeft(money(row.remaining < 0 ? 0 : row.remaining)),
    };
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
                Text(l.budgetPlanOf(money(row.actual), money(row.planned))),
                if (onTap != null) const _Editable(),
              ],
            ),
            const SizedBox(height: 6),
            _Progress(ratio: row.ratio, alarm: over == true),
            if (foot != null) ...[
              const SizedBox(height: 4),
              Text(
                foot,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: over == true ? theme.colorScheme.error : null,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// What came of the sheet of a budget.
sealed class _PlanOutcome {
  const _PlanOutcome();
}

class _PlanSaved extends _PlanOutcome {
  const _PlanSaved();
}

class _PlanRemoved extends _PlanOutcome {
  const _PlanRemoved(this.category, this.planned);

  final String category;

  /// What it was, for „Rückgängig“.
  final int planned;
}

/// Sets the budget of a category, chosen among [choices] where [category]
/// is `null`, or the savings goal; removes one that is set.
class _PlanSheet extends ConsumerStatefulWidget {
  const _PlanSheet({
    required this.category,
    required this.planned,
    required this.choices,
  });

  final String? category;
  final int? planned;
  final List<BudgetCategory> choices;

  @override
  ConsumerState<_PlanSheet> createState() => _PlanSheetState();
}

class _PlanSheetState extends ConsumerState<_PlanSheet> {
  late final _amount = TextEditingController(
    text: widget.planned == null ? '' : _plain(widget.planned!),
  );
  late String? _category =
      widget.category ??
      (widget.choices.isEmpty ? null : widget.choices.first.key);
  String? _error;
  var _busy = false;

  static String _plain(int cents) =>
      '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')}';

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = context.l10n;
    final category = _category;
    final cents = budgetCentsOf(_amount.text);
    if (category == null) return;
    if (cents == null || cents <= 0) {
      setState(() => _error = l.budgetPlanAmountInvalid);
      return;
    }
    final writer = ref.read(budgetWriterProvider);
    if (writer == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final failure = await writer.setPlan(category, cents);
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        _busy = false;
        _error = budgetWriteFailureText(l, failure);
      });
      return;
    }
    Navigator.of(context).pop(const _PlanSaved());
  }

  Future<void> _remove() async {
    final l = context.l10n;
    final category = _category;
    final planned = widget.planned;
    final writer = ref.read(budgetWriterProvider);
    if (category == null || planned == null || writer == null || _busy) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final failure = await writer.removePlan(category);
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        _busy = false;
        _error = budgetWriteFailureText(l, failure);
      });
      return;
    }
    Navigator.of(context).pop(_PlanRemoved(category, planned));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final categories = ref.watch(budgetHeldProvider).categories;
    final currency = ref.watch(householdCurrencyProvider).value ?? 'EUR';
    final savings = widget.category == budgetSavingsKey;
    final title = savings
        ? l.budgetPlanSavings
        : widget.category == null
        ? l.budgetPlanAdd
        : budgetCategoryLabel(l, categories, widget.category!);
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: theme.textTheme.titleLarge),
          const SizedBox(height: 12),
          if (savings) ...[
            Text(l.budgetPlanSavingsHint, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 12),
          ],
          if (widget.category == null) ...[
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: InputDecoration(labelText: l.budgetDetailCategory),
              items: [
                for (final choice in widget.choices)
                  DropdownMenuItem(
                    value: choice.key,
                    child: Text(choice.label),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _category = value),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _amount,
            autofocus: true,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: l.budgetPlanAmount,
              suffixText: NumberFormat.simpleCurrency(
                locale: l.localeName,
                name: currency,
              ).currencySymbol,
              errorText: _error,
              errorMaxLines: 3,
            ),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (widget.planned != null)
                TextButton.icon(
                  onPressed: _busy ? null : _remove,
                  icon: const Icon(Icons.delete_outline),
                  label: Text(l.budgetPlanRemove),
                ),
              const Spacer(),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: Text(l.save),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
