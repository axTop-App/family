/// The payments of a subscription that were due before it was added: what
/// the server finds in a range, and what the person makes of each.
library;

import 'budget_subscriptions.dart';

/// What the server knows of a due date.
enum BudgetHistoryStatus {
  /// Nothing yet.
  open,

  /// Booked already; it is never booked again.
  existing,

  /// An entry of the same name stands at or near that day.
  similar,

  /// Counted while nothing was booked.
  counted;

  static BudgetHistoryStatus? named(Object? name) => switch (name) {
    'new' => open,
    'existing' => existing,
    'similar' => similar,
    'counted' => counted,
    _ => null,
  };

  /// The server's word.
  String get word => this == open ? 'new' : name;
}

/// What becomes of a due date: booked as paid, as still open, or left out.
enum BudgetHistoryChoice { paid, pending, skip }

/// A due date of the range, `YYYY-MM-DD`; [counted] before without an
/// entry, so booking it takes none of the payments left.
typedef BudgetHistoryRow = ({
  String date,
  BudgetHistoryStatus status,
  bool counted,
});

/// What `POST /budget/subscriptions/:id/history/preview` answers.
class BudgetSubscriptionHistory {
  const BudgetSubscriptionHistory({
    required this.rows,
    required this.cents,
    required this.currency,
    required this.bookingCurrency,
    required this.nextPayment,
    this.accountId,
    this.accountArchived = false,
    this.remaining,
    this.completed = false,
  });

  /// The oldest first.
  final List<BudgetHistoryRow> rows;

  /// The price of one payment in [bookingCurrency].
  final int cents;
  final String currency;
  final String bookingCurrency;
  final int? accountId;
  final bool accountArchived;

  /// How many payments the subscription has left; `null` without an end by
  /// number.
  final int? remaining;
  final bool completed;
  final String nextPayment;

  static BudgetSubscriptionHistory? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final rows = json['rows'];
    final amount = json['amount'];
    final next = json['next_payment_date'];
    final currency = json['currency'];
    final booking = json['booking_currency'];
    if (rows is! List ||
        amount is! num ||
        next is! String ||
        currency is! String ||
        booking is! String) {
      return null;
    }
    return BudgetSubscriptionHistory(
      rows: [
        for (final row in rows.whereType<Map<String, dynamic>>())
          if (row['date'] case final String date)
            if (BudgetHistoryStatus.named(row['status']) case final status?)
              (date: date, status: status, counted: row['counted'] == true),
      ],
      cents: (amount * 100).round(),
      currency: currency,
      bookingCurrency: booking,
      nextPayment: next,
      accountId: switch (json['account_id']) {
        final int id => id,
        _ => null,
      },
      accountArchived: json['account_archived'] == true,
      remaining: switch (json['remaining']) {
        final int left => left,
        _ => null,
      },
      completed: json['completed'] == true,
    );
  }

  /// What each date starts with: paid, but nothing beyond the payments
  /// left, and nothing that may be booked already. Those that are booked
  /// have none.
  Map<String, BudgetHistoryChoice> get defaults {
    var left = remaining;
    return {
      for (final row in rows)
        if (row.status != BudgetHistoryStatus.existing)
          row.date: () {
            if (row.status != BudgetHistoryStatus.open ||
                (left != null && left! < 1)) {
              return BudgetHistoryChoice.skip;
            }
            if (left != null) left = left! - 1;
            return BudgetHistoryChoice.paid;
          }(),
    };
  }

  /// How many of the payments left [choices] use up.
  int usedUp(Map<String, BudgetHistoryChoice> choices) => rows
      .where(
        (row) =>
            !row.counted &&
            (choices[row.date] ?? BudgetHistoryChoice.skip) !=
                BudgetHistoryChoice.skip,
      )
      .length;

  /// More than the subscription has left.
  bool tooMany(Map<String, BudgetHistoryChoice> choices) =>
      remaining != null && usedUp(choices) > remaining!;

  /// Booking [choices] ends the subscription.
  bool completes(Map<String, BudgetHistoryChoice> choices) =>
      !completed &&
      remaining != null &&
      remaining! > 0 &&
      usedUp(choices) == remaining;

  /// The dates as `POST /budget/subscriptions/:id/history` takes them, each
  /// with what the person was shown: the server asks again when that is no
  /// longer so.
  List<Map<String, Object?>> body(Map<String, BudgetHistoryChoice> choices) => [
    for (final row in rows)
      if (row.status != BudgetHistoryStatus.existing)
        {
          'date': row.date,
          'status': (choices[row.date] ?? BudgetHistoryChoice.skip).name,
          'shown': row.status.word,
          'counted': row.counted,
        },
  ];
}

/// The last day earlier payments of [subscription] can be added for: before
/// its next payment, and before [today].
String budgetHistoryLatest(BudgetSubscription subscription, String today) {
  final next = subscription.nextPayment;
  final day = DateTime.parse(
    '${next.compareTo(today) < 0 ? next : today}T00:00:00Z',
  ).subtract(const Duration(days: 1));
  return day.toIso8601String().substring(0, 10);
}
