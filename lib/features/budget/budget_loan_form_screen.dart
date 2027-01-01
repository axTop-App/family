import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/account/household_region.dart';
import '../../core/budget/budget.dart';
import '../../core/budget/budget_writer.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../l10n/app_localizations.dart';
import 'budget_providers.dart';

/// What the form says to a refusal, the server's or its own, with the
/// limit it names; [fallback] for a reason it does not know.
String budgetLoanRefusalText(
  AppLocalizations l,
  String? reason,
  int? max, {
  String? fallback,
}) => switch (reason) {
  'loan_title_invalid' => l.budgetLoanTitleInvalid,
  'loan_borrower_invalid' => l.budgetLoanBorrowerRequired,
  'loan_start_month_invalid' => l.budgetLoanStartMonthRequired,
  'loan_notes_invalid' => l.budgetLoanNotesInvalid,
  'loan_amount_invalid' => l.budgetLoanAmountInvalid,
  'loan_installments_invalid' =>
    max == null
        ? l.budgetLoanInstallmentsRequired
        : l.budgetLoanInstallmentsRange(max),
  'loan_principal_invalid' => l.budgetLoanPrincipalRequired,
  'loan_rate_invalid' ||
  'loan_followup_rate_invalid' => l.budgetLoanRateRequired,
  'loan_repayment_invalid' => l.budgetLoanRepaymentRequired,
  'loan_fixed_period_invalid' => l.budgetLoanFixedPeriodRequired,
  'loan_not_amortizing' => l.budgetLoanPreviewInvalid,
  'loan_term_too_long' =>
    max == null ? l.budgetLoanPreviewInvalid : l.budgetLoanTermTooLong(max),
  'loan_currency_invalid' => l.budgetLoanCurrencyInvalid,
  'loan_exchange_rate_invalid' => l.budgetLoanExchangeRateRequired,
  'loan_account_invalid' => l.budgetLoanAccountNotFound,
  'loan_due_day_invalid' => l.budgetLoanDueDayInvalid,
  'loan_paid_installments_invalid' => l.budgetLoanPaidInstallmentsInvalid,
  'loan_paid_installments_exceed' =>
    max == null
        ? l.budgetLoanPaidInstallmentsTooMany
        : l.budgetLoanPaidInstallmentsMax(max),
  'loan_term_below_paid' => l.budgetLoanTermBelowPaid,
  _ => fallback ?? l.budgetLoanSaveFailed,
};

/// The fields at the end of the form, behind "Weitere Angaben".
const _moreFields = {
  BudgetLoanField.title,
  BudgetLoanField.account,
  BudgetLoanField.currency,
  BudgetLoanField.exchangeRate,
  BudgetLoanField.notes,
};

/// Files a new loan or changes the one numbered [loanId], with the fields
/// of the web app's loan dialog. With a connection only.
class BudgetLoanFormScreen extends ConsumerStatefulWidget {
  const BudgetLoanFormScreen({this.loanId, super.key});

  final int? loanId;

  @override
  ConsumerState<BudgetLoanFormScreen> createState() =>
      _BudgetLoanFormScreenState();
}

class _BudgetLoanFormScreenState extends ConsumerState<BudgetLoanFormScreen> {
  final _key = const Uuid().v4();
  final _paid = TextEditingController();
  final _fieldKeys = {for (final f in BudgetLoanField.values) f: GlobalKey()};
  bool _ready = false;
  BudgetLoan? _loan;
  String _base = 'EUR';
  late BudgetLoanDraft _initial;
  late BudgetLoanDraft _draft;
  bool _more = false;
  bool _saving = false;
  bool _closing = false;

  /// What keeps the loan from going, shown at its field.
  BudgetLoanFault? _fault;

  /// A failure that belongs to no field.
  String? _message;

  Timer? _previewTimer;
  Map<String, Object?>? _previewAsked;
  int _previewRequest = 0;
  BudgetLoanPreview? _preview;

  bool get _filing => widget.loanId == null;
  bool get _dirty => _draft != _initial;

  @override
  void dispose() {
    _previewTimer?.cancel();
    _paid.dispose();
    super.dispose();
  }

  /// Takes the loans as read, once.
  void _start(BudgetLoans? loans) {
    if (_ready) return;
    _ready = true;
    _base = loans?.currency ?? 'EUR';
    final id = widget.loanId;
    final loan = id == null ? null : loans?.byId(id);
    _loan = loan;
    final today = ref.read(budgetTodayProvider);
    _initial = _draft = loan == null
        ? BudgetLoanDraft(
            startMonth:
                '${today.year}-${today.month.toString().padLeft(2, '0')}',
            currency: _base,
            // What a household enters is mostly what it pays off.
            borrowed: true,
          )
        : BudgetLoanDraft.of(loan);
    _paid.text = _draft.paid;
    _more = _draft.hasMore(_base);
    _askPreview();
  }

  void _change(BudgetLoanDraft Function(BudgetLoanDraft) change) {
    setState(() {
      _draft = change(_draft);
      if (_fault != null &&
          budgetLoanRefusalField(_fault!.reason, mode: _draft.mode) != null) {
        _fault = null;
      }
      _suggestPaid();
    });
    _askPreview();
  }

  /// Fills "Bereits gezahlte Raten" with the months since the start until
  /// the person types there.
  void _suggestPaid() {
    if (!_filing || _draft.paidTouched) return;
    final term = _preview?.ok == true ? _preview!.months : null;
    final paid =
        '${_draft.suggestedPaid(ref.read(budgetTodayProvider), term: term)}';
    if (paid == _draft.paid) return;
    _draft = _draft.copyWith(paid: paid);
    _paid.text = paid;
  }

  /// Asks the server what the interest comes to, 300 ms after the last
  /// change, as the web app does; an answer overtaken by a later change is
  /// dropped.
  void _askPreview() {
    final body = _draft.previewBody();
    if (mapEquals(body, _previewAsked)) return;
    _previewAsked = body;
    _previewTimer?.cancel();
    final request = ++_previewRequest;
    if (_preview != null) {
      setState(() {
        _preview = null;
        _suggestPaid();
      });
    }
    if (body == null) return;
    _previewTimer = Timer(const Duration(milliseconds: 300), () async {
      BudgetLoanPreview? preview;
      try {
        preview = await ref.read(budgetReaderProvider)?.loanPreview(body);
      } on Exception {
        preview = null;
      }
      if (!mounted || request != _previewRequest) return;
      setState(() {
        _preview = preview;
        _suggestPaid();
      });
    });
  }

  void _show(BudgetLoanFault fault) {
    final field = budgetLoanRefusalField(fault.reason, mode: _draft.mode);
    setState(() {
      _fault = field == null ? null : fault;
      _message = field == null
          ? budgetLoanRefusalText(context.l10n, fault.reason, fault.max)
          : null;
      if (_moreFields.contains(field)) _more = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = field == null ? null : _fieldKeys[field]?.currentContext;
      if (target != null && target.mounted) {
        unawaited(
          Scrollable.ensureVisible(
            target,
            alignment: 0.2,
            duration: const Duration(milliseconds: 200),
          ),
        );
      }
    });
  }

  Future<void> _save() async {
    final l = context.l10n;
    final fault = _draft.fault(baseCurrency: _base, filing: _filing);
    if (fault != null) {
      _show(fault);
      return;
    }
    final writer = ref.read(budgetWriterProvider);
    if (writer == null) {
      setState(
        () =>
            _message = budgetWriteFailureText(l, BudgetWriteFailure.signedOut),
      );
      return;
    }
    final accounts = ref.read(budgetHeldProvider).accountList;
    setState(() {
      _saving = true;
      _fault = null;
      _message = null;
    });
    final (:failure, :reason, :max) = await writer.saveLoan(
      _loan?.id,
      _draft.body(
        baseCurrency: _base,
        filing: _filing,
        withAccount: accounts.isNotEmpty,
      ),
      key: _key,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (failure == BudgetWriteFailure.refused) {
      _show((reason: reason ?? '', max: max));
      return;
    }
    if (failure != null) {
      setState(() => _message = budgetWriteFailureText(l, failure));
      return;
    }
    ProviderScope.containerOf(
      context,
      listen: false,
    ).invalidate(budgetLoansProvider);
    setState(() => _closing = true);
    final messenger = ScaffoldMessenger.of(context);
    if (context.canPop()) context.pop(true);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          _filing ? l.budgetLoanAddedToast : l.budgetLoanSavedToast,
        ),
      ),
    );
  }

  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (!sure || !mounted) return;
    setState(() => _closing = true);
    if (context.canPop()) context.pop();
  }

  Future<void> _pickMonth() async {
    // Else the keyboard comes back for the last field once the dialog
    // closes: unfocusing the field itself clears what the page remembers.
    FocusManager.instance.primaryFocus?.unfocus();
    final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(_draft.startMonth);
    final today = ref.read(budgetTodayProvider);
    final shown = match == null
        ? DateTime(today.year, today.month)
        : DateTime(int.parse(match.group(1)!), int.parse(match.group(2)!));
    final picked = await showDatePicker(
      context: context,
      initialDate: shown,
      firstDate: DateTime(1970),
      lastDate: DateTime(today.year + 50, 12, 31),
      helpText: context.l10n.budgetLoanStartMonth,
    );
    if (picked == null || !mounted) return;
    _change(
      (d) => d.copyWith(
        startMonth: '${picked.year}-${picked.month.toString().padLeft(2, '0')}',
      ),
    );
  }

  /// The error at [field], if the fault is there.
  String? _error(BudgetLoanField field) {
    final fault = _fault;
    if (fault == null) return null;
    if (budgetLoanRefusalField(fault.reason, mode: _draft.mode) != field) {
      return null;
    }
    return budgetLoanRefusalText(context.l10n, fault.reason, fault.max);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final shown = ref.watch(budgetLoansProvider);
    final loans = shown.hasError ? null : shown.value;
    final waiting = !_ready && loans == null && !shown.hasError;
    if (!waiting) _start(loans);
    final missing = widget.loanId != null && _ready && _loan == null;
    return FormGuard(
      canPop: _closing || !_ready || !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_filing ? l.budgetLoanNew : l.budgetLoanEdit),
          actions: [
            if (_saving)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else if (_ready && !missing)
              TextButton(
                onPressed: _save,
                child: Text(_filing ? l.add : l.save),
              ),
          ],
        ),
        body: waiting
            ? const Center(child: CircularProgressIndicator())
            : missing
            ? Padding(
                padding: const EdgeInsets.all(32),
                child: Text(l.budgetLoanGone, textAlign: TextAlign.center),
              )
            : AbsorbPointer(absorbing: _saving, child: _fields(context)),
      ),
    );
  }

  Widget _keyed(BudgetLoanField field, Widget child) =>
      KeyedSubtree(key: _fieldKeys[field], child: child);

  InputDecoration _decoration(
    String label, {
    BudgetLoanField? field,
    String? hint,
    String? helper,
    String? suffix,
  }) => InputDecoration(
    labelText: label,
    hintText: hint,
    helperText: helper,
    helperMaxLines: 4,
    suffixText: suffix,
    border: const OutlineInputBorder(),
    errorText: field == null ? null : _error(field),
    errorMaxLines: 3,
  );

  Widget _text(
    BudgetLoanField field,
    String label,
    String value,
    BudgetLoanDraft Function(BudgetLoanDraft, String) change, {
    String? hint,
    String? helper,
    String? suffix,
    int? maxLength,
    int maxLines = 1,
    TextInputType? keyboard,
    Key? key,
  }) => _keyed(
    field,
    Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        key: key,
        initialValue: value,
        maxLength: maxLength,
        maxLines: maxLines,
        keyboardType: keyboard,
        textCapitalization: keyboard == null
            ? TextCapitalization.sentences
            : TextCapitalization.none,
        decoration: _decoration(
          label,
          field: field,
          hint: hint,
          helper: helper,
          suffix: suffix,
        ),
        onChanged: (text) => _change((d) => change(d, text)),
      ),
    ),
  );

  static const _decimal = TextInputType.numberWithOptions(decimal: true);
  static const _whole = TextInputType.number;

  String _previewText(AppLocalizations l, BudgetLoanPreview preview) {
    if (!preview.ok) {
      return budgetLoanRefusalText(
        l,
        preview.reason,
        preview.max,
        fallback: l.budgetLoanPreviewInvalid,
      );
    }
    final months = preview.months!;
    String money(int cents) =>
        budgetAmountText(cents, _draft.currency, l.localeName);
    return l.budgetLoanPreviewSummary(
      money(preview.monthlyPayment!),
      l.budgetLoanTermYearsMonths(months ~/ 12, months % 12),
      money(preview.totalInterest ?? 0),
    );
  }

  Widget _fields(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final draft = _draft;
    final message = _message;
    final preview = _preview;
    final accounts = [
      for (final account in ref.watch(budgetHeldProvider).accountList)
        if (!account.archived || account.id == draft.accountId) account,
    ];
    final foreign = draft.currency != _base;
    final startMatch = RegExp(r'^(\d{4})-(\d{2})$')
        .firstMatch(draft.startMonth);
    final start = startMatch == null
        ? ''
        : DateFormat.yMMMM(l.localeName).format(
            DateTime(
              int.parse(startMatch.group(1)!),
              int.parse(startMatch.group(2)!),
            ),
          );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        if (message != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              message,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        ..._amountAndTerms(draft: draft, preview: preview),
        ..._startAndFiling(start: start, draft: draft),
        if (_more) ...[
          ..._furtherFields(draft: draft, accounts: accounts, foreign: foreign),
        ],
      ],
    );
  }

  /// Amount, interest and how the loan is paid off.
  List<Widget> _amountAndTerms({
    required BudgetLoanDraft draft,
    required BudgetLoanPreview? preview,
  }) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: DropdownButtonFormField<bool>(
          initialValue: draft.borrowed,
          isExpanded: true,
          decoration: _decoration(l.budgetLoanDirectionLabel),
          items: [
            DropdownMenuItem(
              value: false,
              child: Text(l.budgetLoanDirectionLent),
            ),
            DropdownMenuItem(
              value: true,
              child: Text(l.budgetLoanDirectionBorrowed),
            ),
          ],
          onChanged: (borrowed) {
            if (borrowed != null) {
              _change((d) => d.copyWith(borrowed: borrowed));
            }
          },
        ),
      ),
      _text(
        BudgetLoanField.borrower,
        draft.borrowed ? l.budgetLoanLenderLabel : l.budgetLoanBorrowerLabel,
        draft.borrower,
        (d, t) => d.copyWith(borrower: t),
        hint: draft.borrowed
            ? l.budgetLoanLenderPlaceholder
            : l.budgetLoanBorrowerPlaceholder,
        maxLength: budgetLoanBorrowerMax,
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: DropdownButtonFormField<String>(
          initialValue: draft.mode,
          isExpanded: true,
          decoration: _decoration(l.budgetLoanInterestMode),
          items: [
            for (final mode in budgetLoanModes)
              DropdownMenuItem(
                value: mode,
                child: Text(switch (mode) {
                  'fixed' => l.budgetLoanInterestFixed,
                  'variable' => l.budgetLoanInterestVariable,
                  'fixed_then_variable' =>
                    l.budgetLoanInterestFixedThenVariable,
                  _ => l.budgetLoanInterestNone,
                }),
              ),
          ],
          onChanged: (mode) {
            if (mode != null) _change((d) => d.copyWith(mode: mode));
          },
        ),
      ),
      if (!draft.interest) ...[
        _text(
          BudgetLoanField.amount,
          l.budgetLoanAmount,
          draft.amount,
          (d, t) => d.copyWith(amount: t),
          keyboard: _decimal,
          suffix: draft.currency,
        ),
        _text(
          BudgetLoanField.installments,
          l.budgetLoanInstallmentsLabel,
          draft.installments,
          (d, t) => d.copyWith(installments: t),
          keyboard: _whole,
        ),
      ] else ...[
        _text(
          BudgetLoanField.principal,
          l.budgetLoanPrincipalAmount,
          draft.principal,
          (d, t) => d.copyWith(principal: t),
          keyboard: _decimal,
          suffix: draft.currency,
        ),
        _text(
          BudgetLoanField.rate,
          draft.mode == 'variable'
              ? l.budgetLoanVariableRateLabel
              : l.budgetLoanFixedRateLabel,
          draft.rate,
          (d, t) => d.copyWith(rate: t),
          keyboard: _decimal,
        ),
        _text(
          BudgetLoanField.repayment,
          l.budgetLoanInitialRepayment,
          draft.repayment,
          (d, t) => d.copyWith(repayment: t),
          keyboard: _decimal,
        ),
        if (draft.mode == 'fixed_then_variable') ...[
          _text(
            BudgetLoanField.period,
            l.budgetLoanFixedPeriodLabel,
            draft.period,
            (d, t) => d.copyWith(period: t),
            keyboard: _whole,
          ),
          _text(
            BudgetLoanField.followup,
            l.budgetLoanFollowupRateLabel,
            draft.followup,
            (d, t) => d.copyWith(followup: t),
            keyboard: _decimal,
          ),
        ],
        if (draft.mode == 'variable')
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              l.budgetLoanVariableHint,
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (preview != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              _previewText(l, preview),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: preview.ok ? null : theme.colorScheme.error,
              ),
            ),
          ),
      ],
    ];
  }

  /// When the loan starts and how its payments are filed.
  List<Widget> _startAndFiling({
    required String start,
    required BudgetLoanDraft draft,
  }) {
    final l = context.l10n;
    return [
      _keyed(
        BudgetLoanField.startMonth,
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: InkWell(
            onTap: _pickMonth,
            child: InputDecorator(
              decoration: _decoration(
                l.budgetLoanStartMonth,
                field: BudgetLoanField.startMonth,
              ).copyWith(suffixIcon: const Icon(Icons.calendar_month)),
              child: Text(start),
            ),
          ),
        ),
      ),
      _text(
        BudgetLoanField.dueDay,
        l.budgetLoanDueDay,
        draft.dueDay,
        (d, t) => d.copyWith(dueDay: t),
        keyboard: _whole,
        helper: l.budgetLoanDueDayHint,
      ),
      if (_filing)
        _keyed(
          BudgetLoanField.paid,
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: TextField(
              controller: _paid,
              keyboardType: _whole,
              decoration: _decoration(
                l.budgetLoanPaidInstallmentsLabel,
                field: BudgetLoanField.paid,
                helper: l.budgetLoanPaidInstallmentsHint,
              ),
              onChanged: (text) =>
                  _change((d) => d.copyWith(paid: text, paidTouched: true)),
            ),
          ),
        ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(l.budgetLoanMoreDetails),
        subtitle: Text(l.budgetLoanMoreDetailsHint),
        trailing: Icon(_more ? Icons.expand_less : Icons.expand_more),
        onTap: () => setState(() => _more = !_more),
      ),
    ];
  }

  /// What a loan may carry besides.
  List<Widget> _furtherFields({
    required BudgetLoanDraft draft,
    required List<BudgetAccount> accounts,
    required bool foreign,
  }) {
    final l = context.l10n;
    return [
      const SizedBox(height: 8),
      _text(
        BudgetLoanField.title,
        l.budgetLoanTitleLabel,
        draft.title,
        (d, t) => d.copyWith(title: t),
        hint: l.budgetLoanTitlePlaceholder,
        maxLength: budgetLoanTitleMax,
      ),
      if (accounts.isNotEmpty)
        _keyed(
          BudgetLoanField.account,
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: DropdownButtonFormField<int?>(
              initialValue: draft.accountId,
              isExpanded: true,
              decoration: _decoration(
                l.budgetLoanAccount,
                field: BudgetLoanField.account,
              ),
              items: [
                DropdownMenuItem(child: Text(l.budgetNoAccount)),
                for (final account in accounts)
                  DropdownMenuItem(
                    value: account.id,
                    child: Text(account.name),
                  ),
              ],
              onChanged: (id) =>
                  _change((d) => d.copyWith(accountId: () => id)),
            ),
          ),
        ),
      _keyed(
        BudgetLoanField.currency,
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: DropdownButtonFormField<String>(
            initialValue: draft.currency,
            isExpanded: true,
            decoration: _decoration(
              l.budgetLoanCurrencyLabel,
              field: BudgetLoanField.currency,
            ),
            items: [
              for (final code in {
                ...householdCurrencies,
                _base,
                draft.currency,
              })
                DropdownMenuItem(
                  value: code,
                  child: Text(currencyLabel(code, l.localeName)),
                ),
            ],
            onChanged: (code) {
              if (code != null) _change((d) => d.withCurrency(code));
            },
          ),
        ),
      ),
      if (foreign)
        _text(
          BudgetLoanField.exchangeRate,
          l.budgetLoanExchangeRateLabel,
          draft.exchangeRate,
          (d, t) => d.copyWith(exchangeRate: t),
          keyboard: _decimal,
          helper: l.budgetLoanExchangeRateHint(draft.currency, _base),
          key: ValueKey('rate-${draft.currency}'),
        ),
      _text(
        BudgetLoanField.notes,
        l.budgetLoanNotes,
        draft.notes,
        (d, t) => d.copyWith(notes: t),
        maxLength: budgetLoanNotesMax,
        maxLines: 3,
      ),
    ];
  }
}
