import 'budget.dart' show budgetCents;

/// What no rate is known for, in cents of its own currency. Expenses are
/// negative, or zero; transfers are what went out, zero or above.
typedef BudgetUnconverted = ({
  String currency,
  int income,
  int expenses,
  int transfers,
});

/// What the server did to add accounts in other currencies up in that of the
/// household (`conversion`, since v2.104.0). It comes only where the sums
/// touch such an account.
class BudgetConversion {
  const BudgetConversion({
    this.approx = false,
    this.ratesAt,
    this.missing = const [],
  });

  static BudgetConversion? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final missing = json['unconverted'];
    return BudgetConversion(
      approx: json['approx'] == true,
      ratesAt: DateTime.tryParse(
        json['rates_at'] is String ? json['rates_at'] as String : '',
      ),
      missing: [
        if (missing is List)
          for (final row in missing.whereType<Map<String, dynamic>>())
            if (row['currency'] case final String currency)
              (
                currency: currency,
                income: budgetCents(row['income']) ?? 0,
                expenses: budgetCents(row['expenses']) ?? 0,
                transfers: budgetCents(row['transfers']) ?? 0,
              ),
      ],
    );
  }

  /// Whether something in the sums was converted.
  final bool approx;

  /// How old the rates are, by the oldest of them.
  final DateTime? ratesAt;

  /// What the sums lack.
  final List<BudgetUnconverted> missing;

  /// The amounts the sums lack, each in its currency.
  List<({int cents, String currency})> get amounts => [
    for (final part in missing)
      ...switch ([part.income, part.expenses].where((n) => n != 0)) {
        final sums when sums.isNotEmpty => [
          for (final cents in sums) (cents: cents, currency: part.currency),
        ],
        // Moves alone: what was moved is what lacks.
        _ when part.transfers != 0 => [
          (cents: -part.transfers, currency: part.currency),
        ],
        _ => const [],
      },
  ];
}
