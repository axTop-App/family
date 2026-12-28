import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/household_region.dart' show householdCurrencies;
import '../../core/account/own_account.dart' show ownColors;
import '../../core/budget/budget.dart';
import '../../core/budget/budget_writer.dart';
import '../../core/money/money.dart' show currencyDigits;
import '../../core/widgets/common.dart';
import '../../core/widgets/name_sheet.dart';
import '../../l10n/app_localizations.dart';
import 'budget_categories_screen.dart' show BudgetOrderList;
import 'budget_providers.dart';
import 'budget_subscriptions_screen.dart'
    show budgetSubscriptionCategoryName, budgetSubscriptionPaymentName;

/// What the sheet of a category of subscriptions ([category]) or of a way
/// of paying for them says about [failure].
NameSheetRefusal? budgetSubscriptionChoiceRefusal(
  AppLocalizations l,
  BudgetWriteFailure? failure, {
  required bool category,
}) => switch (failure) {
  null => null,
  BudgetWriteFailure.nameTaken => (
    text: category
        ? l.budgetSubscriptionCategoryExists
        : l.budgetSubscriptionMethodExists,
    taken: true,
  ),
  BudgetWriteFailure.gone => (
    text: category
        ? l.budgetSubscriptionMetaCategoryGone
        : l.budgetSubscriptionMetaMethodGone,
    taken: false,
  ),
  final other => (text: budgetWriteFailureText(l, other), taken: false),
};

/// The categories and the ways of paying the subscription form offers, in
/// their order, each with how many subscriptions carry it; with the right
/// to write, to file, rename, colour, delete and order them.
class BudgetSubscriptionMetaScreen extends ConsumerStatefulWidget {
  const BudgetSubscriptionMetaScreen({super.key});

  @override
  ConsumerState<BudgetSubscriptionMetaScreen> createState() =>
      _BudgetSubscriptionMetaScreenState();
}

class _BudgetSubscriptionMetaScreenState
    extends ConsumerState<BudgetSubscriptionMetaScreen> {
  bool _methods = false;

  /// Reads the choices again, and the subscriptions with their names.
  void _reload() => ref
    ..invalidate(budgetSubscriptionMetaProvider)
    ..invalidate(budgetSubscriptionsProvider);

  String _name(AppLocalizations l, BudgetSubscriptionChoice choice) => _methods
      ? budgetSubscriptionPaymentName(l, choice.labelKey, choice.name)
      : budgetSubscriptionCategoryName(l, choice.labelKey, choice.name);

  Future<void> _open([BudgetSubscriptionChoice? choice]) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final category = !_methods;
    final shown = choice == null ? '' : _name(l, choice);
    var color = choice?.color ?? budgetSubscriptionColorDefault;
    var deleted = false;
    NameSheetRefusal? refusal(BudgetWriteFailure? failure) {
      if (failure == BudgetWriteFailure.gone) _reload();
      return budgetSubscriptionChoiceRefusal(l, failure, category: category);
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => NameSheet(
        title: switch ((choice == null, category)) {
          (true, true) => l.categoryManagerNew,
          (true, false) => l.budgetSubscriptionNewMethod,
          (false, true) => l.budgetSubscriptionEditCategory,
          (false, false) => l.budgetSubscriptionEditMethod,
        },
        name: shown,
        // A name the app translates is gone for good once it changes.
        askBeforeRename: choice?.labelKey != null,
        renameTitle: category ? null : l.budgetSubscriptionMethodRenameTitle,
        colors: category
            ? [budgetSubscriptionColorDefault, ...ownColors]
            : const [],
        color: category ? color : null,
        colorLabel: l.budgetSubscriptionBrandColor,
        onColor: (tone) => color = tone,
        onSave: (name, key) async {
          final writer = ref.read(budgetWriterProvider);
          if (writer == null) return refusal(BudgetWriteFailure.signedOut);
          return refusal(
            await writer.saveSubscriptionChoice(
              category: category,
              id: choice?.id,
              // The translated name unchanged keeps the one it is stored
              // under, and with it the translation.
              name: choice != null && name == shown ? choice.name : name,
              color: category ? color : null,
              key: key,
            ),
          );
        },
        onDelete: choice == null
            ? null
            : () async {
                final writer = ref.read(budgetWriterProvider);
                if (writer == null) {
                  return refusal(BudgetWriteFailure.signedOut);
                }
                final failure = await writer.deleteSubscriptionChoice(
                  category: category,
                  id: choice.id,
                );
                deleted = failure == null;
                return refusal(failure);
              },
        deleteTitle: category
            ? l.contactCategoryDeleteTitle(shown)
            : l.budgetSubscriptionMethodDeleteTitle(shown),
        deleteBody: [
          if ((choice?.usage ?? 0) > 0)
            l.budgetSubscriptionMetaInUse(choice!.usage),
          category
              ? l.budgetSubscriptionCategoryDeleteDetail
              : l.budgetSubscriptionMethodDeleteDetail,
        ].join(' '),
      ),
    );
    if (!mounted) return;
    _reload();
    if (!deleted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          category
              ? l.categoryManagerDeleted
              : l.budgetSubscriptionMethodDeleted,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final read = ref.watch(budgetSubscriptionMetaProvider);
    final meta = read.hasError ? null : read.value;
    final writer = ref.watch(budgetWriterProvider);
    final mayWrite = ref.watch(budgetMayWriteProvider) && writer != null;
    return Scaffold(
      appBar: AppBar(title: Text(l.budgetSubscriptionMetaTitle)),
      floatingActionButton: mayWrite && meta != null
          ? FloatingActionButton.extended(
              onPressed: _open,
              icon: const Icon(Icons.add),
              label: Text(
                _methods ? l.budgetSubscriptionNewMethod : l.categoryManagerNew,
              ),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: false, label: Text(l.budgetCategories)),
                  ButtonSegment(
                    value: true,
                    label: Text(l.budgetSubscriptionPaymentMethods),
                  ),
                ],
                selected: {_methods},
                onSelectionChanged: (choice) =>
                    setState(() => _methods = choice.first),
              ),
            ),
          ),
          Expanded(
            child: meta == null
                ? _waiting(context, read.error)
                : _list(context, meta, mayWrite),
          ),
        ],
      ),
    );
  }

  Widget _list(
    BuildContext context,
    BudgetSubscriptionMeta meta,
    bool mayWrite,
  ) {
    final l = context.l10n;
    final category = !_methods;
    final choices = category ? meta.categories : meta.paymentMethods;
    final byKey = {for (final c in choices) '${c.id}': c};
    return BudgetOrderList(
      key: ValueKey(_methods),
      items: [
        for (final choice in choices)
          (
            key: '${choice.id}',
            label: _name(l, choice),
            detail: l.budgetSubscriptionMetaUsage(choice.usage),
          ),
      ],
      hint: mayWrite ? l.budgetSubscriptionMetaHint : null,
      mayWrite: mayWrite,
      leading: category
          ? (key) => _Dot(byKey[key]?.color ?? budgetSubscriptionColorDefault)
          : null,
      onTap: mayWrite
          ? (key) {
              if (byKey[key] case final choice?) _open(choice);
            }
          : null,
      onReorder: (keys) async {
        final writer = ref.read(budgetWriterProvider);
        if (writer == null) return BudgetWriteFailure.signedOut;
        final failure = await writer.reorderSubscriptionChoices(
          category: category,
          ids: [for (final key in keys) int.parse(key)],
        );
        if (failure == null && mounted) _reload();
        return failure;
      },
    );
  }

  Widget _waiting(BuildContext context, Object? error) {
    final l = context.l10n;
    if (error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    // The full width, else the column hugs its text at the left edge.
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Text(
            budgetFailureOf(error) == BudgetFailure.offline
                ? l.budgetSubscriptionsOffline
                : budgetFailureText(l, error),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => ref.invalidate(budgetSubscriptionMetaProvider),
            child: Text(l.retry),
          ),
        ],
      ),
    );
  }
}

/// The colour of a category, as a dot before its line.
class _Dot extends StatelessWidget {
  const _Dot(this.hex);

  final String hex;

  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 20,
    decoration: BoxDecoration(
      color: parseHexColor(hex, fallback: const Color(0xFF0F766E)),
      shape: BoxShape.circle,
    ),
  );
}

/// Opens the settings of subscriptions as [all] has them: what they may
/// cost a month and the currency the page sums them up in.
Future<void> openBudgetSubscriptionSettings(
  BuildContext context,
  BudgetSubscriptions all,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (context) => BudgetSubscriptionSettingsSheet(
    budget: all.monthlyBudget,
    currency: all.baseCurrency,
  ),
);

/// What subscriptions may cost a month and the currency they are summed
/// up in, to change with a connection.
class BudgetSubscriptionSettingsSheet extends ConsumerStatefulWidget {
  const BudgetSubscriptionSettingsSheet({
    super.key,
    required this.budget,
    required this.currency,
  });

  /// In hundredths of [currency]; 0 for none.
  final int budget;
  final String currency;

  @override
  ConsumerState<BudgetSubscriptionSettingsSheet> createState() =>
      _BudgetSubscriptionSettingsSheetState();
}

class _BudgetSubscriptionSettingsSheetState
    extends ConsumerState<BudgetSubscriptionSettingsSheet> {
  late final _amount = TextEditingController(
    text: widget.budget == 0
        ? ''
        : budgetSubscriptionShown(widget.budget, widget.currency),
  );
  late String _currency = widget.currency;
  String? _fault;
  String? _message;
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final l = context.l10n;
    final digits = currencyDigits(_currency);
    final text = _amount.text.trim();
    final minor = text.isEmpty ? 0 : budgetSubscriptionMinor(text, digits);
    if (minor == null) {
      setState(() => _fault = l.budgetSubscriptionFaultAmount(digits));
      return;
    }
    var scale = 1;
    for (var i = 0; i < digits; i++) {
      scale *= 10;
    }
    final writer = ref.read(budgetWriterProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    // Outlives the page: the subscriptions below it show the budget too.
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() {
      _busy = true;
      _message = null;
    });
    final failure = writer == null
        ? BudgetWriteFailure.signedOut
        : await writer.saveSubscriptionSettings(
            budget: digits == 0 ? minor : minor / scale,
            currency: _currency,
          );
    if (failure == null) container.invalidate(budgetSubscriptionsProvider);
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        _busy = false;
        _message = budgetWriteFailureText(l, failure);
      });
      return;
    }
    navigator.pop();
    messenger.showSnackBar(
      SnackBar(content: Text(l.budgetSubscriptionSettingsSaved)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final message = _message;
    return Padding(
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
              l.budgetSubscriptionSettings,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amount,
              readOnly: _busy,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() => _fault = null),
              decoration: InputDecoration(
                labelText: l.budgetSubscriptionMonthlyBudget,
                suffixText: _currency,
                helperText: l.budgetSubscriptionBudgetHint,
                errorText: _fault,
                errorMaxLines: 3,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _currency,
              decoration: InputDecoration(
                labelText: l.budgetSubscriptionBaseCurrency,
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final code in {...householdCurrencies, widget.currency})
                  DropdownMenuItem(value: code, child: Text(code)),
              ],
              onChanged: _busy
                  ? null
                  : (code) => setState(() {
                      if (code != null) _currency = code;
                      _fault = null;
                    }),
            ),
            if (message != null) ...[
              const SizedBox(height: 12),
              Text(message, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                const Spacer(),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else
                  FilledButton(onPressed: _save, child: Text(l.save)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
