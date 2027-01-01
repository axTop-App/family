/// The accounts of the budget: what they hold, what all hold together, and
/// what the form of an account sends.
library;

import 'budget_draft.dart';

/// The kinds of account the server knows, in the order of the web app.
const budgetAccountTypes = [
  'checking',
  'savings',
  'cash',
  'credit',
  'investment',
  'other',
];

/// The longest name of an account the form takes (the web app's field).
const budgetAccountNameMax = 100;

int? _cents(Object? value) =>
    value is num && value.isFinite ? (value * 100).round() : null;

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

/// An account of the budget, as `GET /budget/accounts` lists it. Amounts
/// are in cents of [currency].
class BudgetAccount {
  const BudgetAccount({
    required this.id,
    required this.name,
    this.type = 'checking',
    this.currency,
    this.foreign = false,
    this.householdRate,
    this.color,
    this.archived = false,
    this.startingBalance = 0,
    this.balance = 0,
    this.creditBank,
    this.creditLimit,
    this.availableLimit,
    this.entryCount = 0,
  });

  final int id;
  final String name;

  /// One of [budgetAccountTypes]; `other` where the server sent another.
  final String type;

  /// The code of its currency; `null` for the currency of the budget.
  final String? currency;

  /// Whether the server says what the currency is worth to the household
  /// (since v2.104.0, for one that is not the budget's): [householdRate],
  /// `null` where it knows none.
  final bool foreign;
  final double? householdRate;

  /// Its colour: one of [budgetAccountTones], a `#RRGGBB` from before
  /// them, or `null` for the tone of the budget.
  final String? color;
  final bool archived;
  final int startingBalance;

  /// What it holds with everything booked until today.
  final int balance;

  /// The bank of a credit card.
  final String? creditBank;

  /// The limit of a credit card; `null` where none is kept.
  final int? creditLimit;

  /// What is left of the limit; `null` without a limit.
  final int? availableLimit;

  /// How many entries are booked on it, as far as the person sees them.
  final int entryCount;

  bool get credit => type == 'credit';

  /// Red is for what asks for doing something: an account below zero, a
  /// credit card beyond its limit; a credit card owes as a rule.
  bool get alarming =>
      credit ? availableLimit != null && availableLimit! < 0 : balance < 0;

  static BudgetAccount? fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    if (id is! int) return null;
    final type = json['type'];
    return BudgetAccount(
      id: id,
      name: _text(json['name']) ?? '',
      type: budgetAccountTypes.contains(type) ? type as String : 'other',
      currency: _text(json['currency']),
      foreign: json.containsKey('household_rate'),
      householdRate: switch (json['household_rate']) {
        final num rate => rate.toDouble(),
        _ => null,
      },
      color: _text(json['color']),
      archived: json['archived'] == 1 || json['archived'] == true,
      startingBalance: _cents(json['starting_balance']) ?? 0,
      balance: _cents(json['current_balance']) ?? 0,
      creditBank: _text(json['credit_bank']),
      creditLimit: _cents(json['credit_limit']),
      availableLimit: _cents(json['available_limit']),
      entryCount: json['entry_count'] is int ? json['entry_count'] as int : 0,
    );
  }
}

/// What the active accounts hold together. Accounts in other currencies
/// count with the server's rates, then [approx]; without a rate there is
/// no sum ([total] `null`), only one per currency.
class BudgetWorth {
  const BudgetWorth({
    this.total,
    this.approx = false,
    this.ratesAt,
    this.byCurrency = const [],
  });

  /// In cents of the budget's currency.
  final int? total;
  final bool approx;

  /// When the oldest rate used was read, as the server writes it.
  final String? ratesAt;
  final List<({String currency, int amount})> byCurrency;

  static BudgetWorth fromJson(Map<String, dynamic> json) {
    final parts = json['net_worth_by_currency'];
    return BudgetWorth(
      total: _cents(json['net_worth']),
      approx: json['net_worth_approx'] == true,
      ratesAt: _text(json['net_worth_rates_at']),
      byCurrency: [
        if (parts is List)
          for (final part in parts.whereType<Map<String, dynamic>>())
            if (_text(part['currency']) case final currency?)
              (currency: currency, amount: _cents(part['amount']) ?? 0),
      ],
    );
  }
}

/// Why the form of an account cannot be saved.
enum BudgetAccountFault { name, balance, limit }

/// What the form of an account holds.
class BudgetAccountDraft {
  const BudgetAccountDraft({
    this.name = '',
    this.type = 'checking',
    this.balance = '',
    this.bank = '',
    this.limit = '',
    this.color = '',
  });

  /// The form of [account], as it is.
  factory BudgetAccountDraft.of(BudgetAccount account) => BudgetAccountDraft(
    name: account.name,
    type: account.type,
    color: account.color ?? '',
    balance: account.startingBalance == 0
        ? ''
        : '${account.startingBalance < 0 ? '-' : ''}'
              '${budgetCentsText(account.startingBalance)}',
    bank: account.creditBank ?? '',
    limit: account.creditLimit == null
        ? ''
        : budgetCentsText(account.creditLimit!),
  );

  final String name;
  final String type;

  /// The starting balance as typed, with a sign where it is below zero.
  final String balance;
  final String bank;
  final String limit;

  /// The colour chosen; `''` for the tone of the budget.
  final String color;

  BudgetAccountDraft copyWith({
    String? name,
    String? type,
    String? balance,
    String? bank,
    String? limit,
    String? color,
  }) => BudgetAccountDraft(
    name: name ?? this.name,
    type: type ?? this.type,
    balance: balance ?? this.balance,
    bank: bank ?? this.bank,
    limit: limit ?? this.limit,
    color: color ?? this.color,
  );

  /// The starting balance in cents; `0` where nothing is typed.
  int? get balanceCents => budgetSignedCentsOf(balance);

  /// The limit in cents; `null` where nothing is typed.
  int? get limitCents => limit.trim().isEmpty ? null : budgetCentsOf(limit);

  /// What keeps it from being saved; `null` where nothing does.
  BudgetAccountFault? get fault {
    final name = this.name.trim();
    if (name.isEmpty || name.length > budgetAccountNameMax) {
      return BudgetAccountFault.name;
    }
    if (balanceCents == null) return BudgetAccountFault.balance;
    if (type == 'credit' && limit.trim().isNotEmpty && limitCents == null) {
      return BudgetAccountFault.limit;
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is BudgetAccountDraft &&
      other.name == name &&
      other.type == type &&
      other.balance == balance &&
      other.bank == bank &&
      other.limit == limit &&
      other.color == color;

  @override
  int get hashCode => Object.hash(name, type, balance, bank, limit, color);
}

/// An amount as typed, with a sign: `-12,50` is −1250; empty is `0`.
int? budgetSignedCentsOf(String text) {
  var value = text.trim();
  if (value.isEmpty) return 0;
  var sign = 1;
  if (value.startsWith('-') || value.startsWith('−')) {
    sign = -1;
    value = value.substring(1);
  } else if (value.startsWith('+')) {
    value = value.substring(1);
  }
  final cents = budgetCentsOf(value);
  return cents == null ? null : sign * cents;
}

/// What `POST` and `PUT /budget/accounts` get from [draft]: bank and limit
/// only for a credit card, `null` otherwise, so that a card that becomes
/// another account loses them. The colour goes as chosen, `null` for the
/// tone of the budget. The currency stays as it is.
Map<String, Object?> budgetAccountBody(BudgetAccountDraft draft) {
  final credit = draft.type == 'credit';
  final bank = draft.bank.trim();
  final limit = draft.limitCents;
  return {
    'name': draft.name.trim(),
    'type': draft.type,
    'starting_balance': (draft.balanceCents ?? 0) / 100,
    'credit_bank': credit && bank.isNotEmpty ? bank : null,
    'credit_limit': credit && limit != null ? limit / 100 : null,
    'color': draft.color.isEmpty ? null : draft.color,
  };
}

/// The colours the web app offers for an account, in its order: teal,
/// blue, violet, magenta, orange, green, ochre. The server keeps them by
/// the variables of the web app's styles and takes no other variable.
const budgetAccountTones = [
  'var(--chart-series-2)',
  'var(--chart-series-4)',
  'var(--chart-series-1)',
  'var(--chart-series-6)',
  'var(--chart-series-3)',
  'var(--chart-series-7)',
  'var(--chart-series-5)',
];

/// What the variables are in the web app's styles (`tokens.css`), as
/// `0xAARRGGBB`: for a light and for a dark page.
const budgetAccountToneValues = <String, (int, int)>{
  'var(--chart-series-1)': (0xFF4F4DC9, 0xFF7D7AFF),
  'var(--chart-series-2)': (0xFF297989, 0xFF22D3EE),
  'var(--chart-series-3)': (0xFFC2410C, 0xFFFB923C),
  'var(--chart-series-4)': (0xFF0284C7, 0xFF60A5FA),
  'var(--chart-series-5)': (0xFF713F12, 0xFFFCD34D),
  'var(--chart-series-6)': (0xFFDB2777, 0xFFF472B6),
  'var(--chart-series-7)': (0xFF1E7B35, 0xFF4ADE80),
};
