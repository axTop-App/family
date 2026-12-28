import 'package:intl/intl.dart';

import '../look/clock.dart' show numberLocale;

// Pocket money as the device keeps it: the rows of the server in the area
// `money`, read leniently into what the page shows. The server keeps the
// books; nothing here adds money up.

/// The name of the rows on the device. The right is the one of the rewards.
const moneyArea = 'money';

/// The id of the row that holds the account.
const moneyAccountRowId = 'account';

/// As many of the latest entries as one answer of the server holds.
const moneyEntryLimit = 500;

/// The longest note the server keeps with a request.
const maxMoneyNoteLength = 500;

/// The largest amount the server takes, in the smallest unit.
const maxMoneyMinor = 1000000000000;

/// The id of a row of the area: the account, a request, an entry.
String? moneyRowId(Map<String, dynamic> row) {
  final id = row['id'];
  if (id is! int) return null;
  if (row.containsKey('balance_minor')) return moneyAccountRowId;
  if (row.containsKey('delta')) return 'e$id';
  if (row.containsKey('cost')) return 'r$id';
  return null;
}

/// An account as the device keeps it: without the picture.
Map<String, dynamic> moneyAccountRow(Map<String, dynamic> account) => {
  for (final entry in account.entries)
    if (entry.key != 'avatar_data') entry.key: entry.value,
};

/// A request or an entry as the device keeps it: without the pictures.
Map<String, dynamic> moneyRow(Map<String, dynamic> row) => {
  for (final entry in row.entries)
    if (entry.key != 'user_avatar') entry.key: entry.value,
};

class MoneyPlan {
  const MoneyPlan({
    required this.amount,
    required this.monthly,
    required this.nextDay,
    required this.paused,
    this.anchorDay,
  });

  /// In the smallest unit of the account's currency.
  final int amount;

  /// Every month; otherwise every week.
  final bool monthly;

  /// The day of the next credit, `2026-11-30`.
  final String? nextDay;
  final bool paused;

  /// The weekday (1 Monday to 7 Sunday) or the day of the month it credits
  /// on.
  final int? anchorDay;
}

class MoneyAccount {
  const MoneyAccount({
    required this.userId,
    required this.balance,
    required this.currency,
    required this.digits,
    this.plan,
  });

  final int userId;

  /// In the smallest unit of [currency].
  final int balance;
  final String currency;

  /// How many decimal places the currency has.
  final int digits;
  final MoneyPlan? plan;

  static MoneyAccount? of(Map<String, dynamic> row) {
    final id = row['id'];
    final balance = row['balance_minor'];
    final currency = row['currency'];
    final digits = row['minor_unit'];
    if (id is! int || balance is! int || currency is! String) return null;
    final plan = row['plan'];
    return MoneyAccount(
      userId: id,
      balance: balance,
      currency: currency,
      digits: digits is int && digits >= 0 && digits <= 4 ? digits : 2,
      plan: plan is Map<String, dynamic> && plan['amount_minor'] is int
          ? MoneyPlan(
              amount: plan['amount_minor'] as int,
              monthly: plan['frequency'] == 'monthly',
              nextDay: _text(plan['next_run_date']),
              paused: plan['paused'] == true || plan['paused'] == 1,
              anchorDay: plan['anchor_day'] is int
                  ? plan['anchor_day'] as int
                  : null,
            )
          : null,
    );
  }
}

enum MoneyRequestKind { withdrawal, deposit }

enum MoneyRequestState { open, accepted, rejected, withdrawn }

class MoneyRequest {
  const MoneyRequest({
    required this.id,
    required this.kind,
    required this.amount,
    required this.state,
    required this.createdAt,
    this.note,
    this.decidedAt,
    this.decidedBy,
  });

  final int id;
  final MoneyRequestKind kind;

  /// In the smallest unit, always above zero.
  final int amount;
  final MoneyRequestState state;
  final String? note;
  final String createdAt;
  final String? decidedAt;
  final String? decidedBy;

  static MoneyRequest? of(Map<String, dynamic> row) {
    final id = row['id'];
    final cost = row['cost'];
    final created = row['created_at'];
    if (id is! int || cost is! int || created is! String) return null;
    final kind = switch (row['kind']) {
      'withdrawal' => MoneyRequestKind.withdrawal,
      'deposit' => MoneyRequestKind.deposit,
      _ => null,
    };
    final state = switch (row['status']) {
      'pending' => MoneyRequestState.open,
      'fulfilled' => MoneyRequestState.accepted,
      'rejected' => MoneyRequestState.rejected,
      'cancelled' => MoneyRequestState.withdrawn,
      _ => null,
    };
    if (kind == null || state == null) return null;
    return MoneyRequest(
      id: id,
      kind: kind,
      amount: cost,
      state: state,
      createdAt: created,
      note: _text(row['note']),
      decidedAt: _text(row['decided_at']),
      decidedBy: _text(row['decided_by_name']),
    );
  }
}

/// What an entry was, as far as the app can tell.
enum MoneyEntryKind {
  /// The credit of the plan.
  allowance,

  /// Money an admin booked onto the account.
  credit,

  /// A correction by an admin.
  adjustment,

  /// A withdrawal that was agreed to.
  withdrawal,

  /// A deposit that was agreed to.
  deposit,

  /// A kind of entry the app does not know.
  other,
}

class MoneyEntry {
  const MoneyEntry({
    required this.id,
    required this.delta,
    required this.kind,
    required this.createdAt,
    this.reason,
    this.actor,
  });

  final int id;

  /// In the smallest unit, with its sign.
  final int delta;
  final MoneyEntryKind kind;

  /// What the server names as the reason; `null` where it names none, and
  /// the kind then stands for it.
  final String? reason;
  final String? actor;
  final String createdAt;

  static MoneyEntry? of(Map<String, dynamic> row) {
    final id = row['id'];
    final delta = row['delta'];
    final created = row['created_at'];
    if (id is! int || delta is! int || created is! String) return null;
    final kind = switch ((row['request_kind'], row['type'])) {
      ('withdrawal', _) => MoneyEntryKind.withdrawal,
      ('deposit', _) => MoneyEntryKind.deposit,
      (_, 'bonus') when _text(row['allowance_date']) != null =>
        MoneyEntryKind.allowance,
      (_, 'bonus') => MoneyEntryKind.credit,
      (_, 'adjust') => MoneyEntryKind.adjustment,
      (_, 'redeem') => MoneyEntryKind.withdrawal,
      _ => MoneyEntryKind.other,
    };
    return MoneyEntry(
      id: id,
      delta: delta,
      kind: kind,
      createdAt: created,
      reason: _text(row['reason']),
      actor: _text(row['actor_name']),
    );
  }
}

/// Everything the page shows, from the rows of the area.
class MoneyBook {
  const MoneyBook({
    this.account,
    this.open = const [],
    this.decided = const [],
    this.entries = const [],
  });

  factory MoneyBook.of(List<Map<String, dynamic>> rows) {
    MoneyAccount? account;
    final open = <MoneyRequest>[];
    final decided = <MoneyRequest>[];
    final entries = <MoneyEntry>[];
    for (final row in rows) {
      switch (moneyRowId(row)) {
        case moneyAccountRowId:
          account ??= MoneyAccount.of(row);
        case final String id when id.startsWith('r'):
          final request = MoneyRequest.of(row);
          if (request == null) break;
          (request.state == MoneyRequestState.open ? open : decided).add(
            request,
          );
        case final String id when id.startsWith('e'):
          final entry = MoneyEntry.of(row);
          if (entry != null) entries.add(entry);
      }
    }
    // The server lists the newest first; a row the device put in itself
    // stands where it belongs only after this.
    int newestFirst(String a, int aId, String b, int bId) {
      final byTime = b.compareTo(a);
      return byTime != 0 ? byTime : bId.compareTo(aId);
    }

    open.sort((a, b) => newestFirst(a.createdAt, a.id, b.createdAt, b.id));
    decided.sort(
      (a, b) => newestFirst(
        a.decidedAt ?? a.createdAt,
        a.id,
        b.decidedAt ?? b.createdAt,
        b.id,
      ),
    );
    entries.sort((a, b) => newestFirst(a.createdAt, a.id, b.createdAt, b.id));
    return MoneyBook(
      account: account,
      open: open,
      decided: decided,
      entries: entries,
    );
  }

  /// `null` where the server keeps no account for the signed-in person.
  final MoneyAccount? account;
  final List<MoneyRequest> open;
  final List<MoneyRequest> decided;
  final List<MoneyEntry> entries;

  /// Whether the device holds as many entries as it reads at most, so that
  /// older ones may exist.
  bool get entriesFull => entries.length >= moneyEntryLimit;
}

String? _text(Object? value) {
  if (value is! String) return null;
  return value.trim().isEmpty ? null : value;
}

// ------------------------------------------------------------------ amounts

/// "5,00 €" for 500 with two places in EUR on a German device.
String formatMoney(int minor, int digits, String currency, String locale) {
  // Written as the household's region writes numbers, whatever [locale].
  final numbers = numberLocale(locale);
  final format = NumberFormat.currency(
    locale: numbers,
    name: currency,
    symbol: NumberFormat.simpleCurrency(
      locale: numbers,
      name: currency,
    ).currencySymbol,
    decimalDigits: digits,
  );
  final text = format.format(minor.abs() / _scale(digits));
  return minor < 0 ? '−$text' : text;
}

/// An entry with its sign: "+5,00 €", "−4,00 €".
String formatMoneyDelta(int minor, int digits, String currency, String locale) {
  final text = formatMoney(minor.abs(), digits, currency, locale);
  return minor > 0
      ? '+$text'
      : minor < 0
      ? '−$text'
      : text;
}

/// What a person typed as an amount, in the smallest unit: digits with a
/// comma or a point before at most [digits] decimal places, above zero and
/// not more than the server takes. `null` for anything else.
int? parseAmount(String text, int digits) {
  final match = RegExp(r'^(\d{1,13})(?:[.,](\d*))?$').firstMatch(text.trim());
  if (match == null) return null;
  final decimals = match.group(2) ?? '';
  if (decimals.length > digits) return null;
  final minor = int.parse(match.group(1)! + decimals.padRight(digits, '0'));
  return minor > 0 && minor <= maxMoneyMinor ? minor : null;
}

/// The decimal places of [currency], as the web app takes them from the
/// browser: two for EUR, none for JPY.
int currencyDigits(String currency) {
  try {
    return NumberFormat.simpleCurrency(name: currency).decimalDigits ?? 2;
  } on Object {
    return 2;
  }
}

/// The highest price of a shopping item the server takes, in the smallest
/// unit.
const maxPriceMinor = 100000000;

/// What a person typed as a price, in the smallest unit: like
/// [parseAmount], but nothing is free too. `null` for anything else.
int? parsePrice(String text, int digits) {
  final match = RegExp(r'^(\d{1,9})(?:[.,](\d*))?$').firstMatch(text.trim());
  if (match == null) return null;
  final decimals = match.group(2) ?? '';
  if (decimals.length > digits) return null;
  final minor = int.parse(match.group(1)! + decimals.padRight(digits, '0'));
  return minor <= maxPriceMinor ? minor : null;
}

/// "2.50" for 250 with two places: the way the server wants an amount.
String amountText(int minor, int digits) {
  if (digits == 0) return '$minor';
  final whole = minor ~/ _scale(digits);
  final rest = '${minor % _scale(digits)}'.padLeft(digits, '0');
  return '$whole.$rest';
}

int _scale(int digits) {
  var scale = 1;
  for (var i = 0; i < digits; i++) {
    scale *= 10;
  }
  return scale;
}
