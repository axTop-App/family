import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/budget/budget.dart';
import '../../core/budget/budget_writer.dart';
import '../../core/look/clock.dart';
import '../../core/money/money.dart';
import '../../core/widgets/common.dart';
import 'budget_providers.dart';
import 'split_expense_form_screen.dart';
import 'split_expenses_screen.dart' show splitMoneyText;

/// "Ausgleich als Einnahme im Budget anlegen?": a payment of a group as
/// income of who received it, with what the server proposes. Nothing is
/// booked without the tap. Pops `true` once it went through.
class SplitIncomeSheet extends ConsumerStatefulWidget {
  const SplitIncomeSheet({
    super.key,
    required this.group,
    required this.payment,
    required this.defaults,
  });

  final int group;
  final SplitPayment payment;
  final SplitIncomeDefaults defaults;

  @override
  ConsumerState<SplitIncomeSheet> createState() => _SplitIncomeSheetState();
}

class _SplitIncomeSheetState extends ConsumerState<SplitIncomeSheet> {
  final _key = const Uuid().v4();
  late final _amount = TextEditingController(
    text: splitShown(
      widget.payment.money.minor.minor,
      widget.payment.money.minor.digits,
    ),
  );
  late final _title = TextEditingController(
    text: context.l10n.splitIncomeEntryTitle(widget.payment.payerName).trim(),
  );
  late int? _account = widget.defaults.accountId;
  late String _category = widget.defaults.category;
  late String _date = widget.defaults.date;
  String? _fault;
  bool _saving = false;

  /// The currency the income is booked in.
  String get _currency => widget.defaults.currencyOf(_account);

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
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

  Future<void> _save() async {
    final l = context.l10n;
    final digits = currencyDigits(_currency);
    final minor = budgetSubscriptionMinor(_amount.text, digits);
    if (minor == null || minor == 0) {
      setState(() => _fault = l.splitFaultAmount(digits));
      return;
    }
    final writer = ref.read(budgetWriterProvider);
    setState(() {
      _saving = true;
      _fault = null;
    });
    final title = _title.text.trim();
    final failure = writer == null
        ? BudgetWriteFailure.signedOut
        : await writer.bookSplitIncome(
            group: widget.group,
            settlement: widget.payment.id,
            body: {
              'title': title.isEmpty
                  ? l.splitIncomeEntryTitle(widget.payment.payerName).trim()
                  : title,
              'amount': splitDecimal(minor, digits),
              'owner_id': widget.defaults.ownerId,
              'account_id': _account,
              if (_category.isNotEmpty) 'category': _category,
              'date': _date,
            },
            key: _key,
          );
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        _saving = false;
        _fault = splitWriteFailureText(l, failure);
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final payment = widget.payment;
    final defaults = widget.defaults;
    // The budget names its own categories in the language of the app.
    final known = ref.watch(budgetHeldProvider).categories;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.splitIncomeTitle, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              l.splitIncomeHint(
                payment.payerName,
                payment.payeeName,
                splitMoneyText(l, payment.money),
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amount,
              decoration: InputDecoration(
                labelText: l.splitAmount,
                suffixText: _currency,
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            if (_currency != payment.money.currency)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  l.splitIncomeCurrency(payment.money.currency),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(l.splitDate),
              subtitle: Text(numericDate(DateTime.parse(_date))),
              trailing: const Icon(Icons.edit_calendar_outlined),
              onTap: _saving ? null : _pickDate,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.person_outline),
              title: Text(l.splitIncomeOwner),
              subtitle: Text(defaults.ownerName),
            ),
            DropdownButtonFormField<int?>(
              initialValue: _account,
              isExpanded: true,
              decoration: InputDecoration(labelText: l.budgetDetailAccount),
              items: [
                DropdownMenuItem(value: null, child: Text(l.budgetNoAccount)),
                for (final account in defaults.accounts)
                  DropdownMenuItem(
                    value: account.id,
                    child: Text(
                      account.currency == null
                          ? account.name
                          : '${account.name} (${account.currency})',
                    ),
                  ),
              ],
              onChanged: (id) => setState(() => _account = id),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              maxLength: 200,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l.splitTitleLabel),
            ),
            DropdownButtonFormField<String>(
              initialValue: defaults.categories.containsKey(_category)
                  ? _category
                  : null,
              isExpanded: true,
              decoration: InputDecoration(labelText: l.budgetDetailCategory),
              items: [
                for (final MapEntry(:key, :value)
                    in defaults.categories.entries)
                  DropdownMenuItem(
                    value: key,
                    child: Text(known[key]?.label ?? value),
                  ),
              ],
              onChanged: (key) => setState(() => _category = key ?? _category),
            ),
            if (_fault case final fault?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  fault,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(l.splitIncomeAdd),
            ),
            TextButton(
              onPressed: _saving ? null : () => Navigator.of(context).pop(),
              child: Text(l.cancel),
            ),
          ],
        ),
      ),
    );
  }
}

/// What the person decided about a payment to take back that is income in
/// the budget: whether the income goes with it.
typedef SplitReverseChoice = ({bool removeIncome});

/// Asks whether a payment with income in the budget is taken back, and the
/// [income] with it. `null` where the person cancels.
Future<SplitReverseChoice?> askSplitReverse(
  BuildContext context, {
  required String detail,
  required SplitLinkedIncome income,
}) => showDialog<SplitReverseChoice>(
  context: context,
  builder: (context) => _SplitReverseDialog(detail: detail, income: income),
);

class _SplitReverseDialog extends StatefulWidget {
  const _SplitReverseDialog({required this.detail, required this.income});

  final String detail;
  final SplitLinkedIncome income;

  @override
  State<_SplitReverseDialog> createState() => _SplitReverseDialogState();
}

class _SplitReverseDialogState extends State<_SplitReverseDialog> {
  bool _remove = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final income = widget.income;
    final amount = splitMoneyText(l, income.money);
    final date = splitDateText(income.date);
    return AlertDialog(
      title: Text(l.splitReversePaymentConfirm),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.detail),
            if (income.edited)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  l.splitIncomeEditedWarning(income.title, amount, date),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            if (income.removable)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _remove,
                onChanged: (on) => setState(() => _remove = on),
                title: Text(
                  income.edited
                      ? l.splitIncomeRemoveEdited(income.title, amount, date)
                      : l.splitIncomeRemove(income.title, amount, date),
                  style: theme.textTheme.bodyMedium,
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(l.splitIncomeKept(income.title, amount, date)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop((removeIncome: _remove)),
          child: Text(l.splitReversePayment),
        ),
      ],
    );
  }
}
