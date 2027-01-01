import 'package:material_ui/material_ui.dart';

import '../../core/budget/budget_conversion.dart';
import '../../core/look/clock.dart';
import '../../l10n/app_localizations.dart';
import 'budget_providers.dart';

String _amounts(AppLocalizations l, BudgetConversion conversion) => [
  for (final part in conversion.amounts)
    budgetAmountText(part.cents, part.currency, l.localeName, sign: true),
].join(' · ');

/// What is converted in a sum and what it lacks; empty where every amount is
/// in the currency of the household.
String budgetConversionText(AppLocalizations l, BudgetConversion? conversion) {
  if (conversion == null) return '';
  final missing = _amounts(l, conversion);
  return [
    if (conversion.ratesAt case final at? when conversion.approx)
      l.budgetNetWorthApprox(numericDate(at.toLocal())),
    if (missing.isNotEmpty) l.budgetMissingRate(missing),
  ].join('. ');
}

/// The same for the time a sum is compared with, named by [headed]: what
/// lacks there reads as a change that never was. Empty where [current] says
/// the same of the rates already.
String budgetPreviousConversionText(
  AppLocalizations l,
  BudgetConversion? previous,
  String Function(String text) headed, {
  required BudgetConversion? current,
}) {
  final text = budgetConversionText(l, previous);
  if (text.isEmpty ||
      (previous!.amounts.isEmpty && (current?.approx ?? false))) {
    return '';
  }
  return headed(text);
}

/// The sentence under a sum; nothing where there is none.
class BudgetConversionNote extends StatelessWidget {
  const BudgetConversionNote(
    this.text, {
    super.key,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 12),
  });

  final String text;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    if (text.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
