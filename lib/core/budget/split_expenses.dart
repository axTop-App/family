/// The shared expenses of groups, as `/split-expenses` lists them: the
/// groups the person is in, what each spent, who owes whom, and what
/// happened. Amounts come as decimal text with their currency.
library;

import 'dart:convert';
import 'dart:typed_data';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../search/places.dart' show foldForSearch;
import 'budget.dart' show BudgetReceipt;
import 'split_income.dart';

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

int? _int(Object? value) => value is int ? value : null;

/// An amount as the server sends it: decimal text ("12.50") in [currency].
class SplitMoney {
  const SplitMoney(this.amount, this.currency);

  /// The decimal text, with a point and a sign where it is below zero.
  final String amount;
  final String currency;

  /// The amount in the smallest unit of its currency, and how many places
  /// that has, as the text tells.
  ({int minor, int digits}) get minor {
    final text = amount.trim();
    final negative = text.startsWith('-');
    final plain = negative ? text.substring(1) : text;
    final point = plain.indexOf('.');
    final digits = point < 0 ? 0 : plain.length - point - 1;
    final value = int.tryParse(plain.replaceFirst('.', '')) ?? 0;
    return (minor: negative ? -value : value, digits: digits);
  }

  bool get isZero => minor.minor == 0;
  bool get isNegative => minor.minor < 0;

  static SplitMoney? of(Object? amount, Object? currency) {
    final text = _text(amount);
    final code = _text(currency);
    if (text == null || code == null) return null;
    return SplitMoney(text, code);
  }
}

/// A group of people who share expenses.
class SplitGroup {
  const SplitGroup({
    required this.id,
    required this.name,
    this.description,
    this.type = 'general',
    this.currency = 'EUR',
    this.archived = false,
    this.memberCount = 1,
    this.role,
    this.color,
    this.defaultMethod = 'equal',
    this.defaultConfig = const {},
  });

  final int id;
  final String name;
  final String? description;

  /// `household`, `couple`, `travel`, `event`, `shopping` or `general`.
  final String type;

  /// The currency it counts in unless an expense says another.
  final String currency;
  final bool archived;
  final int memberCount;

  /// The person's role in it: `owner`, `admin` or `guest`.
  final String? role;
  final String? color;

  /// How a new expense is split, and for `percentage` and `shares` the
  /// value of each member, as text.
  final String defaultMethod;
  final Map<int, String> defaultConfig;

  /// Owner or admin: may change what others entered.
  bool get runs => role == 'owner' || role == 'admin';

  static Map<int, String> _config(Object? raw) {
    Object? rows = raw;
    if (raw is String) {
      try {
        rows = jsonDecode(raw);
      } on FormatException {
        return const {};
      }
    }
    return {
      if (rows is List)
        for (final row in rows.whereType<Map<String, dynamic>>())
          if (_int(row['user_id']) case final user?)
            if (row['percentage'] ?? row['shares'] case final value?)
              user: '$value',
    };
  }

  static SplitGroup? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = _int(json['id']);
    final name = _text(json['name']);
    if (id == null || name == null) return null;
    return SplitGroup(
      id: id,
      name: name,
      description: _text(json['description']),
      type: _text(json['type']) ?? 'general',
      currency: _text(json['default_currency']) ?? 'EUR',
      archived: json['status'] == 'archived',
      memberCount: _int(json['member_count']) ?? 1,
      role: _text(json['member_role']),
      color: _text(json['avatar_color']),
      defaultMethod: _text(json['default_split_method']) ?? 'equal',
      defaultConfig: _config(json['default_split_config']),
    );
  }
}

/// What one member owes of an expense.
typedef SplitShare = ({int userId, String name, SplitMoney money});

/// One expense of a group.
class SplitExpense {
  const SplitExpense({
    required this.id,
    required this.groupId,
    required this.title,
    required this.money,
    this.groupName,
    this.description,
    this.payerId,
    this.payerName,
    this.category,
    this.method = 'equal',
    this.date,
    this.createdAt,
    this.shares = const [],
    this.recurring = false,
    this.budgetCategory,
    this.attachments = 0,
    this.receipts = const [],
    this.createdBy,
    this.converted,
    this.snapshot,
  });

  final int id;
  final int groupId;
  final String? groupName;
  final String title;
  final String? description;

  /// What it cost, in the currency it was paid in.
  final SplitMoney money;
  final int? payerId;
  final String? payerName;

  /// One of the twelve categories the web app no longer shows.
  final String? category;

  /// The expense category of the budget it counts to; `null` for none.
  final String? budgetCategory;

  /// How many receipts hang on it.
  final int attachments;

  /// The receipts that hang on it, each by its document; empty where the
  /// account may not read documents.
  final List<BudgetReceipt> receipts;

  /// Who entered it: they may change it, besides who runs the group.
  final int? createdBy;

  /// What it came to in the currency the shares are counted in, where that
  /// differs from [money].
  final SplitMoney? converted;

  /// The rate [converted] was counted with, as whoever filed it left it;
  /// `null` without one. The app hands it back as it is.
  final Map<String, dynamic>? snapshot;

  /// Paid in another currency than the shares are counted in; the rate
  /// came through the interface of the server.
  bool get foreign => converted != null;

  /// The server keeps the rate as text; whatever is no object counts as
  /// none, as in the web app, since the server takes nothing else back.
  static Map<String, dynamic>? _snapshot(Object? raw) {
    Object? value = raw;
    if (raw is String) {
      try {
        value = jsonDecode(raw);
      } on FormatException {
        return null;
      }
    }
    return value is Map<String, dynamic> ? value : null;
  }

  /// `equal`, `exact`, `percentage` or `shares`.
  final String method;

  /// `YYYY-MM-DD`.
  final String? date;
  final String? createdAt;
  final List<SplitShare> shares;

  /// Booked by a recurring expense.
  final bool recurring;

  static SplitExpense? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = _int(json['id']);
    final group = _int(json['group_id']);
    final title = _text(json['title']);
    final money = SplitMoney.of(json['amount'], json['currency']);
    if (id == null || group == null || title == null || money == null) {
      return null;
    }
    final splits = json['splits'];
    return SplitExpense(
      id: id,
      groupId: group,
      groupName: _text(json['group_name']),
      title: title,
      description: _text(json['description']),
      money: money,
      payerId: _int(json['payer_id']),
      payerName: _text(json['payer_name']),
      category: _text(json['category']),
      method: _text(json['split_method']) ?? 'equal',
      date: _text(json['expense_date']),
      createdAt: _text(json['created_at']),
      recurring: json['recurring_rule_id'] != null,
      budgetCategory: _text(json['budget_category']),
      createdBy: _int(json['created_by']),
      converted: json['converted_currency'] == json['currency']
          ? null
          : SplitMoney.of(json['converted_amount'], json['converted_currency']),
      snapshot: _snapshot(json['exchange_snapshot']),
      attachments: json['attachments'] is List
          ? (json['attachments'] as List).length
          : 0,
      receipts: [
        if (json['attachments'] case final List<Object?> held)
          for (final receipt in held.whereType<Map<String, dynamic>>())
            if (_int(receipt['document_id']) case final document?)
              (documentId: document, name: _text(receipt['name']) ?? ''),
      ],
      shares: [
        if (splits is List)
          for (final split in splits.whereType<Map<String, dynamic>>())
            if (_int(split['user_id']) case final user?)
              if (SplitMoney.of(split['amount'], split['currency'])
                  case final share?)
                (
                  userId: user,
                  name: _text(split['display_name']) ?? '',
                  money: share,
                ),
      ],
    );
  }
}

/// A recurring expense of a group: the server books it on [nextRun] and
/// moves on by [frequency].
class SplitRecurring {
  const SplitRecurring({
    required this.id,
    required this.groupId,
    required this.title,
    required this.money,
    required this.frequency,
    required this.nextRun,
    this.description,
    this.payerId,
    this.payerName,
    this.method = 'equal',
    this.participants = const [],
    this.values = const {},
    this.budgetCategory,
    this.paused = false,
    this.failing = false,
    this.blockedReason,
    this.canEdit = false,
    this.missedCount = 0,
    this.resumeDate,
  });

  final int id;
  final int groupId;
  final String title;
  final String? description;
  final SplitMoney money;
  final int? payerId;
  final String? payerName;

  /// `equal`, `exact`, `percentage` or `shares`.
  final String method;
  final List<int> participants;

  /// What is stored per person for [method], as the server writes it:
  /// amounts and percentages as decimal text, shares as whole numbers.
  final Map<int, String> values;
  final String? budgetCategory;

  /// `weekly`, `monthly` or `yearly`.
  final String frequency;

  /// `YYYY-MM-DD`.
  final String nextRun;
  final bool paused;

  /// The last booking failed and the server tries again every hour; only
  /// while it runs.
  final bool failing;

  /// Why the server does not book it: `split_invalid` or `not_a_member`.
  final String? blockedReason;

  /// Whether the reader may change, pause and delete it.
  final bool canEdit;

  /// Paused only: how many dates were missed, and the first date from
  /// today on.
  final int missedCount;
  final String? resumeDate;

  static SplitRecurring? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = _int(json['id']);
    final group = _int(json['group_id']);
    final title = _text(json['title']);
    final money = SplitMoney.of(json['amount'], json['currency']);
    final frequency = _text(json['frequency']);
    final next = _text(json['next_run_date']);
    if (id == null ||
        group == null ||
        title == null ||
        money == null ||
        frequency == null ||
        next == null) {
      return null;
    }
    final method = _text(json['split_method']) ?? 'equal';
    final participants = json['participants'];
    final splits = json['splits'];
    final paused = json['paused_at'] != null;
    return SplitRecurring(
      id: id,
      groupId: group,
      title: title,
      description: _text(json['description']),
      money: money,
      payerId: _int(json['payer_id']),
      payerName: _text(json['payer_name']),
      method: method,
      participants: [
        if (participants is List)
          for (final user in participants)
            if (user is int) user,
      ],
      values: {
        if (splits is List)
          for (final split in splits.whereType<Map<String, dynamic>>())
            if (_int(split['user_id']) case final user?)
              if (switch (method) {
                    'exact' => split['amount'],
                    'percentage' => split['percentage'],
                    'shares' => split['shares'],
                    _ => null,
                  }
                  case final value?)
                user: '$value',
      },
      budgetCategory: _text(json['budget_category']),
      frequency: frequency,
      nextRun: next,
      paused: paused,
      failing: json['failed_at'] != null && !paused,
      blockedReason: _text(json['blocked_reason']),
      canEdit: json['can_edit'] == true,
      missedCount: _int(json['missed_count']) ?? 0,
      resumeDate: _text(json['resume_date']),
    );
  }
}

/// What the overview shows: what the person is owed and owes, each per
/// currency, the active groups and the latest expenses.
class SplitDashboard {
  const SplitDashboard({
    this.owed = const [],
    this.owing = const [],
    this.groups = const [],
    this.recent = const [],
  });

  final List<SplitMoney> owed;
  final List<SplitMoney> owing;
  final List<SplitGroup> groups;
  final List<SplitExpense> recent;

  static List<SplitMoney> _totals(Object? rows) => [
    if (rows is List)
      for (final row in rows.whereType<Map<String, dynamic>>())
        ?SplitMoney.of(row['amount'], row['currency']),
  ];

  static SplitDashboard fromJson(Map<String, dynamic> json) {
    final groups = json['groups'];
    final recent = json['recent_expenses'];
    return SplitDashboard(
      owed: _totals(json['total_owed']),
      owing: _totals(json['total_owing']),
      groups: [
        if (groups is List)
          for (final row in groups) ?SplitGroup.fromJson(row),
      ],
      recent: [
        if (recent is List)
          for (final row in recent) ?SplitExpense.fromJson(row),
      ],
    );
  }
}

/// Someone's net in a currency: above zero they get money back.
typedef SplitNet = ({int userId, String name, SplitMoney net});

/// One payment that settles the group: [fromName] pays [toName].
typedef SplitDebt = ({
  int fromId,
  String fromName,
  int toId,
  String toName,
  SplitMoney money,
});

/// What a member paid and what their share was, in a currency.
typedef SplitMemberTotal = ({
  int userId,
  String name,
  SplitMoney paid,
  SplitMoney share,
});

/// What an expense category of the budget cost in a currency; `''` for
/// expenses without one.
typedef SplitCategoryTotal = ({String category, SplitMoney total});

/// Who owes whom in a group, and what was spent by whom and on what.
class SplitBalances {
  const SplitBalances({
    this.nets = const [],
    this.debts = const [],
    this.members = const [],
    this.categories = const [],
  });

  /// Members at zero are left out.
  final List<SplitNet> nets;
  final List<SplitDebt> debts;
  final List<SplitMemberTotal> members;
  final List<SplitCategoryTotal> categories;

  static SplitBalances fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> rows(String key) => [
      if (json[key] case final List list)
        ...list.whereType<Map<String, dynamic>>(),
    ];
    return SplitBalances(
      nets: [
        for (final row in rows('balances'))
          if ((_int(row['user_id']), SplitMoney.of(row['net'], row['currency']))
              case (final user?, final net?))
            (userId: user, name: _text(row['display_name']) ?? '', net: net),
      ],
      debts: [
        for (final row in rows('simplified_debts'))
          if ((
                _int(row['from_user_id']),
                _int(row['to_user_id']),
                SplitMoney.of(row['amount'], row['currency']),
              )
              case (final from?, final to?, final money?))
            (
              fromId: from,
              fromName: _text(row['from_name']) ?? '',
              toId: to,
              toName: _text(row['to_name']) ?? '',
              money: money,
            ),
      ],
      members: [
        for (final row in rows('member_totals'))
          if ((
                _int(row['user_id']),
                SplitMoney.of(row['paid'], row['currency']),
                SplitMoney.of(row['share'], row['currency']),
              )
              case (final user?, final paid?, final share?))
            (
              userId: user,
              name: _text(row['display_name']) ?? '',
              paid: paid,
              share: share,
            ),
      ],
      categories: [
        for (final row in rows('budget_category_totals'))
          if (SplitMoney.of(row['total'], row['currency']) case final total?)
            (category: _text(row['budget_category']) ?? '', total: total),
      ],
    );
  }
}

/// A member of a group.
typedef SplitMember = ({int userId, String name, String role, String? color});

/// Someone who can be in a group: an account of the household or a guest
/// of the group ([userId]), or a contact without an account ([contactId]),
/// which gets one when added. [role] is theirs in the group, if [inGroup].
typedef SplitCandidate = ({
  int? userId,
  int? contactId,
  String name,
  bool inGroup,
  String? role,
});

/// Something that happened in a group, newest first.
class SplitActivity {
  const SplitActivity({
    required this.id,
    required this.type,
    this.actorName,
    this.createdAt,
    this.metadata = const {},
    this.entityId,
    this.payerName,
    this.payeeName,
    this.money,
    this.reversed = false,
    this.expenseDeleted = false,
    this.settlementId,
    this.canReverse = false,
    this.payeeId,
    this.canAddIncome = false,
    this.income,
    this.incomeHidden = false,
  });

  final int id;

  /// `expense_created`, `payment_registered`, `member_added`, …
  final String type;
  final String? actorName;
  final String? createdAt;

  /// What the server noted with it: a title, an amount, a name, a role.
  final Map<String, dynamic> metadata;
  final int? entityId;

  /// For a payment: who paid whom how much, and whether it was taken back.
  final String? payerName;
  final String? payeeName;
  final SplitMoney? money;
  final bool reversed;

  /// The expense it is about was deleted since.
  final bool expenseDeleted;

  /// The payment a `payment_registered` entry is about, and whether the
  /// person may take it back (the server tells per reader).
  final int? settlementId;
  final bool canReverse;
  final int? payeeId;

  /// Whether the person may book the payment as income; the income booked
  /// for it; or that there is one the person may not see (v2.104.0).
  final bool canAddIncome;
  final SplitLinkedIncome? income;
  final bool incomeHidden;

  static SplitActivity? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = _int(json['id']);
    final type = _text(json['type']);
    if (id == null || type == null) return null;
    final metadata = json['metadata'];
    final settlement = json['settlement'];
    final paid = settlement is Map<String, dynamic> ? settlement : null;
    final noted = metadata is Map<String, dynamic>
        ? metadata
        : const <String, dynamic>{};
    return SplitActivity(
      id: id,
      type: type,
      actorName: _text(json['actor_name']),
      createdAt: _text(json['created_at']),
      metadata: noted,
      entityId: _int(json['entity_id']),
      payerName: _text(paid?['payer_name']),
      payeeName: _text(paid?['payee_name']),
      money:
          SplitMoney.of(paid?['amount'], paid?['currency']) ??
          SplitMoney.of(noted['amount'], noted['currency']),
      reversed: paid?['reversed_at'] != null,
      settlementId: _int(paid?['id']),
      canReverse: paid?['can_reverse'] == true,
      payeeId: _int(paid?['payee_id']),
      canAddIncome: paid?['can_add_income'] == true,
      income: SplitLinkedIncome.fromJson(paid?['budget_income']),
      incomeHidden: paid?['budget_income_recorded'] == true,
      expenseDeleted: switch (json['expense']) {
        final Map<String, dynamic> expense => expense['deleted_at'] != null,
        _ => false,
      },
    );
  }
}

/// What the file of the exported [group] is called: the name the server
/// gives it, `split-wg-koln-1.csv`.
String splitExportName(SplitGroup group, {required bool json}) {
  var slug = foldForSearch(group.name.replaceAll('ß', '-'))
      .replaceAll(RegExp('[^a-z0-9]+'), '-');
  if (slug.length > 48) slug = slug.substring(0, 48);
  slug = slug.replaceAll(RegExp(r'^-+|-+$'), '');
  return 'split-${slug.isEmpty ? '' : '$slug-'}${group.id}.'
      '${json ? 'json' : 'csv'}';
}

/// The [groups] whose name holds [query], whatever the case; all of them
/// for an empty one.
List<SplitGroup> splitGroupsMatching(List<SplitGroup> groups, String query) {
  final wanted = query.trim().toLowerCase();
  if (wanted.isEmpty) return groups;
  return [
    for (final group in groups)
      if (group.name.toLowerCase().contains(wanted)) group,
  ];
}

/// A part of a long list, and where the next part starts.
class SplitPage<T> {
  const SplitPage(this.items, {this.next});

  final List<T> items;

  /// The query that reads the next part; `null` at the end.
  final Map<String, String>? next;
}

/// Reads the shared expenses with a connection.
class SplitReader {
  const SplitReader(this.api);

  final ApiClient api;

  static Map<String, dynamic> _data(Object? answer) {
    if (answer is Map<String, dynamic> &&
        answer['data'] is Map<String, dynamic>) {
      return answer['data'] as Map<String, dynamic>;
    }
    throw const ApiException(ApiErrorKind.protocol);
  }

  static List<Object?> _list(Object? answer) {
    if (answer is Map<String, dynamic> && answer['data'] is List) {
      return answer['data'] as List;
    }
    throw const ApiException(ApiErrorKind.protocol);
  }

  static Map<String, String>? _next(Object? answer) {
    final paging = answer is Map<String, dynamic> ? answer['pagination'] : null;
    if (paging is! Map<String, dynamic> || paging['has_more'] != true) {
      return null;
    }
    final cursor = paging['next_cursor'];
    if (cursor is! Map<String, dynamic>) return null;
    return {
      for (final MapEntry(:key, :value) in cursor.entries)
        if (value != null) key: '$value',
    };
  }

  /// The currencies an expense may be in, and the household's.
  Future<({List<String> currencies, String fallback})> meta() async {
    final data = _data(await api.get('/split-expenses/meta'));
    final list = data['currencies'];
    return (
      currencies: [
        if (list is List)
          for (final code in list)
            if (code is String) code,
      ],
      fallback: _text(data['default_currency']) ?? 'EUR',
    );
  }

  Future<SplitDashboard> dashboard() async => SplitDashboard.fromJson(
    _data(await api.get('/split-expenses/dashboard')),
  );

  /// The groups the person is in, the active ones or the archived.
  Future<List<SplitGroup>> groups({bool archived = false}) async {
    final answer = await api.get(
      '/split-expenses/groups',
      query: {'status': archived ? 'archived' : 'active'},
    );
    return [for (final row in _list(answer)) ?SplitGroup.fromJson(row)];
  }

  Future<List<SplitMember>> members(int group) async {
    final answer = await api.get('/split-expenses/groups/$group/members');
    return [
      for (final row in _list(answer).whereType<Map<String, dynamic>>())
        if (_int(row['user_id']) case final user?)
          (
            userId: user,
            name: _text(row['display_name']) ?? _text(row['username']) ?? '',
            role: _text(row['role']) ?? 'guest',
            color: _text(row['avatar_color']),
          ),
    ];
  }

  /// Who can be in [group], those in it among them.
  Future<List<SplitCandidate>> candidates(int group) async {
    final answer = await api.get(
      '/split-expenses/groups/$group/member-candidates',
    );
    return [
      for (final row in _list(answer).whereType<Map<String, dynamic>>())
        if (row['source'] == 'contact'
            ? _int(row['contact_id']) != null
            : _int(row['user_id']) != null)
          (
            userId: row['source'] == 'contact' ? null : _int(row['user_id']),
            contactId: row['source'] == 'contact'
                ? _int(row['contact_id'])
                : null,
            name: _text(row['display_name']) ?? _text(row['username']) ?? '',
            inGroup: row['in_group'] == 1 || row['in_group'] == true,
            role: _text(row['group_role']),
          ),
    ];
  }

  Future<SplitBalances> balances(int group) async => SplitBalances.fromJson(
    _data(await api.get('/split-expenses/groups/$group/balances')),
  );

  /// The expenses of [group], newest first, [limit] at a time; [after] is
  /// the [SplitPage.next] of the part before. With a [category] only those
  /// of that budget category, `none` for those without; the server
  /// filters, so that the list is whole however far it was read.
  Future<SplitPage<SplitExpense>> expenses(
    int group, {
    Map<String, String>? after,
    int limit = 30,
    String? category,
  }) async {
    final answer = await api.get(
      '/split-expenses/groups/$group/expenses',
      query: {'limit': '$limit', 'budget_category': ?category, ...?after},
    );
    return SplitPage([
      for (final row in _list(answer)) ?SplitExpense.fromJson(row),
    ], next: _next(answer));
  }

  /// The whole [group] as a file of the server, as CSV or with [json] as
  /// JSON (since v2.104.0).
  Future<Uint8List> export(int group, {required bool json}) => api.getBytes(
    '/split-expenses/groups/$group/export',
    query: {'format': json ? 'json' : 'csv'},
  );

  /// What the server proposes where a payment in [group] to [payee]
  /// becomes income (since v2.104.0).
  Future<SplitIncomeDefaults> incomeDefaults(int group, int? payee) async =>
      SplitIncomeDefaults.fromJson(
        _data(
          await api.get(
            '/split-expenses/groups/$group/settlement-income-defaults',
            query: {if (payee != null) 'payee_id': '$payee'},
          ),
        ),
      ) ??
      (throw const ApiException(ApiErrorKind.protocol));

  /// The recurring expenses of [group], newest first.
  Future<List<SplitRecurring>> recurring(int group) async {
    final answer = await api.get('/split-expenses/groups/$group/recurring');
    return [for (final row in _list(answer)) ?SplitRecurring.fromJson(row)];
  }

  /// What happened in [group], newest first, as [expenses].
  Future<SplitPage<SplitActivity>> activity(
    int group, {
    Map<String, String>? after,
    int limit = 30,
  }) async {
    final answer = await api.get(
      '/split-expenses/groups/$group/activity',
      query: {'limit': '$limit', ...?after},
    );
    return SplitPage([
      for (final row in _list(answer)) ?SplitActivity.fromJson(row),
    ], next: _next(answer));
  }
}
