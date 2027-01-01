import 'dart:async';
import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import 'bank_csv.dart';
import 'budget.dart';

/// Why a change to the budget did not go through.
enum BudgetWriteFailure {
  offline,
  unanswered,
  temporary,
  signedOut,
  readOnly,
  noAccess,

  /// Each member keeps an own budget, and the entry is somebody else's.
  notOwner,
  gone,

  /// The expected entry is booked already.
  booked,
  title,
  amount,

  /// The payment of a loan is more than what is left of the loan.
  exceedsLoan,
  date,

  /// The start of a series cannot move before the month of its booked
  /// first entry.
  startTooEarly,
  category,
  subcategory,
  account,
  count,

  /// The name of an account is missing or too long.
  name,

  /// The limit of a credit card is below zero.
  creditLimit,

  /// The account has transfers and can only be archived.
  hasTransfers,

  /// Receipts are documents, and the account may not read them.
  noDocuments,

  /// Inviting a contact takes the right to read the contacts.
  noContacts,

  /// A transfer names an archived account.
  transferArchived,

  /// The accounts of a transfer keep different currencies.
  transferCurrency,

  /// The name of a category or subcategory is missing or too long.
  categoryName,

  /// Another category or subcategory has this name already.
  nameTaken,

  /// Entries still carry the category or subcategory; the count comes with
  /// [BudgetCategoryDelete].
  inUse,

  /// The last category of its kind or the last subcategory of its category.
  last,

  /// The loan is paid off, or the installment is paid already.
  settled,

  /// No exchange rate is known for the currency of the loan's account.
  rate,

  /// The group of shared expenses is archived and takes no changes.
  archived,

  /// A group of the shared expenses that has expenses or payments cannot
  /// be deleted, only archived.
  history,

  /// Another account has the user name already.
  usernameTaken,

  /// Another account has the email address already.
  emailInUse,

  /// A series would end before it begins.
  endBeforeStart,

  /// The new entry could not be split, so nothing was filed: the split does
  /// not fit, somebody is not in the group, or the group is archived.
  splitInvalid,
  splitNotMember,
  splitArchived,

  /// The payment is income in the budget already, or was taken back.
  incomeExists,
  paymentReversed,

  /// The income of a payment was changed in the meantime, or belongs to a
  /// transfer or a loan by now: it is not removed with the payment.
  incomeEdited,
  incomeTied,
  refused,
}

/// What deleting a category or subcategory answers: no failure when it went
/// through, and for [BudgetWriteFailure.inUse] how many carry it.
typedef BudgetCategoryDelete = ({BudgetWriteFailure? failure, int count});

BudgetWriteFailure budgetWriteFailureOf(Object error) {
  if (error is! ApiException) return BudgetWriteFailure.unanswered;
  return switch (error.kind) {
    ApiErrorKind.network =>
      error.maybeDelivered
          ? BudgetWriteFailure.unanswered
          : BudgetWriteFailure.offline,
    ApiErrorKind.unauthorized => BudgetWriteFailure.signedOut,
    ApiErrorKind.forbidden => switch (error.reason) {
      'module_read_only' => BudgetWriteFailure.readOnly,
      'module_access_denied' => BudgetWriteFailure.noAccess,
      // Receipts are documents: linking one takes the right to read them.
      'cross_module_access' => BudgetWriteFailure.noDocuments,
      'budget_income_forbidden' => BudgetWriteFailure.notOwner,
      // "You cannot modify this entry." comes without a reason.
      null => BudgetWriteFailure.notOwner,
      _ => BudgetWriteFailure.noAccess,
    },
    ApiErrorKind.notFound => BudgetWriteFailure.gone,
    ApiErrorKind.rejected => switch (error.reason) {
      'entry_already_booked' => BudgetWriteFailure.booked,
      'entry_title_invalid' ||
      'budget_title_invalid' => BudgetWriteFailure.title,
      'entry_amount_invalid' ||
      'amount_invalid' ||
      'loan_payment_amount_invalid' ||
      'account_balance_invalid' => BudgetWriteFailure.amount,
      'entry_amount_exceeds_loan' ||
      'loan_payment_amount_exceeds' => BudgetWriteFailure.exceedsLoan,
      'entry_date_invalid' ||
      'entry_end_date_invalid' ||
      'budget_date_invalid' ||
      'loan_payment_date_invalid' => BudgetWriteFailure.date,
      'series_start_too_early' => BudgetWriteFailure.startTooEarly,
      'series_end_before_start' => BudgetWriteFailure.endBeforeStart,
      'entry_split_invalid' => BudgetWriteFailure.splitInvalid,
      'entry_split_not_member' => BudgetWriteFailure.splitNotMember,
      'entry_split_archived' => BudgetWriteFailure.splitArchived,
      'budget_income_exists' => BudgetWriteFailure.incomeExists,
      'settlement_reversed' => BudgetWriteFailure.paymentReversed,
      'budget_income_edited' => BudgetWriteFailure.incomeEdited,
      'budget_entry_transfer' ||
      'budget_entry_loan' => BudgetWriteFailure.incomeTied,
      'transfer_account_archived' => BudgetWriteFailure.transferArchived,
      'transfer_currency_mismatch' => BudgetWriteFailure.transferCurrency,
      'entry_category_invalid' ||
      'budget_category_invalid' => BudgetWriteFailure.category,
      'entry_subcategory_invalid' => BudgetWriteFailure.subcategory,
      'entry_account_invalid' ||
      'budget_account_invalid' => BudgetWriteFailure.account,
      'entry_interval_count_invalid' => BudgetWriteFailure.count,
      'account_name_invalid' => BudgetWriteFailure.name,
      'account_credit_limit_invalid' => BudgetWriteFailure.creditLimit,
      'account_has_transfers' => BudgetWriteFailure.hasTransfers,
      'category_name_invalid' ||
      'subcategory_name_invalid' => BudgetWriteFailure.categoryName,
      'category_exists' ||
      'subcategory_exists' ||
      'subscriptions_category_exists' ||
      'subscriptions_payment_method_exists' => BudgetWriteFailure.nameTaken,
      'category_in_use' || 'subcategory_in_use' => BudgetWriteFailure.inUse,
      'category_last' || 'subcategory_last' => BudgetWriteFailure.last,
      'loan_settled' || 'loan_installment_paid' => BudgetWriteFailure.settled,
      'loan_payment_rate_unavailable' => BudgetWriteFailure.rate,
      'group_archived' => BudgetWriteFailure.archived,
      'unknown_budget_category' => BudgetWriteFailure.category,
      _ => BudgetWriteFailure.refused,
    },
    ApiErrorKind.server ||
    ApiErrorKind.rateLimited => BudgetWriteFailure.temporary,
    _ => BudgetWriteFailure.unanswered,
  };
}

/// Changes entries of the budget on the server, with a connection only.
/// Every call answers `null` when it went through and has the budget read
/// anew.
class BudgetWriter {
  BudgetWriter({
    required this.api,
    required this.refresh,
    required this.refreshRights,
    required this.sessionEnded,
  });

  final ApiClient api;

  /// Reads the budget again.
  final Future<void> Function() refresh;

  /// Reads again what the account may do.
  final Future<void> Function() refreshRights;

  /// The server no longer accepts the sign-in.
  final Future<void> Function() sessionEnded;

  /// Files a new entry. [key] names the try: sent again with the same
  /// body, the server files the entry once. [answered] gets what the server
  /// says the entry is now, here and at the three calls below.
  Future<BudgetWriteFailure?> create(
    Map<String, Object?> body, {
    required String key,
    void Function(Object? answer)? answered,
  }) => _send(
    () => _post('/budget', body: body, key: key),
    answered: answered,
  );

  /// Writes [body] over the entry [id], or with [series] over every
  /// occurrence of its series from today on.
  Future<BudgetWriteFailure?> update(
    int id,
    Map<String, Object?> body, {
    bool series = false,
    void Function(Object? answer)? answered,
  }) => _send(
    () => api.put(series ? '/budget/$id/series' : '/budget/$id', body: body),
    answered: answered,
  );

  /// Files a transfer: both sides at once; [key] names the try, as at
  /// [create].
  Future<BudgetWriteFailure?> createTransfer(
    Map<String, Object?> body, {
    required String key,
    void Function(Object? answer)? answered,
  }) => _send(
    () => _post('/budget/transfers', body: body, key: key),
    answered: answered,
  );

  /// Writes [body] over the transfer that [id] is a side of, or with
  /// [series] over its series from today on.
  Future<BudgetWriteFailure?> updateTransfer(
    int id,
    Map<String, Object?> body, {
    bool series = false,
    void Function(Object? answer)? answered,
  }) => _send(
    () => api.put(
      series ? '/budget/transfers/$id/series' : '/budget/transfers/$id',
      body: body,
    ),
    answered: answered,
  );

  /// Deletes the entry [id], or with [series] its whole series. An entry
  /// that is gone already is what the person wanted.
  Future<BudgetWriteFailure?> delete(int id, {bool series = false}) async {
    final failure = await _send(
      () => api.delete(series ? '/budget/$id/series' : '/budget/$id'),
    );
    return failure == BudgetWriteFailure.gone ? null : failure;
  }

  /// Books the expected entry [id] with [amount] (in the main unit, with
  /// its sign) on [date].
  Future<BudgetWriteFailure?> confirm(
    int id, {
    required num? amount,
    required String date,
  }) => _send(
    () => api.patch(
      '/budget/$id/confirm',
      body: {'amount': ?amount, 'date': date},
    ),
  );

  /// Sets the receipts of the entry [id] to the documents [documents]: of
  /// this entry alone, also in a series. Answers the receipts the server
  /// holds then, or why not.
  Future<({BudgetWriteFailure? failure, List<BudgetReceipt>? receipts})>
  setReceipts(int id, List<int> documents) async {
    Object? answer;
    final failure = await _send(() async {
      answer = await api.put(
        '/budget/$id',
        body: {'attachment_document_ids': documents},
      );
    });
    if (failure != null) return (failure: failure, receipts: null);
    final data = answer is Map<String, dynamic>
        ? (answer! as Map<String, dynamic>)['data']
        : null;
    final rows = data is Map<String, dynamic> ? data['attachments'] : null;
    return (
      failure: null,
      receipts: rows is List ? budgetReceiptsOf(rows) : null,
    );
  }

  /// Books the [rows] of a file of the bank on [account], or on none, and
  /// keeps [mapping] for files with the same [header]. Every row that fits is
  /// booked, one that is there already is left out. [key] names the try, as
  /// at [create].
  Future<({BudgetWriteFailure? failure, BankImportResult? result})> importRows({
    required int? account,
    required List<String> header,
    required BankMapping mapping,
    required List<BankRow> rows,
    required String key,
  }) async {
    Object? answer;
    final failure = await _send(
      () async => answer = await _post(
        '/budget/import',
        body: bankImportBody(account, header, mapping, rows),
        key: key,
      ),
    );
    if (failure != null) return (failure: failure, result: null);
    final result = BankImportResult.fromJson(
      answer is Map<String, dynamic>
          ? (answer! as Map<String, dynamic>)['data']
          : null,
    );
    return (
      failure: result == null ? BudgetWriteFailure.unanswered : null,
      result: result,
    );
  }

  /// Files a new account; [key] names the try, as at [create].
  Future<BudgetWriteFailure?> createAccount(
    Map<String, Object?> body, {
    required String key,
  }) => _send(() => _post('/budget/accounts', body: body, key: key));

  /// Writes [body] over the account [id]; `{archived: true}` archives it.
  Future<BudgetWriteFailure?> updateAccount(
    int id,
    Map<String, Object?> body,
  ) => _send(() => api.put('/budget/accounts/$id', body: body));

  /// Deletes the account [id]; its entries stay without an account. One
  /// that is gone already is what the person wanted.
  Future<BudgetWriteFailure?> deleteAccount(int id) async {
    final failure = await _send(() => api.delete('/budget/accounts/$id'));
    return failure == BudgetWriteFailure.gone ? null : failure;
  }

  /// Sets what [category] may cost a month, or the savings goal under
  /// [budgetSavingsKey], to [cents]; for the household.
  Future<BudgetWriteFailure?> setPlan(String category, int cents) => _send(
    () => api.put(
      '/budget/plans/${Uri.encodeComponent(category)}',
      body: {'amount': cents / 100},
    ),
  );

  /// Removes the budget of [category] or the savings goal.
  Future<BudgetWriteFailure?> removePlan(String category) =>
      _send(() => api.delete('/budget/plans/${Uri.encodeComponent(category)}'));

  static String _part(String key) => Uri.encodeComponent(key);

  /// Files a category of the household named [name], for income or for
  /// expenses; [key] names the try.
  Future<BudgetWriteFailure?> addCategory(
    String name, {
    required bool income,
    required String key,
  }) => _send(
    () => _post(
      '/budget/categories',
      body: {'name': name, 'type': income ? 'income' : 'expense'},
      key: key,
    ),
  );

  Future<BudgetWriteFailure?> renameCategory(String category, String name) =>
      _send(
        () => api.put(
          '/budget/categories/${_part(category)}',
          body: {'name': name},
        ),
      );

  /// Puts the categories of income or of expenses in the order of [keys];
  /// the server moves only what is named, so [keys] are all of them.
  Future<BudgetWriteFailure?> reorderCategories(
    List<String> keys, {
    required bool income,
  }) => _send(
    () => api.patch(
      '/budget/categories/reorder',
      body: {'type': income ? 'income' : 'expense', 'order': keys},
    ),
  );

  /// Deletes [category] with its subcategories; one that is gone already
  /// is what the person wanted.
  Future<BudgetCategoryDelete> deleteCategory(String category) =>
      _deleteCounted('/budget/categories/${_part(category)}');

  Future<BudgetWriteFailure?> addSubcategory(
    String category,
    String name, {
    required String key,
  }) => _send(
    () => _post(
      '/budget/categories/${_part(category)}/subcategories',
      body: {'name': name},
      key: key,
    ),
  );

  Future<BudgetWriteFailure?> renameSubcategory(
    String category,
    String subcategory,
    String name,
  ) => _send(
    () => api.put(
      '/budget/categories/${_part(category)}/subcategories/'
      '${_part(subcategory)}',
      body: {'name': name},
    ),
  );

  /// Puts the subcategories of [category] in the order of [keys], all of
  /// them.
  Future<BudgetWriteFailure?> reorderSubcategories(
    String category,
    List<String> keys,
  ) => _send(
    () => api.patch(
      '/budget/categories/${_part(category)}/subcategories/reorder',
      body: {'order': keys},
    ),
  );

  Future<BudgetCategoryDelete> deleteSubcategory(
    String category,
    String subcategory,
  ) => _deleteCounted(
    '/budget/categories/${_part(category)}/subcategories/'
    '${_part(subcategory)}',
  );

  /// Pays an installment of the loan [loan] with [body] (see
  /// [BudgetLoan.nextPayment]); [key] names the try, as at [create].
  /// Answers the number of the payment, to take it back.
  Future<({BudgetWriteFailure? failure, int? payment})> payLoan(
    int loan,
    Map<String, Object?> body, {
    required String key,
  }) async {
    Object? answer;
    final failure = await _send(() async {
      answer = await _post(
        '/budget/loans/$loan/payments',
        body: body,
        key: key,
      );
    });
    if (failure != null) return (failure: failure, payment: null);
    final data = answer is Map<String, dynamic>
        ? (answer! as Map<String, dynamic>)['data']
        : null;
    final payment = data is Map<String, dynamic> ? data['payment'] : null;
    final id = payment is Map<String, dynamic> ? payment['id'] : null;
    return (failure: null, payment: id is int ? id : null);
  }

  /// Files a loan with [body] (see [BudgetLoanDraft.body]), or with [id]
  /// writes it over that loan; [key] names the try of filing, as at
  /// [create]. A refusal comes with the server's `reason` and limit, for
  /// the form to show at its field.
  Future<({BudgetWriteFailure? failure, String? reason, int? max})> saveLoan(
    int? id,
    Map<String, Object?> body, {
    required String key,
  }) async {
    ApiException? refusal;
    final failure = await _send(() async {
      try {
        await (id == null
            ? _post('/budget/loans', body: body, key: key)
            : api.put('/budget/loans/$id', body: body));
      } on ApiException catch (error) {
        refusal = error;
        rethrow;
      }
    });
    return (
      failure: failure,
      reason: failure == BudgetWriteFailure.refused ? refusal?.reason : null,
      max: failure == BudgetWriteFailure.refused ? refusal?.limit : null,
    );
  }

  /// Deletes the payment [payment] of [loan] with the entry it booked. One
  /// that is gone already is what the person wanted.
  Future<BudgetWriteFailure?> deleteLoanPayment(int loan, int payment) async {
    final failure = await _send(
      () => api.delete('/budget/loans/$loan/payments/$payment'),
    );
    return failure == BudgetWriteFailure.gone ? null : failure;
  }

  /// Deletes the loan [id] with the entries its payments booked.
  Future<BudgetWriteFailure?> deleteLoan(int id) async {
    final failure = await _send(() => api.delete('/budget/loans/$id'));
    return failure == BudgetWriteFailure.gone ? null : failure;
  }

  /// Adds a subscription with [body] (see [BudgetSubscriptionDraft.body]),
  /// or with [id] writes it over that one; [key] names the try of adding,
  /// as at [create]. A refusal comes with the server's `reason`, for the
  /// form to show at its field.
  Future<
    ({
      BudgetWriteFailure? failure,
      String? reason,
      BudgetSubscription? subscription,
    })
  >
  saveSubscription(
    int? id,
    Map<String, Object?> body, {
    required String key,
  }) async {
    Object? answer;
    final (:failure, :reason) = await _sendForReason(
      () async => answer = await (id == null
          ? _post('/budget/subscriptions', body: body, key: key)
          : api.put('/budget/subscriptions/$id', body: body)),
    );
    return (
      failure: failure,
      reason: reason,
      subscription: _subscriptionOf(answer),
    );
  }

  /// The subscription an answer carries as its `data`.
  static BudgetSubscription? _subscriptionOf(Object? answer) =>
      switch (answer) {
        {'data': final Map<String, dynamic> data} =>
          BudgetSubscription.fromJson(data),
        _ => null,
      };

  /// What was due from [from] to [to] before the subscription [id] was
  /// added, at [amount] in [currency] each; nothing is written.
  Future<
    ({
      BudgetWriteFailure? failure,
      String? reason,
      BudgetSubscriptionHistory? history,
    })
  >
  previewSubscriptionHistory(
    int id, {
    required String from,
    required String to,
    required num amount,
    required String currency,
  }) async {
    Object? answer;
    final (:failure, :reason) = await _sendForReason(
      () async => answer = await api.post(
        '/budget/subscriptions/$id/history/preview',
        body: {'from': from, 'to': to, 'amount': amount, 'currency': currency},
      ),
      refreshing: false,
    );
    return (
      failure: failure,
      reason: reason,
      history: switch (answer) {
        {'data': final Object data} => BudgetSubscriptionHistory.fromJson(data),
        _ => null,
      },
    );
  }

  /// Books what [choices] say of the dates of [history], read for the same
  /// range and price. Answers how many entries that made and the
  /// subscription as it is now. [key] names the try, as at [create].
  Future<
    ({
      BudgetWriteFailure? failure,
      String? reason,
      int created,
      BudgetSubscription? subscription,
    })
  >
  addSubscriptionHistory(
    int id, {
    required String from,
    required String to,
    required num amount,
    required BudgetSubscriptionHistory history,
    required Map<String, BudgetHistoryChoice> choices,
    required String key,
  }) async {
    Object? answer;
    final (:failure, :reason) = await _sendForReason(
      () async => answer = await _post(
        '/budget/subscriptions/$id/history',
        body: {
          'from': from,
          'to': to,
          'amount': amount,
          'currency': history.currency,
          'booking_currency': history.bookingCurrency,
          'account_id': history.accountId,
          'rows': history.body(choices),
        },
        key: key,
      ),
    );
    final data = switch (answer) {
      {'data': final Map<String, dynamic> data} => data,
      _ => const <String, dynamic>{},
    };
    return (
      failure: failure,
      reason: reason,
      created: switch (data['created']) {
        final int count => count,
        _ => 0,
      },
      subscription: _subscriptionOf({'data': data['subscription']}),
    );
  }

  /// Marks the subscription [id] as renewed: its payment stays in the
  /// budget, the next is due a cycle later, the last ends it. [key] names
  /// the try, as at [create]. [due] is the payment the person saw: where
  /// somebody, or the server itself, booked it since, nothing is booked
  /// again; a server before 2.104.0 does not know it. Answers the
  /// subscription as it is now and the mark to take the payment back with,
  /// none where nothing was booked.
  Future<
    ({
      BudgetWriteFailure? failure,
      String? reason,
      BudgetSubscription? subscription,
      String? token,
    })
  >
  renewSubscription(int id, {required String key, String? due}) async {
    Object? answer;
    final (:failure, :reason) = await _sendForReason(
      () async => answer = await _post(
        '/budget/subscriptions/$id/renew',
        body: {'due_date': ?due},
        key: key,
      ),
    );
    return (
      failure: failure,
      reason: reason,
      subscription: _subscriptionOf(answer),
      token: switch (answer) {
        {'undo': {'token': final String token}} => token,
        _ => null,
      },
    );
  }

  /// Takes back the payment [renewSubscription] marked with [token].
  Future<({BudgetWriteFailure? failure, String? reason})> undoRenewal(
    int id,
    String token,
  ) => _sendForReason(
    () => api.post(
      '/budget/subscriptions/$id/renew/undo',
      body: {'token': token},
    ),
  );

  /// Deletes the subscription [id] with the entry it booked. One that is
  /// gone already is what the person wanted.
  Future<BudgetWriteFailure?> deleteSubscription(int id) async {
    final failure = await _send(() => api.delete('/budget/subscriptions/$id'));
    return failure == BudgetWriteFailure.gone ? null : failure;
  }

  /// Files a category of subscriptions ([category]) or a way of paying
  /// for them named [name], or with [id] renames that one; a category with
  /// [color]. [key] names the try of filing, as at [create].
  Future<BudgetWriteFailure?> saveSubscriptionChoice({
    required bool category,
    int? id,
    required String name,
    String? color,
    required String key,
  }) {
    final path =
        '/budget/subscriptions/${category ? 'categories' : 'payment-methods'}';
    final body = {'name': name, 'color': ?color};
    return _send(
      () => id == null
          ? _post(path, body: body, key: key)
          : api.put('$path/$id', body: body),
    );
  }

  /// Deletes the category of subscriptions or way of paying [id]; the
  /// subscriptions keep going without it. One that is gone already is
  /// what the person wanted.
  Future<BudgetWriteFailure?> deleteSubscriptionChoice({
    required bool category,
    required int id,
  }) async {
    final failure = await _send(
      () => api.delete(
        '/budget/subscriptions/'
        '${category ? 'categories' : 'payment-methods'}/$id',
      ),
    );
    return failure == BudgetWriteFailure.gone ? null : failure;
  }

  /// Puts the categories of subscriptions or the ways of paying in the
  /// order of [ids].
  Future<BudgetWriteFailure?> reorderSubscriptionChoices({
    required bool category,
    required List<int> ids,
  }) => _send(
    () => api.put(
      '/budget/subscriptions/meta/order',
      body: {category ? 'categories' : 'payment_methods': ids},
    ),
  );

  /// Sets what subscriptions may cost a month, [budget] in [currency]
  /// (0 for no budget), and the currency the page sums them up in.
  Future<BudgetWriteFailure?> saveSubscriptionSettings({
    required num budget,
    required String currency,
  }) => _send(
    () => api.put(
      '/budget/subscriptions/settings',
      body: {'monthly_budget': budget, 'base_currency': currency},
    ),
  );

  Future<BudgetCategoryDelete> _deleteCounted(String path) async {
    try {
      await api.delete(path);
    } on ApiException catch (error) {
      final failure = await _failed(error);
      if (failure != BudgetWriteFailure.gone) {
        return (failure: failure, count: error.count ?? 0);
      }
    }
    unawaited(_quietly(refresh));
    return (failure: null, count: 0);
  }

  /// Files an expense in [group] or, with [id], replaces it whole, as
  /// `PUT /split-expenses/expenses/:id` takes it; [key] names the try.
  Future<BudgetWriteFailure?> saveSplitExpense({
    required int group,
    int? id,
    required Map<String, Object?> body,
    required String key,
  }) => _send(
    () => id == null
        ? _post('/split-expenses/groups/$group/expenses', body: body, key: key)
        : api.put('/split-expenses/expenses/$id', body: body),
  );

  /// Cancels an expense with a counter booking; one that is gone counts as
  /// done.
  Future<BudgetWriteFailure?> deleteSplitExpense(int id) async {
    final failure = await _send(
      () => api.delete('/split-expenses/expenses/$id'),
    );
    return failure == BudgetWriteFailure.gone ? null : failure;
  }

  /// Notes that [payer] paid [payee] [amount] (decimal text) in [group];
  /// [proof] is the document that shows it. [answered] gets the payment as
  /// the server filed it.
  Future<BudgetWriteFailure?> settleSplit({
    required int group,
    required int payer,
    required int payee,
    required String amount,
    required String currency,
    String? notes,
    int? proof,
    required String key,
    void Function(Object? answer)? answered,
  }) => _send(
    () => _post(
      '/split-expenses/groups/$group/settlements',
      body: {
        'payer_id': payer,
        'payee_id': payee,
        'amount': amount,
        'currency': currency,
        'notes': ?notes,
        'proof_document_id': ?proof,
      },
      key: key,
    ),
    answered: answered,
  );

  /// Books the payment [settlement] of [group] as income in the budget with
  /// [body]; [key] names the try.
  Future<BudgetWriteFailure?> bookSplitIncome({
    required int group,
    required int settlement,
    required Map<String, Object?> body,
    required String key,
  }) => _send(
    () => _post(
      '/split-expenses/groups/$group/settlements/$settlement/budget-income',
      body: body,
      key: key,
    ),
  );

  /// Takes a payment back with a counter booking; one taken back already
  /// (409 without a reason) counts as done. [income] is the income of the
  /// budget it is linked with, removed along with it where [removeIncome];
  /// `kept` says that the server left it, since somebody changed it.
  Future<({BudgetWriteFailure? failure, bool kept})> reverseSplitSettlement({
    required int group,
    required int settlement,
    SplitLinkedIncome? income,
    bool removeIncome = false,
  }) async {
    Object? answer;
    try {
      answer = await api.post(
        '/split-expenses/groups/$group/settlements/$settlement/reverse',
        body: {
          if (income != null) 'remove_budget_income': removeIncome,
          // The person was told that it was changed and wants it gone.
          if (income != null && removeIncome && income.edited)
            'confirm_edited_budget_income': true,
        },
      );
    } on ApiException catch (error) {
      if (error.statusCode == 409 && error.reason == null) {
        return (failure: null, kept: false);
      }
      return (failure: await _failed(error), kept: false);
    }
    unawaited(_quietly(refresh));
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    return (
      failure: null,
      kept: data is Map<String, dynamic> && data['budget_income_kept'] == true,
    );
  }

  /// Files a recurring expense in [group] or, with [id], changes what
  /// [body] names. Where the next date would book a day again, answers
  /// the last day booked.
  Future<({BudgetWriteFailure? failure, String? lastBooked})>
  saveSplitRecurring({
    required int group,
    int? id,
    required Map<String, Object?> body,
    required String key,
  }) async {
    ApiException? refusal;
    final failure = await _send(() async {
      try {
        await (id == null
            ? _post(
                '/split-expenses/groups/$group/recurring',
                body: body,
                key: key,
              )
            : api.put('/split-expenses/recurring/$id', body: body));
      } on ApiException catch (error) {
        refusal = error;
        rethrow;
      }
    });
    return (
      failure: failure,
      lastBooked: refusal?.reason == 'next_run_not_after_last_booking'
          ? refusal?.lastBooked
          : null,
    );
  }

  /// Pauses the recurring expense [id] or, with [missed] (`skip` or
  /// `book`), lets it run again.
  Future<BudgetWriteFailure?> toggleSplitRecurring(int id, {String? missed}) =>
      _send(
        () => api.post(
          '/split-expenses/recurring/$id/pause',
          body: {'missed': ?missed},
        ),
      );

  /// Ends the recurring expense [id]; what it booked stays. One that is
  /// gone counts as done.
  Future<BudgetWriteFailure?> deleteSplitRecurring(int id) async {
    final failure = await _send(
      () => api.delete('/split-expenses/recurring/$id'),
    );
    return failure == BudgetWriteFailure.gone ? null : failure;
  }

  /// Files a group of the shared expenses or, with [id], changes it.
  /// Answers the group's id.
  Future<({BudgetWriteFailure? failure, int? id})> saveSplitGroup({
    int? id,
    required Map<String, Object?> body,
    required String key,
  }) async {
    Object? answer;
    final failure = await _send(() async {
      answer = await (id == null
          ? _post('/split-expenses/groups', body: body, key: key)
          : api.patch('/split-expenses/groups/$id', body: body));
    });
    final data = answer is Map<String, dynamic>
        ? (answer! as Map<String, dynamic>)['data']
        : null;
    final made = data is Map<String, dynamic> ? data['id'] : null;
    return (
      failure: failure,
      id: failure != null ? null : (made is int ? made : id),
    );
  }

  /// Archives the group [id] or, with [restore], takes it back.
  Future<BudgetWriteFailure?> archiveSplitGroup(
    int id, {
    bool restore = false,
  }) => _send(
    () => api.post(
      '/split-expenses/groups/$id/${restore ? 'unarchive' : 'archive'}',
      body: const <String, Object?>{},
    ),
  );

  /// Deletes the group [id]; only one without expenses and payments. One
  /// that is gone counts as done.
  Future<BudgetWriteFailure?> deleteSplitGroup(int id) async {
    try {
      await api.delete('/split-expenses/groups/$id');
    } on ApiException catch (error) {
      if (error.kind == ApiErrorKind.notFound) return null;
      if (error.statusCode == 409 && error.reason == null) {
        return BudgetWriteFailure.history;
      }
      return _failed(error);
    }
    unawaited(_quietly(refresh));
    return null;
  }

  /// Adds someone to [group] as [role] (`guest` or `admin`): an account
  /// ([user]) or a contact without one ([contact]), which gets one. Only
  /// for someone not in the group: the server gives a member the role sent,
  /// and makes its owner a guest so.
  Future<BudgetWriteFailure?> addSplitMember(
    int group, {
    int? user,
    int? contact,
    String role = 'guest',
  }) =>
      _send(
        () => api.post(
          '/split-expenses/groups/$group/members',
          body: {'user_id': ?user, 'contact_id': ?contact, 'role': role},
        ),
      ).then(
        // Here it is the contacts the person may not read, not the documents.
        (failure) => failure == BudgetWriteFailure.noDocuments
            ? BudgetWriteFailure.noContacts
            : failure,
      );

  /// Takes [user] out of [group]; one out already counts as done.
  Future<BudgetWriteFailure?> removeSplitMember(int group, int user) async {
    try {
      await api.delete('/split-expenses/groups/$group/members/$user');
    } on ApiException catch (error) {
      if (error.kind == ApiErrorKind.notFound) return null;
      return _failed(error);
    }
    unawaited(_quietly(refresh));
    return null;
  }

  /// Makes a guest with an own account and adds them to [group].
  Future<BudgetWriteFailure?> createSplitGuest(
    int group,
    Map<String, Object?> body, {
    required String key,
  }) async {
    try {
      await _post('/split-expenses/groups/$group/guests', body: body, key: key);
    } on ApiException catch (error) {
      if (error.statusCode == 409) {
        if (error.reason == 'email_in_use') {
          return BudgetWriteFailure.emailInUse;
        }
        if (error.reason == null) return BudgetWriteFailure.usernameTaken;
      }
      return _failed(error);
    }
    unawaited(_quietly(refresh));
    return null;
  }

  /// Posts under a key made of [key], which names the try, and of what is
  /// sent: the same thing sent again after a lost answer is booked once, and
  /// what was corrected since is no longer refused as another request under a
  /// used key.
  Future<Object?> _post(String path, {Object? body, required String key}) =>
      api.post(
        path,
        body: body,
        idempotencyKey: const Uuid().v5(
          Namespace.url.value,
          '$key\n$path\n${jsonEncode(body)}',
        ),
      );

  Future<BudgetWriteFailure?> _send(
    Future<dynamic> Function() send, {
    void Function(Object? answer)? answered,
    bool refreshing = true,
  }) async {
    try {
      final answer = await send();
      answered?.call(answer);
    } on ApiException catch (error) {
      return _failed(error);
    }
    if (refreshing) unawaited(_quietly(refresh));
    return null;
  }

  /// [_send], with the `reason` of the server where it refused; without
  /// [refreshing] for a call that changes nothing.
  Future<({BudgetWriteFailure? failure, String? reason})> _sendForReason(
    Future<dynamic> Function() send, {
    bool refreshing = true,
  }) async {
    String? reason;
    final failure = await _send(() async {
      try {
        return await send();
      } on ApiException catch (error) {
        reason = error.reason;
        rethrow;
      }
    }, refreshing: refreshing);
    return (
      failure: failure,
      reason: failure == BudgetWriteFailure.refused ? reason : null,
    );
  }

  /// What a failure sets in motion besides its message.
  Future<BudgetWriteFailure> _failed(ApiException error) async {
    final failure = budgetWriteFailureOf(error);
    switch (failure) {
      case BudgetWriteFailure.signedOut:
        await sessionEnded();
      case BudgetWriteFailure.readOnly ||
          BudgetWriteFailure.noAccess ||
          BudgetWriteFailure.noDocuments ||
          BudgetWriteFailure.noContacts:
        unawaited(_quietly(refreshRights));
        unawaited(_quietly(refresh));
      case BudgetWriteFailure.notOwner ||
          BudgetWriteFailure.gone ||
          BudgetWriteFailure.booked ||
          BudgetWriteFailure.unanswered ||
          BudgetWriteFailure.account ||
          BudgetWriteFailure.category ||
          BudgetWriteFailure.subcategory ||
          BudgetWriteFailure.hasTransfers ||
          // The accounts held are not what the server holds.
          BudgetWriteFailure.transferArchived ||
          BudgetWriteFailure.transferCurrency ||
          // The categories held are not what the server holds.
          BudgetWriteFailure.nameTaken ||
          BudgetWriteFailure.inUse ||
          BudgetWriteFailure.last ||
          // The loans read are not what the server holds.
          BudgetWriteFailure.settled ||
          BudgetWriteFailure.exceedsLoan ||
          BudgetWriteFailure.rate ||
          BudgetWriteFailure.archived ||
          BudgetWriteFailure.history ||
          BudgetWriteFailure.incomeExists ||
          BudgetWriteFailure.paymentReversed ||
          BudgetWriteFailure.incomeEdited ||
          BudgetWriteFailure.incomeTied:
        unawaited(_quietly(refresh));
      case BudgetWriteFailure.usernameTaken || BudgetWriteFailure.emailInUse:
        break;
      case BudgetWriteFailure.offline ||
          BudgetWriteFailure.temporary ||
          BudgetWriteFailure.title ||
          BudgetWriteFailure.amount ||
          BudgetWriteFailure.date ||
          BudgetWriteFailure.startTooEarly ||
          BudgetWriteFailure.count ||
          BudgetWriteFailure.name ||
          BudgetWriteFailure.creditLimit ||
          BudgetWriteFailure.categoryName ||
          BudgetWriteFailure.endBeforeStart ||
          BudgetWriteFailure.splitInvalid ||
          BudgetWriteFailure.splitNotMember ||
          BudgetWriteFailure.splitArchived ||
          BudgetWriteFailure.refused:
        break;
    }
    return failure;
  }

  static Future<void> _quietly(Future<void> Function() call) async {
    try {
      await call();
    } on Exception {
      // The next sync tells.
    }
  }
}
