import 'budget.dart';

// How the budget page orders and narrows what it shows, by the rules of
// the web app (`public/utils/ledger-order.js`, `loan-order.js`).

/// Whether the month's list stands by amount; kept on the device.
const budgetSortAmountKey = 'budget_sort_amount';

/// How the loans are ordered and which are shown; kept on the device.
const budgetLoanSortKey = 'budget_loan_sort';

/// [entries] by amount: the expenses first, the largest on top, then the
/// income likewise; what is equal keeps its place.
List<BudgetEntry> sortLedgerByAmount(List<BudgetEntry> entries) {
  final indexed = [for (final (index, entry) in entries.indexed) (index, entry)]
    ..sort((a, b) {
      final groupA = a.$2.cents < 0 ? 0 : 1;
      final groupB = b.$2.cents < 0 ? 0 : 1;
      if (groupA != groupB) return groupA - groupB;
      final bySize = b.$2.cents.abs().compareTo(a.$2.cents.abs());
      return bySize != 0 ? bySize : a.$1.compareTo(b.$1);
    });
  return [for (final (_, entry) in indexed) entry];
}

/// What one subcategory of a category comes to in a month. [key] is
/// `null` for the entries without one.
typedef SubcategorySum = ({String? key, int cents, int count});

/// The entries of [category] among [entries] by subcategory, the largest
/// sum first and what has none last. Entries whose details are hidden
/// count as without one: their subcategory is not ours to show. [cents]
/// says what an entry counts, its own amount where left out.
List<SubcategorySum> subcategorySums(
  List<BudgetEntry> entries,
  String category, {
  int Function(BudgetEntry entry)? cents,
}) {
  final sums = <String?, (int, int)>{};
  for (final entry in entries) {
    if (entry.category != category) continue;
    final key = entry.detailsHidden ? null : entry.subcategory;
    final (sum, count) = sums[key] ?? (0, 0);
    sums[key] = (sum + (cents?.call(entry) ?? entry.cents), count + 1);
  }
  final rows = [
    for (final MapEntry(:key, :value) in sums.entries)
      (key: key, cents: value.$1, count: value.$2),
  ];
  rows.sort((a, b) {
    if ((a.key == null) != (b.key == null)) return a.key == null ? 1 : -1;
    return b.cents.abs().compareTo(a.cents.abs());
  });
  return rows;
}

/// Whether [entry] belongs to the subcategory [key] (`null`: none).
bool inSubcategory(BudgetEntry entry, String? key) =>
    (entry.detailsHidden ? null : entry.subcategory) == key;

/// Which loans the page shows.
enum LoanStatus { active, paid, all }

/// How the loans are ordered.
enum LoanSort { start, rate, balance }

LoanSort loanSortOf(String? name) => LoanSort.values.firstWhere(
  (sort) => sort.name == name,
  orElse: () => LoanSort.start,
);

/// [loans] of [status].
List<BudgetLoan> loansOfStatus(List<BudgetLoan> loans, LoanStatus status) => [
  for (final loan in loans)
    if (status == LoanStatus.all || (status == LoanStatus.paid) == loan.settled)
      loan,
];

/// The rate a loan is ordered by: today's, 0 without interest.
double loanSortRate(BudgetLoan loan) =>
    loan.interest?.currentRate ?? loan.interest?.fixedRate ?? 0;

/// What is still owed in the household's currency.
double loanSortBalance(BudgetLoan loan) =>
    loan.open * (loan.exchangeRate > 0 ? loan.exchangeRate : 1);

/// [loans] in the order of [sort]. By start they stay as the server gave
/// them; else the borrowed come first, then the lent, then the paid, the
/// open ones by the highest rate or the smallest balance.
List<BudgetLoan> sortLoans(List<BudgetLoan> loans, LoanSort sort) {
  if (sort == LoanSort.start) return [...loans];
  int group(BudgetLoan loan) => loan.settled ? 2 : (loan.borrowed ? 0 : 1);
  final indexed = [for (final (index, loan) in loans.indexed) (index, loan)]
    ..sort((a, b) {
      final byGroup = group(a.$2) - group(b.$2);
      if (byGroup != 0) return byGroup;
      if (a.$2.settled) return a.$1.compareTo(b.$1);
      final by = sort == LoanSort.rate
          ? loanSortRate(b.$2).compareTo(loanSortRate(a.$2))
          : loanSortBalance(a.$2).compareTo(loanSortBalance(b.$2));
      return by != 0 ? by : a.$1.compareTo(b.$1);
    });
  return [for (final (_, loan) in indexed) loan];
}
