/// A payment between two members of a group as income in the budget of who
/// received it (since v2.104.0): what the server proposes for it, and the
/// entry a payment is linked with.
library;

import '../money/money.dart' show currencyDigits;
import 'split_expenses.dart' show SplitMoney;

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

/// The income of the budget a payment is linked with, where the person may
/// see it.
class SplitLinkedIncome {
  const SplitLinkedIncome({
    required this.title,
    required this.money,
    required this.date,
    this.edited = false,
    this.removable = false,
  });

  final String title;
  final SplitMoney money;

  /// `YYYY-MM-DD`.
  final String date;

  /// Changed in the budget since it was booked.
  final bool edited;

  /// Whether the person may have it removed with the payment.
  final bool removable;

  static SplitLinkedIncome? fromJson(Object? json) {
    if (json is! Map<String, dynamic> || json['id'] is! int) return null;
    final amount = json['amount'];
    final currency = _text(json['currency']);
    final date = _text(json['date']);
    if (amount is! num || currency == null || date == null) return null;
    return SplitLinkedIncome(
      title: _text(json['title']) ?? '',
      money: SplitMoney(
        amount.toStringAsFixed(currencyDigits(currency)),
        currency,
      ),
      date: date,
      edited: json['edited'] == true,
      removable: json['can_remove'] == true,
    );
  }
}

/// A payment that can become income: who paid whom how much.
class SplitPayment {
  const SplitPayment({
    required this.id,
    required this.money,
    this.payeeId,
    this.payerName = '',
    this.payeeName = '',
  });

  final int id;
  final SplitMoney money;
  final int? payeeId;
  final String payerName;
  final String payeeName;
}

/// What the server proposes for the income of a payment.
class SplitIncomeDefaults {
  const SplitIncomeDefaults({
    required this.ownerId,
    required this.date,
    required this.currency,
    this.ownerName = '',
    this.accountId,
    this.category = '',
    this.accounts = const [],
    this.categories = const {},
  });

  /// Whose income it is: who received the payment, or the person reading
  /// where that is no member of the household.
  final int ownerId;
  final String ownerName;
  final int? accountId;
  final String category;

  /// `YYYY-MM-DD`.
  final String date;

  /// The currency of the household, for an entry without an account.
  final String currency;
  final List<({int id, String name, String? currency})> accounts;

  /// The names of the categories of income by their key, in their order.
  final Map<String, String> categories;

  /// The currency an entry on [account] is booked in.
  String currencyOf(int? account) =>
      accounts.where((a) => a.id == account).firstOrNull?.currency ?? currency;

  static SplitIncomeDefaults? fromJson(Map<String, dynamic> json) {
    final owner = json['owner_id'];
    final date = _text(json['date']);
    if (owner is! int || date == null) return null;
    final accounts = json['accounts'];
    final categories = json['categories'];
    return SplitIncomeDefaults(
      ownerId: owner,
      ownerName: _text(json['owner_name']) ?? '',
      accountId: json['account_id'] is int ? json['account_id'] as int : null,
      category: _text(json['category']) ?? '',
      date: date,
      currency: _text(json['currency']) ?? 'EUR',
      accounts: [
        if (accounts is List)
          for (final row in accounts.whereType<Map<String, dynamic>>())
            if (row['id'] case final int id)
              (
                id: id,
                name: _text(row['name']) ?? '',
                currency: _text(row['currency']),
              ),
      ],
      categories: {
        if (categories is List)
          for (final row in categories.whereType<Map<String, dynamic>>())
            if (_text(row['key']) case final String key)
              key: _text(row['name']) ?? key,
      },
    );
  }
}
