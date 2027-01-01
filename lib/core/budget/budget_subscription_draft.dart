/// A subscription as the form holds it while the person types, with the
/// checks of the web app's subscription dialog and the body the server
/// takes.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../money/money.dart';
import 'budget_subscription_dates.dart';
import 'budget_subscriptions.dart';

/// The longest name, as the server takes it.
const budgetSubscriptionNameMax = 200;

/// The longest description and notes.
const budgetSubscriptionTextMax = 5000;

/// The longest "Registriert unter".
const budgetSubscriptionUsernameMax = 200;

/// The colour of a subscription without one of its own, the web app's.
const budgetSubscriptionColorDefault = '#0F766E';

/// The fields of the form, where a refusal is shown.
enum BudgetSubscriptionField {
  name,
  description,
  amount,
  interval,
  nextPayment,
  account,
  reminderDays,
  endDate,
  endCount,
  category,
  paymentMethod,
  username,
  notes,
  logo,
}

/// The field a reason of the server, or of the form's own checks, belongs
/// to; `null` for one that belongs to none.
BudgetSubscriptionField? budgetSubscriptionRefusalField(
  String reason,
) => switch (reason) {
  'subscription_name_invalid' => BudgetSubscriptionField.name,
  'subscription_description_invalid' => BudgetSubscriptionField.description,
  'subscription_amount_invalid' => BudgetSubscriptionField.amount,
  'subscription_interval_invalid' => BudgetSubscriptionField.interval,
  'subscription_next_payment_invalid' => BudgetSubscriptionField.nextPayment,
  'subscriptions_account_not_found' ||
  'subscriptions_no_exchange_rate' => BudgetSubscriptionField.account,
  'subscription_reminder_days_invalid' => BudgetSubscriptionField.reminderDays,
  'subscription_end_date_invalid' ||
  'subscriptions_end_before_next_payment' => BudgetSubscriptionField.endDate,
  'subscription_end_count_invalid' ||
  'subscriptions_occurrence_count_too_low' => BudgetSubscriptionField.endCount,
  'subscriptions_selected_category_not_found' =>
    BudgetSubscriptionField.category,
  'subscriptions_selected_payment_method_not_found' =>
    BudgetSubscriptionField.paymentMethod,
  'subscription_username_invalid' => BudgetSubscriptionField.username,
  'subscriptions_logo_content_mismatch' ||
  'subscription_logo_too_large' ||
  'subscription_logo_type' => BudgetSubscriptionField.logo,
  'subscription_notes_invalid' => BudgetSubscriptionField.notes,
  _ => null,
};

/// A whole number from [min] to [max], `null` for anything else.
int? _whole(String text, int min, int max) {
  final trimmed = text.trim();
  if (!RegExp(r'^\d{1,6}$').hasMatch(trimmed)) return null;
  final value = int.parse(trimmed);
  return value >= min && value <= max ? value : null;
}

/// The largest file the app takes as a logo, in bytes: as the web app.
const budgetSubscriptionLogoMax = 500000;

/// [bytes] of a file as the data URL the server takes as a logo; with the
/// reason why not instead: `subscription_logo_too_large` above
/// [budgetSubscriptionLogoMax], `subscription_logo_type` for anything but
/// PNG, JPEG and WebP, told by its first bytes, not by its name.
({String? data, String? reason}) budgetSubscriptionLogoOf(List<int> bytes) {
  if (bytes.length > budgetSubscriptionLogoMax) {
    return (data: null, reason: 'subscription_logo_too_large');
  }
  bool starts(List<int> head, [int at = 0]) =>
      bytes.length >= at + head.length &&
      [for (var i = 0; i < head.length; i++) bytes[at + i] == head[i]]
          .every((same) => same);
  final type = starts(const [0x89, 0x50, 0x4E, 0x47])
      ? 'png'
      : starts(const [0xFF, 0xD8, 0xFF])
      ? 'jpeg'
      : starts(const [0x52, 0x49, 0x46, 0x46]) &&
            starts(const [0x57, 0x45, 0x42, 0x50], 8)
      ? 'webp'
      : null;
  if (type == null) return (data: null, reason: 'subscription_logo_type');
  return (data: 'data:image/$type;base64,${base64Encode(bytes)}', reason: null);
}

/// What a person typed as an amount, in the smallest unit of a currency
/// with [digits] places: like [parseAmount], but nothing is free too.
int? budgetSubscriptionMinor(String text, int digits) {
  final match = RegExp(r'^(\d{1,13})(?:[.,](\d*))?$').firstMatch(text.trim());
  if (match == null) return null;
  final decimals = match.group(2) ?? '';
  if (decimals.length > digits) return null;
  final minor = int.parse(match.group(1)! + decimals.padRight(digits, '0'));
  return minor <= maxMoneyMinor ? minor : null;
}

/// What a person typed as an amount, as the server takes it; `null` where it
/// is none in [currency].
num? budgetSubscriptionAmountOf(String text, String currency) {
  final digits = currencyDigits(currency);
  final minor = budgetSubscriptionMinor(text, digits);
  if (minor == null || digits == 0) return minor;
  var scale = 1;
  for (var i = 0; i < digits; i++) {
    scale *= 10;
  }
  return minor / scale;
}

/// An amount as the field shows it: a comma, the places of its currency.
String budgetSubscriptionShown(int cents, String currency) {
  final digits = currencyDigits(currency);
  final text = (cents / 100).toStringAsFixed(digits);
  return text.replaceAll('.', ',');
}

/// A subscription as the form holds it: what was typed as text, the rest
/// as chosen. [completed], [occurrencesDone] and [websiteUrl] come with the
/// subscription and are not changed here; [logoData] is changed by its own
/// buttons.
@immutable
class BudgetSubscriptionDraft {
  const BudgetSubscriptionDraft({
    required this.currency,
    required this.nextPayment,
    this.name = '',
    this.description = '',
    this.amount = '',
    this.cycle = 'monthly',
    this.interval = '1',
    this.accountId,
    this.reminder = true,
    this.reminderDays = '3',
    this.endType = 'never',
    this.endDate = '',
    this.endCount = '',
    this.visibility = 'shared',
    this.categoryId,
    this.paymentMethodId,
    this.color = budgetSubscriptionColorDefault,
    this.username = '',
    this.notes = '',
    this.enabled = true,
    this.completed = false,
    this.occurrencesDone = 0,
    this.websiteUrl,
    this.logoData,
    this.autoRenew = false,
    this.bookExpense = true,
  });

  /// The form filled with [s].
  factory BudgetSubscriptionDraft.of(BudgetSubscription s) =>
      BudgetSubscriptionDraft(
        currency: s.currency,
        nextPayment: s.nextPayment,
        name: s.name,
        description: s.description ?? '',
        amount: budgetSubscriptionShown(s.cents, s.currency),
        cycle: s.cycle,
        interval: '${s.interval}',
        accountId: s.accountId,
        reminder: s.reminder,
        reminderDays: '${s.reminderDays}',
        endType: s.endType,
        endDate: s.endDate ?? '',
        endCount: s.occurrenceCount == null ? '' : '${s.occurrenceCount}',
        visibility: s.visibility == 'private' ? 'private' : 'shared',
        categoryId: s.categoryId,
        paymentMethodId: s.paymentMethodId,
        color: s.brandColor ?? budgetSubscriptionColorDefault,
        username: s.accountUsername ?? '',
        notes: s.notes ?? '',
        enabled: s.enabled,
        completed: s.status == BudgetSubscriptionStatus.completed,
        occurrencesDone: s.occurrencesDone,
        websiteUrl: s.websiteUrl,
        logoData: s.logoData,
        autoRenew: s.autoRenew,
        bookExpense: s.bookExpense,
      );

  final String name;
  final String description;
  final String amount;
  final String currency;

  /// `daily`, `weekly`, `monthly` or `yearly`.
  final String cycle;
  final String interval;

  /// `YYYY-MM-DD`.
  final String nextPayment;
  final int? accountId;
  final bool reminder;
  final String reminderDays;

  /// `never`, `on_date` or `after_count`.
  final String endType;

  /// `YYYY-MM-DD`, or `''` while none is chosen.
  final String endDate;
  final String endCount;

  /// `private` or `shared`.
  final String visibility;
  final int? categoryId;
  final int? paymentMethodId;

  /// `#RRGGBB`.
  final String color;
  final String username;
  final String notes;
  final bool enabled;
  final bool completed;
  final int occurrencesDone;
  final String? websiteUrl;
  final String? logoData;

  /// See [BudgetSubscription.autoRenew] and
  /// [BudgetSubscription.bookExpense].
  final bool autoRenew;
  final bool bookExpense;

  /// Something behind "Weitere Angaben" is set, as the web app opens it:
  /// a category, a way of paying, a colour of its own, notes, switched
  /// off where the switch is there ([withEnabled]), or private where there
  /// is a choice.
  bool hasMore({required bool personal, bool withEnabled = true}) =>
      categoryId != null ||
      paymentMethodId != null ||
      color.toUpperCase() != budgetSubscriptionColorDefault ||
      notes.trim().isNotEmpty ||
      (withEnabled && !enabled) ||
      (personal && visibility == 'private');

  BudgetSubscriptionDraft copyWith({
    String? name,
    String? description,
    String? amount,
    String? currency,
    String? cycle,
    String? interval,
    String? nextPayment,
    int? Function()? accountId,
    bool? reminder,
    String? reminderDays,
    String? endType,
    String? endDate,
    String? endCount,
    String? visibility,
    int? Function()? categoryId,
    int? Function()? paymentMethodId,
    String? color,
    String? username,
    String? notes,
    bool? enabled,
    String? Function()? logoData,
    bool? autoRenew,
    bool? bookExpense,
  }) => BudgetSubscriptionDraft(
    name: name ?? this.name,
    description: description ?? this.description,
    amount: amount ?? this.amount,
    currency: currency ?? this.currency,
    cycle: cycle ?? this.cycle,
    interval: interval ?? this.interval,
    nextPayment: nextPayment ?? this.nextPayment,
    accountId: accountId == null ? this.accountId : accountId(),
    reminder: reminder ?? this.reminder,
    reminderDays: reminderDays ?? this.reminderDays,
    endType: endType ?? this.endType,
    endDate: endDate ?? this.endDate,
    endCount: endCount ?? this.endCount,
    visibility: visibility ?? this.visibility,
    categoryId: categoryId == null ? this.categoryId : categoryId(),
    paymentMethodId: paymentMethodId == null
        ? this.paymentMethodId
        : paymentMethodId(),
    color: color ?? this.color,
    username: username ?? this.username,
    notes: notes ?? this.notes,
    enabled: enabled ?? this.enabled,
    completed: completed,
    occurrencesDone: occurrencesDone,
    websiteUrl: websiteUrl,
    logoData: logoData == null ? this.logoData : logoData(),
    autoRenew: autoRenew ?? this.autoRenew,
    bookExpense: bookExpense ?? this.bookExpense,
  );

  /// It is completed and stays so: then the end need not leave room for
  /// another payment, as the server reckons (`stillCompleted`).
  bool get _staysCompleted => completed && !enabled;

  /// The amount in the smallest unit of [currency]; `null` where it is
  /// not one.
  int? get _amountMinor =>
      budgetSubscriptionMinor(amount, currencyDigits(currency));

  /// What keeps it from being saved, in the order the web app checks,
  /// as a reason [budgetSubscriptionRefusalField] knows; `null` for
  /// nothing.
  String? fault() {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > budgetSubscriptionNameMax) {
      return 'subscription_name_invalid';
    }
    if (description.trim().length > budgetSubscriptionTextMax) {
      return 'subscription_description_invalid';
    }
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(nextPayment)) {
      return 'subscription_next_payment_invalid';
    }
    if (_amountMinor == null) return 'subscription_amount_invalid';
    if (_whole(interval, 1, 365) == null) {
      return 'subscription_interval_invalid';
    }
    if (reminder && _whole(reminderDays, 0, 365) == null) {
      return 'subscription_reminder_days_invalid';
    }
    if (endType == 'on_date') {
      if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(endDate)) {
        return 'subscription_end_date_invalid';
      }
      if (!_staysCompleted && endDate.compareTo(nextPayment) < 0) {
        return 'subscriptions_end_before_next_payment';
      }
    } else if (endType == 'after_count') {
      final count = _whole(endCount, 1, 1200);
      if (count == null) return 'subscription_end_count_invalid';
      if (!_staysCompleted && count <= occurrencesDone) {
        return 'subscriptions_occurrence_count_too_low';
      }
    }
    if (username.trim().length > budgetSubscriptionUsernameMax) {
      return 'subscription_username_invalid';
    }
    if (notes.trim().length > budgetSubscriptionTextMax) {
      return 'subscription_notes_invalid';
    }
    return null;
  }

  /// What `POST` and `PUT /budget/subscriptions` take, every field as the
  /// web app sends it; the account only [withAccount], where there are
  /// accounts to choose, the visibility only where it is [personal], how it
  /// renews and is booked only [withRenewal], which a server before 2.104.0
  /// does not know; [missed] is the answer to [missedPayments].
  Map<String, Object?> body({
    required bool withAccount,
    required bool personal,
    bool withRenewal = false,
    String? missed,
  }) {
    String? optional(String text) => text.trim().isEmpty ? null : text.trim();
    return {
      'name': name.trim(),
      'description': optional(description),
      'amount': budgetSubscriptionAmountOf(amount, currency) ?? 0,
      'currency': currency,
      'billing_cycle': cycle,
      'cycle_interval': _whole(interval, 1, 365) ?? 1,
      'next_payment_date': nextPayment,
      'reminder_days': _whole(reminderDays, 0, 365) ?? 3,
      'reminder_enabled': reminder,
      'category_id': categoryId,
      'payment_method_id': paymentMethodId,
      'website_url': websiteUrl,
      'brand_color': color,
      'logo_data': logoData,
      'notes': optional(notes),
      'account_username': optional(username),
      'enabled': enabled,
      'end_type': endType,
      'end_date': endType == 'on_date' ? endDate : null,
      'occurrence_count': endType == 'after_count'
          ? _whole(endCount, 1, 1200)
          : null,
      if (withAccount) 'account_id': accountId,
      if (personal) 'visibility': visibility,
      if (withRenewal) ...{
        'auto_renew': autoRenew,
        'book_expense': bookExpense,
      },
      'missed': ?missed,
    };
  }

  /// Payments before [today] may stand in the budget already, entered by
  /// hand: the server books them only when told to. What to ask before
  /// [stored] is saved like this, `null` for nothing. [count] is what it
  /// would book, 0 where all of it is paid; [next] the first payment from
  /// today on, [over] where that lies after the end.
  ///
  /// Asked when it starts to renew by itself or gets another day, not for one
  /// that already does: the server catches its missed days up.
  ({int count, String next, bool over})? missedPayments(
    BudgetSubscription? stored,
    String today,
  ) {
    if (!autoRenew || !enabled || !bookExpense) return null;
    if (stored != null &&
        stored.autoRenew &&
        stored.bookExpense &&
        !stored.neverStarted &&
        stored.status != BudgetSubscriptionStatus.completed &&
        stored.nextPayment == nextPayment) {
      return null;
    }
    final step = _whole(interval, 1, 365) ?? 1;
    final last = endType == 'on_date' ? endDate : null;
    final found = subscriptionNextNotBefore(
      nextPayment,
      cycle,
      step,
      today,
      lastDay: last,
    );
    if (found.skipped == 0) return null;
    final total = endType == 'after_count' ? _whole(endCount, 1, 1200) : null;
    return (
      count: subscriptionMissedToBook(
        nextPayment,
        cycle,
        step,
        today,
        lastDay: last,
        left: total == null ? null : total - (stored?.occurrencesDone ?? 0),
        paid: stored?.paidDays ?? const [],
        counted: stored?.countedDays ?? const [],
      ),
      next: found.date,
      over: last != null && found.date.compareTo(last) > 0,
    );
  }

  List<Object?> get _props => [
    name,
    description,
    amount,
    currency,
    cycle,
    interval,
    nextPayment,
    accountId,
    reminder,
    reminderDays,
    endType,
    endDate,
    endCount,
    visibility,
    categoryId,
    paymentMethodId,
    color,
    username,
    notes,
    enabled,
    logoData,
    autoRenew,
    bookExpense,
  ];

  @override
  bool operator ==(Object other) =>
      other is BudgetSubscriptionDraft && listEquals(other._props, _props);

  @override
  int get hashCode => Object.hashAll(_props);
}
