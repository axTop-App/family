import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/areas/area_providers.dart';
import '../../core/areas/area_store.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/budget/budget.dart';
import '../../core/budget/budget_writer.dart';
import '../../core/documents/documents.dart' show documentsArea;
import '../../core/money/money.dart' show currencyDigits;
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/time/clock.dart';
import '../../core/time/household_time.dart';
import '../../l10n/app_localizations.dart';
import '../../core/look/clock.dart' show numberLocale;

/// What the device holds of the budget.
final budgetHeldProvider = Provider<BudgetHeld>(
  (ref) => budgetHeldOf(ref.watch(areaRowsProvider(budgetArea)).value ?? []),
);

/// The household's `budget_mode`; `null` until a sync has read it.
final budgetModeProvider = StreamProvider<String?>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(budgetModeKey)))
      .watchSingleOrNull()
      .map((row) => row?.value)
      .distinct();
});

/// The view the person chose where each member keeps an own budget.
final budgetChosenScopeProvider = StreamProvider<BudgetScope>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(budgetScopeKey)))
      .watchSingleOrNull()
      .map((row) => BudgetScope.named(row?.value))
      .distinct();
});

/// Whether the month's card shows the expenses alone; kept on the device.
final budgetExpensesOnlyProvider = StreamProvider<bool>(
  (ref) => _metaSwitch(ref, budgetExpensesOnlyKey),
);

/// Whether the month's list stands in groups of those responsible; kept on
/// the device.
final budgetGroupResponsibleProvider = StreamProvider<bool>(
  (ref) => _metaSwitch(ref, budgetGroupResponsibleKey),
);

/// When the device last read the budget; `null` before the first time.
final budgetReadAtProvider = StreamProvider<DateTime?>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)
        ..where((m) => m.key.equals(AreaStore.readAtKey(budgetArea))))
      .watchSingleOrNull()
      .map((row) => DateTime.tryParse(row?.value ?? ''))
      .distinct();
});

/// Whether the month's list stands by amount; kept on the device.
final budgetSortAmountProvider = StreamProvider<bool>(
  (ref) => _metaSwitch(ref, budgetSortAmountKey),
);

/// How the loans are ordered; kept on the device.
final budgetLoanSortProvider = StreamProvider<LoanSort>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(budgetLoanSortKey)))
      .watchSingleOrNull()
      .map((row) => loanSortOf(row?.value))
      .distinct();
});

/// Keeps the order of the loans.
Future<void> setBudgetLoanSort(WidgetRef ref, LoanSort sort) =>
    ref.read(databaseProvider).writeMeta(budgetLoanSortKey, sort.name);

Stream<bool> _metaSwitch(Ref ref, String key) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(key)))
      .watchSingleOrNull()
      .map((row) => row?.value == '1')
      .distinct();
}

/// Turns one of the budget page's kept switches, [budgetExpensesOnlyKey]
/// or [budgetGroupResponsibleKey].
Future<void> setBudgetSwitch(WidgetRef ref, String key, {required bool on}) =>
    ref.read(databaseProvider).writeMeta(key, on ? '1' : '0');

/// The view the server is asked for; `null` where the household shares
/// its budget.
final budgetScopeProvider = Provider<BudgetScope?>(
  (ref) => budgetScopeFor(
    ref.watch(budgetModeProvider).value,
    ref.watch(budgetChosenScopeProvider).value ?? BudgetScope.mine,
  ),
);

/// The month the budget page shows, `YYYY-MM`; `null` for the one the
/// device holds. Forgotten when the page closes.
final budgetShownMonthProvider =
    NotifierProvider.autoDispose<BudgetShownMonth, String?>(
      BudgetShownMonth.new,
    );

class BudgetShownMonth extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? month) => state = month;
}

/// Reads the areas anew, as pulling down does.
final budgetRefreshProvider = Provider<Future<void> Function()>(
  (ref) =>
      () => ref.read(syncProvider.notifier).syncNow(),
);

/// Keeps [scope] as the person's view and reads the running month in it.
Future<void> chooseBudgetScope(WidgetRef ref, BudgetScope scope) async {
  await ref.read(databaseProvider).writeMeta(budgetScopeKey, scope.name);
  try {
    await ref.read(budgetRefreshProvider)();
  } on Exception {
    // Without an answer the page reads the view itself and says why not.
  }
}

/// Reads what the device does not hold; `null` while nobody is signed in.
final budgetReaderProvider = Provider<BudgetReader?>((ref) {
  final api = ref.watch(apiClientProvider);
  return api == null ? null : BudgetReader(api);
});

BudgetReader _reader(Ref ref) {
  final reader = ref.watch(budgetReaderProvider);
  if (reader == null) throw BudgetFailure.signedOut;
  return reader;
}

/// Now, as the household's clock shows it: what is due, paid or begun today
/// goes by its day, not by that of a device somewhere else.
final budgetTodayProvider = Provider<DateTime>((ref) {
  final now = householdToday(
    ref.watch(householdZoneProvider).value,
    ref.watch(clockProvider),
  );
  return DateTime(now.year, now.month, now.day, now.hour, now.minute);
});

/// A month the device does not hold, read while its page is open.
final budgetMonthProvider = FutureProvider.autoDispose
    .family<BudgetMonth, (String, BudgetScope?)>(
      (ref, key) => _reader(ref).month(key.$1, key.$2),
    );

/// A month of one account, read while its statement is open.
final budgetAccountMonthProvider = FutureProvider.autoDispose
    .family<BudgetMonth, (String, BudgetScope?, int)>(
      (ref, key) => _reader(ref).month(key.$1, key.$2, account: key.$3),
    );

/// What a search found.
final budgetSearchProvider = FutureProvider.autoDispose
    .family<BudgetFound, (String, BudgetScope?)>(
      (ref, key) => _reader(ref).search(key.$1, key.$2),
    );

/// The evaluation of a stretch of time.
final budgetStatsProvider = FutureProvider.autoDispose
    .family<BudgetStats, (BudgetRange, DateTime, BudgetScope?)>(
      (ref, key) => _reader(ref).stats(key.$1, key.$2, key.$3),
    );

/// The plan of a month in a view, read while the plan is open.
final budgetPlanProvider = FutureProvider.autoDispose
    .family<BudgetPlan, (String, BudgetScope?)>(
      (ref, key) => _reader(ref).plan(key.$1, key.$2),
    );

/// The loans, read while their page is open.
final budgetLoansProvider = FutureProvider.autoDispose<BudgetLoans>(
  (ref) => _reader(ref).loans(),
);

/// The subscriptions, read while their page is open.
final budgetSubscriptionsProvider =
    FutureProvider.autoDispose<BudgetSubscriptions>(
      (ref) => _reader(ref).subscriptions(),
    );

/// What the subscription form offers to choose, read while it is open.
final budgetSubscriptionMetaProvider =
    FutureProvider.autoDispose<BudgetSubscriptionMeta>(
      (ref) => _reader(ref).subscriptionMeta(),
    );

/// Changes entries; `null` while nobody is signed in. After a change the
/// months, searches and evaluations read while open are read again too.
final budgetWriterProvider = Provider<BudgetWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return BudgetWriter(
    api: api,
    refresh: () {
      ref
        ..invalidate(budgetMonthProvider)
        ..invalidate(budgetAccountMonthProvider)
        ..invalidate(budgetSearchProvider)
        ..invalidate(budgetStatsProvider)
        ..invalidate(budgetPlanProvider)
        ..invalidate(budgetLoansProvider)
        ..invalidate(budgetSubscriptionsProvider);
      return ref.read(budgetRefreshProvider)();
    },
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// Whether the account may write in the budget.
final budgetMayWriteProvider = Provider<bool>(
  (ref) => ref.watch(authProvider).value?.canWrite(budgetArea) ?? false,
);

/// Whether the account may read the documents: receipts are documents.
final budgetReadsDocumentsProvider = Provider<bool>((ref) {
  final session = ref.watch(authProvider).value;
  return session != null &&
      session.canRead(documentsArea) &&
      !session.switchedOff(documentsArea);
});

/// Whether the account may file a new document as a receipt.
final budgetFilesDocumentsProvider = Provider<bool>(
  (ref) =>
      ref.watch(budgetReadsDocumentsProvider) &&
      (ref.watch(authProvider).value?.canWrite(documentsArea) ?? false),
);

/// What the app may do with an entry.
enum BudgetEditing {
  /// Nothing: no right, somebody else's, or the payment of a subscription.
  none,
  change,
}

/// What the account may do with [entry]. Where each member keeps an own
/// budget, only with its own entries.
BudgetEditing budgetEditingOf(
  BudgetEntry entry, {
  required bool mayWrite,
  required bool personal,
  required int? me,
}) {
  if (!mayWrite || entry.id == null || entry.expected) {
    return BudgetEditing.none;
  }
  if (entry.detailsHidden || (personal && entry.ownerId != me)) {
    return BudgetEditing.none;
  }
  return BudgetEditing.change;
}

/// The number of the account signed in.
final budgetMeProvider = Provider<int?>(
  (ref) => ref.watch(authProvider).value?.account.user.id,
);

/// [budgetEditingOf] for the account signed in, watched by [ref].
BudgetEditing budgetEditing(WidgetRef ref, BudgetEntry entry) =>
    budgetEditingOf(
      entry,
      mayWrite: ref.watch(budgetMayWriteProvider),
      personal: ref.watch(budgetModeProvider).value == 'personal',
      me: ref.watch(budgetMeProvider),
    );

/// What the app says when a tap without inputs (book, delete) did not go
/// through: offline, nothing stays to be kept.
String budgetActionFailureText(
  AppLocalizations l,
  BudgetWriteFailure failure,
) => failure == BudgetWriteFailure.offline
    ? l.budgetActionOffline
    : budgetWriteFailureText(l, failure);

/// What the app says when a change did not go through.
String budgetWriteFailureText(AppLocalizations l, BudgetWriteFailure failure) =>
    switch (failure) {
      BudgetWriteFailure.offline => l.budgetWriteOffline,
      BudgetWriteFailure.unanswered => l.noteFailUnanswered,
      BudgetWriteFailure.temporary => l.noteFailTemporary,
      BudgetWriteFailure.signedOut => l.noteFailSignedOut,
      BudgetWriteFailure.readOnly => l.budgetWriteReadOnly,
      BudgetWriteFailure.noAccess => l.budgetFailNoAccess,
      BudgetWriteFailure.notOwner => l.budgetWriteNotOwner,
      BudgetWriteFailure.gone => l.budgetWriteGone,
      BudgetWriteFailure.booked => l.budgetWriteBooked,
      BudgetWriteFailure.title => l.budgetFaultTitle,
      BudgetWriteFailure.amount => l.budgetFaultAmount,
      BudgetWriteFailure.exceedsLoan => l.budgetAmountExceedsLoan,
      BudgetWriteFailure.date => l.budgetWriteDate,
      BudgetWriteFailure.startTooEarly => l.budgetWriteStartTooEarly,
      BudgetWriteFailure.category => l.budgetWriteCategory,
      BudgetWriteFailure.subcategory => l.budgetWriteCategory,
      BudgetWriteFailure.account => l.budgetWriteAccount,
      BudgetWriteFailure.count => l.budgetFaultCount,
      BudgetWriteFailure.name => l.budgetAccountFaultName,
      BudgetWriteFailure.creditLimit => l.budgetAccountFaultLimit,
      BudgetWriteFailure.noDocuments => l.budgetReceiptNoDocuments,
      BudgetWriteFailure.noContacts => l.splitMemberNoContacts,
      BudgetWriteFailure.transferArchived => l.budgetTransferArchived,
      BudgetWriteFailure.transferCurrency => l.budgetTransferCurrency,
      BudgetWriteFailure.hasTransfers => l.budgetAccountHasTransfers,
      BudgetWriteFailure.categoryName => l.contactCategoryNameMissing,
      BudgetWriteFailure.nameTaken => l.categoryManagerExists,
      // The page says how many; see [budgetCategoryFailureText].
      BudgetWriteFailure.inUse => l.categoryManagerInUse(0),
      BudgetWriteFailure.last => l.categoryManagerLast,
      BudgetWriteFailure.settled => l.budgetLoanAlreadyPaid,
      BudgetWriteFailure.rate => l.budgetLoanPaymentRateUnavailable,
      BudgetWriteFailure.archived => l.splitArchivedWrite,
      BudgetWriteFailure.history => l.splitGroupHasHistory,
      BudgetWriteFailure.usernameTaken => l.membersUsernameTaken,
      BudgetWriteFailure.emailInUse => l.splitEmailInUse,
      BudgetWriteFailure.endBeforeStart => l.budgetSeriesEndEarly,
      BudgetWriteFailure.splitInvalid => l.budgetSplitFailed,
      BudgetWriteFailure.splitNotMember => l.budgetSplitNotMember,
      BudgetWriteFailure.splitArchived => l.budgetSplitArchived,
      BudgetWriteFailure.incomeExists => l.splitIncomeExists,
      BudgetWriteFailure.paymentReversed => l.splitIncomeReversed,
      BudgetWriteFailure.incomeEdited => l.splitIncomeEdited,
      BudgetWriteFailure.incomeTied => l.splitIncomeTied,
      BudgetWriteFailure.refused => l.budgetWriteRefused,
    };

/// The views a month is read in to find an entry: where each member keeps
/// an own budget "mine" holds the own private ones and "household" those of
/// the others, so both.
List<BudgetScope?> _scopesToFind(String? mode) =>
    mode == 'personal' ? BudgetScope.values : const [null];

/// The entries of [month] a thing can be linked with: booked, of their own
/// (no occurrence of a series), newest first. Read while the choice is
/// open.
final budgetLinkableProvider = FutureProvider.autoDispose
    .family<List<BudgetEntry>, String>((ref, month) async {
      final reader = _reader(ref);
      final seen = <int, BudgetEntry>{};
      for (final scope in _scopesToFind(ref.watch(budgetModeProvider).value)) {
        for (final entry in (await reader.month(month, scope)).entries) {
          if (entry.id case final id?
              when !entry.pending && !entry.occurrence) {
            seen[id] = entry;
          }
        }
      }
      return seen.values.toList()..sort((a, b) => b.date.compareTo(a.date));
    });

/// The entry [id], booked in [month] (`YYYY-MM`): from the month the device
/// holds, else read. `null` where the server no longer names it; throws
/// what the read threw.
Future<BudgetEntry?> findBudgetEntry(
  WidgetRef ref,
  int id,
  String month,
) async {
  final held = ref.read(budgetHeldProvider).month;
  if (held != null && held.summary.month == month) {
    for (final entry in held.entries) {
      if (entry.id == id) return entry;
    }
  }
  final reader = ref.read(budgetReaderProvider);
  if (reader == null) throw BudgetFailure.signedOut;
  for (final scope in _scopesToFind(ref.read(budgetModeProvider).value)) {
    for (final entry in (await reader.month(month, scope)).entries) {
      if (entry.id == id) return entry;
    }
  }
  return null;
}

/// Why a read did not go through, for the person.
String budgetFailureText(AppLocalizations l, Object error) =>
    switch (error is BudgetFailure ? error : budgetFailureOf(error)) {
      BudgetFailure.offline => l.budgetFailOffline,
      BudgetFailure.unanswered => l.budgetFailUnanswered,
      BudgetFailure.temporary => l.noteFailTemporary,
      BudgetFailure.signedOut => l.noteFailSignedOut,
      BudgetFailure.noAccess => l.budgetFailNoAccess,
    };

/// The currency of what is booked on [accountId]: that of the account, else
/// the household's.
String budgetCurrencyOf(WidgetRef ref, int? accountId) =>
    ref.watch(budgetHeldProvider).currencyOf(accountId) ??
    ref.watch(householdCurrencyProvider).value ??
    'EUR';

/// How many places the amount of an entry in [currency] may have: two, as
/// the server keeps them, three where the currency has them.
int budgetEntryDigits(String? currency) =>
    currencyDigits(currency ?? 'EUR') > 2 ? 3 : 2;

/// An amount in cents of [currency]: "−900,00 €",
/// "+2.500,00 €" with [sign]. [mills] has the third place some have.
String budgetAmountText(
  int cents,
  String currency,
  String locale, {
  bool sign = false,
  int? mills,
}) {
  final digits =
      NumberFormat.simpleCurrency(
        locale: locale,
        name: currency,
      ).decimalDigits ??
      2;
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
  final text = format.format((mills ?? cents * 10).abs() / 1000);
  if (cents < 0) return '−$text';
  return sign && cents > 0 ? '+$text' : text;
}

/// How a category is named: as the server names it, "Privat" for the
/// hidden ones, the key where the device does not know it.
String budgetCategoryLabel(
  AppLocalizations l,
  Map<String, BudgetCategory> categories,
  String key,
) {
  if (key == budgetPrivateCategory) return l.budgetPrivate;
  if (key.isEmpty) return l.budgetNoCategory;
  return categories[key]?.label ?? key;
}

/// Category and subcategory of [entry]: "Wohnen / Zuhause › Miete".
String budgetCategoryLine(
  AppLocalizations l,
  Map<String, BudgetCategory> categories,
  BudgetEntry entry,
) {
  final category = budgetCategoryLabel(l, categories, entry.category);
  final sub = entry.subcategory;
  if (sub == null || entry.detailsHidden) return category;
  final subLabel = categories[entry.category]?.subcategories[sub] ?? sub;
  return '$category › $subLabel';
}
