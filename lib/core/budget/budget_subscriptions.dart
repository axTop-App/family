/// The subscriptions of the budget, as `GET /budget/subscriptions` lists
/// them: what each costs, how often, when it is due next and what belongs
/// to it.
library;

import 'dart:convert';
import 'dart:typed_data';

int? _cents(Object? value) =>
    value is num && value.isFinite ? (value * 100).round() : null;

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

int? _int(Object? value) => value is int ? value : null;

List<String> _days(Object? value) =>
    value is List ? [...value.whereType<String>()] : const [];

/// Where a subscription stands.
enum BudgetSubscriptionStatus {
  active,

  /// Switched off: not in the budget, no reminder.
  paused,

  /// Its last payment is made.
  completed;

  static BudgetSubscriptionStatus named(Object? name) => switch (name) {
    'paused' => paused,
    'completed' => completed,
    _ => active,
  };
}

/// A subscription. [cents] in its [currency], the monthly figures in cents
/// too.
class BudgetSubscription {
  const BudgetSubscription({
    required this.id,
    required this.name,
    required this.cents,
    required this.currency,
    required this.nextPayment,
    this.cycle = 'monthly',
    this.interval = 1,
    this.status = BudgetSubscriptionStatus.active,
    this.monthlyNative,
    this.monthlyBase,
    this.description,
    this.notes,
    this.categoryName,
    this.categoryLabelKey,
    this.paymentMethodName,
    this.paymentMethodLabelKey,
    this.accountName,
    this.accountArchived = false,
    this.websiteUrl,
    this.brandColor,
    this.categoryColor,
    this.logoData,
    this.accountUsername,
    this.endType = 'never',
    this.endDate,
    this.occurrencesRemaining,
    this.completedAt,
    this.reminder = true,
    this.reminderDays = 3,
    this.visibility = 'shared',
    this.ownerId,
    this.creatorName,
    this.categoryId,
    this.paymentMethodId,
    this.accountId,
    this.enabled = true,
    this.occurrenceCount,
    this.occurrencesDone = 0,
    this.createdBy,
    this.autoRenew = false,
    this.bookExpense = true,
    this.neverStarted = false,
    this.paidDays = const [],
    this.countedDays = const [],
  });

  final int id;
  final String name;
  final int cents;
  final String currency;

  /// `daily`, `weekly`, `monthly` or `yearly`.
  final String cycle;

  /// Every how many [cycle]s it is paid.
  final int interval;

  /// `YYYY-MM-DD`.
  final String nextPayment;
  final BudgetSubscriptionStatus status;

  /// What it comes to a month in its currency.
  final int? monthlyNative;

  /// What it comes to a month in the base currency of the subscriptions;
  /// `null` where no exchange rate is known.
  final int? monthlyBase;
  final String? description;
  final String? notes;
  final String? categoryName;

  /// The key of the web app's name of a category it came with.
  final String? categoryLabelKey;
  final String? paymentMethodName;
  final String? paymentMethodLabelKey;
  final String? accountName;
  final bool accountArchived;
  final String? websiteUrl;

  /// `#RRGGBB`.
  final String? brandColor;
  final String? categoryColor;

  /// A `data:` URL of its picture.
  final String? logoData;

  /// The e-mail address or name it is registered under.
  final String? accountUsername;

  /// `never`, `on_date` or `after_count`.
  final String endType;
  final String? endDate;
  final int? occurrencesRemaining;

  /// When it ended, an ISO time.
  final String? completedAt;
  final bool reminder;
  final int reminderDays;
  final String visibility;
  final int? ownerId;
  final String? creatorName;
  final int? categoryId;
  final int? paymentMethodId;

  /// The account its payments are booked to.
  final int? accountId;

  /// Whether it counts in the budget; off it is paused, or completed.
  final bool enabled;

  /// After how many payments it ends, with [endType] `after_count`.
  final int? occurrenceCount;

  /// The payments made so far.
  final int occurrencesDone;

  /// Who added it; with the owner the one who may change it where the
  /// budget is personal.
  final int? createdBy;

  /// The server books each payment on its due day by itself (from 2.104.0).
  final bool autoRenew;

  /// Its payments are expenses in the budget; off they are only counted
  /// (from 2.104.0).
  final bool bookExpense;

  /// Added switched off, and never on since.
  final bool neverStarted;

  /// The due days paid already, `YYYY-MM-DD`, and those counted while
  /// nothing was booked; only for who may change it.
  final List<String> paidDays;
  final List<String> countedDays;

  /// The colour it is drawn in: its brand's, its category's, else the
  /// web app's teal.
  int get color => _hex(brandColor) ?? _hex(categoryColor) ?? 0xFF0F766E;

  static int? _hex(String? value) {
    final match = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(value ?? '');
    return match == null ? null : 0xFF000000 | int.parse(match[1]!, radix: 16);
  }

  /// The picture as bytes where it is one the app can draw; see
  /// [budgetSubscriptionLogoBytes].
  Uint8List? get logo => budgetSubscriptionLogoBytes(logoData);

  /// Whether [text] is in its name, description or notes, as the web app
  /// searches.
  bool matches(String text) {
    final needle = text.trim().toLowerCase();
    if (needle.isEmpty) return true;
    return [
      name,
      description,
      notes,
    ].any((part) => part != null && part.toLowerCase().contains(needle));
  }

  static BudgetSubscription? fromJson(Map<String, dynamic> json) {
    final id = _int(json['id']);
    final name = _text(json['name']);
    final cents = _cents(json['amount']);
    final next = _text(json['next_payment_date']);
    if (id == null || name == null || cents == null || next == null) {
      return null;
    }
    final interval = _int(json['cycle_interval']);
    final days = _int(json['reminder_days']);
    return BudgetSubscription(
      id: id,
      name: name,
      cents: cents,
      currency: _text(json['currency']) ?? 'EUR',
      cycle: _text(json['billing_cycle']) ?? 'monthly',
      interval: interval != null && interval > 0 ? interval : 1,
      nextPayment: next,
      status: BudgetSubscriptionStatus.named(json['status']),
      monthlyNative: _cents(json['monthly_native']),
      monthlyBase: _cents(json['monthly_base']),
      description: _text(json['description']),
      notes: _text(json['notes']),
      categoryName: _text(json['category_name']),
      categoryLabelKey: _text(json['category_label_key']),
      paymentMethodName: _text(json['payment_method_name']),
      paymentMethodLabelKey: _text(json['payment_method_label_key']),
      accountName: _text(json['account_name']),
      accountArchived:
          json['account_archived'] == true || json['account_archived'] == 1,
      websiteUrl: _text(json['website_url']),
      brandColor: _text(json['brand_color']),
      categoryColor: _text(json['category_color']),
      logoData: _text(json['logo_data']),
      accountUsername: _text(json['account_username']),
      endType: _text(json['end_type']) ?? 'never',
      endDate: _text(json['end_date']),
      occurrencesRemaining: _int(json['occurrences_remaining']),
      completedAt: _text(json['completed_at']),
      reminder:
          json['reminder_enabled'] != false && json['reminder_enabled'] != 0,
      reminderDays: days ?? 3,
      visibility: _text(json['visibility']) ?? 'shared',
      ownerId: _int(json['owner_id']),
      creatorName: _text(json['creator_name']),
      categoryId: _int(json['category_id']),
      paymentMethodId: _int(json['payment_method_id']),
      accountId: _int(json['account_id']),
      enabled: json['enabled'] != false && json['enabled'] != 0,
      occurrenceCount: _int(json['occurrence_count']),
      occurrencesDone: _int(json['occurrences_done']) ?? 0,
      createdBy: _int(json['created_by']),
      autoRenew: json['auto_renew'] == true || json['auto_renew'] == 1,
      bookExpense: json['book_expense'] != false && json['book_expense'] != 0,
      neverStarted: json['never_started'] == true || json['never_started'] == 1,
      paidDays: _days(json['paid_days']),
      countedDays: _days(json['counted_days']),
    );
  }
}

/// The subscriptions the person sees, in the order of the server (next
/// payment, then name), and their sums.
class BudgetSubscriptions {
  const BudgetSubscriptions({
    this.subscriptions = const [],
    this.monthlyTotal = 0,
    this.monthlyBudget = 0,
    this.remainingBudget = 0,
    this.baseCurrency = 'EUR',
    this.activeCount = 0,
    this.ratesSource,
  });

  /// Where the server's exchange rates came from: `fixer`, `cache`,
  /// `stale-cache`, or `unavailable` where it has none.
  final String? ratesSource;

  final List<BudgetSubscription> subscriptions;

  /// What the active ones cost a month in [baseCurrency], those without a
  /// rate left out.
  final int monthlyTotal;

  /// The monthly budget for subscriptions; 0 for none.
  final int monthlyBudget;
  final int remainingBudget;
  final String baseCurrency;
  final int activeCount;

  /// An active one has no rate: the sum leaves it out.
  bool get missingRates => subscriptions.any(
    (s) => s.status == BudgetSubscriptionStatus.active && s.monthlyBase == null,
  );

  static BudgetSubscriptions? fromJson(Map<String, dynamic> json) {
    final rows = json['subscriptions'];
    if (rows is! List) return null;
    final summary = json['summary'];
    final sums = summary is Map<String, dynamic> ? summary : const {};
    return BudgetSubscriptions(
      subscriptions: [
        for (final row in rows.whereType<Map<String, dynamic>>())
          ?BudgetSubscription.fromJson(row),
      ],
      monthlyTotal: _cents(sums['monthly_total']) ?? 0,
      monthlyBudget: _cents(sums['monthly_budget']) ?? 0,
      remainingBudget: _cents(sums['remaining_budget']) ?? 0,
      baseCurrency: _text(sums['base_currency']) ?? 'EUR',
      activeCount: _int(sums['active_count']) ?? 0,
      ratesSource: switch (json['rates']) {
        {'source': final String source} => source,
        _ => null,
      },
    );
  }
}

/// A category or a way of paying to choose for a subscription.
class BudgetSubscriptionChoice {
  const BudgetSubscriptionChoice({
    required this.id,
    required this.name,
    this.labelKey,
    this.color,
    this.usage = 0,
  });

  final int id;
  final String name;

  /// The key of the web app's name of one it came with.
  final String? labelKey;

  /// A category's colour as `#RRGGBB`; `null` for a way of paying.
  final String? color;

  /// How many subscriptions carry it.
  final int usage;

  static List<BudgetSubscriptionChoice> _listOf(Object? rows) => [
    if (rows is List)
      for (final row in rows.whereType<Map<String, dynamic>>())
        if (_int(row['id']) case final id?)
          if (_text(row['name']) case final name?)
            BudgetSubscriptionChoice(
              id: id,
              name: name,
              labelKey: _text(row['label_key']),
              color: _text(row['color']),
              usage: _int(row['usage_count']) ?? 0,
            ),
  ];
}

/// The picture of a logo [data] URL as bytes where it is one the app can
/// draw (PNG, JPEG, WebP, GIF, ICO); `null` for none, SVG, an empty one
/// (measured: the server offers it for a page with an empty icon) or
/// anything broken.
Uint8List? budgetSubscriptionLogoBytes(String? data) {
  if (data == null) return null;
  final match = RegExp(
    r'^data:image/(png|jpe?g|webp|gif|x-icon|vnd\.microsoft\.icon);base64,',
    caseSensitive: false,
  ).firstMatch(data);
  if (match == null) return null;
  try {
    final bytes = base64Decode(data.substring(match.end).trim());
    return bytes.isEmpty ? null : bytes;
  } on FormatException {
    return null;
  }
}

/// An account to book a subscription to.
typedef BudgetSubscriptionAccount = ({int id, String name, bool archived});

/// What the subscription form offers to choose, as
/// `GET /budget/subscriptions/meta` lists it.
class BudgetSubscriptionMeta {
  const BudgetSubscriptionMeta({
    this.categories = const [],
    this.paymentMethods = const [],
    this.cycles = const ['daily', 'weekly', 'monthly', 'yearly'],
    this.accounts = const [],
    this.mode = 'shared',
  });

  final List<BudgetSubscriptionChoice> categories;
  final List<BudgetSubscriptionChoice> paymentMethods;
  final List<String> cycles;
  final List<BudgetSubscriptionAccount> accounts;

  /// `personal` or `shared`: only `personal` has a visibility to choose.
  final String mode;

  static BudgetSubscriptionMeta? fromJson(Map<String, dynamic> json) {
    if (json['categories'] is! List) return null;
    final cycles = json['billing_cycles'];
    final accounts = json['accounts'];
    return BudgetSubscriptionMeta(
      categories: BudgetSubscriptionChoice._listOf(json['categories']),
      paymentMethods: BudgetSubscriptionChoice._listOf(json['payment_methods']),
      cycles: cycles is List && cycles.isNotEmpty
          ? [...cycles.whereType<String>()]
          : const ['daily', 'weekly', 'monthly', 'yearly'],
      accounts: [
        if (accounts is List)
          for (final row in accounts.whereType<Map<String, dynamic>>())
            if (_int(row['id']) case final id?)
              if (_text(row['name']) case final name?)
                (
                  id: id,
                  name: name,
                  archived: row['archived'] == true || row['archived'] == 1,
                ),
      ],
      mode: _text(json['budget_mode']) ?? 'shared',
    );
  }
}

/// One line of an evaluation: a category or a way of paying, `null` [id]
/// for those without, and what its subscriptions come to a month.
class BudgetSubscriptionShare {
  const BudgetSubscriptionShare({
    required this.id,
    required this.cents,
    this.name,
    this.labelKey,
  });

  final int? id;
  final String? name;
  final String? labelKey;
  final int cents;
}

/// What the subscriptions shown come to, as the server sums them: the
/// switched-on ones, by what they cost a month in the base currency.
({
  int monthlyTotal,
  List<BudgetSubscriptionShare> byCategory,
  List<BudgetSubscriptionShare> byPaymentMethod,
})
budgetSubscriptionStats(List<BudgetSubscription> subscriptions) {
  final on = subscriptions.where((s) => s.enabled).toList();
  List<BudgetSubscriptionShare> by(
    int? Function(BudgetSubscription) id,
    String? Function(BudgetSubscription) name,
    String? Function(BudgetSubscription) labelKey,
  ) {
    final sums = <int?, BudgetSubscriptionShare>{};
    for (final s in on) {
      final key = id(s);
      final before = sums[key];
      sums[key] = BudgetSubscriptionShare(
        id: key,
        name: before?.name ?? name(s),
        labelKey: before?.labelKey ?? labelKey(s),
        cents: (before?.cents ?? 0) + (s.monthlyBase ?? 0),
      );
    }
    // As the web app draws them: the largest first, none without a sum.
    return sums.values.where((share) => share.cents > 0).toList()
      ..sort((a, b) => b.cents.compareTo(a.cents));
  }

  return (
    monthlyTotal: on.fold(0, (sum, s) => sum + (s.monthlyBase ?? 0)),
    byCategory: by(
      (s) => s.categoryId,
      (s) => s.categoryName,
      (s) => s.categoryLabelKey,
    ),
    byPaymentMethod: by(
      (s) => s.paymentMethodId,
      (s) => s.paymentMethodName,
      (s) => s.paymentMethodLabelKey,
    ),
  );
}

DateTime _addMonths(DateTime date, int count) {
  final first = DateTime(date.year, date.month + count);
  final last = DateTime(first.year, first.month + 1, 0).day;
  return DateTime(first.year, first.month, date.day < last ? date.day : last);
}

DateTime _nextDue(DateTime date, String cycle, int interval) => switch (cycle) {
  'daily' => DateTime(date.year, date.month, date.day + interval),
  'weekly' => DateTime(date.year, date.month, date.day + 7 * interval),
  'yearly' => _addMonths(date, 12 * interval),
  _ => _addMonths(date, interval),
};

/// The last payment a subscription with an end still makes; `null` for
/// one without an end.
DateTime? _lastDue(BudgetSubscription s) {
  if (s.endType == 'on_date' && s.endDate != null) {
    return DateTime.tryParse(s.endDate!);
  }
  if (s.endType == 'after_count') {
    final remaining = (s.occurrenceCount ?? 0) - s.occurrencesDone;
    if (remaining <= 0) return DateTime(0);
    var last = DateTime.parse(s.nextPayment);
    for (var i = 1; i < remaining; i++) {
      last = _nextDue(last, s.cycle, s.interval < 1 ? 1 : s.interval);
    }
    return last;
  }
  return null;
}

/// What one payment of [s] comes to in [base] currency, in cents; 0 where
/// no rate is known.
int _paymentInBase(BudgetSubscription s, String base) {
  final monthly = s.monthlyBase;
  if (monthly == null) return 0;
  if (s.currency == base) return s.cents;
  final native = s.monthlyNative ?? 0;
  if (native == 0) return monthly;
  return (s.cents * monthly / native).round();
}

/// The six months from the one of [today] on and what the switched-on
/// subscriptions are due to cost in each, as the web app's forecast:
/// every payment from the next one on, in its rhythm, until it ends.
List<({DateTime month, int cents})> budgetSubscriptionForecast(
  List<BudgetSubscription> subscriptions,
  DateTime today, {
  required String base,
}) {
  final start = DateTime(today.year, today.month);
  final months = [
    for (var i = 0; i < 6; i++) DateTime(start.year, start.month + i),
  ];
  final sums = List.filled(months.length, 0);
  final end = DateTime(start.year, start.month + months.length);
  for (final s in subscriptions.where((s) => s.enabled)) {
    final first = DateTime.tryParse(s.nextPayment);
    if (first == null) continue;
    final interval = s.interval < 1 ? 1 : s.interval;
    final last = _lastDue(s);
    final amount = _paymentInBase(s, base);
    var due = first;
    while (due.isBefore(start)) {
      due = _nextDue(due, s.cycle, interval);
    }
    while (due.isBefore(end) && (last == null || !due.isAfter(last))) {
      final index = (due.year - start.year) * 12 + due.month - start.month;
      if (index >= 0 && index < sums.length) sums[index] += amount;
      due = _nextDue(due, s.cycle, interval);
    }
  }
  return [
    for (var i = 0; i < months.length; i++) (month: months[i], cents: sums[i]),
  ];
}

/// How the list can be ordered, as in the web app.
enum BudgetSubscriptionSort { due, costDesc, costAsc, name }

/// [subscriptions] in the order [sort]; those without a monthly figure
/// last when ordered by cost.
List<BudgetSubscription> sortBudgetSubscriptions(
  List<BudgetSubscription> subscriptions,
  BudgetSubscriptionSort sort,
) {
  int byName(BudgetSubscription a, BudgetSubscription b) =>
      a.name.toLowerCase().compareTo(b.name.toLowerCase());
  return [...subscriptions]..sort(
    (a, b) => switch (sort) {
      BudgetSubscriptionSort.costDesc => (b.monthlyBase ?? -1).compareTo(
        a.monthlyBase ?? -1,
      ),
      BudgetSubscriptionSort.costAsc => (a.monthlyBase ?? 1 << 62).compareTo(
        b.monthlyBase ?? 1 << 62,
      ),
      BudgetSubscriptionSort.name => byName(a, b),
      BudgetSubscriptionSort.due => switch (a.nextPayment.compareTo(
        b.nextPayment,
      )) {
        0 => byName(a, b),
        final order => order,
      },
    },
  );
}
