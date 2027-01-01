import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../core/api/server_since.dart';
import '../../core/budget/budget.dart';
import '../../core/budget/budget_writer.dart';
import '../../core/time/clock.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'budget_providers.dart';
import 'budget_subscription_form_screen.dart';
import 'budget_subscription_meta_screen.dart';
import '../../core/look/clock.dart';
import '../../core/widgets/search_field.dart';

/// How the web app names a category of subscriptions it came with, the
/// name the server keeps where it was renamed or added.
String budgetSubscriptionCategoryLabel(
  AppLocalizations l,
  BudgetSubscription subscription,
) => budgetSubscriptionCategoryName(
  l,
  subscription.categoryLabelKey,
  subscription.categoryName,
);

/// The name of a category with [labelKey] and [name], as above.
String budgetSubscriptionCategoryName(
  AppLocalizations l,
  String? labelKey,
  String? name,
) => switch (labelKey) {
  'budget.subcatSubscriptionEntertainment' =>
    l.budgetSubscriptionCatEntertainment,
  'budget.subcatSubscriptionProductivity' =>
    l.budgetSubscriptionCatProductivity,
  'budget.subcatSubscriptionUtilities' => l.budgetSubscriptionCatUtilities,
  'budget.subcatSubscriptionHealth' => l.budgetSubscriptionCatHealth,
  'budget.subcatSubscriptionEducation' => l.budgetSubscriptionCatEducation,
  'budget.subcatSubscriptionOther' => l.budgetSubscriptionCatOther,
  _ => name ?? l.budgetSubscriptionUncategorized,
};

/// The same for a way of paying.
String budgetSubscriptionPaymentLabel(
  AppLocalizations l,
  BudgetSubscription subscription,
) => budgetSubscriptionPaymentName(
  l,
  subscription.paymentMethodLabelKey,
  subscription.paymentMethodName,
);

/// The name of a way of paying with [labelKey] and [name], as above.
String budgetSubscriptionPaymentName(
  AppLocalizations l,
  String? labelKey,
  String? name,
) => switch (labelKey) {
  'subscriptions.paymentMethodCreditCard' => l.budgetSubscriptionPayCreditCard,
  'subscriptions.paymentMethodDebitCard' => l.budgetSubscriptionPayDebitCard,
  'subscriptions.paymentMethodPaypal' => l.budgetSubscriptionPayPaypal,
  'subscriptions.paymentMethodApplePay' => l.budgetSubscriptionPayApplePay,
  'subscriptions.paymentMethodGooglePay' => l.budgetSubscriptionPayGooglePay,
  'subscriptions.paymentMethodBankTransfer' =>
    l.budgetSubscriptionPayBankTransfer,
  'subscriptions.paymentMethodOther' => l.budgetSubscriptionPayOther,
  _ => name ?? l.budgetSubscriptionUnspecified,
};

/// "Jeden Monat", "Alle 3 Monate".
String budgetSubscriptionCycle(
  AppLocalizations l,
  BudgetSubscription subscription,
) => switch (subscription.cycle) {
  'daily' => l.budgetRepeatDays(subscription.interval),
  'weekly' => l.budgetRepeatWeeks(subscription.interval),
  'yearly' => l.budgetRepeatYears(subscription.interval),
  _ => l.budgetRepeatMonths(subscription.interval),
};

/// "Heute fällig", "Fällig in 5 Tagen", "3 Tage überfällig" from [today].
String budgetSubscriptionDue(
  AppLocalizations l,
  BudgetSubscription subscription,
  DateTime today,
) {
  final due = DateTime.tryParse(subscription.nextPayment);
  if (due == null) return '';
  final days = DateTime.utc(
    due.year,
    due.month,
    due.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  return switch (days) {
    0 => l.budgetSubscriptionDueToday,
    1 => l.budgetSubscriptionDueTomorrow,
    < 0 => l.budgetSubscriptionOverdueDays(-days),
    _ => l.budgetSubscriptionDueInDays(days),
  };
}

String _day(String day) {
  final date = DateTime.tryParse(day);
  return date == null ? day : numericDate(date.toLocal());
}

String _money(AppLocalizations l, int cents, String currency) =>
    budgetAmountText(cents, currency, l.localeName);

/// What a subscription comes to a month where that is not its amount, or
/// that no rate is known.
String? budgetSubscriptionMonthly(
  AppLocalizations l,
  BudgetSubscription subscription,
  String base,
) {
  final monthly = subscription.monthlyBase;
  if (monthly == null) return l.budgetSubscriptionConversionUnavailable;
  final same =
      subscription.cycle == 'monthly' &&
      subscription.interval == 1 &&
      subscription.currency == base;
  return same
      ? null
      : l.budgetSubscriptionMonthlyEquivalent(_money(l, monthly, base));
}

enum _Shown { all, active, paused, completed }

/// The subscriptions of the budget: what they cost a month, then each one,
/// filtered by status and searched on the device. Read with a connection
/// only; changed in the web app.
/// Marks [subscription] as renewed and says so with "Rückgängig", as the
/// web app does; the list is read anew.
Future<void> renewBudgetSubscription(
  BuildContext context,
  WidgetRef ref,
  BudgetSubscription subscription,
) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  // The sheet is gone when the person takes the payment back.
  final container = ProviderScope.containerOf(context, listen: false);
  final writer = ref.read(budgetWriterProvider);
  void say(String text, {SnackBarAction? action}) => messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        action: action,
        // With an action it would stay until wiped away; five seconds as
        // at "Rate buchen".
        persist: false,
        duration: action == null
            ? const Duration(milliseconds: 4000)
            : const Duration(seconds: 5),
      ),
    );
  if (writer == null) {
    say(budgetActionFailureText(l, BudgetWriteFailure.signedOut));
    return;
  }
  // The payment the person sees: booked since, it is not booked again.
  final since = await ref.read(serverSinceProvider((2, 104)).future);
  final (:failure, :reason, subscription: renewed, :token) = await writer
      .renewSubscription(
        subscription.id,
        key: const Uuid().v4(),
        due: since ? subscription.nextPayment : null,
      );
  if (failure != null) {
    say(switch (reason) {
      'subscriptions_subscription_completed' =>
        l.budgetSubscriptionCompletedError,
      'subscriptions_no_exchange_rate' => l.budgetSubscriptionNoExchangeRate,
      _ when failure == BudgetWriteFailure.gone => l.budgetSubscriptionGone,
      _ => budgetActionFailureText(l, failure),
    });
    if (reason != null || failure == BudgetWriteFailure.gone) {
      container.invalidate(budgetSubscriptionsProvider);
    }
    return;
  }
  container.invalidate(budgetSubscriptionsProvider);
  final next = DateTime.tryParse(renewed?.nextPayment ?? '');
  say(
    renewed?.status == BudgetSubscriptionStatus.completed || next == null
        ? l.budgetSubscriptionCompletedNamed(subscription.name)
        : l.budgetSubscriptionRenewedNamed(
            subscription.name,
            '${DateFormat('EEE', l.localeName).format(next)}, ${numericDate(next)}',
          ),
    action: token == null
        ? null
        : SnackBarAction(
            label: l.undo,
            onPressed: () async {
              final (:failure, :reason) = await writer.undoRenewal(
                subscription.id,
                token,
              );
              container.invalidate(budgetSubscriptionsProvider);
              if (failure != null) {
                say(
                  reason == 'subscriptions_renew_undo_stale'
                      ? l.budgetSubscriptionUndoStale
                      : budgetActionFailureText(l, failure),
                );
              }
            },
          ),
  );
}

class BudgetSubscriptionsScreen extends ConsumerStatefulWidget {
  const BudgetSubscriptionsScreen({super.key});

  @override
  ConsumerState<BudgetSubscriptionsScreen> createState() =>
      _BudgetSubscriptionsScreenState();
}

class _BudgetSubscriptionsScreenState
    extends ConsumerState<BudgetSubscriptionsScreen> {
  _Shown _shown = _Shown.all;
  String _search = '';
  BudgetSubscriptionSort _sort = BudgetSubscriptionSort.due;
  int? _categoryId;
  int? _paymentMethodId;
  bool _refreshing = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final read = ref.watch(budgetSubscriptionsProvider);
    final subscriptions = read.hasError ? null : read.value;
    final mayWrite = ref.watch(budgetMayWriteProvider);
    final any = subscriptions?.subscriptions.isNotEmpty ?? false;
    final filters =
        (_categoryId != null ? 1 : 0) + (_paymentMethodId != null ? 1 : 0);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.budgetSubscriptions),
        actions: [
          if (any) ...[
            PopupMenuButton<BudgetSubscriptionSort>(
              key: const ValueKey('subscriptions sort'),
              tooltip: l.budgetSubscriptionSort,
              icon: const Icon(Icons.sort),
              initialValue: _sort,
              onSelected: (sort) => setState(() => _sort = sort),
              itemBuilder: (context) => [
                for (final (sort, label) in [
                  (BudgetSubscriptionSort.due, l.budgetSubscriptionSortDue),
                  (
                    BudgetSubscriptionSort.costDesc,
                    l.budgetSubscriptionSortCostDesc,
                  ),
                  (
                    BudgetSubscriptionSort.costAsc,
                    l.budgetSubscriptionSortCostAsc,
                  ),
                  (BudgetSubscriptionSort.name, l.budgetSubscriptionSortName),
                ])
                  CheckedPopupMenuItem(
                    key: ValueKey('subscriptions sort ${sort.name}'),
                    value: sort,
                    checked: _sort == sort,
                    child: Text(label),
                  ),
              ],
            ),
            IconButton(
              key: const ValueKey('subscriptions filter'),
              tooltip: filters == 0
                  ? l.budgetSubscriptionFilters
                  : l.budgetSubscriptionFiltersActive(filters),
              onPressed: () => _openFilters(subscriptions!),
              // The number would take the place of the name the tooltip
              // gives it.
              icon: ExcludeSemantics(
                child: Badge(
                  isLabelVisible: filters > 0,
                  label: Text('$filters'),
                  child: const Icon(Icons.filter_list),
                ),
              ),
            ),
          ],
          if (mayWrite)
            PopupMenuButton<bool>(
              tooltip: l.more,
              onSelected: (settings) {
                if (!settings) {
                  context.push('/more/budget/subscriptions/meta');
                } else if (subscriptions != null) {
                  openBudgetSubscriptionSettings(context, subscriptions);
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: false,
                  child: ListTile(
                    leading: const Icon(Icons.sell_outlined),
                    title: Text(l.budgetSubscriptionManage),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: true,
                  enabled: subscriptions != null,
                  child: ListTile(
                    leading: const Icon(Icons.tune),
                    title: Text(l.budgetSubscriptionSettings),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
        ],
      ),
      floatingActionButton: mayWrite
          ? FloatingActionButton(
              tooltip: l.budgetSubscriptionNew,
              onPressed: () => context.push('/more/budget/subscriptions/new'),
              child: const Icon(Icons.add),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(budgetSubscriptionsProvider.future),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: subscriptions == null
              ? _waiting(context, read)
              : _parts(context, subscriptions),
        ),
      ),
    );
  }

  List<Widget> _waiting(
    BuildContext context,
    AsyncValue<BudgetSubscriptions> read,
  ) {
    final l = context.l10n;
    final error = read.error;
    if (error == null) {
      return const [
        Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    return [
      Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text(
              budgetFailureOf(error) == BudgetFailure.offline
                  ? l.budgetSubscriptionsOffline
                  : budgetFailureText(l, error),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => ref.invalidate(budgetSubscriptionsProvider),
              child: Text(l.retry),
            ),
          ],
        ),
      ),
    ];
  }

  /// The categories and ways of paying to filter by: those the server
  /// lists, then any a subscription has besides.
  ({List<(int, String)> categories, List<(int, String)> methods}) _choices(
    AppLocalizations l,
    BudgetSubscriptions all,
  ) {
    final meta = ref.watch(budgetSubscriptionMetaProvider).value;
    final categories = <int, String>{
      for (final c in meta?.categories ?? const <BudgetSubscriptionChoice>[])
        c.id: budgetSubscriptionCategoryName(l, c.labelKey, c.name),
    };
    final methods = <int, String>{
      for (final m
          in meta?.paymentMethods ?? const <BudgetSubscriptionChoice>[])
        m.id: budgetSubscriptionPaymentName(l, m.labelKey, m.name),
    };
    for (final s in all.subscriptions) {
      if (s.categoryId case final id?) {
        categories.putIfAbsent(id, () => budgetSubscriptionCategoryLabel(l, s));
      }
      if (s.paymentMethodId case final id?) {
        methods.putIfAbsent(id, () => budgetSubscriptionPaymentLabel(l, s));
      }
    }
    // One chosen and gone since still has its line.
    if (_categoryId case final id?) {
      categories.putIfAbsent(id, () => l.budgetSubscriptionUncategorized);
    }
    if (_paymentMethodId case final id?) {
      methods.putIfAbsent(id, () => l.budgetSubscriptionUnspecified);
    }
    return (
      categories: [for (final e in categories.entries) (e.key, e.value)],
      methods: [for (final e in methods.entries) (e.key, e.value)],
    );
  }

  /// Category and way of paying to filter by, each applied at once.
  Future<void> _openFilters(BudgetSubscriptions all) {
    final l = context.l10n;
    final (:categories, :methods) = _choices(l, all);
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) {
          void choose(void Function() change) {
            setState(change);
            setSheet(() {});
          }

          Widget field(
            String key,
            String label,
            List<(int, String)> choices,
            int? value,
            void Function(int?) onChanged,
          ) => DropdownButtonFormField<int?>(
            key: ValueKey(key),
            initialValue: value,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: label,
              border: const OutlineInputBorder(),
            ),
            items: [
              DropdownMenuItem(
                value: null,
                child: Text(l.budgetSubscriptionAll),
              ),
              for (final (id, name) in choices)
                DropdownMenuItem(
                  value: id,
                  child: Text(name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (id) => choose(() => onChanged(id)),
          );

          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              16 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l.budgetSubscriptionFilters,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                field(
                  'subscriptions filter category',
                  l.budgetSubscriptionCategory,
                  categories,
                  _categoryId,
                  (id) => _categoryId = id,
                ),
                const SizedBox(height: 12),
                field(
                  'subscriptions filter payment',
                  l.budgetSubscriptionPaymentMethod,
                  methods,
                  _paymentMethodId,
                  (id) => _paymentMethodId = id,
                ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: _categoryId == null && _paymentMethodId == null
                      ? null
                      : () {
                          setState(() {
                            _categoryId = null;
                            _paymentMethodId = null;
                          });
                          Navigator.of(context).pop();
                        },
                  child: Text(l.budgetSubscriptionFilterReset),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Has the server fetch the exchange rates anew, then reads the list.
  Future<void> _refreshRates() async {
    final reader = ref.read(budgetReaderProvider);
    if (reader == null || _refreshing) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _refreshing = true);
    try {
      await reader.subscriptions(refreshRates: true);
      if (mounted) {
        final _ = await ref.refresh(budgetSubscriptionsProvider.future);
      }
    } on Object catch (error) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              budgetFailureOf(error) == BudgetFailure.offline
                  ? l.budgetSubscriptionsOffline
                  : budgetFailureText(l, error),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  List<Widget> _parts(BuildContext context, BudgetSubscriptions all) {
    final l = context.l10n;
    final today = ref.watch(clockProvider);
    if (all.subscriptions.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.all(32),
          child: Text(l.budgetSubscriptionsEmpty, textAlign: TextAlign.center),
        ),
      ];
    }
    final anyCompleted = all.subscriptions.any(
      (s) => s.status == BudgetSubscriptionStatus.completed,
    );
    final shown = [
      for (final s in all.subscriptions)
        if (switch (_shown) {
              _Shown.all => true,
              _Shown.active => s.status == BudgetSubscriptionStatus.active,
              _Shown.paused => s.status == BudgetSubscriptionStatus.paused,
              _Shown.completed =>
                s.status == BudgetSubscriptionStatus.completed,
            } &&
            (_categoryId == null || s.categoryId == _categoryId) &&
            (_paymentMethodId == null ||
                s.paymentMethodId == _paymentMethodId) &&
            s.matches(_search))
          s,
    ];
    final sorted = sortBudgetSubscriptions(shown, _sort);
    // Sums and evaluation are of what is shown, as the web app has the
    // server sum up the filtered list.
    final total = budgetSubscriptionStats(shown).monthlyTotal;
    final base = all.baseCurrency;
    final foreign = shown.any((s) => s.currency != base);
    final missing = shown.any(
      (s) =>
          s.status == BudgetSubscriptionStatus.active && s.monthlyBase == null,
    );
    final budget = all.monthlyBudget;
    final over = budget > 0 && total > budget;
    final (:categories, :methods) = _choices(l, all);
    String named(List<(int, String)> choices, int id) =>
        choices.firstWhere((c) => c.$1 == id).$2;
    final chips = [
      if (_categoryId case final id?)
        (
          key: 'category',
          field: l.budgetSubscriptionCategory,
          value: named(categories, id),
          remove: () => setState(() => _categoryId = null),
        ),
      if (_paymentMethodId case final id?)
        (
          key: 'payment',
          field: l.budgetSubscriptionPaymentMethod,
          value: named(methods, id),
          remove: () => setState(() => _paymentMethodId = null),
        ),
    ];
    Widget chip(_Shown value, String label) => ChoiceChip(
      label: Text(label),
      selected: _shown == value,
      onSelected: (_) => setState(() => _shown = value),
    );
    return [
      _SumCard(
        total: total,
        budget: budget,
        base: base,
        ratesUnavailable:
            missing || (foreign && all.ratesSource == 'unavailable'),
        refreshing: _refreshing,
        onRefreshRates: foreign && all.ratesSource != 'unavailable'
            ? _refreshRates
            : null,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: TextField(
          decoration: searchDecoration(
            context,
            hint: l.budgetSubscriptionsSearch,
          ),
          onChanged: (text) => setState(() => _search = text),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            chip(_Shown.all, l.budgetSubscriptionAll),
            chip(_Shown.active, l.budgetSubscriptionActive),
            chip(_Shown.paused, l.budgetSubscriptionDisabled),
            if (anyCompleted || _shown == _Shown.completed)
              chip(_Shown.completed, l.budgetSubscriptionCompleted),
          ],
        ),
      ),
      if (chips.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final chip in chips)
                InputChip(
                  key: ValueKey('subscriptions chip ${chip.key}'),
                  label: Text(
                    l.budgetSubscriptionFilterChip(chip.field, chip.value),
                  ),
                  onDeleted: chip.remove,
                  deleteButtonTooltipMessage: l.budgetSubscriptionRemoveFilter(
                    chip.value,
                  ),
                ),
              if (chips.length > 1)
                TextButton(
                  onPressed: () => setState(() {
                    _categoryId = null;
                    _paymentMethodId = null;
                  }),
                  child: Text(l.budgetSubscriptionFilterReset),
                ),
            ],
          ),
        ),
      if (over && shown.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l.budgetSubscriptionBudgetUsed(
                    NumberFormat.percentPattern(numberLocale(l.localeName))
                        .format((total * 100 / budget).round() / 100),
                  ),
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: Theme.of(context).colorScheme.error),
                ),
              ),
              TextButton(
                key: const ValueKey('subscriptions most expensive'),
                onPressed: () =>
                    setState(() => _sort = BudgetSubscriptionSort.costDesc),
                child: Text(l.budgetSubscriptionOverBudgetAction),
              ),
            ],
          ),
        ),
      if (shown.isEmpty)
        Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            l.budgetSubscriptionsNoMatch,
            textAlign: TextAlign.center,
          ),
        )
      else
        for (final subscription in sorted)
          BudgetSubscriptionTile(
            subscription: subscription,
            base: all.baseCurrency,
            today: today,
            onTap: () => showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              isScrollControlled: true,
              builder: (context) => BudgetSubscriptionSheet(
                subscription: subscription,
                base: all.baseCurrency,
              ),
            ),
          ),
      if (shown.isNotEmpty)
        _Analytics(subscriptions: shown, base: base, today: today),
    ];
  }
}

class _SumCard extends StatelessWidget {
  const _SumCard({
    required this.total,
    required this.budget,
    required this.base,
    required this.ratesUnavailable,
    this.refreshing = false,
    this.onRefreshRates,
  });

  /// What the subscriptions shown come to a month, in cents.
  final int total;

  /// The monthly budget for subscriptions; 0 for none.
  final int budget;
  final String base;
  final bool ratesUnavailable;
  final bool refreshing;

  /// Fetches the exchange rates anew; `null` where none can be.
  final VoidCallback? onRefreshRates;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final remaining = budget - total;
    final over = remaining < 0;
    Widget part(String label, String value, {String? note, Color? color}) =>
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              Text(
                value,
                style: theme.textTheme.titleLarge?.copyWith(color: color),
              ),
              if (note != null)
                Text(
                  note,
                  style: theme.textTheme.bodySmall?.copyWith(color: color),
                ),
            ],
          ),
        );
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                part(l.budgetSubscriptionMonthlyCost, _money(l, total, base)),
                if (budget > 0) ...[
                  const SizedBox(width: 16),
                  part(
                    l.budgetSubscriptionRemainingBudget,
                    _money(l, remaining, base),
                    note: over ? l.budgetSubscriptionOverBudget : null,
                    color: over ? theme.colorScheme.error : null,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            MergeSemantics(
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l.budgetSubscriptionYearlyProjection,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  Text(
                    _money(l, total * 12, base),
                    key: const ValueKey('subscriptions yearly'),
                    style: theme.textTheme.titleSmall,
                  ),
                ],
              ),
            ),
            if (ratesUnavailable) ...[
              const SizedBox(height: 8),
              Text(
                l.budgetSubscriptionRatesUnavailable,
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (onRefreshRates != null) ...[
              const SizedBox(height: 4),
              TextButton.icon(
                key: const ValueKey('subscriptions refresh rates'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                onPressed: refreshing ? null : onRefreshRates,
                icon: refreshing
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
                label: Text(l.budgetSubscriptionRefreshRates),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The evaluation under the list, as the web app draws it: the next six
/// months, then what the subscriptions come to a month by category and by
/// way of paying.
class _Analytics extends StatelessWidget {
  const _Analytics({
    required this.subscriptions,
    required this.base,
    required this.today,
  });

  final List<BudgetSubscription> subscriptions;
  final String base;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final stats = budgetSubscriptionStats(subscriptions);
    final forecast = budgetSubscriptionForecast(
      subscriptions,
      today,
      base: base,
    );
    final month = DateFormat.MMMM(l.localeName);
    final percent = NumberFormat.percentPattern(numberLocale(l.localeName));
    ({DateTime month, int cents})? peak;
    for (final row in forecast) {
      if (row.cents > (peak?.cents ?? 0)) peak = row;
    }
    int most(Iterable<int> sums) =>
        sums.fold(0, (top, cents) => cents > top ? cents : top);

    Widget section(
      String key,
      String title, {
      required List<Widget> rows,
      Widget? head,
    }) => Padding(
      key: ValueKey(key),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: theme.textTheme.titleMedium),
          ),
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ?head,
                  if (rows.isEmpty)
                    Text(l.budgetSubscriptionNoAnalytics)
                  else
                    ...rows,
                ],
              ),
            ),
          ),
        ],
      ),
    );

    List<Widget> shares(
      String key,
      List<BudgetSubscriptionShare> rows,
      String Function(BudgetSubscriptionShare) name,
    ) {
      final top = most(rows.map((r) => r.cents));
      final sum = rows.fold(0, (all, r) => all + r.cents);
      return [
        for (final row in rows)
          _ShareRow(
            key: ValueKey('$key ${row.id}'),
            label: name(row),
            amount: _money(l, row.cents, base),
            fraction: top == 0 ? 0 : row.cents / top,
            share: percent.format(row.cents / sum),
          ),
      ];
    }

    final top = most(forecast.map((r) => r.cents));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        section(
          'subscriptions forecast',
          l.budgetSubscriptionRenewalForecast,
          head: peak == null
              ? null
              : Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: MergeSemantics(
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            l.budgetSubscriptionForecastPeak(
                              month.format(peak.month),
                            ),
                          ),
                        ),
                        Text(
                          _money(l, peak.cents, base),
                          style: theme.textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                ),
          rows: [
            for (final row in forecast)
              _ShareRow(
                key: ValueKey(
                  'subscriptions forecast ${row.month.year}-${row.month.month}',
                ),
                label: month.format(row.month),
                amount: _money(l, row.cents, base),
                fraction: top == 0 ? 0 : row.cents / top,
              ),
          ],
        ),
        section(
          'subscriptions by category',
          l.budgetSubscriptionByCategory,
          rows: shares(
            'subscriptions category',
            stats.byCategory,
            (row) => budgetSubscriptionCategoryName(l, row.labelKey, row.name),
          ),
        ),
        section(
          'subscriptions by payment',
          l.budgetSubscriptionByPaymentMethod,
          rows: shares(
            'subscriptions payment',
            stats.byPaymentMethod,
            (row) => budgetSubscriptionPaymentName(l, row.labelKey, row.name),
          ),
        ),
      ],
    );
  }
}

/// A line of the evaluation: name, amount and its share of all, under
/// them a bar against the largest, as long for every line; read out as
/// one.
class _ShareRow extends StatelessWidget {
  const _ShareRow({
    required this.label,
    required this.amount,
    required this.fraction,
    this.share,
    super.key,
  });

  final String label;
  final String amount;
  final double fraction;
  final String? share;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 12),
                Text(amount, style: theme.textTheme.titleSmall),
                if (share != null)
                  SizedBox(
                    width: 52,
                    child: Text(
                      share!,
                      textAlign: TextAlign.end,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            ExcludeSemantics(
              child: LinearProgressIndicator(
                value: fraction.clamp(0, 1).toDouble(),
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Its picture, or the first letters of its name in its colour.
class BudgetSubscriptionLogo extends StatelessWidget {
  const BudgetSubscriptionLogo({
    required this.name,
    required this.color,
    this.logoData,
    this.size = 40,
    super.key,
  });

  /// The logo of [subscription].
  BudgetSubscriptionLogo.of(
    BudgetSubscription subscription, {
    this.size = 40,
    super.key,
  }) : name = subscription.name,
       color = Color(subscription.color),
       logoData = subscription.logoData;

  /// Gives the letters where there is no logo the app can draw.
  final String name;
  final Color color;
  final String? logoData;
  final double size;

  @override
  Widget build(BuildContext context) {
    final bytes = budgetSubscriptionLogoBytes(logoData);
    final letters = name.characters.take(2).toString().toUpperCase();
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(size / 4),
      ),
      child: Text(
        letters,
        style: TextStyle(
          color: ThemeData.estimateBrightnessForColor(color) == Brightness.dark
              ? Colors.white
              : Colors.black,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    if (bytes == null) return ExcludeSemantics(child: fallback);
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size / 4),
        child: Image.memory(
          bytes,
          width: size,
          height: size,
          fit: BoxFit.contain,
          cacheWidth: (size * 3).round(),
          errorBuilder: (_, _, _) => fallback,
        ),
      ),
    );
  }
}

/// A subscription in the list: when it is due, how often, what it costs.
class BudgetSubscriptionTile extends StatelessWidget {
  const BudgetSubscriptionTile({
    required this.subscription,
    required this.base,
    required this.today,
    this.onTap,
    super.key,
  });

  final BudgetSubscription subscription;
  final String base;
  final DateTime today;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final s = subscription;
    final completed = s.status == BudgetSubscriptionStatus.completed;
    final details = [
      if (!completed) _day(s.nextPayment),
      if (!completed) budgetSubscriptionDue(l, s, today),
      budgetSubscriptionCycle(l, s),
      if (s.status == BudgetSubscriptionStatus.paused)
        l.budgetSubscriptionDisabled,
      if (completed) l.budgetSubscriptionCompleted,
      if (s.autoRenew && !completed) l.budgetSubscriptionAutoRenew,
      if (!s.bookExpense && s.status == BudgetSubscriptionStatus.active)
        l.budgetSubscriptionNotBooked,
    ];
    final monthly = budgetSubscriptionMonthly(l, s, base);
    return ListTile(
      leading: BudgetSubscriptionLogo.of(s),
      title: Text(s.name),
      subtitle: Text(details.join(' · ')),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            _money(l, s.cents, s.currency),
            style: theme.textTheme.titleSmall,
          ),
          if (monthly != null) Text(monthly, style: theme.textTheme.bodySmall),
        ],
      ),
      onTap: onTap,
    );
  }
}

/// Everything a subscription holds, as the web app keeps it.
class BudgetSubscriptionSheet extends ConsumerWidget {
  const BudgetSubscriptionSheet({
    required this.subscription,
    required this.base,
    super.key,
  });

  final BudgetSubscription subscription;
  final String base;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final s = subscription;
    final personal = ref.watch(budgetModeProvider).value == 'personal';
    Widget line(IconData icon, String label, String value) => ListTile(
      dense: true,
      leading: Icon(icon),
      title: Text(label),
      subtitle: Text(value, style: theme.textTheme.bodyLarge),
    );
    final completedAt = s.completedAt;
    final end = switch (s.endType) {
      _ when s.status == BudgetSubscriptionStatus.completed =>
        completedAt == null
            ? l.budgetSubscriptionCompleted
            : l.budgetSubscriptionCompletedOn(_day(completedAt)),
      'on_date' when s.endDate != null => l.budgetSubscriptionEndsOn(
        _day(s.endDate!),
      ),
      'after_count' when s.occurrencesRemaining != null =>
        l.budgetSubscriptionEndsAfter(s.occurrencesRemaining!),
      _ => l.budgetSubscriptionEndNever,
    };
    final monthly = budgetSubscriptionMonthly(l, s, base);
    final website = Uri.tryParse(s.websiteUrl ?? '');
    final account = s.accountName;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              leading: BudgetSubscriptionLogo.of(s, size: 48),
              title: Text(s.name, style: theme.textTheme.titleLarge),
              subtitle: s.status == BudgetSubscriptionStatus.active
                  ? null
                  : Text(
                      s.status == BudgetSubscriptionStatus.paused
                          ? l.budgetSubscriptionDisabled
                          : l.budgetSubscriptionCompleted,
                    ),
            ),
            line(
              Icons.payments_outlined,
              l.budgetSubscriptionAmount,
              [
                '${_money(l, s.cents, s.currency)} · '
                    '${budgetSubscriptionCycle(l, s)}',
                ?monthly,
              ].join('\n'),
            ),
            if (s.status != BudgetSubscriptionStatus.completed)
              line(
                Icons.event_outlined,
                l.budgetSubscriptionNextPayment,
                '${_day(s.nextPayment)} · '
                '${budgetSubscriptionDue(l, s, ref.watch(clockProvider))}',
              ),
            if (s.autoRenew && s.status != BudgetSubscriptionStatus.completed)
              line(
                Icons.autorenew,
                l.budgetSubscriptionAutoRenew,
                s.bookExpense
                    ? l.budgetSubscriptionAutoRenewHint
                    : l.budgetSubscriptionAutoRenewHintUnbooked,
              ),
            if (!s.bookExpense)
              line(
                Icons.money_off,
                l.budgetSubscriptionBookExpense,
                l.budgetSubscriptionNotBooked,
              ),
            line(Icons.flag_outlined, l.budgetSubscriptionEnd, end),
            line(
              Icons.notifications_outlined,
              l.budgetSubscriptionReminder,
              s.reminder
                  ? l.budgetSubscriptionReminderDays(s.reminderDays)
                  : l.budgetSubscriptionNoReminder,
            ),
            line(
              Icons.label_outline,
              l.budgetSubscriptionCategory,
              budgetSubscriptionCategoryLabel(l, s),
            ),
            line(
              Icons.credit_card,
              l.budgetSubscriptionPaymentMethod,
              budgetSubscriptionPaymentLabel(l, s),
            ),
            if (account != null && s.bookExpense)
              line(
                Icons.account_balance_outlined,
                l.budgetDetailAccount,
                s.accountArchived
                    ? l.budgetSubscriptionAccountArchived(account)
                    : account,
              ),
            if (website != null && website.hasScheme)
              ListTile(
                dense: true,
                leading: const Icon(Icons.language),
                title: Text(l.budgetSubscriptionWebsite),
                subtitle: Text(
                  s.websiteUrl!,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
                trailing: const Icon(Icons.open_in_new),
                onTap: () =>
                    launchUrl(website, mode: LaunchMode.externalApplication),
              ),
            if (s.accountUsername != null)
              line(
                Icons.alternate_email,
                l.budgetSubscriptionUsername,
                s.accountUsername!,
              ),
            if (s.description != null)
              line(
                Icons.subject,
                l.budgetSubscriptionDescription,
                s.description!,
              ),
            if (s.notes != null)
              line(Icons.notes, l.budgetSubscriptionNotes, s.notes!),
            if (personal)
              line(
                Icons.visibility_outlined,
                l.budgetDetailVisibility,
                s.visibility == 'private'
                    ? l.budgetVisibilityPrivate
                    : l.budgetVisibilityShared,
              ),
            if (s.creatorName != null)
              line(Icons.person_outline, l.budgetDetailCreator, s.creatorName!),
            if (budgetSubscriptionMayChange(ref, s) &&
                s.status != BudgetSubscriptionStatus.completed)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: _RenewButton(subscription: s),
              ),
            if (budgetSubscriptionMayChange(ref, s))
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: FilledButton.tonalIcon(
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(l.budgetEdit),
                  onPressed: () {
                    final router = GoRouter.of(context);
                    Navigator.of(context).pop();
                    unawaited(
                      router.push('/more/budget/subscriptions/${s.id}/edit'),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// "Als verlängert markieren": waits for the server, then closes the sheet.
class _RenewButton extends ConsumerStatefulWidget {
  const _RenewButton({required this.subscription});

  final BudgetSubscription subscription;

  @override
  ConsumerState<_RenewButton> createState() => _RenewButtonState();
}

class _RenewButtonState extends ConsumerState<_RenewButton> {
  bool _busy = false;

  Future<void> _renew() async {
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    await renewBudgetSubscription(context, ref, widget.subscription);
    if (mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    icon: const Icon(Icons.event_available),
    label: Text(context.l10n.budgetSubscriptionMarkRenewed),
    onPressed: _busy ? null : _renew,
  );
}
