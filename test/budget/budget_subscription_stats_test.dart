import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/budget/budget_subscriptions.dart';

/// The six of the throwaway server, as measured on 19.12.2026.
final _measured = [
  const BudgetSubscription(
    id: 1,
    name: 'Netflix',
    cents: 1399,
    currency: 'EUR',
    nextPayment: '2026-12-28',
    monthlyNative: 1399,
    monthlyBase: 1399,
    categoryId: 1,
    categoryLabelKey: 'budget.subcatSubscriptionEntertainment',
    paymentMethodId: 1,
  ),
  const BudgetSubscription(
    id: 2,
    name: 'Spotify',
    cents: 1099,
    currency: 'EUR',
    nextPayment: '2027-01-05',
    monthlyNative: 1099,
    monthlyBase: 1099,
    categoryId: 1,
    paymentMethodId: 3,
  ),
  const BudgetSubscription(
    id: 3,
    name: 'Versicherung',
    cents: 12000,
    currency: 'EUR',
    nextPayment: '2027-01-15',
    interval: 3,
    monthlyNative: 4000,
    monthlyBase: 4000,
    categoryId: 3,
    paymentMethodId: 6,
  ),
  const BudgetSubscription(
    id: 4,
    name: 'Domain',
    cents: 1200,
    currency: 'USD',
    nextPayment: '2027-03-01',
    cycle: 'yearly',
    monthlyNative: 100,
    categoryId: 2,
    paymentMethodId: 1,
  ),
  const BudgetSubscription(
    id: 5,
    name: 'Zeitung',
    cents: 2490,
    currency: 'EUR',
    nextPayment: '2027-01-10',
    monthlyNative: 2490,
    monthlyBase: 2490,
    enabled: false,
    status: BudgetSubscriptionStatus.paused,
  ),
  const BudgetSubscription(
    id: 6,
    name: 'Fitnessstudio',
    cents: 3000,
    currency: 'EUR',
    nextPayment: '2027-01-01',
    monthlyNative: 3000,
    monthlyBase: 3000,
    categoryId: 4,
    paymentMethodId: 6,
    endType: 'after_count',
    occurrenceCount: 2,
  ),
];

void main() {
  test('the sums are the server\'s: switched on, by the monthly figure', () {
    final stats = budgetSubscriptionStats(_measured);
    expect(stats.monthlyTotal, 9498);
    expect(
      [for (final s in stats.byCategory) (s.id, s.cents)],
      [(3, 4000), (4, 3000), (1, 2498)],
    );
    expect(
      stats.byCategory.last.labelKey,
      'budget.subcatSubscriptionEntertainment',
    );
    expect(
      [for (final s in stats.byPaymentMethod) (s.id, s.cents)],
      [(6, 7000), (1, 1399), (3, 1099)],
    );
  });

  test('the ones without a category count together', () {
    final stats = budgetSubscriptionStats([
      const BudgetSubscription(
        id: 1,
        name: 'A',
        cents: 500,
        currency: 'EUR',
        nextPayment: '2027-01-01',
        monthlyBase: 500,
      ),
      const BudgetSubscription(
        id: 2,
        name: 'B',
        cents: 700,
        currency: 'EUR',
        nextPayment: '2027-01-01',
        monthlyBase: 700,
      ),
    ]);
    expect([for (final s in stats.byCategory) (s.id, s.cents)], [(null, 1200)]);
  });

  test('the forecast counts every payment in its rhythm until the end', () {
    final months = budgetSubscriptionForecast(
      _measured,
      DateTime(2026, 12, 19),
      base: 'EUR',
    );
    expect(
      [for (final m in months) m.month],
      [
        DateTime(2026, 12),
        DateTime(2027),
        DateTime(2027, 2),
        DateTime(2027, 3),
        DateTime(2027, 4),
        DateTime(2027, 5),
      ],
    );
    expect(
      [for (final m in months) m.cents],
      [
        1399, // Netflix
        1399 + 1099 + 12000 + 3000, // + Spotify, Versicherung, Fitness
        1399 + 1099 + 3000, // Fitness for the last time
        1399 + 1099, // Domain has no rate: 0
        1399 + 1099 + 12000,
        1399 + 1099,
      ],
    );
  });

  test('a payment in another currency counts at the rate of its month', () {
    final months = budgetSubscriptionForecast(
      [
        const BudgetSubscription(
          id: 1,
          name: 'Domain',
          cents: 1200,
          currency: 'USD',
          nextPayment: '2027-03-01',
          cycle: 'yearly',
          monthlyNative: 100,
          monthlyBase: 93,
        ),
      ],
      DateTime(2026, 12, 19),
      base: 'EUR',
    );
    expect(months[3].cents, 1116);
  });

  test('an end on a date stops it there', () {
    final months = budgetSubscriptionForecast(
      [
        const BudgetSubscription(
          id: 1,
          name: 'Kurs',
          cents: 1000,
          currency: 'EUR',
          nextPayment: '2026-11-20',
          monthlyBase: 1000,
          endType: 'on_date',
          endDate: '2027-01-31',
        ),
      ],
      DateTime(2026, 12, 19),
      base: 'EUR',
    );
    expect([for (final m in months) m.cents], [1000, 1000, 0, 0, 0, 0]);
  });

  test('sorted by when due, by cost either way and by name', () {
    String names(BudgetSubscriptionSort sort) =>
        sortBudgetSubscriptions(_measured, sort).map((s) => s.name).join(',');
    expect(
      names(BudgetSubscriptionSort.due),
      'Netflix,Fitnessstudio,Spotify,Zeitung,Versicherung,Domain',
    );
    expect(
      names(BudgetSubscriptionSort.costDesc),
      'Versicherung,Fitnessstudio,Zeitung,Netflix,Spotify,Domain',
    );
    expect(
      names(BudgetSubscriptionSort.costAsc),
      'Spotify,Netflix,Zeitung,Fitnessstudio,Versicherung,Domain',
    );
    expect(
      names(BudgetSubscriptionSort.name),
      'Domain,Fitnessstudio,Netflix,Spotify,Versicherung,Zeitung',
    );
  });
}
