/// An expense or a recurring expense of a group as its form holds it,
/// checked as the web app checks it, and the body `POST` and `PUT` take.
library;

import 'dart:math' show pow;

import 'package:flutter/foundation.dart';

import '../money/money.dart' show currencyDigits;
import 'budget_subscription_draft.dart' show budgetSubscriptionMinor;
import 'split_expenses.dart';

/// What keeps an expense from going to the server.
enum SplitFault {
  title,
  amount,

  /// Nobody takes part.
  participants,

  /// The values of the split do not add up or cannot be read.
  split,

  /// Who paid has left the group; the form knows who is in it.
  payer,
}

/// How often a recurring expense books, in the order of the web app's list.
const splitFrequencies = ['weekly', 'monthly', 'yearly'];

DateTime _day(String key) => DateTime.parse('${key}T00:00:00Z');

String _key(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

int _lastDay(int year, int month) => DateTime.utc(year, month + 1, 0).day;

/// [day] (`YYYY-MM-DD`) one [frequency] later, as the server moves a
/// series on: months and years clamp to the end of the month and lift
/// back to [anchor], the day the series is meant for, where the month has
/// it (31.01. -> 28.02. -> 31.03.). A week is seven days.
String splitAddInterval(String day, String frequency, [int? anchor]) {
  final from = _day(day);
  if (frequency == 'weekly') {
    return _key(from.add(const Duration(days: 7)));
  }
  final months = frequency == 'yearly' ? 12 : 1;
  final year = from.year + (from.month - 1 + months) ~/ 12;
  final month = (from.month - 1 + months) % 12 + 1;
  final last = _lastDay(year, month);
  var date = from.day < last ? from.day : last;
  if (anchor != null && anchor >= 1 && anchor <= 31) {
    final lifted = anchor < last ? anchor : last;
    if (lifted > date) date = lifted;
  }
  return _key(DateTime.utc(year, month, date));
}

/// The first date of a series from [day] on that is not before [today],
/// counted in whole steps as the server counts, and how many dates it
/// passed. A date on [today] does not count as missed.
({String date, int skipped}) splitNextRunNotBefore(
  String day,
  String frequency,
  String today, [
  int? anchor,
]) {
  final form = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  if (!form.hasMatch(day) || !form.hasMatch(today)) {
    return (date: day, skipped: 0);
  }
  var date = day;
  var skipped = 0;
  while (date.compareTo(today) < 0) {
    final next = splitAddInterval(date, frequency, anchor);
    if (next.compareTo(date) <= 0) break;
    date = next;
    skipped += 1;
  }
  return (date: date, skipped: skipped);
}

/// The ways of splitting, in the order of the web app's list.
const splitMethods = ['equal', 'percentage', 'exact', 'shares'];

/// The largest share of one person the server takes (since v2.101.0).
const splitSharesMax = 1000000;

/// Whether [text] is a share the server takes: a whole number from 1 to
/// [splitSharesMax].
bool splitShareValid(String text) {
  final value = int.tryParse(text.trim());
  return value != null && value > 0 && value <= splitSharesMax;
}

/// "12.50" for 1250 with two places: what the server takes.
String splitDecimal(int minor, int digits) {
  if (digits == 0) return '$minor';
  final text = minor.abs().toString().padLeft(digits + 1, '0');
  final cut = text.length - digits;
  return '${minor < 0 ? '-' : ''}${text.substring(0, cut)}.'
      '${text.substring(cut)}';
}

/// As a field shows it: with a comma.
String splitShown(int minor, int digits) =>
    splitDecimal(minor, digits).replaceAll('.', ',');

/// A percentage typed with at most two places, in hundredths: 3333 for
/// "33,33". `null` for anything else.
int? splitHundredths(String text) {
  final match = RegExp(r'^(\d{1,3})(?:[.,](\d{0,2}))?$')
      .firstMatch(text.trim());
  if (match == null) return null;
  return int.parse(match.group(1)!) * 100 +
      int.parse((match.group(2) ?? '').padRight(2, '0'));
}

int _gcd(int a, int b) => b == 0 ? a.abs() : _gcd(b, a % b);

/// What a budget entry hands to a new shared expense, as the web app's
/// "In geteilte Ausgaben übernehmen" does.
@immutable
class SplitPrefill {
  const SplitPrefill({
    required this.title,
    required this.cents,
    required this.currency,
    required this.date,
    this.mills,
    this.people = const [],
  });

  final String title;

  /// The amount without its sign.
  final int cents;

  /// The same in thousandths, where the currency has three places.
  final int? mills;
  final String currency;

  /// `YYYY-MM-DD`.
  final String date;

  /// Those responsible for the entry; who of them is in the group shares
  /// the expense.
  final List<int> people;
}

/// What an expense paid in one currency came to in the one its shares are
/// counted in, as the server keeps it: [from] as paid, [to] with the
/// decimal text of the server, [snapshot] the rate or `null`.
@immutable
class SplitConversion {
  const SplitConversion({required this.from, required this.to, this.snapshot});

  final SplitMoney from;
  final SplitMoney to;
  final Map<String, dynamic>? snapshot;
}

@immutable
class SplitExpenseDraft {
  const SplitExpenseDraft({
    required this.title,
    required this.amount,
    required this.currency,
    required this.date,
    required this.payer,
    required this.method,
    required this.members,
    required this.participants,
    this.category,
    this.values = const {},
    this.notes = '',
    this.frequency,
    this.receipts = const [],
    this.conversion,
  });

  /// A new expense in [group]: paid by [me], shared by all [members] in
  /// the group's way, dated [today].
  factory SplitExpenseDraft.fresh({
    required SplitGroup group,
    required List<SplitMember> members,
    required int? me,
    required String today,
    bool recurring = false,
  }) {
    final ids = [for (final member in members) member.userId];
    final method = splitMethods.contains(group.defaultMethod)
        ? group.defaultMethod
        : 'equal';
    return SplitExpenseDraft(
      title: '',
      amount: '',
      currency: group.currency,
      date: today,
      payer: ids.contains(me) ? me! : (ids.firstOrNull ?? 0),
      method: method,
      members: ids,
      participants: ids.toSet(),
      frequency: recurring ? 'monthly' : null,
      values: {
        if (method == 'percentage' || method == 'shares')
          method: {
            for (final MapEntry(:key, :value) in group.defaultConfig.entries)
              key: value.replaceAll('.', ','),
          },
      },
    );
  }

  /// A new expense in [group] filled with what [prefill] hands over. Those
  /// responsible who are in the group share it; where none is, the group
  /// shares it as it always does.
  factory SplitExpenseDraft.prefilled({
    required SplitGroup group,
    required List<SplitMember> members,
    required int? me,
    required SplitPrefill prefill,
  }) {
    final fresh = SplitExpenseDraft.fresh(
      group: group,
      members: members,
      me: me,
      today: prefill.date,
    );
    final inGroup = {
      for (final id in prefill.people)
        if (fresh.members.contains(id)) id,
    };
    final digits = currencyDigits(prefill.currency);
    return fresh.copyWith(
      title: prefill.title,
      amount: splitShown(
        // From thousandths to the smallest unit of the currency.
        ((prefill.mills ?? prefill.cents * 10).abs() * pow(10, digits) / 1000)
            .round(),
        digits,
      ),
      currency: prefill.currency,
      participants: inGroup.isEmpty ? null : inGroup,
    );
  }

  /// [expense] as stored. The values of each way of splitting come from
  /// the shares as the web app derives them: the amounts, percentages
  /// with the rest at the last person, the amounts over their greatest
  /// common divisor.
  factory SplitExpenseDraft.of(
    SplitExpense expense,
    List<SplitMember> members,
  ) {
    final digits = currencyDigits(expense.money.currency);
    final converted = expense.converted;
    // The shares of a converted expense stand in its currency, with the
    // places the server keeps for it.
    final shareDigits = converted == null ? digits : converted.minor.digits;
    final shares = [
      for (final share in expense.shares)
        (user: share.userId, minor: share.money.minor.minor),
    ];
    final total = shares.fold<int>(0, (sum, share) => sum + share.minor);
    final percentages = <int, String>{};
    var given = 0;
    for (final (index, share) in shares.indexed) {
      final part = index == shares.length - 1
          ? 10000 - given
          : total == 0
          ? 0
          : (share.minor * 10000 / total).round();
      given += part;
      percentages[share.user] = splitShown(part, 2);
    }
    final divisor = shares.fold<int>(0, (gcd, share) => _gcd(gcd, share.minor));
    final ids = [for (final member in members) member.userId];
    for (final share in shares) {
      if (!ids.contains(share.user)) ids.add(share.user);
    }
    return SplitExpenseDraft(
      title: expense.title,
      amount: splitShown(expense.money.minor.minor, digits),
      currency: expense.money.currency,
      date: expense.date ?? '',
      payer: expense.payerId ?? 0,
      method: splitMethods.contains(expense.method) ? expense.method : 'equal',
      members: ids,
      participants: {for (final share in shares) share.user},
      category: expense.budgetCategory,
      notes: expense.description ?? '',
      receipts: [for (final receipt in expense.receipts) receipt.documentId],
      conversion: converted == null
          ? null
          : SplitConversion(
              from: expense.money,
              to: converted,
              snapshot: expense.snapshot,
            ),
      values: {
        'exact': {
          for (final share in shares)
            share.user: splitShown(share.minor, shareDigits),
        },
        'percentage': percentages,
        'shares': {
          for (final share in shares)
            share.user: '${divisor == 0 ? 1 : share.minor ~/ divisor}',
        },
      },
    );
  }

  /// [series] as stored: the values of its way of splitting as the server
  /// keeps them, the other ways empty.
  factory SplitExpenseDraft.ofRecurring(
    SplitRecurring series,
    List<SplitMember> members,
  ) {
    final ids = [for (final member in members) member.userId];
    for (final user in series.participants) {
      if (!ids.contains(user)) ids.add(user);
    }
    final digits = currencyDigits(series.money.currency);
    return SplitExpenseDraft(
      title: series.title,
      amount: splitShown(series.money.minor.minor, digits),
      currency: series.money.currency,
      date: series.nextRun,
      payer: series.payerId ?? 0,
      method: splitMethods.contains(series.method) ? series.method : 'equal',
      members: ids,
      participants: series.participants.toSet(),
      category: series.budgetCategory,
      notes: series.description ?? '',
      frequency: series.frequency,
      values: {
        series.method: {
          for (final MapEntry(:key, :value) in series.values.entries)
            key: value.replaceAll('.', ','),
        },
      },
    );
  }

  final String title;
  final String amount;
  final String currency;

  /// `YYYY-MM-DD`; for a recurring expense the next date.
  final String date;
  final int payer;
  final String method;

  /// The members of the group in their order, and who of them takes part.
  final List<int> members;
  final Set<int> participants;

  /// The expense category of the budget; `null` for none.
  final String? category;

  /// What was typed for each person, per way of splitting.
  final Map<String, Map<int, String>> values;
  final String notes;

  /// `weekly`, `monthly` or `yearly` for a recurring expense; `null` for
  /// an expense.
  final String? frequency;

  bool get recurring => frequency != null;

  /// The documents chosen as receipts, in their order.
  final List<int> receipts;

  /// The conversion the expense was opened with; `null` where it had none.
  final SplitConversion? conversion;

  int get digits => currencyDigits(currency);

  /// The stored conversion, as long as amount and currency are what they
  /// were: then it goes back to the server as it came. Once one of them
  /// differs it no longer fits, and the expense counts in what was typed,
  /// as in the web app.
  SplitConversion? get kept {
    final held = conversion;
    if (held == null || currency != held.from.currency) return null;
    final typed = budgetSubscriptionMinor(amount, digits);
    if (typed == null) return null;
    final stored = held.from.minor;
    // As numbers: the server may keep more places than the field shows.
    return BigInt.from(typed) * BigInt.from(10).pow(stored.digits) ==
            BigInt.from(stored.minor) * BigInt.from(10).pow(digits)
        ? held
        : null;
  }

  /// The currency the exact shares stand in, and their places: those of a
  /// kept conversion, as the server's text tells, otherwise those typed.
  String get shareCurrency => kept?.to.currency ?? currency;
  int get shareDigits => kept?.to.minor.digits ?? digits;

  /// What the exact shares must add up to, in the smallest unit of
  /// [shareCurrency]; `null` where the amount cannot be read.
  int? get shareBasis =>
      kept?.to.minor.minor ?? budgetSubscriptionMinor(amount, digits);

  /// What was typed for [user] in the way chosen.
  String valueOf(int user) => values[method]?[user] ?? '';

  SplitExpenseDraft copyWith({
    String? title,
    String? amount,
    String? currency,
    String? date,
    int? payer,
    String? method,
    Set<int>? participants,
    String? Function()? category,
    String? notes,
    String? frequency,
    List<int>? receipts,
  }) => SplitExpenseDraft(
    title: title ?? this.title,
    amount: amount ?? this.amount,
    currency: currency ?? this.currency,
    date: date ?? this.date,
    payer: payer ?? this.payer,
    method: method ?? this.method,
    members: members,
    participants: participants ?? this.participants,
    category: category == null ? this.category : category(),
    values: values,
    notes: notes ?? this.notes,
    frequency: frequency ?? this.frequency,
    receipts: receipts ?? this.receipts,
    conversion: conversion,
  );

  /// With [text] typed for [user] in the way chosen.
  SplitExpenseDraft withValue(int user, String text) => SplitExpenseDraft(
    title: title,
    amount: amount,
    currency: currency,
    date: date,
    payer: payer,
    method: method,
    members: members,
    participants: participants,
    category: category,
    notes: notes,
    frequency: frequency,
    receipts: receipts,
    conversion: conversion,
    values: {
      ...values,
      method: {...?values[method], user: text},
    },
  );

  List<int> get _taking => [
    for (final user in members)
      if (participants.contains(user)) user,
  ];

  /// What the values of those taking part add up to: hundredths of a
  /// percent or the smallest unit; `null` where one cannot be read or the
  /// way has no sum.
  int? get total {
    if (method != 'percentage' && method != 'exact') return null;
    var sum = 0;
    for (final user in _taking) {
      final value = method == 'percentage'
          ? splitHundredths(valueOf(user))
          : budgetSubscriptionMinor(valueOf(user), shareDigits);
      if (value == null) return null;
      sum += value;
    }
    return sum;
  }

  /// The first thing that keeps the expense from the server, in the order
  /// of the form; `null` when it may go.
  SplitFault? get fault {
    final minor = budgetSubscriptionMinor(amount, digits);
    if (minor == null || minor == 0) return SplitFault.amount;
    final name = title.trim();
    if (name.isEmpty || name.length > 200) return SplitFault.title;
    final taking = _taking;
    if (taking.isEmpty) return SplitFault.participants;
    switch (method) {
      case 'exact':
        for (final user in taking) {
          final value = budgetSubscriptionMinor(valueOf(user), shareDigits);
          if (value == null || value == 0) return SplitFault.split;
        }
        // Against what the server counts: the converted amount where the
        // conversion stays.
        if (total != shareBasis) return SplitFault.split;
      case 'percentage':
        if (total != 10000) return SplitFault.split;
      case 'shares':
        for (final user in taking) {
          if (!splitShareValid(valueOf(user))) return SplitFault.split;
        }
    }
    return null;
  }

  /// What the server takes; only when [fault] is `null`. [replace] adds
  /// what `PUT` needs besides: the conversion as it came where it is
  /// [kept], otherwise the amount in its own currency and no rate (the
  /// app converts nothing).
  Map<String, Object?> body({bool replace = false}) {
    final minor = budgetSubscriptionMinor(amount, digits)!;
    final text = splitDecimal(minor, digits);
    final taking = _taking;
    final note = notes.trim();
    final kept = replace ? this.kept : null;
    final shareDigits = kept?.to.minor.digits ?? digits;
    return {
      'title': title.trim(),
      'amount': text,
      'currency': currency,
      'expense_date': date,
      'payer_id': payer,
      'split_method': method,
      'budget_category': category,
      'description': note.isEmpty ? null : note,
      'participants': taking,
      'splits': [
        for (final user in taking)
          switch (method) {
            'exact' => {
              'user_id': user,
              'amount': splitDecimal(
                budgetSubscriptionMinor(valueOf(user), shareDigits)!,
                shareDigits,
              ),
            },
            'percentage' => {
              'user_id': user,
              'percentage': splitDecimal(splitHundredths(valueOf(user))!, 2),
            },
            'shares' => {
              'user_id': user,
              'shares': int.parse(valueOf(user).trim()),
            },
            _ => null,
          },
      ].nonNulls.toList(),
      if (replace && kept != null) ...{
        // The decimal text of the server, never counted anew.
        'converted_amount': kept.to.amount,
        'converted_currency': kept.to.currency,
        'exchange_snapshot': kept.snapshot,
      } else if (replace) ...{
        'converted_amount': text,
        'converted_currency': currency,
        'exchange_snapshot': null,
      },
    };
  }

  /// What the server takes for the expense, with the documents [uploaded]
  /// as receipts besides those chosen; only when [fault] is `null`. A new
  /// expense names its receipts when it has any; a change ([shown] the
  /// expense as it was opened) only when they differ, so receipts the
  /// person cannot see stay where they are.
  Map<String, Object?> expenseBody({
    SplitExpenseDraft? shown,
    List<int> uploaded = const [],
  }) {
    final held = [...receipts, ...uploaded];
    final changed = shown == null
        ? held.isNotEmpty
        : !listEquals(held, shown.receipts);
    return {
      ...body(replace: shown != null),
      if (changed) 'attachment_document_ids': held,
    };
  }

  /// How a new entry of the budget is split in [group]: the rest of the
  /// expense the server takes from the entry (since v2.104.0). Only when
  /// [fault] is `null`.
  Map<String, Object?> entrySplit(int group) => {
    'group_id': group,
    for (final MapEntry(:key, :value) in body().entries)
      if (const {
        'payer_id',
        'split_method',
        'participants',
        'splits',
      }.contains(key))
        key: value,
  };

  /// What the server takes for a new recurring expense; only when [fault]
  /// is `null`.
  Map<String, Object?> recurringBody() => {
    for (final MapEntry(:key, :value) in body().entries)
      if (key != 'expense_date') key: value,
    'frequency': frequency,
    'next_run_date': date,
  };

  /// What changed against [shown], as the web app sends it: the amount
  /// with its currency, the split with who takes part; empty when nothing
  /// did. Only when [fault] is `null`.
  Map<String, Object?> changesFrom(SplitExpenseDraft shown) {
    final now = recurringBody();
    List<Object?> split(SplitExpenseDraft draft) => [
      draft.method,
      for (final user in draft._taking) ...[
        user,
        if (draft.method != 'equal') draft.valueOf(user).trim(),
      ],
    ];
    return {
      if (title.trim() != shown.title.trim()) 'title': now['title'],
      if (payer != shown.payer) 'payer_id': payer,
      if (frequency != shown.frequency) 'frequency': frequency,
      if (date != shown.date) 'next_run_date': date,
      if (category != shown.category) 'budget_category': category,
      if (notes.trim() != shown.notes.trim()) 'description': now['description'],
      if (budgetSubscriptionMinor(amount, digits) !=
              budgetSubscriptionMinor(shown.amount, shown.digits) ||
          currency != shown.currency) ...{
        'amount': now['amount'],
        'currency': currency,
      },
      if (!listEquals(split(this), split(shown))) ...{
        'split_method': method,
        'participants': now['participants'],
        'splits': now['splits'],
      },
    };
  }

  List<Object?> get _props => [
    title,
    amount,
    currency,
    date,
    payer,
    method,
    category,
    notes,
    frequency,
    receipts.join(','),
    ...[for (final user in members) participants.contains(user)],
    for (final way in splitMethods)
      for (final user in members) values[way]?[user] ?? '',
  ];

  @override
  bool operator ==(Object other) =>
      other is SplitExpenseDraft && listEquals(other._props, _props);

  @override
  int get hashCode => Object.hashAll(_props);
}
