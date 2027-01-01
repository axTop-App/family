/// The plan of the budget: what each category of expenses may cost in a
/// month and what the month should save, with how far the month has come.
library;

import 'budget_conversion.dart';

/// The key under which the server keeps the savings goal.
const budgetSavingsKey = '__savings__';

int _cents(Object? value) =>
    value is num && value.isFinite ? (value * 100).round() : 0;

/// The budget of a category in a month.
class BudgetPlanRow {
  const BudgetPlanRow({
    required this.category,
    required this.planned,
    required this.actual,
    this.over,
  });

  final String category;

  /// In cents.
  final int planned;

  /// What was spent, in cents.
  final int actual;

  /// Whether more was spent than planned; `null` for a month other than the
  /// running one, which the plan of today does not judge.
  final bool? over;

  /// What is left, in cents; below zero where more was spent.
  int get remaining => planned - actual;

  /// How much of the budget is spent: 1 for all of it.
  double get ratio => planned > 0 ? actual / planned : 0;

  static BudgetPlanRow? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final category = json['category'];
    if (category is! String || category.isEmpty) return null;
    final over = json['over'];
    return BudgetPlanRow(
      category: category,
      planned: _cents(json['planned']),
      actual: _cents(json['actual']),
      over: over is bool ? over : null,
    );
  }
}

/// The savings goal of a month: income less expenses against the goal.
class BudgetSavings {
  const BudgetSavings({required this.planned, required this.actual, this.met});

  /// In cents.
  final int planned;

  /// What the month saved so far, in cents; below zero where it spent more
  /// than came in.
  final int actual;

  /// Whether the goal is met; `null` for a month other than the running one.
  final bool? met;

  int get remaining => planned - actual;
  double get ratio => planned > 0 ? actual / planned : 0;
}

/// The plan of a month as the server measures it.
class BudgetPlan {
  const BudgetPlan({
    required this.month,
    required this.current,
    required this.rows,
    this.savings,
    this.conversion,
  });

  /// `YYYY-MM`.
  final String month;

  /// Whether it is the running month: only then does the plan judge.
  final bool current;

  /// The budgets, the most spent first.
  final List<BudgetPlanRow> rows;

  /// `null` where no goal is set.
  final BudgetSavings? savings;

  /// What of the sums is converted.
  final BudgetConversion? conversion;

  static BudgetPlan? fromJson(Map<String, dynamic> json) {
    final month = json['month'];
    final plans = json['plans'];
    if (month is! String || plans is! List) return null;
    final savings = json['savings'];
    return BudgetPlan(
      month: month,
      current: json['isCurrentMonth'] == true,
      conversion: BudgetConversion.fromJson(json['conversion']),
      rows: [for (final row in plans) ?BudgetPlanRow.fromJson(row)],
      savings: savings is Map<String, dynamic>
          ? BudgetSavings(
              planned: _cents(savings['planned']),
              actual: _cents(savings['actual']),
              met: savings['met'] is bool ? savings['met'] as bool : null,
            )
          : null,
    );
  }
}
