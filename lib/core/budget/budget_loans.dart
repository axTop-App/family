/// The loans of the budget, as `GET /budget/loans` lists them: money lent
/// that comes back and money borrowed that is paid off, with their
/// installments.
library;

int? _cents(Object? value) =>
    value is num && value.isFinite ? (value * 100).round() : null;

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

int? _int(Object? value) => value is int ? value : null;

double? _number(Object? value) =>
    value is num && value.isFinite ? value.toDouble() : null;

/// What the interest of a loan comes to, as the server reckons it.
class BudgetLoanInterest {
  const BudgetLoanInterest({
    required this.mode,
    required this.monthlyPayment,
    this.principal = 0,
    this.fixedRate,
    this.currentRate,
    this.initialRepaymentRate,
    this.followupRate,
    this.fixedPeriodMonths,
    this.totalInterest = 0,
    this.remainingAfterBinding = 0,
    this.bindingEndMonth,
  });

  /// `fixed`, `variable` or `fixed_then_variable`.
  final String mode;

  /// The installment of a month, in cents.
  final int monthlyPayment;
  final int principal;

  /// Percent a year; for `variable` the rate of today.
  final double? fixedRate;

  /// The rate of the next installment, where the server names it.
  final double? currentRate;
  final double? initialRepaymentRate;

  /// The rate after the fixed period, a forecast.
  final double? followupRate;

  /// How many months the first rate is fixed, for `fixed_then_variable`.
  final int? fixedPeriodMonths;
  final int totalInterest;

  /// What is still owed when the fixed period ends.
  final int remainingAfterBinding;

  /// `YYYY-MM`, the month the fixed period ends.
  final String? bindingEndMonth;

  /// The loan reaches the end of its fixed period with money still owed.
  bool get variablePhase =>
      mode == 'fixed_then_variable' && remainingAfterBinding > 0;

  static BudgetLoanInterest? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final mode = _text(json['mode']);
    final monthly = _cents(json['monthly_payment']);
    if (mode == null || monthly == null) return null;
    return BudgetLoanInterest(
      mode: mode,
      monthlyPayment: monthly,
      principal: _cents(json['principal']) ?? 0,
      fixedRate: _number(json['fixed_rate']),
      currentRate: _number(json['current_rate']),
      initialRepaymentRate: _number(json['initial_repayment_rate']),
      followupRate: _number(json['followup_rate']),
      fixedPeriodMonths: _int(json['fixed_period_months']),
      totalInterest: _cents(json['total_interest']) ?? 0,
      remainingAfterBinding: _cents(json['remaining_after_binding']) ?? 0,
      bindingEndMonth: _text(json['binding_end_month']),
    );
  }
}

/// A payment of a loan.
class BudgetLoanPayment {
  const BudgetLoanPayment({
    required this.id,
    required this.number,
    required this.cents,
    required this.date,
    this.entryId,
  });

  final int id;

  /// Which installment it pays, from 1.
  final int number;
  final int cents;

  /// `YYYY-MM-DD`.
  final String date;

  /// The entry it booked in the budget; `null` for an installment added
  /// afterwards, paid before the loan was entered.
  final int? entryId;

  static BudgetLoanPayment? fromJson(Map<String, dynamic> json) {
    final id = _int(json['id']);
    final number = _int(json['installment_number']);
    final cents = _cents(json['amount']);
    final date = _text(json['paid_date']);
    if (id == null || number == null || cents == null || date == null) {
      return null;
    }
    return BudgetLoanPayment(
      id: id,
      number: number,
      cents: cents,
      date: date,
      entryId: _int(json['budget_entry_id']),
    );
  }
}

/// A loan of the budget. Amounts are in cents of [currency].
class BudgetLoan {
  const BudgetLoan({
    required this.id,
    required this.title,
    required this.borrower,
    required this.currency,
    this.borrowed = false,
    this.foreign = false,
    this.exchangeRate = 1,
    this.total = 0,
    this.installmentCount = 1,
    this.installment = 0,
    this.paid = 0,
    this.paidInstallments = 0,
    this.remaining = 0,
    this.remainingPrincipal = 0,
    this.remainingInstallments = 0,
    this.forecastInstallments,
    this.projectedEndMonth,
    this.settled = false,
    this.nextNumber,
    this.nextDueMonth,
    this.nextDueDate,
    this.startMonth,
    this.dueDay,
    this.accountId,
    this.notes,
    this.ownerId,
    this.interest,
    this.payments = const [],
  });

  final int id;
  final String title;

  /// Who the money went to or came from.
  final String borrower;

  /// Money borrowed, paid off by the household; else money lent.
  final bool borrowed;
  final String currency;

  /// Its currency is not the budget's.
  final bool foreign;

  /// What one unit of [currency] is worth in the budget's.
  final double exchangeRate;

  /// What is paid back in all, interest included.
  final int total;
  final int installmentCount;

  /// The installment of a month.
  final int installment;
  final int paid;
  final int paidInstallments;

  /// What the installments still to pay come to, interest included.
  final int remaining;

  /// What is still owed; with interest the figure of the bank.
  final int remainingPrincipal;
  final int remainingInstallments;

  /// The installments still to pay as the money goes, where the interest
  /// lets it be reckoned.
  final int? forecastInstallments;

  /// `YYYY-MM`, the month of the last installment.
  final String? projectedEndMonth;

  /// Nothing more to pay.
  final bool settled;

  /// The number of the next installment; `null` once settled.
  final int? nextNumber;

  /// `YYYY-MM`, when the next installment is due.
  final String? nextDueMonth;

  /// `YYYY-MM-DD`, the day the next installment is booked on.
  final String? nextDueDate;
  final String? startMonth;

  /// The day of the month installments are due, 1 to 31.
  final int? dueDay;
  final int? accountId;
  final String? notes;
  final int? ownerId;

  /// `null` for a loan without interest.
  final BudgetLoanInterest? interest;

  /// Its payments, in the order of the installments.
  final List<BudgetLoanPayment> payments;

  /// The leading figure: what is still owed with interest, what the
  /// installments still come to without.
  int get open => interest == null ? remaining : remainingPrincipal;

  /// What [open] is measured against.
  int get openOf => interest?.principal ?? total;

  /// How far it is paid, 0 to 1.
  double get progress => total <= 0 ? 1 : (paid / total).clamp(0, 1).toDouble();

  /// What paying the next installment sends, as the web app does: the
  /// installment, the last one the rest; on its due day, else [today].
  Map<String, Object?>? nextPayment(String today) {
    final number = nextNumber;
    if (settled || number == null) return null;
    final cents = number == installmentCount
        ? remaining
        : (installment < remaining ? installment : remaining);
    return {
      'installment_number': number,
      'amount': cents / 100,
      'paid_date': nextDueDate ?? today,
    };
  }

  static BudgetLoan? fromJson(Map<String, dynamic> json) {
    final id = _int(json['id']);
    if (id == null) return null;
    final payments = json['payments'];
    final count = _int(json['installment_count']);
    return BudgetLoan(
      id: id,
      title: _text(json['title']) ?? _text(json['borrower']) ?? '',
      borrower: _text(json['borrower']) ?? '',
      borrowed: json['direction'] == 'borrowed',
      currency: _text(json['currency']) ?? 'EUR',
      foreign: json['is_foreign_currency'] == true,
      exchangeRate: _number(json['exchange_rate']) ?? 1,
      total: _cents(json['total_amount']) ?? 0,
      installmentCount: count != null && count > 0 ? count : 1,
      installment: _cents(json['installment_amount']) ?? 0,
      paid: _cents(json['paid_amount']) ?? 0,
      paidInstallments: _int(json['paid_installments']) ?? 0,
      remaining: _cents(json['remaining_amount']) ?? 0,
      remainingPrincipal:
          _cents(json['remaining_principal']) ??
          _cents(json['remaining_amount']) ??
          0,
      remainingInstallments: _int(json['remaining_installments']) ?? 0,
      forecastInstallments: _int(json['remaining_installments_forecast']),
      projectedEndMonth: _text(json['projected_end_month']),
      settled: json['is_settled'] == true || json['status'] == 'paid',
      nextNumber: _int(json['next_installment_number']),
      nextDueMonth: _text(json['next_due_month']),
      nextDueDate: _text(json['next_due_date']),
      startMonth: _text(json['start_month']),
      dueDay: _int(json['due_day']),
      accountId: _int(json['account_id']),
      notes: _text(json['notes']),
      ownerId: _int(json['owner_id']),
      interest: BudgetLoanInterest.fromJson(json['interest']),
      payments: [
        if (payments is List)
          for (final row in payments.whereType<Map<String, dynamic>>())
            ?BudgetLoanPayment.fromJson(row),
      ]..sort((a, b) => a.number.compareTo(b.number)),
    );
  }
}

/// What the loans of one direction come to, in the budget's currency.
class BudgetLoanTotals {
  const BudgetLoanTotals({
    this.count = 0,
    this.interest = false,
    this.remaining = 0,
    this.remainingPrincipal = 0,
  });

  final int count;

  /// One of them bears interest: the figure is what is owed.
  final bool interest;
  final int remaining;
  final int remainingPrincipal;

  /// The figure the page leads with, as [BudgetLoan.open].
  int get open => interest ? remainingPrincipal : remaining;

  static BudgetLoanTotals fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return const BudgetLoanTotals();
    return BudgetLoanTotals(
      count: _int(json['count']) ?? 0,
      interest: json['has_interest'] == true,
      remaining: _cents(json['remaining_amount']) ?? 0,
      remainingPrincipal:
          _cents(json['remaining_principal']) ??
          _cents(json['remaining_amount']) ??
          0,
    );
  }
}

/// The loans the person sees, active ones first, and their sums.
class BudgetLoans {
  const BudgetLoans({
    this.loans = const [],
    this.borrowed = const BudgetLoanTotals(),
    this.lent = const BudgetLoanTotals(),
    this.currency = 'EUR',
    this.foreign = false,
  });

  final List<BudgetLoan> loans;
  final BudgetLoanTotals borrowed;
  final BudgetLoanTotals lent;

  /// The budget's currency, the one of the sums.
  final String currency;

  /// A loan in another currency is in the sums at its fixed rate.
  final bool foreign;

  BudgetLoan? byId(int id) {
    for (final loan in loans) {
      if (loan.id == id) return loan;
    }
    return null;
  }

  static BudgetLoans? fromJson(Map<String, dynamic> json) {
    final loans = json['loans'];
    if (loans is! List) return null;
    final summary = json['summary'];
    final sums = summary is Map<String, dynamic> ? summary : const {};
    final directions = sums['by_direction'];
    final by = directions is Map<String, dynamic> ? directions : const {};
    return BudgetLoans(
      loans: [
        for (final row in loans.whereType<Map<String, dynamic>>())
          ?BudgetLoan.fromJson(row),
      ],
      borrowed: BudgetLoanTotals.fromJson(by['borrowed']),
      lent: BudgetLoanTotals.fromJson(by['lent']),
      currency: _text(sums['currency']) ?? 'EUR',
      foreign: sums['has_foreign_currency'] == true,
    );
  }
}
