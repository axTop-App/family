import 'budget.dart';

/// The rhythms a series of the budget can keep.
const budgetIntervals = ['weekly', 'monthly', 'yearly'];

/// The longest title the server takes.
const budgetTitleMax = 200;

/// What the web app proposes for the side of a transfer that leaves:
/// "Finanzdienstleistungen und Sonstiges › Sparen".
const budgetTransferCategory = 'financial_other';
const budgetTransferSubcategory = 'saving';

/// What a draft lacks before it can go to the server.
enum BudgetDraftFault {
  title,
  amount,
  category,
  count,

  /// A transfer lacks one of its accounts, or has the same on both sides.
  accounts,

  /// The series would end before it begins.
  end,
}

/// An amount as a person types it, in cents: `3,50`, `3.50`, `1.234,56`
/// or `1,234.56`; `null` for what is no amount of money.
int? budgetCentsOf(String text) {
  final mills = budgetMillsOf(text);
  return mills == null ? null : mills ~/ 10;
}

/// The same in thousandths, with at most [digits] places: three for a
/// currency like the Kuwaiti dinar.
int? budgetMillsOf(String text, [int digits = 2]) {
  var value = text.trim().replaceAll(' ', '').replaceAll(' ', '');
  if (value.startsWith('-') || value.startsWith('+')) return null;
  final comma = value.lastIndexOf(',');
  final point = value.lastIndexOf('.');
  if (comma >= 0 && point >= 0) {
    // The later mark parts the cents, the other groups the thousands.
    final decimal = comma > point ? ',' : '.';
    final group = decimal == ',' ? '.' : ',';
    value = value.replaceAll(group, '').replaceAll(decimal, '.');
  } else {
    value = value.replaceAll(',', '.');
  }
  if (!RegExp('^\\d+(\\.\\d{1,$digits})?\$').hasMatch(value)) return null;
  final parts = value.split('.');
  final whole = int.tryParse(parts.first);
  if (whole == null) return null;
  final rest = parts.length == 2 ? int.parse(parts[1].padRight(3, '0')) : 0;
  return whole * 1000 + rest;
}

/// [cents] as a form shows it: without a sign, with a comma.
String budgetCentsText(int cents) => budgetMillsText(cents * 10);

/// [mills] the same way, with a third place only where there is one.
String budgetMillsText(int mills) {
  final value = mills.abs();
  final rest = value % 1000;
  final places = rest.toString().padLeft(3, '0');
  return rest == 0
      ? '${value ~/ 1000}'
      : '${value ~/ 1000},'
            '${rest % 10 == 0 ? places.substring(0, 2) : places}';
}

/// Whether [entry] itself waits for the person to book it: not the first
/// entry of a series, which the server never keeps waiting, and not the
/// payment a subscription will make.
bool _waits(BudgetEntry entry) =>
    entry.pending && !entry.expected && !entry.seriesStart;

/// What the form of an entry holds.
class BudgetDraft {
  const BudgetDraft({
    required this.date,
    this.income = false,
    this.transfer = false,
    this.toAccountId,
    this.amount = '',
    this.title = '',
    this.category = '',
    this.subcategory,
    this.accountId,
    this.responsible = const [],
    this.visibility = 'shared',
    this.repeat = false,
    this.interval = 'monthly',
    this.count = '1',
    this.confirm = false,
    this.pending = false,
    this.smoothed = false,
    this.end,
    this.seriesFrom,
    this.digits = 2,
  });

  /// The form of [entry]. The rhythm is only that of the first entry: an
  /// occurrence carries the defaults of the columns.
  /// A transfer is read from either side: from the account it leaves, to
  /// the one it reaches.
  /// The first entry of a smoothed series shows what a period costs, not
  /// the share of a month the entry holds: the server reads an amount it
  /// is sent as that of the period and would spread the share once more.
  /// A transfer in a series shows the [rhythm] read with it at every
  /// entry. Its category is that of the side that leaves; read from the
  /// other side it stays empty and is not sent.
  /// The amount shows as many places as its currency has, at most [digits].
  factory BudgetDraft.of(
    BudgetEntry entry, {
    BudgetRhythm? rhythm,
    int digits = 2,
  }) {
    final draft = BudgetDraft._of(entry, digits);
    if (!entry.transfer) return draft;
    final arriving = entry.income;
    final shown = arriving
        ? draft.copyWith(category: '', subcategory: () => null)
        : draft;
    if (rhythm == null || !entry.series) return shown;
    return shown.copyWith(
      repeat: true,
      interval: budgetIntervals.contains(rhythm.interval)
          ? rhythm.interval
          : 'monthly',
      count: '${rhythm.count}',
      confirm: rhythm.confirm,
    );
  }

  factory BudgetDraft._of(BudgetEntry entry, int digits) => BudgetDraft(
    digits: digits,
    date: entry.date,
    income: !entry.transfer && entry.income,
    transfer: entry.transfer,
    toAccountId: entry.transfer
        ? (entry.income ? entry.accountId : entry.transferAccountId)
        : null,
    amount: entry.seriesStart && entry.smoothed
        ? _shown(
            entry.fullCents ?? entry.cents,
            entry.fullCents == null ? entry.mills : entry.fullMills,
            digits,
          )
        : _shown(entry.cents, entry.mills, digits),
    title: entry.title,
    category: entry.category,
    subcategory: entry.subcategory,
    accountId: entry.transfer && entry.income
        ? entry.transferAccountId
        : entry.accountId,
    responsible: [for (final person in entry.responsible) person.id],
    visibility: entry.visibility,
    repeat: entry.seriesStart,
    interval: budgetIntervals.contains(entry.interval)
        ? entry.interval!
        : 'monthly',
    count: '${entry.intervalCount}',
    confirm: entry.seriesStart && entry.confirm,
    pending: _waits(entry),
    smoothed: entry.seriesStart && entry.smoothed,
    end: entry.seriesStart ? entry.seriesEnd : null,
    seriesFrom: entry.seriesStart ? entry.seriesFrom : null,
  );

  static String _shown(int cents, int? mills, int digits) =>
      digits > 2 && mills != null
      ? budgetMillsText(mills)
      : budgetCentsText(cents);

  /// `YYYY-MM-DD`.
  final String date;
  final bool income;

  /// A move from [accountId] to [toAccountId] instead of an expense or an
  /// income.
  final bool transfer;
  final int? toAccountId;

  /// As typed, without a sign: [income] gives it.
  final String amount;
  final String title;
  final String category;
  final String? subcategory;
  final int? accountId;
  final List<int> responsible;

  /// `shared`, `shared_amount` or `private`; only sent where each member
  /// keeps an own budget.
  final String visibility;
  final bool repeat;
  final String interval;

  /// Every how many weeks, months or years, as typed.
  final String count;

  /// Occurrences wait until the person books them.
  final bool confirm;

  /// This entry alone waits until the person books it: in the list, in no
  /// sum and in no balance. Only without [repeat]; a series has [confirm].
  final bool pending;

  /// The amount is spread evenly over the months ("virtual budget").
  final bool smoothed;

  /// The last day a series books on, `YYYY-MM-DD`; `null` without an end.
  /// Only with [repeat] and never for a transfer, whose series the server
  /// gives no end.
  final String? end;

  /// The day the series of a first entry begins on, as long as [date] is
  /// what it was: the entry itself may have been moved since.
  final String? seriesFrom;

  /// The day [end] must not lie before.
  String get beginsOn => seriesFrom ?? date;

  /// How many places the amount may have: two, three where the currency has
  /// them.
  final int digits;

  /// In thousandths of the main unit.
  int? get mills => budgetMillsOf(amount, digits);

  /// What "book only after confirmation" shows: the switch is one for the
  /// series and for the entry alone.
  bool get waits => repeat ? confirm : pending;

  int? get intervalCount {
    final value = int.tryParse(count.trim());
    return value != null && value >= 1 && value <= 99 ? value : null;
  }

  BudgetDraft copyWith({
    String? date,
    bool? income,
    bool? transfer,
    int? Function()? toAccountId,
    String? amount,
    String? title,
    String? category,
    String? Function()? subcategory,
    int? Function()? accountId,
    List<int>? responsible,
    String? visibility,
    bool? repeat,
    String? interval,
    String? count,
    bool? confirm,
    bool? pending,
    bool? smoothed,
    String? Function()? end,
    int? digits,
  }) => BudgetDraft(
    digits: digits ?? this.digits,
    date: date ?? this.date,
    income: income ?? this.income,
    transfer: transfer ?? this.transfer,
    toAccountId: toAccountId == null ? this.toAccountId : toAccountId(),
    amount: amount ?? this.amount,
    title: title ?? this.title,
    category: category ?? this.category,
    subcategory: subcategory == null ? this.subcategory : subcategory(),
    accountId: accountId == null ? this.accountId : accountId(),
    responsible: responsible ?? this.responsible,
    visibility: visibility ?? this.visibility,
    repeat: repeat ?? this.repeat,
    interval: interval ?? this.interval,
    count: count ?? this.count,
    confirm: confirm ?? this.confirm,
    pending: pending ?? this.pending,
    smoothed: smoothed ?? this.smoothed,
    end: end == null ? this.end : end(),
    seriesFrom: date == null || date == this.date ? seriesFrom : null,
  );

  /// The first thing that keeps the draft from the server.
  BudgetDraftFault? get fault {
    // Without a title the form fills one in: that of the transfer, or
    // the name of the category.
    if (title.trim().length > budgetTitleMax) return BudgetDraftFault.title;
    final mills = this.mills;
    if (mills == null || mills <= 0) return BudgetDraftFault.amount;
    if (transfer) {
      if (accountId == null ||
          toAccountId == null ||
          accountId == toAccountId) {
        return BudgetDraftFault.accounts;
      }
    } else if (category.isEmpty) {
      return BudgetDraftFault.category;
    }
    if (repeat && intervalCount == null) return BudgetDraftFault.count;
    if (_ends case final end? when end.compareTo(beginsOn) < 0) {
      return BudgetDraftFault.end;
    }
    return null;
  }

  /// The amount with the sign of an expense or income, in the main unit.
  num get _signed => (income ? 1 : -1) * (mills ?? 0) / 1000;

  /// Whether the amount and what it stands for are those of [before]. It is
  /// then not sent: the server keeps it to the last place, and the rate it
  /// was booked with.
  bool _sameAmount(BudgetDraft before) =>
      amount.trim() == before.amount.trim() &&
      income == before.income &&
      transfer == before.transfer &&
      repeat == before.repeat &&
      smoothed == before.smoothed;

  /// The values of the entry itself. [personal] sends who sees it.
  Map<String, Object?> _values({required bool personal}) => {
    'title': title.trim(),
    'amount': _signed,
    'category': category,
    // Empty where the category has none: left out, the server checks the one
    // the entry had against the new category and refuses (measured).
    'subcategory': subcategory ?? '',
    'account_id': accountId,
    'responsible_user_ids': [...responsible]..sort(),
    if (personal) 'visibility': visibility,
  };

  /// The end that goes to the server; `null` for none.
  String? get _ends => repeat && !transfer ? end : null;

  Map<String, Object?> get _rhythm => {
    'is_recurring': true,
    'recurrence_interval': interval,
    'recurrence_interval_count': intervalCount ?? 1,
    'recurrence_confirm': confirm,
    // A transfer moves what was paid: the server refuses to spread it,
    // so the field stays out there.
    if (!transfer) 'recurrence_virtual': smoothed,
  };

  /// Whether the rhythm differs from that of [before].
  bool rhythmDiffers(BudgetDraft before) =>
      repeat != before.repeat ||
      (repeat &&
          (interval != before.interval ||
              intervalCount != before.intervalCount ||
              confirm != before.confirm ||
              smoothed != before.smoothed));

  /// Whether the series ends on another day than in [before].
  bool endDiffers(BudgetDraft before) => repeat && _ends != before._ends;
}

/// What `POST /budget` gets for [draft].
Map<String, Object?> budgetCreateBody(
  BudgetDraft draft, {
  required bool personal,
}) => {
  ...draft._values(personal: personal),
  'date': draft.date,
  if (draft.repeat) ...draft._rhythm else if (draft.pending) 'is_pending': true,
  'end_date': ?draft._ends,
};

/// What `PUT /budget/:id` gets: [after] for this entry alone. An entry of
/// its own may become a series, a first entry may end its series; an
/// occurrence sends no rhythm, it has none of its own. Whether the entry
/// waits goes along only where it differs: a server up to 2.100.0 does not
/// know it for an entry alone, and the payment of a loan never waits.
Map<String, Object?> budgetEntryBody(
  BudgetEntry entry,
  BudgetDraft after, {
  required bool personal,
  BudgetDraft? before,
}) => {
  ...after._values(personal: personal)..removeWhere(
    (key, _) =>
        key == 'amount' && after._sameAmount(before ?? BudgetDraft.of(entry)),
  ),
  'date': after.date,
  if (!entry.occurrence)
    if (after.repeat)
      ...after._rhythm
    else if (entry.seriesStart)
      'is_recurring': false,
  if (!entry.occurrence && after.endDiffers(BudgetDraft.of(entry)))
    'end_date': after._ends,
  ...budgetWaitBody(entry, after),
};

/// `is_pending` of [entry] alone where [after] differs in it, else nothing:
/// what the form sends after "all coming", since the series does not take
/// it.
Map<String, Object?> budgetWaitBody(BudgetEntry entry, BudgetDraft after) => {
  if (!after.repeat && !entry.loan && after.pending != _waits(entry))
    'is_pending': after.pending,
};

/// What `PUT /budget/:id/series` gets for "all coming": only what differs
/// from [before], as the web app sends it. The date belongs to the entry,
/// except at the first entry, where it moves the start of the series. Only
/// the first entry carries the rhythm; from an occurrence it stays out,
/// since the form shows the defaults of the columns there. An account the
/// form shows empty stays out where there was none.
Map<String, Object?> budgetSeriesBody(
  BudgetEntry entry,
  BudgetDraft before,
  BudgetDraft after, {
  required bool personal,
}) {
  final was = before._values(personal: personal);
  final out = <String, Object?>{};
  after._values(personal: personal).forEach((key, value) {
    final old = was[key];
    final same = value is List && old is List
        ? value.length == old.length &&
              [for (var i = 0; i < value.length; i++) value[i] == old[i]]
                  .every((same) => same)
        : value == old;
    if (!same) out[key] = value;
  });
  if (entry.seriesStart) {
    final ends = after.endDiffers(before);
    // The end alone: whatever else came with it, the server would write
    // the values of the series over every coming entry, over one that was
    // corrected by hand too.
    if (ends &&
        out.isEmpty &&
        after.date == before.date &&
        !after.rhythmDiffers(before)) {
      return {'end_date': after._ends};
    }
    if (ends) out['end_date'] = after._ends;
    out.addAll(after._rhythm);
    // Measured: where the spreading is switched on or off without an
    // amount, the server takes the share of a month for the amount of the
    // period (100 a year instead of 1200). So the amount goes along.
    if (after.smoothed != before.smoothed) out['amount'] = after._signed;
    if (after.date != before.date) out['start_date'] = after.date;
  }
  return out;
}

/// The values of the transfer [draft]: [fallbackTitle] where it has none.
/// The category is that of the side that leaves, and goes with its
/// subcategory: the server checks a category that comes alone against the
/// subcategory the transfer had (measured). Without one the server keeps
/// or chooses it. [personal] sends who sees it.
Map<String, Object?> _transferValues(
  BudgetDraft draft,
  String fallbackTitle, {
  required bool personal,
}) {
  final title = draft.title.trim();
  return {
    'title': title.isEmpty ? fallbackTitle : title,
    'amount': (draft.mills ?? 0) / 1000,
    'from_account_id': draft.accountId,
    'to_account_id': draft.toAccountId,
    if (draft.category.isNotEmpty) ...{
      'category': draft.category,
      'subcategory': draft.subcategory ?? '',
    },
    if (personal) 'visibility': draft.visibility,
  };
}

/// What `POST /budget/transfers` gets for [draft], and without [create]
/// `PUT /budget/transfers/:id` for one transfer: both sides at once. A
/// transfer of its own may wait for the person to book it; changing
/// [entry], that goes along where it differs. One in a series follows its
/// series.
Map<String, Object?> budgetTransferBody(
  BudgetDraft draft, {
  required String fallbackTitle,
  required bool personal,
  bool create = true,
  BudgetEntry? entry,
  BudgetDraft? before,
}) => {
  ..._transferValues(draft, fallbackTitle, personal: personal)..removeWhere(
    (key, _) =>
        key == 'amount' &&
        !create &&
        before != null &&
        draft._sameAmount(before),
  ),
  'date': draft.date,
  if (create)
    if (draft.repeat)
      ...draft._rhythm
    else if (draft.pending)
      'is_pending': true,
  if (!create &&
      entry != null &&
      !entry.series &&
      draft.pending != _waits(entry))
    'is_pending': draft.pending,
};

/// What `PUT /budget/transfers/:id/series` gets: only what differs from
/// [before], the category always with its subcategory. A rhythm that
/// differs goes along and holds from today on. The date is the entry's,
/// except at the first entry [entry], where it moves the start of the
/// series.
Map<String, Object?> budgetTransferSeriesBody(
  BudgetEntry entry,
  BudgetDraft before,
  BudgetDraft after, {
  required String fallbackTitle,
  required bool personal,
}) {
  final was = _transferValues(before, fallbackTitle, personal: personal);
  final now = _transferValues(after, fallbackTitle, personal: personal);
  const pair = ['category', 'subcategory'];
  final pairDiffers = pair.any((key) => now[key] != was[key]);
  return {
    for (final MapEntry(:key, :value) in now.entries)
      if (pair.contains(key) ? pairDiffers : value != was[key]) key: value,
    if (after.rhythmDiffers(before)) ...{
      'recurrence_interval': after.interval,
      'recurrence_interval_count': after.intervalCount ?? 1,
      'recurrence_confirm': after.confirm,
    },
    if (entry.seriesStart && after.date != before.date) 'date': after.date,
  };
}
