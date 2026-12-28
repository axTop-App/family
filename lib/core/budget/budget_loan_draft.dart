/// A loan as the form holds it while it is filed or changed: what was
/// typed, checked as the web app checks it before sending, and the body
/// of `POST /budget/loans` and `PUT /budget/loans/:id`.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../money/money.dart';
import 'budget_loans.dart';

/// The interest models of a loan, as the server names them.
const budgetLoanModes = ['none', 'fixed', 'variable', 'fixed_then_variable'];

/// The most installments of a loan without interest (server).
const budgetLoanMaxInstallments = 360;

/// The longest fixed period in months (server).
const budgetLoanMaxPeriod = 600;

/// How long the title, the other party and the notes may be (server).
const budgetLoanTitleMax = 200;
const budgetLoanBorrowerMax = 100;
const budgetLoanNotesMax = 1000;

/// A field of the loan form.
enum BudgetLoanField {
  borrower,
  amount,
  installments,
  principal,
  rate,
  repayment,
  period,
  followup,
  startMonth,
  dueDay,
  paid,
  title,
  account,
  currency,
  exchangeRate,
  notes,
}

/// What is wrong with a loan, as the server's `reason` names it, with the
/// limit where there is one.
typedef BudgetLoanFault = ({String reason, int? max});

/// The field a refusal of the server belongs to; `null` for one the form
/// cannot show at a field.
BudgetLoanField? budgetLoanRefusalField(
  String? reason, {
  required String mode,
}) => switch (reason) {
  'loan_title_invalid' => BudgetLoanField.title,
  'loan_borrower_invalid' => BudgetLoanField.borrower,
  'loan_start_month_invalid' => BudgetLoanField.startMonth,
  'loan_notes_invalid' => BudgetLoanField.notes,
  'loan_amount_invalid' => BudgetLoanField.amount,
  'loan_installments_invalid' => BudgetLoanField.installments,
  'loan_principal_invalid' => BudgetLoanField.principal,
  'loan_rate_invalid' => BudgetLoanField.rate,
  'loan_repayment_invalid' ||
  'loan_not_amortizing' ||
  'loan_term_too_long' => BudgetLoanField.repayment,
  'loan_fixed_period_invalid' => BudgetLoanField.period,
  'loan_followup_rate_invalid' => BudgetLoanField.followup,
  'loan_currency_invalid' => BudgetLoanField.currency,
  'loan_exchange_rate_invalid' => BudgetLoanField.exchangeRate,
  'loan_account_invalid' => BudgetLoanField.account,
  'loan_due_day_invalid' => BudgetLoanField.dueDay,
  'loan_paid_installments_invalid' ||
  'loan_paid_installments_exceed' => BudgetLoanField.paid,
  'loan_term_below_paid' =>
    mode == 'none' ? BudgetLoanField.installments : BudgetLoanField.repayment,
  _ => null,
};

/// What the server reckons for a loan with interest, before it is saved.
class BudgetLoanPreview {
  const BudgetLoanPreview({
    this.monthlyPayment,
    this.months,
    this.totalInterest,
    this.reason,
    this.max,
  });

  /// In cents of the loan's currency.
  final int? monthlyPayment;
  final int? months;
  final int? totalInterest;

  /// Why the values do not make a loan (`loan_not_amortizing`,
  /// `loan_term_too_long`, …); `null` when they do.
  final String? reason;
  final int? max;

  bool get ok => reason == null && monthlyPayment != null && months != null;

  static BudgetLoanPreview? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    int? cents(Object? value) =>
        value is num && value.isFinite ? (value * 100).round() : null;
    if (json['ok'] == true) {
      final months = json['total_months'];
      return BudgetLoanPreview(
        monthlyPayment: cents(json['monthly_payment']),
        months: months is int ? months : null,
        totalInterest: cents(json['total_interest']),
      );
    }
    final reason = json['reason'];
    final max = json['max'];
    return BudgetLoanPreview(
      reason: reason is String ? reason : 'loan_preview_invalid',
      max: max is int ? max : null,
    );
  }
}

/// A number with a decimal comma or point, `null` for anything else.
double? _decimal(String text) {
  final trimmed = text.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(trimmed)) return null;
  return double.tryParse(trimmed);
}

/// A whole number, `null` for anything else.
int? _whole(String text) {
  final trimmed = text.trim();
  return RegExp(r'^\d{1,6}$').hasMatch(trimmed) ? int.parse(trimmed) : null;
}

/// A rate or a sum as the field shows it: a comma, no trailing zeros.
String _shown(num? value) {
  if (value == null) return '';
  var text = value.toString();
  if (text.contains('.')) {
    text = text
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }
  return text.replaceAll('.', ',');
}

/// Cents as the field shows them (the server keeps loan sums in
/// hundredths whatever the currency).
String _amount(int cents) => _shown(cents / 100);

@immutable
class BudgetLoanDraft {
  const BudgetLoanDraft({
    required this.startMonth,
    required this.currency,
    this.borrowed = false,
    this.borrower = '',
    this.mode = 'none',
    this.amount = '',
    this.installments = '',
    this.principal = '',
    this.rate = '',
    this.repayment = '',
    this.period = '',
    this.followup = '',
    this.dueDay = '',
    this.paid = '0',
    this.paidTouched = false,
    this.title = '',
    this.accountId,
    this.exchangeRate = '',
    this.notes = '',
  });

  /// The form of [loan], to change it.
  factory BudgetLoanDraft.of(BudgetLoan loan) {
    final interest = loan.interest;
    return BudgetLoanDraft(
      startMonth: loan.startMonth ?? '',
      currency: loan.currency,
      borrowed: loan.borrowed,
      borrower: loan.borrower,
      mode: interest?.mode ?? 'none',
      amount: interest == null ? _amount(loan.total) : '',
      installments: interest == null ? '${loan.installmentCount}' : '',
      principal: interest == null ? '' : _amount(interest.principal),
      rate: _shown(interest?.fixedRate),
      repayment: _shown(interest?.initialRepaymentRate),
      period: interest?.fixedPeriodMonths == null
          ? ''
          : '${interest!.fixedPeriodMonths}',
      followup: _shown(interest?.followupRate),
      dueDay: loan.dueDay == null ? '' : '${loan.dueDay}',
      paid: '',
      title: loan.title == loan.borrower ? '' : loan.title,
      accountId: loan.accountId,
      exchangeRate: loan.foreign ? _shown(loan.exchangeRate) : '',
      notes: loan.notes ?? '',
    );
  }

  /// Money borrowed, paid off by the household; else money lent.
  final bool borrowed;

  /// Who the money went to or came from.
  final String borrower;

  /// One of [budgetLoanModes].
  final String mode;

  /// Without interest: the sum and how many installments.
  final String amount;
  final String installments;

  /// With interest: the sum borrowed, the rate (of today for `variable`),
  /// the initial repayment, and for `fixed_then_variable` the fixed period
  /// in months and the rate after it.
  final String principal;
  final String rate;
  final String repayment;
  final String period;
  final String followup;

  /// `YYYY-MM`, the month of the first installment.
  final String startMonth;

  /// The day of the month installments are due, empty for none.
  final String dueDay;

  /// Installments paid before the loan is entered; filing only.
  final String paid;

  /// The person changed [paid]: it is no longer suggested.
  final bool paidTouched;
  final String title;
  final int? accountId;
  final String currency;

  /// What one unit of [currency] is worth in the budget's.
  final String exchangeRate;
  final String notes;

  bool get interest => mode != 'none';

  /// Shows the fields of the last part of the form open: one of them
  /// holds something, or the currency is not the budget's.
  bool hasMore(String baseCurrency) =>
      title.trim().isNotEmpty ||
      notes.trim().isNotEmpty ||
      accountId != null ||
      currency != baseCurrency;

  BudgetLoanDraft copyWith({
    bool? borrowed,
    String? borrower,
    String? mode,
    String? amount,
    String? installments,
    String? principal,
    String? rate,
    String? repayment,
    String? period,
    String? followup,
    String? startMonth,
    String? dueDay,
    String? paid,
    bool? paidTouched,
    String? title,
    int? Function()? accountId,
    String? currency,
    String? exchangeRate,
    String? notes,
  }) => BudgetLoanDraft(
    borrowed: borrowed ?? this.borrowed,
    borrower: borrower ?? this.borrower,
    mode: mode ?? this.mode,
    amount: amount ?? this.amount,
    installments: installments ?? this.installments,
    principal: principal ?? this.principal,
    rate: rate ?? this.rate,
    repayment: repayment ?? this.repayment,
    period: period ?? this.period,
    followup: followup ?? this.followup,
    startMonth: startMonth ?? this.startMonth,
    dueDay: dueDay ?? this.dueDay,
    paid: paid ?? this.paid,
    paidTouched: paidTouched ?? this.paidTouched,
    title: title ?? this.title,
    accountId: accountId == null ? this.accountId : accountId(),
    currency: currency ?? this.currency,
    exchangeRate: exchangeRate ?? this.exchangeRate,
    notes: notes ?? this.notes,
  );

  /// Another currency: the rate of the one before is wrong for it, so the
  /// field empties, as in the web app.
  BudgetLoanDraft withCurrency(String code) =>
      code == currency ? this : copyWith(currency: code, exchangeRate: '');

  int get _digits => currencyDigits(currency);

  int? get _amountMinor => parseAmount(amount, _digits);
  int? get _principalMinor => parseAmount(principal, _digits);
  num _major(int minor) => minor / math.pow(10, _digits);

  /// The number of installments typed, without interest.
  int? get installmentCount {
    final count = _whole(installments);
    return count != null && count >= 1 ? count : null;
  }

  /// The body of `POST /budget/loans/preview`; `null` without interest or
  /// while the values are not all there.
  Map<String, Object?>? previewBody() {
    if (!interest) return null;
    final principal = _principalMinor;
    final rate = _decimal(this.rate);
    final repayment = _decimal(this.repayment);
    if (principal == null || rate == null || repayment == null) return null;
    if (repayment <= 0) return null;
    final body = <String, Object?>{
      'interest_mode': mode,
      'principal': _major(principal),
      'fixed_rate': rate,
      'initial_repayment_rate': repayment,
    };
    if (mode == 'fixed_then_variable') {
      final period = _whole(this.period);
      final followup = _decimal(this.followup);
      if (period == null || period < 1 || followup == null) return null;
      body['fixed_period_months'] = period;
      body['followup_rate'] = followup;
    }
    return body;
  }

  /// The months from [startMonth] to [today], at most the installments of
  /// the loan: [term] with interest (from the preview; 0 while unknown),
  /// the typed count without.
  int suggestedPaid(DateTime today, {int? term}) {
    final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(startMonth);
    if (match == null) return 0;
    final start = int.parse(match.group(1)!) * 12 + int.parse(match.group(2)!);
    final now = today.year * 12 + today.month;
    final months = math.max(0, now - start);
    if (!interest) {
      final count = installmentCount;
      return count == null ? months : math.min(months, count);
    }
    return term == null ? 0 : math.min(months, term);
  }

  /// What keeps the loan from being sent, in the order the web app checks;
  /// `null` when it may go. [filing]: a new loan, with [paid].
  BudgetLoanFault? fault({required String baseCurrency, bool filing = true}) {
    if (borrower.trim().isEmpty ||
        borrower.trim().length > budgetLoanBorrowerMax) {
      return (reason: 'loan_borrower_invalid', max: null);
    }
    if (!RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(startMonth)) {
      return (reason: 'loan_start_month_invalid', max: null);
    }
    if (currency != baseCurrency) {
      final rate = _decimal(exchangeRate);
      if (rate == null || rate <= 0) {
        return (reason: 'loan_exchange_rate_invalid', max: null);
      }
    }
    if (!interest) {
      if (_amountMinor == null) {
        return (reason: 'loan_amount_invalid', max: null);
      }
      final count = _whole(installments);
      if (count == null || count < 1) {
        return (reason: 'loan_installments_invalid', max: null);
      }
      if (count > budgetLoanMaxInstallments) {
        return (
          reason: 'loan_installments_invalid',
          max: budgetLoanMaxInstallments,
        );
      }
      final paid = _paidFault();
      if (filing && paid != null) return paid;
      final paidCount = _whole(this.paid);
      if (filing && paidCount != null && paidCount > count) {
        return (reason: 'loan_paid_installments_exceed', max: count);
      }
    } else {
      if (_principalMinor == null) {
        return (reason: 'loan_principal_invalid', max: null);
      }
      final rate = _decimal(this.rate);
      if (rate == null || rate > 100) {
        return (reason: 'loan_rate_invalid', max: null);
      }
      final repayment = _decimal(this.repayment);
      if (repayment == null || repayment <= 0 || repayment > 100) {
        return (reason: 'loan_repayment_invalid', max: null);
      }
      if (mode == 'fixed_then_variable') {
        final period = _whole(this.period);
        if (period == null || period < 1 || period > budgetLoanMaxPeriod) {
          return (reason: 'loan_fixed_period_invalid', max: null);
        }
        final followup = _decimal(this.followup);
        if (followup == null || followup > 100) {
          return (reason: 'loan_followup_rate_invalid', max: null);
        }
      }
      final paid = _paidFault();
      if (filing && paid != null) return paid;
    }
    if (dueDay.trim().isNotEmpty) {
      final day = _whole(dueDay);
      if (day == null || day < 1 || day > 31) {
        return (reason: 'loan_due_day_invalid', max: null);
      }
    }
    return null;
  }

  BudgetLoanFault? _paidFault() {
    if (paid.trim().isEmpty) return null;
    return _whole(paid) == null
        ? (reason: 'loan_paid_installments_invalid', max: null)
        : null;
  }

  /// The body of `POST` ([filing]) or `PUT`; only once [fault] is `null`.
  /// [withAccount]: the household has accounts, so the account is sent
  /// (none for "Kein Konto"); else it is left out and stays.
  Map<String, Object?> body({
    required String baseCurrency,
    required bool filing,
    required bool withAccount,
  }) {
    final name = borrower.trim();
    final foreign = currency != baseCurrency;
    final body = <String, Object?>{
      'borrower': name,
      'title': title.trim().isEmpty ? name : title.trim(),
      'start_month': startMonth,
      'notes': notes.trim(),
      'interest_mode': mode,
    };
    if (!interest) {
      body['total_amount'] = _major(_amountMinor!);
      body['installment_count'] = _whole(installments);
    } else {
      body.addAll(previewBody()!);
    }
    final paid = _whole(this.paid);
    if (filing && paid != null) body['paid_installments'] = paid;
    final day = _whole(dueDay);
    body['due_day'] = dueDay.trim().isEmpty ? null : day;
    body['currency'] = currency;
    body['exchange_rate'] = foreign ? _decimal(exchangeRate) : 1;
    body['direction'] = borrowed ? 'borrowed' : 'lent';
    if (withAccount) body['account_id'] = accountId;
    return body;
  }

  List<Object?> get _props => [
    borrowed,
    borrower,
    mode,
    amount,
    installments,
    principal,
    rate,
    repayment,
    period,
    followup,
    startMonth,
    dueDay,
    paid,
    title,
    accountId,
    currency,
    exchangeRate,
    notes,
  ];

  @override
  bool operator ==(Object other) =>
      other is BudgetLoanDraft && listEquals(other._props, _props);

  @override
  int get hashCode => Object.hashAll(_props);
}
