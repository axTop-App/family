import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';

BudgetEntry _entry(
  String title,
  int cents, {
  String category = 'food',
  String? sub,
  bool hidden = false,
}) => BudgetEntry(
  title: title,
  cents: cents,
  date: '2026-12-10',
  category: category,
  subcategory: sub,
  detailsHidden: hidden,
);

BudgetLoan _loan(
  int id, {
  bool borrowed = false,
  bool settled = false,
  int remaining = 0,
  double? rate,
  double exchangeRate = 1,
}) => BudgetLoan(
  id: id,
  title: 'Darlehen $id',
  borrower: 'Bank',
  currency: 'EUR',
  borrowed: borrowed,
  settled: settled,
  remaining: remaining,
  remainingPrincipal: rate == null ? 0 : remaining,
  exchangeRate: exchangeRate,
  interest: rate == null
      ? null
      : BudgetLoanInterest(
          mode: 'fixed',
          monthlyPayment: 10000,
          fixedRate: rate,
        ),
);

/// How the month's list and the loans are ordered and narrowed.
void main() {
  test('by amount: expenses first, the largest on top, then the income; '
      'equal amounts keep their place', () {
    final sorted = sortLedgerByAmount([
      _entry('Brot', -350),
      _entry('Gehalt', 300000),
      _entry('Miete', -95000),
      _entry('Kuchen', -350),
      _entry('Erstattung', 5000),
    ]);
    expect(
      [for (final e in sorted) e.title],
      ['Miete', 'Brot', 'Kuchen', 'Gehalt', 'Erstattung'],
    );
  });

  test('a category by subcategory: the largest sum first, what has none '
      'last; hidden details count as none', () {
    final entries = [
      _entry('Brot', -350, sub: 'bakery'),
      _entry('Markt', -4200, sub: 'market'),
      _entry('Kuchen', -650, sub: 'bakery'),
      _entry('Irgendwas', -9900),
      _entry('Verdeckt', -100, sub: 'market', hidden: true),
      _entry('Miete', -95000, category: 'housing', sub: 'rent'),
    ];
    expect(subcategorySums(entries, 'food'), [
      (key: 'market', cents: -4200, count: 1),
      (key: 'bakery', cents: -1000, count: 2),
      (key: null, cents: -10000, count: 2),
    ]);
    expect(inSubcategory(entries[0], 'bakery'), isTrue);
    expect(inSubcategory(entries[3], null), isTrue);
    expect(inSubcategory(entries[4], 'market'), isFalse);
    expect(subcategorySums(entries, 'travel'), isEmpty);
  });

  test('loans by status', () {
    final loans = [_loan(1), _loan(2, settled: true), _loan(3)];
    List<int> ids(LoanStatus status) => [
      for (final loan in loansOfStatus(loans, status)) loan.id,
    ];
    expect(ids(LoanStatus.active), [1, 3]);
    expect(ids(LoanStatus.paid), [2]);
    expect(ids(LoanStatus.all), [1, 2, 3]);
  });

  test('loans by start stay as the server gave them; else borrowed, lent, '
      'paid, the open ones by rate or balance', () {
    final loans = [
      _loan(1, remaining: 50000),
      _loan(2, settled: true),
      _loan(3, borrowed: true, remaining: 900000, rate: 2.5),
      _loan(4, borrowed: true, remaining: 100000, rate: 4.1),
      _loan(5, remaining: 20000),
      // 300 francs at 1.06 are more than 300 euros.
      _loan(6, remaining: 30000, exchangeRate: 1.06),
    ];
    List<int> ids(LoanSort sort) => [
      for (final loan in sortLoans(loans, sort)) loan.id,
    ];
    expect(ids(LoanSort.start), [1, 2, 3, 4, 5, 6]);
    expect(ids(LoanSort.rate), [4, 3, 1, 5, 6, 2]);
    expect(ids(LoanSort.balance), [4, 3, 5, 6, 1, 2]);
    expect(loanSortOf('rate'), LoanSort.rate);
    expect(loanSortOf('nonsense'), LoanSort.start);
    expect(loanSortOf(null), LoanSort.start);
  });
}
