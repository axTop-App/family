import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/budget/budget.dart';
import '../../core/budget/budget_writer.dart';
import '../../core/providers.dart';
import '../../core/time/clock.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'budget_providers.dart';
import '../../core/look/clock.dart';

/// Whether the account may book on [loan] and delete it: with the right to
/// write, and where each member keeps an own budget only on its own.
bool budgetLoanMayChange(WidgetRef ref, BudgetLoan loan) =>
    ref.watch(budgetMayWriteProvider) &&
    (ref.watch(budgetModeProvider).value != 'personal' ||
        loan.ownerId == ref.watch(budgetMeProvider));

String _money(AppLocalizations l, BudgetLoan loan, int cents) =>
    budgetAmountText(cents, loan.currency, l.localeName);

String _rate(AppLocalizations l, double? rate) =>
    '${NumberFormat('#,##0.##', numberLocale(l.localeName)).format(rate ?? 0)} %';

String _month(AppLocalizations l, String month) =>
    DateFormat.yMMMM(l.localeName).format(budgetMonthStart(month));

String _day(String day) {
  final date = DateTime.tryParse(day);
  return date == null ? day : numericDate(date);
}

/// "125,00 €/Monat · 5 % fest", as the card of the web app says it.
String budgetLoanInterestLine(AppLocalizations l, BudgetLoan loan) {
  final interest = loan.interest!;
  final monthly = l.budgetLoanMonthlyRate(
    _money(l, loan, interest.monthlyPayment),
  );
  final until = interest.bindingEndMonth;
  final phase = interest.variablePhase
      ? l.budgetLoanRateFixedThenVariable(
          _rate(l, interest.fixedRate),
          until == null ? '' : _month(l, until),
          _rate(l, interest.followupRate),
        )
      : interest.mode == 'variable'
      ? l.budgetLoanRateVariable(_rate(l, interest.fixedRate))
      : l.budgetLoanRateFixed(_rate(l, interest.fixedRate));
  return '$monthly · $phase';
}

/// When the next installment is due: the day where the loan names one,
/// else the month.
String budgetLoanNextDue(AppLocalizations l, BudgetLoan loan) {
  final date = loan.nextDueDate;
  if (loan.dueDay != null && date != null) return _day(date);
  final month = loan.nextDueMonth;
  return month == null ? l.budgetLoanPaidStatus : _month(l, month);
}

/// Books the next installment of [loan] as the web app does and offers to
/// take it back.
Future<void> payBudgetLoan(
  BuildContext context,
  WidgetRef ref,
  BudgetLoan loan,
) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  // The page may be gone when the person takes the payment back.
  final container = ProviderScope.containerOf(context, listen: false);
  final writer = ref.read(budgetWriterProvider);
  final body = loan.nextPayment(dayKey(ref.read(clockProvider)));
  if (body == null) return;
  void say(String text, {SnackBarAction? action}) => messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        action: action,
        // With an action it would stay until wiped away, over the payments
        // and onto other pages; five seconds as in the web app.
        persist: false,
        duration: action == null
            ? const Duration(milliseconds: 4000)
            : const Duration(seconds: 5),
      ),
    );
  if (writer == null) {
    say(budgetActionFailureText(l, BudgetWriteFailure.signedOut));
    return;
  }
  final (:failure, :payment) = await writer.payLoan(
    loan.id,
    body,
    key: const Uuid().v4(),
  );
  if (failure != null) {
    say(budgetActionFailureText(l, failure));
    return;
  }
  container.invalidate(budgetLoansProvider);
  say(
    l.budgetLoanPaymentAddedOn(_day(body['paid_date']! as String)),
    action: payment == null
        ? null
        : SnackBarAction(
            label: l.undo,
            onPressed: () async {
              final undone = await writer.deleteLoanPayment(loan.id, payment);
              if (undone != null) {
                say(budgetActionFailureText(l, undone));
              } else {
                container.invalidate(budgetLoansProvider);
              }
            },
          ),
  );
}

/// What the page shows while the loans are read or could not be.
List<Widget> _waiting(
  BuildContext context,
  WidgetRef ref,
  AsyncValue<BudgetLoans> shown,
) {
  final l = context.l10n;
  final error = shown.error;
  if (error == null) {
    return const [
      Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      ),
    ];
  }
  return [
    Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Text(
            budgetFailureOf(error) == BudgetFailure.offline
                ? l.budgetLoansOffline
                : budgetFailureText(l, error),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => ref.invalidate(budgetLoansProvider),
            child: Text(l.retry),
          ),
        ],
      ),
    ),
  ];
}

/// The loans of the budget: what is still to pay and still owed, then each
/// loan. Read with a connection only.
class BudgetLoansScreen extends ConsumerStatefulWidget {
  const BudgetLoansScreen({super.key});

  @override
  ConsumerState<BudgetLoansScreen> createState() => _BudgetLoansScreenState();
}

class _BudgetLoansScreenState extends ConsumerState<BudgetLoansScreen> {
  /// Which loans are listed; the running ones on every visit, as in the
  /// web app.
  LoanStatus _status = LoanStatus.active;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final shown = ref.watch(budgetLoansProvider);
    final loans = shown.hasError ? null : shown.value;
    final sort = ref.watch(budgetLoanSortProvider).value ?? LoanSort.start;
    // Without a paid loan there is nothing to choose between.
    final anyPaid = loans?.loans.any((loan) => loan.settled) ?? false;
    final listed = loans == null
        ? const <BudgetLoan>[]
        : sortLoans(
            loansOfStatus(loans.loans, anyPaid ? _status : LoanStatus.all),
            sort,
          );
    return Scaffold(
      appBar: AppBar(
        title: Text(l.budgetLoans),
        actions: [
          if ((loans?.loans.length ?? 0) > 1)
            PopupMenuButton<LoanSort>(
              key: const ValueKey('loan sort'),
              icon: const Icon(Icons.sort),
              tooltip: l.budgetLoanSortLabel,
              initialValue: sort,
              onSelected: (choice) => setBudgetLoanSort(ref, choice),
              itemBuilder: (context) => [
                for (final choice in LoanSort.values)
                  CheckedPopupMenuItem(
                    value: choice,
                    checked: choice == sort,
                    child: Text(switch (choice) {
                      LoanSort.start => l.budgetLoanSortStart,
                      LoanSort.rate => l.budgetLoanSortRate,
                      LoanSort.balance => l.budgetLoanSortBalance,
                    }),
                  ),
              ],
            ),
        ],
      ),
      floatingActionButton: ref.watch(budgetMayWriteProvider)
          ? FloatingActionButton(
              tooltip: l.budgetLoanNew,
              onPressed: () => context.push('/more/budget/loans/new'),
              child: const Icon(Icons.add),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(budgetLoansProvider.future),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: loans == null
              ? _waiting(context, ref, shown)
              : [
                  if (loans.loans.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        l.budgetLoansEmpty,
                        textAlign: TextAlign.center,
                      ),
                    )
                  else ...[
                    _TotalsCard(loans: loans),
                    if (anyPaid)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                        child: SegmentedButton<LoanStatus>(
                          key: const ValueKey('loan status'),
                          showSelectedIcon: false,
                          segments: [
                            ButtonSegment(
                              value: LoanStatus.active,
                              label: Text(l.budgetLoanStatusActive),
                            ),
                            ButtonSegment(
                              value: LoanStatus.paid,
                              label: Text(l.budgetLoanStatusPaid),
                            ),
                            ButtonSegment(
                              value: LoanStatus.all,
                              label: Text(l.budgetLoanStatusAll),
                            ),
                          ],
                          selected: {_status},
                          onSelectionChanged: (choice) =>
                              setState(() => _status = choice.first),
                        ),
                      ),
                    if (listed.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          l.budgetLoanStatusEmpty,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    for (final loan in listed)
                      BudgetLoanCard(
                        loan: loan,
                        onTap: () =>
                            context.push('/more/budget/loans/${loan.id}'),
                      ),
                  ],
                ],
        ),
      ),
    );
  }
}

class _TotalsCard extends StatelessWidget {
  const _TotalsCard({required this.loans});

  final BudgetLoans loans;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    Widget part(String label, BudgetLoanTotals totals, String note) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.labelLarge),
          const SizedBox(height: 4),
          Text(
            budgetAmountText(totals.open, loans.currency, l.localeName),
            style: theme.textTheme.titleLarge,
          ),
          Text(note, style: theme.textTheme.bodySmall),
        ],
      ),
    );
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (loans.borrowed.count > 0)
                  part(
                    l.budgetLoanBorrowed,
                    loans.borrowed,
                    loans.borrowed.interest
                        ? l.budgetLoanRemainingPrincipal
                        : l.budgetLoanStillToPay,
                  ),
                if (loans.borrowed.count > 0 && loans.lent.count > 0)
                  const SizedBox(width: 16),
                if (loans.lent.count > 0)
                  part(l.budgetLoanLent, loans.lent, l.budgetLoanOwedToYou),
              ],
            ),
            if (loans.foreign) ...[
              const SizedBox(height: 8),
              Text(
                l.budgetLoanSummaryConverted(loans.currency),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A loan in the list: who, how far, what is open, when the next
/// installment is due, and the way to book it.
class BudgetLoanCard extends ConsumerWidget {
  const BudgetLoanCard({required this.loan, this.onTap, super.key});

  final BudgetLoan loan;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final end = loan.projectedEndMonth;
    final dates = [
      l.budgetLoanNextDue(budgetLoanNextDue(l, loan)),
      if (end != null) l.budgetLoanProjectedEnd(_month(l, end)),
    ].join(' · ');
    final of = l.budgetLoanRemainingOf(_money(l, loan, loan.openOf));
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(loan.title, style: theme.textTheme.titleMedium),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _money(l, loan, loan.open),
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      [
                        loan.borrowed ? l.budgetLoanBorrowed : l.budgetLoanLent,
                        if (loan.borrower.isNotEmpty) loan.borrower,
                        l.budgetLoanInstallmentMeta(
                          loan.paidInstallments,
                          loan.installmentCount,
                        ),
                      ].join(' · '),
                      style: small,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    loan.interest == null
                        ? of
                        : '${loan.borrowed ? l.budgetLoanRemainingPrincipal : l.budgetLoanOwedToYou} · $of',
                    style: small,
                  ),
                ],
              ),
              if (loan.interest != null) ...[
                const SizedBox(height: 2),
                Text(budgetLoanInterestLine(l, loan), style: small),
              ],
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: loan.progress,
                semanticsLabel: l.budgetLoanPaidAmount,
              ),
              const SizedBox(height: 8),
              Text(loan.settled ? l.budgetLoanPaidStatus : dates, style: small),
              if (!loan.settled && budgetLoanMayChange(ref, loan))
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: BudgetLoanPayButton(loan: loan, outlined: true),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Rate buchen" for money borrowed, "Rückzahlung erhalten" for money lent;
/// off while it books.
class BudgetLoanPayButton extends ConsumerStatefulWidget {
  const BudgetLoanPayButton({
    required this.loan,
    this.outlined = false,
    super.key,
  });

  final BudgetLoan loan;
  final bool outlined;

  @override
  ConsumerState<BudgetLoanPayButton> createState() =>
      _BudgetLoanPayButtonState();
}

class _BudgetLoanPayButtonState extends ConsumerState<BudgetLoanPayButton> {
  bool _busy = false;

  Future<void> _pay() async {
    setState(() => _busy = true);
    try {
      await payBudgetLoan(context, ref, widget.loan);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final label = Text(
      widget.loan.borrowed
          ? l.budgetLoanBookInstallment
          : l.budgetLoanReceiveRepayment,
    );
    final onPressed = _busy ? null : _pay;
    return widget.outlined
        ? OutlinedButton(onPressed: onPressed, child: label)
        : FilledButton.icon(
            onPressed: onPressed,
            icon: const Icon(Icons.check),
            label: label,
          );
  }
}

/// One loan: its figures and details as the report of the web app shows
/// them, then its payments. Who may change it books, deletes a payment or
/// the loan.
class BudgetLoanScreen extends ConsumerWidget {
  const BudgetLoanScreen({required this.loanId, super.key});

  final int loanId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final shown = ref.watch(budgetLoansProvider);
    final loans = shown.hasError ? null : shown.value;
    final loan = loans?.byId(loanId);
    final mayChange = loan != null && budgetLoanMayChange(ref, loan);
    return Scaffold(
      appBar: AppBar(
        title: Text(loan?.title ?? l.budgetLoans),
        actions: [
          if (mayChange)
            IconButton(
              tooltip: l.budgetLoanEdit,
              icon: const Icon(Icons.edit_outlined),
              onPressed: () =>
                  context.push('/more/budget/loans/${loan.id}/edit'),
            ),
          if (mayChange)
            IconButton(
              tooltip: l.budgetLoanDelete,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(context, ref, loan),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(budgetLoansProvider.future),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: loans == null
              ? _waiting(context, ref, shown)
              : loan == null
              ? [
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(l.budgetLoanGone, textAlign: TextAlign.center),
                  ),
                ]
              : _parts(context, ref, loan, mayChange),
        ),
      ),
    );
  }

  List<Widget> _parts(
    BuildContext context,
    WidgetRef ref,
    BudgetLoan loan,
    bool mayChange,
  ) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final interest = loan.interest;
    Widget figure(String label, String value) => ListTile(
      dense: true,
      title: Text(label),
      trailing: Text(value, style: theme.textTheme.titleSmall),
    );
    Widget detail(String label, String value) => ListTile(
      dense: true,
      title: Text(label),
      subtitle: Text(value, style: theme.textTheme.bodyLarge),
    );
    final paidLabel = loan.borrowed
        ? l.budgetLoanPaidAmount
        : l.budgetLoanReceivedAmount;
    final forecast = loan.forecastInstallments;
    final installments =
        interest != null &&
            forecast != null &&
            forecast != loan.remainingInstallments
        ? l.budgetLoanRemainingInstallmentsForecast(
            forecast,
            loan.remainingInstallments,
          )
        : '${loan.remainingInstallments}';
    final account = loan.accountId == null
        ? null
        : ref.watch(budgetHeldProvider).accounts[loan.accountId];
    final payments = [...loan.payments]
      ..sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        return byDate != 0 ? byDate : b.number.compareTo(a.number);
      });
    final base = ref.watch(householdCurrencyProvider).value ?? 'EUR';
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text(
          [
            loan.borrowed ? l.budgetLoanBorrowed : l.budgetLoanLent,
            if (loan.borrower.isNotEmpty) loan.borrower,
            if (loan.settled) l.budgetLoanPaidStatus,
          ].join(' · '),
          style: theme.textTheme.titleMedium,
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: LinearProgressIndicator(
          value: loan.progress,
          semanticsLabel: paidLabel,
        ),
      ),
      if (interest != null) ...[
        figure(
          l.budgetLoanPrincipalAmount,
          _money(l, loan, interest.principal),
        ),
        figure(
          loan.borrowed
              ? l.budgetLoanRemainingPrincipal
              : l.budgetLoanOwedToYou,
          _money(l, loan, loan.remainingPrincipal),
        ),
        figure(l.budgetLoanStillToPay, _money(l, loan, loan.remaining)),
      ] else ...[
        figure(l.budgetLoanAmount, _money(l, loan, loan.total)),
        figure(l.budgetLoanRemainingAmount, _money(l, loan, loan.remaining)),
      ],
      figure(paidLabel, _money(l, loan, loan.paid)),
      figure(l.budgetLoanRemainingInstallments, installments),
      if (!loan.settled)
        figure(l.budgetLoanNextDueLabel, budgetLoanNextDue(l, loan)),
      if (account != null) detail(l.budgetLoanAccount, account),
      if (loan.startMonth != null)
        detail(l.budgetLoanStartMonth, _month(l, loan.startMonth!)),
      if (loan.dueDay != null) detail(l.budgetLoanDueDay, '${loan.dueDay}'),
      if (interest?.initialRepaymentRate != null)
        detail(
          l.budgetLoanInitialRepayment,
          NumberFormat(
            '#,##0.##',
            numberLocale(l.localeName),
          ).format(interest!.initialRepaymentRate),
        ),
      if (interest != null)
        detail(l.budgetLoanInterestMode, budgetLoanInterestLine(l, loan)),
      if (loan.notes != null) detail(l.budgetLoanNotes, loan.notes!),
      if (loan.foreign)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Text(
            l.budgetLoanRateInfo(
              loan.currency,
              NumberFormat(
                '#,##0.######',
                numberLocale(l.localeName),
              ).format(loan.exchangeRate),
              base,
              budgetAmountText(
                (loan.open * loan.exchangeRate).round(),
                base,
                l.localeName,
              ),
            ),
            style: theme.textTheme.bodySmall,
          ),
        ),
      if (!loan.settled && mayChange)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: BudgetLoanPayButton(loan: loan),
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(
          l.budgetLoanTransactions,
          style: theme.textTheme.titleSmall,
        ),
      ),
      if (payments.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(l.budgetLoanNoTransactions),
        )
      else
        for (final payment in payments)
          ListTile(
            title: Text(
              l.budgetLoanInstallmentNumber(
                payment.number,
                loan.installmentCount,
              ),
            ),
            subtitle: Text(
              [
                _day(payment.date),
                if (payment.entryId == null) l.budgetLoanSeeded,
              ].join(' · '),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _money(l, loan, payment.cents),
                  style: theme.textTheme.titleSmall,
                ),
                // One added afterwards booked nothing that could be changed.
                if (mayChange && payment.entryId != null)
                  IconButton(
                    key: ValueKey('loan payment edit ${payment.id}'),
                    tooltip: l.budgetEdit,
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => _editPayment(context, ref, loan, payment),
                  ),
                if (mayChange)
                  IconButton(
                    tooltip: l.budgetLoanPaymentDelete,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () =>
                        _deletePayment(context, ref, loan, payment),
                  ),
              ],
            ),
          ),
    ];
  }

  /// Opens the entry [payment] booked in the form of an entry, as the web
  /// app does: the same row the month lists, read anew.
  Future<void> _editPayment(
    BuildContext context,
    WidgetRef ref,
    BudgetLoan loan,
    BudgetLoanPayment payment,
  ) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final reader = ref.read(budgetReaderProvider);
    BudgetEntry? entry;
    var failure = reader == null ? BudgetWriteFailure.signedOut : null;
    if (reader != null) {
      try {
        entry = (await reader.loanEntries(loan.id))
            .where((e) => e.id == payment.entryId)
            .firstOrNull;
        if (entry == null) failure = BudgetWriteFailure.gone;
      } on Object catch (error) {
        failure = budgetWriteFailureOf(error);
      }
      // Whoever left meanwhile does not want the form over another page.
      if (!context.mounted) return;
    }
    if (failure != null) {
      // What the page shows is not what the server holds.
      if (failure == BudgetWriteFailure.gone) {
        ref.invalidate(budgetLoansProvider);
      }
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(budgetActionFailureText(l, failure))),
        );
      return;
    }
    unawaited(router.push('/more/budget/edit', extra: entry));
  }

  Future<void> _deletePayment(
    BuildContext context,
    WidgetRef ref,
    BudgetLoan loan,
    BudgetLoanPayment payment,
  ) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final sure = await confirmAction(
      context,
      title: l.budgetLoanPaymentDeleteConfirm,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure) return;
    final writer = ref.read(budgetWriterProvider);
    final failure = writer == null
        ? BudgetWriteFailure.signedOut
        : await writer.deleteLoanPayment(loan.id, payment.id);
    if (failure == null) ref.invalidate(budgetLoansProvider);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            failure == null
                ? l.budgetLoanPaymentDeleted
                : budgetActionFailureText(l, failure),
          ),
        ),
      );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    BudgetLoan loan,
  ) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final sure = await confirmAction(
      context,
      title: l.budgetLoanDelete,
      detail: l.budgetLoanDeleteConfirm(loan.title),
      confirm: l.delete,
      destructive: true,
    );
    if (!sure) return;
    final writer = ref.read(budgetWriterProvider);
    final failure = writer == null
        ? BudgetWriteFailure.signedOut
        : await writer.deleteLoan(loan.id);
    if (failure == null) {
      container.invalidate(budgetLoansProvider);
      if (router.canPop()) router.pop();
    }
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            failure == null
                ? l.budgetLoanDeleted
                : budgetActionFailureText(l, failure),
          ),
        ),
      );
  }
}
