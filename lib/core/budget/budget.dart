/// The budget as the app reads it: the month the sync holds, its sums, the
/// categories and the accounts; other months, the search and
/// the evaluation only while there is a connection.
library;

import 'dart:typed_data';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import 'bank_csv.dart' show BankSavedMapping;
import 'budget_accounts.dart';
import 'budget_categories.dart';
import 'budget_loan_draft.dart';
import 'budget_loans.dart';
import 'budget_period.dart';
import 'budget_plan.dart';
import 'budget_subscriptions.dart';
import 'budget_conversion.dart';

export 'budget_accounts.dart';
export 'budget_categories.dart';
export 'budget_loan_draft.dart';
export 'budget_loans.dart';
export 'budget_order.dart';
export 'budget_period.dart';
export 'budget_plan.dart';
export 'budget_subscription_dates.dart';
export 'budget_subscription_draft.dart';
export 'budget_subscription_history.dart';
export 'budget_subscriptions.dart';
export 'split_expense_draft.dart';
export 'split_group_draft.dart';
export 'split_receipts.dart';
export 'split_expenses.dart';
export 'split_income.dart';

/// The name of the rows of the budget on the device, and of its right.
const budgetArea = 'budget';

/// Where `Meta` keeps the household's `budget_mode` (`shared` or
/// `personal`), and which view the person chose in `personal`.
const budgetModeKey = 'budget_mode';
const budgetScopeKey = 'budget_scope';

/// Where `Meta` keeps the group a new entry was split in last, which the
/// next one proposes.
const budgetSplitGroupKey = 'budget_split_group';

/// Where `Meta` keeps how the person likes the budget page: the card with
/// the expenses alone, the list in groups of those responsible (`1`/`0`).
const budgetExpensesOnlyKey = 'budget_expenses_only';
const budgetGroupResponsibleKey = 'budget_group_responsible';

/// What a person sees of the budget in the household mode `personal`: their
/// own entries, or all the household shows them.
enum BudgetScope {
  mine,
  household;

  static BudgetScope named(String? name) =>
      name == household.name ? household : mine;
}

/// The view the server is asked for: none where the household shares its
/// budget, else the person's.
BudgetScope? budgetScopeFor(String? mode, BudgetScope chosen) =>
    mode == 'personal' ? chosen : null;

/// The category a hidden entry runs under.
const budgetPrivateCategory = '__private__';

/// An amount of the server, a number in the main unit, in cents.
int? budgetCents(Object? value) =>
    value is num && value.isFinite ? (value * 100).round() : null;

/// The same in thousandths.
int? budgetMills(Object? value) =>
    value is num && value.isFinite ? (value * 1000).round() : null;

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

bool _flag(Object? value) => value == true || value == 1;

// ------------------------------------------------------------------ rows

String _kindOf(Map<String, dynamic> row) => row['kind'] as String? ?? '';

/// The id of a row of the budget on the device.
String? budgetRowId(Map<String, dynamic> row) => switch (_kindOf(row)) {
  'category' => _text(row['key']) == null ? null : 'c:${row['key']}',
  'account' => row['id'] is int ? 'a:${row['id']}' : null,
  'entry' => _entryRowId(row),
  'summary' => 's',
  'worth' => 'w',
  _ => null,
};

String? _entryRowId(Map<String, dynamic> row) {
  final id = row['id'];
  if (id is int) return 'e:$id';
  // An expected payment of a subscription has no number of its own.
  final subscription = row['subscription_id'];
  final date = row['date'];
  if (subscription is int && date is String) return 'x:$subscription:$date';
  return null;
}

/// The rows the device keeps of what the sync read: the categories, the
/// accounts with what they hold, the net worth, the entries of the month
/// and its sum, which also names the month and the view it was read in.
List<Map<String, dynamic>> budgetRows({
  required List<Map<String, dynamic>> categories,
  required List<Map<String, dynamic>> accounts,
  required List<Map<String, dynamic>> entries,
  required Map<String, dynamic> summary,
  Map<String, dynamic> worth = const {},
  BudgetScope? scope,
}) => [
  for (final category in categories) {...category, 'kind': 'category'},
  for (final account in accounts)
    if (account['id'] is int) {...account, 'kind': 'account'},
  {...worth, 'kind': 'worth'},
  for (final entry in entries) {...entry, 'kind': 'entry'},
  {...summary, 'kind': 'summary', 'scope': scope?.name},
];

// ------------------------------------------------------------------ model

/// A category with its subcategories, named as the server names them in
/// the language it was asked in.
class BudgetCategory {
  const BudgetCategory({
    required this.key,
    required this.label,
    required this.income,
    this.name,
    this.subcategories = const {},
  });

  final String key;
  final String label;
  final bool income;

  /// The name the server keeps, where it is not the [label].
  final String? name;

  /// The names of the subcategories by their key, in their order.
  final Map<String, String> subcategories;

  /// One the server names itself; another name would not show.
  bool get builtIn => budgetTranslatedCategories.contains(key);

  static BudgetCategory? fromJson(Map<String, dynamic> json) {
    final key = _text(json['key']);
    if (key == null) return null;
    final subs = json['subcategories'];
    return BudgetCategory(
      key: key,
      label: _text(json['label']) ?? _text(json['name']) ?? key,
      income: json['type'] == 'income',
      name: _text(json['name']),
      subcategories: {
        if (subs is List)
          for (final sub in subs.whereType<Map<String, dynamic>>())
            if (_text(sub['key']) != null)
              sub['key'] as String:
                  _text(sub['label']) ?? _text(sub['name']) ?? sub['key'],
      },
    );
  }
}

/// The category a file means with [value]: its key, or a name of it. One of
/// the expenses and one of the income may share a name; the [cents] of the
/// row tell which. `null` where there is none such.
BudgetCategory? budgetCategoryNamed(
  Iterable<BudgetCategory> categories,
  String value,
  int cents,
) {
  final income = cents > 0;
  final all = [
    ...categories.where((c) => c.income == income),
    ...categories.where((c) => c.income != income),
  ];
  final key = value.trim();
  final wanted = key.toLowerCase();
  // The key first, for every category: another one may have been renamed
  // to it.
  return all.where((c) => c.key == key).firstOrNull ??
      all
          .where(
            (c) => [
              c.key,
              c.label,
              ?c.name,
            ].any((name) => name.toLowerCase() == wanted),
          )
          .firstOrNull;
}

/// A person named at an entry.
typedef BudgetPerson = ({int id, String name, String? color});

/// One group of the list by those responsible: [person] and the entries
/// they share; `null` gathers those nobody is responsible for.
typedef BudgetResponsibleGroup = ({
  BudgetPerson? person,
  List<BudgetEntry> entries,
});

/// [entries] in groups of those responsible, as the web app does: an entry
/// for two stands in both, so the groups add up to more than the month.
/// Members come in [order] (the household's), others after them by name,
/// and those nobody is responsible for last.
List<BudgetResponsibleGroup> groupBudgetByResponsible(
  List<BudgetEntry> entries, {
  List<int> order = const [],
}) {
  final people = <int, BudgetPerson>{};
  final grouped = <int, List<BudgetEntry>>{};
  final nobody = <BudgetEntry>[];
  for (final entry in entries) {
    if (entry.responsible.isEmpty) {
      nobody.add(entry);
      continue;
    }
    for (final person in entry.responsible) {
      people.putIfAbsent(person.id, () => person);
      (grouped[person.id] ??= []).add(entry);
    }
  }
  int rank(int id) {
    final at = order.indexOf(id);
    return at < 0 ? order.length : at;
  }

  final ids = grouped.keys.toList()
    ..sort(
      (a, b) => rank(a) != rank(b)
          ? rank(a) - rank(b)
          : people[a]!.name.toLowerCase().compareTo(
              people[b]!.name.toLowerCase(),
            ),
    );
  return [
    for (final id in ids) (person: people[id], entries: grouped[id]!),
    if (nobody.isNotEmpty) (person: null, entries: nobody),
  ];
}

/// One entry of the budget, as the server sends it.
class BudgetEntry {
  const BudgetEntry({
    required this.title,
    required this.cents,
    required this.date,
    required this.category,
    this.id,
    this.subcategory,
    this.pending = false,
    this.expected = false,
    this.series = false,
    this.parentId,
    this.confirm = false,
    this.smoothed = false,
    this.fullCents,
    this.mills,
    this.fullMills,
    this.loanId,
    this.interval,
    this.intervalCount = 1,
    this.accountId,
    this.visibility = 'shared',
    this.ownerId,
    this.creatorName,
    this.detailsHidden = false,
    this.transfer = false,
    this.transferAccountId,
    this.responsible = const [],
    this.attachments = 0,
    this.receipts = const [],
    this.seriesFrom,
    this.seriesEnd,
  });

  /// `null` for the expected payment of a subscription.
  final int? id;
  final String title;
  final int cents;

  /// [cents] and [fullCents] in thousandths, as the server keeps them: a
  /// currency like the Kuwaiti dinar has three places.
  final int? mills;
  final int? fullMills;

  /// `YYYY-MM-DD`.
  final String date;
  final String category;
  final String? subcategory;

  /// Expected, not yet booked: in the list, but in no sum.
  final bool pending;

  /// The payment a subscription will make, not an entry of its own.
  final bool expected;

  /// Part of a series: its first entry or one of its occurrences.
  final bool series;

  /// The first entry of the series this one occurs in.
  final int? parentId;

  /// The series books its occurrences only once they are confirmed.
  final bool confirm;

  /// The series spreads its amount over the months (`recurrence_virtual`).
  /// [cents] is then the share of a month.
  final bool smoothed;

  /// What a smoothed series costs or brings each period, without a sign
  /// (`recurrence_full_amount`); only its first entry carries it.
  final int? fullCents;

  /// The loan it is a payment of.
  final int? loanId;

  /// The payment of a loan.
  bool get loan => loanId != null;

  /// `weekly`, `monthly` or `yearly`, where the server names it.
  final String? interval;
  final int intervalCount;
  final int? accountId;

  /// `shared`, `shared_amount` or `private`.
  final String visibility;
  final int? ownerId;
  final String? creatorName;

  /// Another person's entry that shows only its amount.
  final bool detailsHidden;

  /// One half of a move between two accounts.
  final bool transfer;

  /// The account at the other side of a transfer.
  final int? transferAccountId;
  final List<BudgetPerson> responsible;

  /// How many documents hang at it; `null` where the account may not read
  /// the documents.
  final int? attachments;

  /// The documents that hang at it; `null` where the account may not read
  /// the documents.
  final List<BudgetReceipt>? receipts;

  /// The first and the last day (`YYYY-MM-DD`) of the series it is part of,
  /// which every one of its entries names (v2.104.0). The last is `null`
  /// for a series without an end, both for a server that does not say and
  /// the first where its first entry is hidden from the person.
  final String? seriesFrom;
  final String? seriesEnd;

  bool get income => cents > 0;

  /// The first entry of a series: it carries the rhythm.
  bool get seriesStart => series && parentId == null;

  /// One the series made.
  bool get occurrence => parentId != null;

  static BudgetEntry? fromJson(Map<String, dynamic> json) {
    final cents = budgetCents(json['amount']);
    final date = json['date'];
    if (cents == null || date is! String || date.length < 10) return null;
    final people = json['responsible_users'];
    final attachments = json['attachments'];
    final count = json['recurrence_interval_count'];
    return BudgetEntry(
      id: json['id'] is int ? json['id'] as int : null,
      title: json['title'] is String ? json['title'] as String : '',
      cents: cents,
      date: date.substring(0, 10),
      category: _text(json['category']) ?? '',
      subcategory: _text(json['subcategory']),
      pending: _flag(json['is_pending']) || json['expected'] == true,
      expected: json['expected'] == true,
      series:
          _flag(json['is_recurring']) || json['recurrence_parent_id'] is int,
      parentId: json['recurrence_parent_id'] is int
          ? json['recurrence_parent_id'] as int
          : null,
      confirm: _flag(json['recurrence_confirm']),
      smoothed: _flag(json['recurrence_virtual']),
      fullCents: budgetCents(json['recurrence_full_amount'])?.abs(),
      mills: budgetMills(json['amount']),
      fullMills: budgetMills(json['recurrence_full_amount'])?.abs(),
      loanId: json['loan_id'] is int ? json['loan_id'] as int : null,
      interval: _text(json['recurrence_interval']),
      intervalCount: count is int && count > 0 ? count : 1,
      accountId: json['account_id'] is int ? json['account_id'] as int : null,
      visibility: _text(json['visibility']) ?? 'shared',
      ownerId: json['owner_id'] is int ? json['owner_id'] as int : null,
      creatorName: _text(json['creator_name']),
      detailsHidden:
          json['details_hidden'] == true ||
          json['category'] == budgetPrivateCategory,
      transfer: json['transfer_entry_id'] is int,
      transferAccountId: json['transfer_account_id'] is int
          ? json['transfer_account_id'] as int
          : null,
      responsible: [
        if (people is List)
          for (final person in people.whereType<Map<String, dynamic>>())
            if (person['id'] is int)
              (
                id: person['id'] as int,
                name: _text(person['display_name']) ?? '',
                color: _text(person['color']),
              ),
      ],
      attachments: attachments is List ? attachments.length : null,
      receipts: attachments is List ? budgetReceiptsOf(attachments) : null,
      seriesFrom: _text(json['series_start_date']),
      seriesEnd: _text(json['series_end_date']),
    );
  }
}

/// A document that hangs at an entry as its receipt.
typedef BudgetReceipt = ({int documentId, String name});

/// The receipts of `attachments` as the server lists them.
List<BudgetReceipt> budgetReceiptsOf(List<dynamic> attachments) => [
  for (final row in attachments.whereType<Map<String, dynamic>>())
    if (row['document_id'] case final int id)
      (
        documentId: id,
        name: _text(row['name']) ?? _text(row['original_name']) ?? '#$id',
      ),
];

/// What a month adds up to. Expected entries count apart; moves between
/// accounts count in neither.
class BudgetSummary {
  const BudgetSummary({
    required this.month,
    this.income = 0,
    this.expenses = 0,
    this.balance = 0,
    this.pendingCount = 0,
    this.pendingIncome = 0,
    this.pendingExpenses = 0,
    this.transfersOut = 0,
    this.transfersIn = 0,
    this.startDay = budgetFirstDay,
    this.conversion,
    this.pendingConversion,
  });

  /// `YYYY-MM`.
  final String month;

  /// The day the months of the household start on.
  final int startDay;
  final int income;

  /// Negative, or zero.
  final int expenses;
  final int balance;
  final int pendingCount;
  final int pendingIncome;
  final int pendingExpenses;

  /// What went out to and came in from other accounts, in cents, both
  /// zero or above; apart from income and expenses.
  final int transfersOut;
  final int transfersIn;

  /// What of these sums is converted, and of the expected ones; `null`
  /// where all of it is in the currency of the household.
  final BudgetConversion? conversion;
  final BudgetConversion? pendingConversion;

  static BudgetSummary? fromJson(Map<String, dynamic> json) {
    final month = json['month'];
    if (month is! String || !budgetMonthPattern.hasMatch(month)) return null;
    final pending = json['pending'];
    final open = pending is Map<String, dynamic> ? pending : const {};
    return BudgetSummary(
      month: month,
      income: budgetCents(json['income']) ?? 0,
      expenses: budgetCents(json['expenses']) ?? 0,
      balance: budgetCents(json['balance']) ?? 0,
      pendingCount: open['count'] is int ? open['count'] as int : 0,
      pendingIncome: budgetCents(open['income']) ?? 0,
      pendingExpenses: budgetCents(open['expenses']) ?? 0,
      transfersOut: budgetCents(json['transfers']) ?? 0,
      transfersIn: budgetCents(json['transfers_in']) ?? 0,
      startDay: budgetStartDayOf(json['period']),
      conversion: BudgetConversion.fromJson(json['conversion']),
      pendingConversion: BudgetConversion.fromJson(open['conversion']),
    );
  }
}

/// A month of the budget: its sum and its entries, newest first.
class BudgetMonth {
  const BudgetMonth({
    required this.summary,
    required this.entries,
    this.scope,
    this.accounts,
  });

  final BudgetSummary summary;
  final List<BudgetEntry> entries;

  /// The view it was read in; `null` where the household shares all.
  final BudgetScope? scope;

  /// The accounts read together with it, so that its entries are converted
  /// by the rates its sums are; `null` where nothing is converted.
  final List<BudgetAccount>? accounts;

  String get month => summary.month;
}

/// What the device holds of the budget.
class BudgetHeld {
  const BudgetHeld({
    this.categories = const {},
    this.accounts = const {},
    this.accountList = const [],
    this.worth,
    this.month,
  });

  final Map<String, BudgetCategory> categories;

  /// The names of the accounts by their number, archived ones too.
  final Map<int, String> accounts;

  /// The accounts as the server lists them, archived ones too.
  final List<BudgetAccount> accountList;

  /// What all active accounts hold together; `null` before the first read.
  final BudgetWorth? worth;

  /// The month the sync read last; `null` before the first read.
  final BudgetMonth? month;

  /// The day the months of the household start on, as last read.
  int get startDay => month?.summary.startDay ?? budgetFirstDay;

  BudgetAccount? _account(int? id, [List<BudgetAccount>? among]) => id == null
      ? null
      : (among ?? accountList).where((account) => account.id == id).firstOrNull;

  /// The currency of what is booked on [accountId]; `null` for that of the
  /// budget.
  String? currencyOf(int? accountId) => _account(accountId)?.currency;

  /// [entry] in the currency of the budget, as the sums count it; `null`
  /// where there is no rate for its currency. An entry of a [month] read by
  /// itself goes by the rates read with that.
  int? householdCents(BudgetEntry entry, [BudgetMonth? month]) {
    final account = _account(entry.accountId, month?.accounts);
    if (account == null || !account.foreign) return entry.cents;
    final rate = account.householdRate;
    return rate == null ? null : (entry.cents * rate).round();
  }
}

BudgetHeld budgetHeldOf(List<Map<String, dynamic>> rows) {
  final categories = <String, BudgetCategory>{};
  final accounts = <int, String>{};
  final accountList = <BudgetAccount>[];
  BudgetWorth? worth;
  final entries = <BudgetEntry>[];
  BudgetSummary? summary;
  BudgetScope? scope;
  for (final row in rows) {
    switch (_kindOf(row)) {
      case 'category':
        final category = BudgetCategory.fromJson(row);
        if (category != null) categories[category.key] = category;
      case 'account':
        final id = row['id'];
        if (id is int) accounts[id] = _text(row['name']) ?? '';
        final account = BudgetAccount.fromJson(row);
        if (account != null) accountList.add(account);
      case 'worth':
        worth = BudgetWorth.fromJson(row);
      case 'entry':
        final entry = BudgetEntry.fromJson(row);
        if (entry != null) entries.add(entry);
      case 'summary':
        summary = BudgetSummary.fromJson(row);
        final named = row['scope'];
        scope = named is String ? BudgetScope.named(named) : null;
    }
  }
  final held = summary;
  return BudgetHeld(
    categories: categories,
    accounts: accounts,
    accountList: accountList,
    worth: worth,
    month: held == null
        ? null
        : BudgetMonth(summary: held, entries: entries, scope: scope),
  );
}

// ------------------------------------------------------------------ months

final budgetMonthPattern = RegExp(r'^\d{4}-(0[1-9]|1[0-2])$');

// ------------------------------------------------------------------ evaluation

enum BudgetRange { week, month, year }

/// The sums of one stretch of time.
typedef BudgetTotals = ({int income, int expenses, int balance});

BudgetTotals _totals(Object? json) {
  final map = json is Map<String, dynamic> ? json : const {};
  return (
    income: budgetCents(map['income']) ?? 0,
    expenses: budgetCents(map['expenses']) ?? 0,
    balance: budgetCents(map['balance']) ?? 0,
  );
}

/// One day (week, month) or one month (year) of an evaluation.
typedef BudgetPeriod = ({String period, int income, int expenses});

/// What a category adds up to in an evaluation.
typedef BudgetCategoryTotal = ({String category, int income, int expenses});

class BudgetStats {
  const BudgetStats({
    required this.range,
    required this.from,
    required this.to,
    required this.totals,
    required this.comparison,
    required this.series,
    required this.categories,
    this.conversion,
    this.comparisonConversion,
    this.plans = const {},
  });

  final BudgetRange range;

  /// `YYYY-MM-DD`, both included.
  final String from;
  final String to;
  final BudgetTotals totals;

  /// The sums of the stretch before, as long.
  final BudgetTotals comparison;
  final List<BudgetPeriod> series;
  final List<BudgetCategoryTotal> categories;

  /// What each category may cost in a month, in cents; only for a month,
  /// which is what the plan is made for.
  final Map<String, int> plans;

  /// What of [totals] and of [comparison] is converted.
  final BudgetConversion? conversion;
  final BudgetConversion? comparisonConversion;

  /// The day the months start on; `null` for a week, which does not say.
  int? get startDay =>
      range == BudgetRange.week ? null : budgetStartDayOf({'from': from});

  static BudgetStats? fromJson(BudgetRange range, Map<String, dynamic> json) {
    final from = json['from'];
    final to = json['to'];
    if (from is! String || to is! String) return null;
    final series = json['series'];
    final categories = json['byCategory'];
    return BudgetStats(
      range: range,
      from: from,
      to: to,
      totals: _totals(json['totals']),
      comparison: _totals(json['comparison']),
      conversion: BudgetConversion.fromJson(json['conversion']),
      comparisonConversion: switch (json['comparison']) {
        {'conversion': final Object? note} => BudgetConversion.fromJson(note),
        _ => null,
      },
      plans: {
        if (range == BudgetRange.month)
          if (json['plans'] case final Map<String, dynamic> plans)
            for (final MapEntry(:key, :value) in plans.entries)
              key: ?budgetCents(value),
      },
      series: [
        if (series is List)
          for (final item in series.whereType<Map<String, dynamic>>())
            if (item['period'] is String)
              (
                period: item['period'] as String,
                income: budgetCents(item['income']) ?? 0,
                expenses: budgetCents(item['expenses']) ?? 0,
              ),
      ],
      categories: [
        if (categories is List)
          for (final item in categories.whereType<Map<String, dynamic>>())
            if (item['category'] is String)
              (
                category: item['category'] as String,
                income: budgetCents(item['income']) ?? 0,
                expenses: budgetCents(item['expenses']) ?? 0,
              ),
      ],
    );
  }
}

/// What a search found, newest first, and whether the server stopped at
/// its limit.
typedef BudgetFound = ({List<BudgetEntry> entries, bool truncated});

// ------------------------------------------------------------------ reading

/// Why a read of the budget did not go through.
enum BudgetFailure { offline, unanswered, temporary, signedOut, noAccess }

BudgetFailure budgetFailureOf(Object error) {
  if (error is! ApiException) return BudgetFailure.unanswered;
  return switch (error.kind) {
    ApiErrorKind.network =>
      error.maybeDelivered ? BudgetFailure.unanswered : BudgetFailure.offline,
    ApiErrorKind.unauthorized => BudgetFailure.signedOut,
    ApiErrorKind.forbidden => BudgetFailure.noAccess,
    ApiErrorKind.server || ApiErrorKind.rateLimited => BudgetFailure.temporary,
    _ => BudgetFailure.unanswered,
  };
}

/// The rhythm of a series, as the server keeps it for a transfer.
class BudgetRhythm {
  const BudgetRhythm({
    required this.interval,
    required this.count,
    required this.confirm,
  });

  /// `weekly`, `monthly` or `yearly`.
  final String interval;

  /// Every how many of them.
  final int count;

  /// Occurrences wait until the person books them.
  final bool confirm;

  static BudgetRhythm fromJson(Map<String, dynamic> json) {
    final count = json['recurrence_interval_count'];
    return BudgetRhythm(
      interval: _text(json['recurrence_interval']) ?? 'monthly',
      count: count is int && count > 0 ? count : 1,
      confirm: _flag(json['recurrence_confirm']),
    );
  }
}

/// A transfer read for its form: the side that leaves, and the rhythm of
/// its series where it is part of one.
class BudgetTransferRead {
  const BudgetTransferRead(this.entry, this.rhythm);

  final BudgetEntry entry;
  final BudgetRhythm? rhythm;
}

Map<String, dynamic> _dataOf(Object? answer) {
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  if (data is! Map<String, dynamic>) {
    throw const ApiException(ApiErrorKind.protocol);
  }
  return data;
}

List<Map<String, dynamic>> _listOf(Object? answer) {
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  if (data is! List) throw const ApiException(ApiErrorKind.protocol);
  return data.whereType<Map<String, dynamic>>().toList();
}

/// Reads what the device does not hold. Each read throws the
/// [ApiException] of the server; [budgetFailureOf] names it.
class BudgetReader {
  const BudgetReader(this.api);

  final ApiClient api;

  static Map<String, dynamic> _scoped(BudgetScope? scope) => {
    if (scope != null) 'scope': scope.name,
  };

  /// The categories, named in [language].
  Future<List<Map<String, dynamic>>> categories(String language) async =>
      _listOf(await api.get('/budget/categories', query: {'lang': language}));

  /// The accounts, archived ones too, as the server lists them, and what
  /// the active ones hold together (the answer without `accounts`).
  Future<(List<Map<String, dynamic>>, Map<String, dynamic>)> accounts() async {
    final data = _dataOf(
      await api.get('/budget/accounts', query: {'include_archived': '1'}),
    );
    final accounts = data['accounts'];
    if (accounts is! List) throw const ApiException(ApiErrorKind.protocol);
    return (
      accounts.whereType<Map<String, dynamic>>().toList(),
      {...data}..remove('accounts'),
    );
  }

  /// The entries and the sum of [month]; the household's running month
  /// where `null`.
  Future<(List<Map<String, dynamic>>, Map<String, dynamic>)> monthRows(
    String? month,
    BudgetScope? scope, {
    int? account,
  }) async {
    final query = {
      'month': ?month,
      ..._scoped(scope),
      if (account != null) 'account_id': '$account',
    };
    final entries = _listOf(await api.get('/budget', query: query));
    final summary = _dataOf(await api.get('/budget/summary', query: query));
    return (entries, summary);
  }

  /// The entries and the sum of [month]; with [account] only those of
  /// that account.
  Future<BudgetMonth> month(
    String month,
    BudgetScope? scope, {
    int? account,
  }) async {
    final (entries, summary) = await monthRows(month, scope, account: account);
    final sum = BudgetSummary.fromJson(summary);
    if (sum == null) throw const ApiException(ApiErrorKind.protocol);
    return BudgetMonth(
      summary: sum,
      scope: scope,
      entries: [for (final row in entries) ?BudgetEntry.fromJson(row)],
      accounts: sum.conversion == null
          ? null
          : [
              for (final row in (await accounts()).$1)
                ?BudgetAccount.fromJson(row),
            ],
    );
  }

  /// The transfer that [id] is a side of, as the web app reads it before
  /// changing one: the side that leaves, whichever was asked for, and the
  /// rhythm of its series where it has one.
  Future<BudgetTransferRead> transfer(int id) async {
    final data = _dataOf(await api.get('/budget/transfers/$id'));
    final entry = BudgetEntry.fromJson({
      ...data,
      // The answer names both accounts; an entry names the other one.
      'transfer_account_id': data['to_account_id'],
    });
    if (entry == null || !entry.transfer) {
      throw const ApiException(ApiErrorKind.protocol);
    }
    final series = data['series'];
    return BudgetTransferRead(
      entry,
      series is Map<String, dynamic> ? BudgetRhythm.fromJson(series) : null,
    );
  }

  /// The entries the payments of the loan [loan] booked, each with the
  /// number of its payment.
  Future<List<BudgetEntry>> loanEntries(int loan) async => [
    for (final row in _listOf(
      await api.get('/budget', query: {'loan_id': '$loan'}),
    ))
      ?BudgetEntry.fromJson(row),
  ];

  /// [month] as the CSV file of the server, in [scope]'s view.
  Future<Uint8List> export(String month, BudgetScope? scope) => api.getBytes(
    '/budget/export',
    query: {'month': month, ..._scoped(scope)},
  );

  /// The days from [from] to [to] (`YYYY-MM-DD`) as the CSV file of the
  /// server, in [scope]'s view.
  Future<Uint8List> exportRange(String from, String to, BudgetScope? scope) =>
      api.getBytes(
        '/budget/export',
        query: {'from': from, 'to': to, ..._scoped(scope)},
      );

  /// The entries of all months whose title holds [text].
  Future<BudgetFound> search(String text, BudgetScope? scope) async {
    final answer = await api.get(
      '/budget',
      query: {'q': text, ..._scoped(scope)},
    );
    final meta = answer is Map<String, dynamic> ? answer['meta'] : null;
    return (
      entries: [for (final row in _listOf(answer)) ?BudgetEntry.fromJson(row)],
      truncated: meta is Map<String, dynamic> && meta['truncated'] == true,
    );
  }

  /// The evaluation of the [range] that holds [anchor].
  Future<BudgetStats> stats(
    BudgetRange range,
    DateTime anchor,
    BudgetScope? scope,
  ) async {
    final day =
        '${budgetMonthOf(anchor)}-${anchor.day.toString().padLeft(2, '0')}';
    final stats = BudgetStats.fromJson(
      range,
      _dataOf(
        await api.get(
          '/budget/stats',
          query: {'range': range.name, 'anchor': day, ..._scoped(scope)},
        ),
      ),
    );
    if (stats == null) throw const ApiException(ApiErrorKind.protocol);
    return stats;
  }

  /// The plan of [month], measured in [scope]'s view.
  Future<BudgetPlan> plan(String month, BudgetScope? scope) async {
    final plan = BudgetPlan.fromJson(
      _dataOf(
        await api.get(
          '/budget/plans',
          query: {'month': month, ..._scoped(scope)},
        ),
      ),
    );
    if (plan == null) throw const ApiException(ApiErrorKind.protocol);
    return plan;
  }

  /// The loans the person sees.
  Future<BudgetLoans> loans() async {
    final loans = BudgetLoans.fromJson(_dataOf(await api.get('/budget/loans')));
    if (loans == null) throw const ApiException(ApiErrorKind.protocol);
    return loans;
  }

  /// What the server reckons for a loan with interest from [body] (see
  /// [BudgetLoanDraft.previewBody]), without saving it.
  Future<BudgetLoanPreview> loanPreview(Map<String, Object?> body) async {
    final preview = BudgetLoanPreview.fromJson(
      _dataOf(await api.post('/budget/loans/preview', body: body)),
    );
    if (preview == null) throw const ApiException(ApiErrorKind.protocol);
    return preview;
  }

  /// The categories, ways of paying and accounts to choose for a
  /// subscription.
  Future<BudgetSubscriptionMeta> subscriptionMeta() async {
    final meta = BudgetSubscriptionMeta.fromJson(
      _dataOf(await api.get('/budget/subscriptions/meta')),
    );
    if (meta == null) throw const ApiException(ApiErrorKind.protocol);
    return meta;
  }

  /// The columns somebody mapped for the files they imported before; none
  /// where they cannot be read, for they can be mapped again.
  Future<List<BankSavedMapping>> importMappings() async {
    try {
      return [
        for (final row in _listOf(await api.get('/budget/import/mappings')))
          if (row['header_key'] case final String header)
            (headerKey: header, mapping: row['mapping']),
      ];
    } on ApiException {
      return const [];
    }
  }

  /// The logos the server finds for [query] (a website or the name of a
  /// service) that the app can draw, as data URLs; none where it finds
  /// none.
  Future<List<String>> subscriptionLogos(String query) async {
    final Object? answer;
    try {
      answer = await api.post(
        '/budget/subscriptions/logo-search',
        body: {'query': query},
      );
    } on ApiException catch (error) {
      if (error.reason == 'subscriptions_no_logo_found') return const [];
      rethrow;
    }
    final options = _dataOf(answer)['options'];
    return [
      if (options is List)
        for (final option in options.whereType<Map<String, dynamic>>())
          if (option['logo_data'] case final String data)
            if (budgetSubscriptionLogoBytes(data) != null) data,
    ];
  }

  /// The subscriptions the person sees, of every status. [refreshRates]
  /// has the server fetch an outdated exchange rate first.
  Future<BudgetSubscriptions> subscriptions({bool refreshRates = false}) async {
    final subscriptions = BudgetSubscriptions.fromJson(
      _dataOf(
        await api.get(
          '/budget/subscriptions',
          query: refreshRates ? {'refresh_rates': 'true'} : null,
        ),
      ),
    );
    if (subscriptions == null) {
      throw const ApiException(ApiErrorKind.protocol);
    }
    return subscriptions;
  }
}
