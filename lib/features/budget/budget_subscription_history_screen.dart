import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/budget/budget.dart';
import '../../core/budget/budget_writer.dart';
import '../../core/look/clock.dart';
import '../../core/money/money.dart';
import '../../core/time/clock.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'budget_providers.dart';

/// What the page says to a refusal of the server.
String budgetHistoryRefusalText(
  AppLocalizations l,
  String? reason,
) => switch (reason) {
  'subscriptions_history_range' => l.budgetSubscriptionHistoryErrorRange,
  'subscriptions_history_not_past' => l.budgetSubscriptionHistoryErrorNotPast,
  'subscriptions_history_too_long' => l.budgetSubscriptionHistoryErrorTooLong,
  'subscriptions_history_too_many' => l.budgetSubscriptionHistoryErrorTooMany,
  'subscriptions_history_changed' => l.budgetSubscriptionHistoryErrorChanged,
  'subscriptions_history_not_booked' =>
    l.budgetSubscriptionHistoryErrorNotBooked,
  'subscriptions_no_exchange_rate' => l.budgetSubscriptionNoExchangeRate,
  _ => l.budgetSubscriptionSaveFailed,
};

String _shownDay(String day) => switch (DateTime.tryParse(day)) {
  final date? => numericDate(date),
  null => day,
};

/// Adds the payments of a subscription that were due before it was added: a
/// range and a price, then every due date the server finds in it, each to be
/// booked as paid, as still open, or left out.
class BudgetSubscriptionHistoryScreen extends ConsumerStatefulWidget {
  const BudgetSubscriptionHistoryScreen({
    required this.subscriptionId,
    super.key,
  });

  final int subscriptionId;

  @override
  ConsumerState<BudgetSubscriptionHistoryScreen> createState() =>
      _BudgetSubscriptionHistoryScreenState();
}

class _BudgetSubscriptionHistoryScreenState
    extends ConsumerState<BudgetSubscriptionHistoryScreen> {
  final _price = TextEditingController();
  BudgetSubscription? _subscription;
  String _from = '';
  String _to = '';
  bool _ready = false;
  bool _busy = false;
  String? _fromError;
  String? _toError;
  String? _priceError;
  String? _message;

  /// What the server found, the range and price it was asked for, and the
  /// name of the try of booking it.
  ({
    BudgetSubscriptionHistory history,
    String from,
    String to,
    num amount,
    String key,
  })?
  _shown;
  Map<String, BudgetHistoryChoice> _choices = const {};

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  String get _today => DateFormat('yyyy-MM-dd').format(ref.read(clockProvider));

  String get _latest => budgetHistoryLatest(_subscription!, _today);

  /// Takes the subscription as read, its price and the last day possible.
  void _take(BudgetSubscription subscription) {
    _subscription = subscription;
    _price.text = budgetSubscriptionShown(
      subscription.cents,
      subscription.currency,
    );
  }

  /// What was found no longer fits what is asked for.
  void _clear() {
    _shown = null;
    _choices = const {};
    _message = null;
  }

  Future<void> _pick({required bool from}) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final l = context.l10n;
    final latest = DateTime.parse(_latest);
    final held = DateTime.tryParse(from ? _from : _to);
    final picked = await showDatePicker(
      context: context,
      initialDate: held == null || held.isAfter(latest) ? latest : held,
      firstDate: DateTime(1900),
      lastDate: latest,
      helpText: from
          ? l.budgetSubscriptionHistoryFrom
          : l.budgetSubscriptionHistoryTo,
    );
    if (picked == null || !mounted) return;
    final day = DateFormat('yyyy-MM-dd').format(picked);
    setState(() {
      _clear();
      if (from) {
        _from = day;
        _fromError = null;
      } else {
        _to = day;
        _toError = null;
      }
    });
  }

  /// The price was typed in a currency the subscription no longer has: its
  /// price as it is now, in its currency.
  Future<void> _readAgain() async {
    try {
      final all = await ref.refresh(budgetSubscriptionsProvider.future);
      if (!mounted) return;
      final now = all.subscriptions
          .where((s) => s.id == widget.subscriptionId)
          .firstOrNull;
      setState(() {
        _clear();
        if (now != null) _take(now);
      });
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _clear();
          _message = budgetFailureText(context.l10n, error);
        });
      }
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Asks the server for the range.
  Future<void> _show() async {
    final l = context.l10n;
    final subscription = _subscription!;
    final latest = _latest;
    final amount = budgetSubscriptionAmountOf(
      _price.text,
      subscription.currency,
    );
    final invalid = l.budgetSubscriptionHistoryDateInvalid(_shownDay(latest));
    bool fits(String day) => day.isNotEmpty && day.compareTo(latest) <= 0;
    setState(() {
      _clear();
      _fromError = fits(_from) ? null : invalid;
      _toError = fits(_to) ? null : invalid;
      _priceError = amount != null
          ? null
          : _price.text.trim().isEmpty
          ? l.budgetSubscriptionHistoryPriceMissing
          : l.budgetSubscriptionFaultAmount(
              currencyDigits(subscription.currency),
            );
    });
    if (_fromError != null || _toError != null || amount == null) {
      setState(() => _busy = false);
      return;
    }
    final writer = ref.read(budgetWriterProvider);
    if (writer == null) {
      setState(
        () =>
            _message = budgetActionFailureText(l, BudgetWriteFailure.signedOut),
      );
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final (from, to) = (_from, _to);
    setState(() => _busy = true);
    final (:failure, :reason, :history) = await writer
        .previewSubscriptionHistory(
          subscription.id,
          from: from,
          to: to,
          amount: amount,
          currency: subscription.currency,
        );
    if (!mounted) return;
    if (reason == 'subscriptions_history_changed') {
      _say(budgetHistoryRefusalText(l, reason));
      await _readAgain();
      if (mounted) setState(() => _busy = false);
      return;
    }
    setState(() {
      _busy = false;
      if (failure != null || history == null) {
        _message = _failureText(l, failure, reason);
        return;
      }
      _shown = (
        history: history,
        from: from,
        to: to,
        amount: amount,
        key: const Uuid().v4(),
      );
      _choices = history.defaults;
    });
  }

  String _failureText(
    AppLocalizations l,
    BudgetWriteFailure? failure,
    String? reason,
  ) => switch (failure) {
    BudgetWriteFailure.refused => budgetHistoryRefusalText(l, reason),
    BudgetWriteFailure.gone => l.budgetSubscriptionGone,
    final failure => budgetActionFailureText(
      l,
      failure ?? BudgetWriteFailure.unanswered,
    ),
  };

  Future<void> _add() async {
    final l = context.l10n;
    final shown = _shown;
    final writer = ref.read(budgetWriterProvider);
    if (shown == null || writer == null) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final (:failure, :reason, :created, subscription: now) = await writer
        .addSubscriptionHistory(
          widget.subscriptionId,
          from: shown.from,
          to: shown.to,
          amount: shown.amount,
          history: shown.history,
          choices: _choices,
          key: shown.key,
        );
    if (!mounted) return;
    if (reason == 'subscriptions_history_changed') {
      _say(budgetHistoryRefusalText(l, reason));
      // The same range once more, with what stands there now.
      await _show();
      return;
    }
    setState(() => _busy = false);
    if (failure != null) {
      setState(() => _message = _failureText(l, failure, reason));
      return;
    }
    _say(l.budgetSubscriptionHistoryAdded(created));
    // A later period with another price starts where this one ended.
    final next = subscriptionAddCycle(shown.to, 'daily', 1);
    if (next.compareTo(_latest) > 0 ||
        now?.status == BudgetSubscriptionStatus.completed) {
      if (context.canPop()) context.pop();
      return;
    }
    setState(() {
      _clear();
      _from = next;
      _to = _latest;
      _take(now ?? _subscription!);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final read = ref.watch(budgetSubscriptionsProvider);
    if (!_ready && !read.isLoading && read.hasValue && !read.hasError) {
      _ready = true;
      final found = read.value!.subscriptions
          .where((s) => s.id == widget.subscriptionId)
          .firstOrNull;
      if (found != null) {
        _take(found);
        _to = _latest;
      }
    }
    final error = _ready || read.isLoading ? null : read.error;
    return Scaffold(
      appBar: AppBar(title: Text(l.budgetSubscriptionHistoryTitle)),
      body: error != null
          ? _notice(
              budgetFailureOf(error) == BudgetFailure.offline
                  ? l.budgetSubscriptionsOffline
                  : budgetFailureText(l, error),
              again: () => ref.invalidate(budgetSubscriptionsProvider),
            )
          : !_ready
          ? const Center(child: CircularProgressIndicator())
          : _subscription == null
          ? _notice(l.budgetSubscriptionGone)
          : AbsorbPointer(absorbing: _busy, child: _body(context)),
    );
  }

  Widget _notice(String text, {VoidCallback? again}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(32),
    child: Column(
      children: [
        Text(text, textAlign: TextAlign.center),
        if (again != null) ...[
          const SizedBox(height: 12),
          OutlinedButton(onPressed: again, child: Text(context.l10n.retry)),
        ],
      ],
    ),
  );

  Widget _day(String key, String label, String day, String? error, bool from) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: InkWell(
          key: ValueKey(key),
          onTap: () => unawaited(_pick(from: from)),
          child: InputDecorator(
            isEmpty: day.isEmpty,
            decoration: InputDecoration(
              labelText: label,
              border: const OutlineInputBorder(),
              errorText: error,
              errorMaxLines: 3,
              suffixIcon: const Icon(Icons.calendar_month),
            ),
            child: day.isEmpty ? null : Text(_shownDay(day)),
          ),
        ),
      );

  Widget _body(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final subscription = _subscription!;
    final shown = _shown?.history;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverList.list(
            children: [
              Text(l.budgetSubscriptionHistoryIntro(subscription.name)),
              const SizedBox(height: 16),
              _day(
                'history from',
                l.budgetSubscriptionHistoryFrom,
                _from,
                _fromError,
                true,
              ),
              _day(
                'history to',
                l.budgetSubscriptionHistoryTo,
                _to,
                _toError,
                false,
              ),
              TextField(
                key: const ValueKey('history price'),
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: l.budgetSubscriptionHistoryPrice(
                    subscription.currency,
                  ),
                  helperText: l.budgetSubscriptionHistoryPriceHint,
                  helperMaxLines: 3,
                  border: const OutlineInputBorder(),
                  errorText: _priceError,
                  errorMaxLines: 3,
                ),
                onChanged: (_) => setState(() {
                  _clear();
                  _priceError = null;
                }),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _busy ? null : () => unawaited(_show()),
                child: _busy && shown == null
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l.budgetSubscriptionHistoryShow),
              ),
              if (_message case final message?)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      message,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                ),
              if (shown != null) ...[
                const SizedBox(height: 16),
                for (final text in _hints(l, shown))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(text, style: theme.textTheme.bodySmall),
                  ),
              ],
            ],
          ),
        ),
        if (shown != null)
          SliverList.builder(
            itemCount: shown.rows.length,
            itemBuilder: (context, index) => _row(context, shown.rows[index]),
          ),
        if (shown != null && _choices.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            sliver: SliverToBoxAdapter(child: _end(context, shown)),
          )
        else
          const SliverPadding(padding: EdgeInsets.only(bottom: 32)),
      ],
    );
  }

  /// What holds for all the payments found.
  List<String> _hints(AppLocalizations l, BudgetSubscriptionHistory shown) => [
    if (shown.rows.isEmpty)
      l.budgetSubscriptionHistoryEmpty(_shownDay(shown.nextPayment))
    else ...[
      if (shown.currency != shown.bookingCurrency)
        l.budgetSubscriptionHistoryConverted(
          shown.currency,
          shown.bookingCurrency,
        ),
      if (shown.accountArchived) l.budgetSubscriptionHistoryArchived,
      if (shown.accountId != null) l.budgetSubscriptionHistoryBalance,
      if (shown.remaining case final left?)
        l.budgetSubscriptionHistoryRemaining(left),
    ],
  ];

  Widget _row(BuildContext context, BudgetHistoryRow row) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final shown = _shown!.history;
    final date = _shownDay(row.date);
    final note = switch (row.status) {
      BudgetHistoryStatus.similar => l.budgetSubscriptionHistorySimilar,
      BudgetHistoryStatus.counted => l.budgetSubscriptionHistoryCounted,
      _ => null,
    };
    final existing = row.status == BudgetHistoryStatus.existing;
    return ListTile(
      key: ValueKey('history row ${row.date}'),
      title: Text(date),
      subtitle: Text(
        [
          // One that is booked may have had another price.
          if (existing)
            l.budgetSubscriptionHistoryExisting
          else
            budgetAmountText(shown.cents, shown.bookingCurrency, l.localeName),
          ?note,
        ].join('\n'),
      ),
      trailing: existing
          ? null
          : Semantics(
              label: l.budgetSubscriptionHistoryStatusLabel(date),
              child: DropdownButton<BudgetHistoryChoice>(
                value: _choices[row.date],
                style: theme.textTheme.bodyMedium,
                items: [
                  for (final choice in BudgetHistoryChoice.values)
                    DropdownMenuItem(
                      value: choice,
                      child: Text(switch (choice) {
                        BudgetHistoryChoice.paid =>
                          l.budgetSubscriptionHistoryPaid,
                        BudgetHistoryChoice.pending =>
                          l.budgetSubscriptionHistoryPending,
                        BudgetHistoryChoice.skip =>
                          l.budgetSubscriptionHistorySkip,
                      }),
                    ),
                ],
                onChanged: (choice) {
                  if (choice == null) return;
                  setState(() => _choices = {..._choices, row.date: choice});
                },
              ),
            ),
    );
  }

  /// What booking the choices means, and the button that does it.
  Widget _end(BuildContext context, BudgetSubscriptionHistory shown) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final count = _choices.values
        .where((choice) => choice != BudgetHistoryChoice.skip)
        .length;
    final tooMany = shown.tooMany(_choices);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tooMany)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              l.budgetSubscriptionHistoryErrorTooMany,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        if (shown.completes(_choices))
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              l.budgetSubscriptionHistoryCompletes(
                _shownDay(shown.nextPayment),
              ),
            ),
          ),
        FilledButton(
          onPressed: _busy || count == 0 || tooMany ? null : _add,
          child: Text(l.budgetSubscriptionHistoryAdd(count)),
        ),
      ],
    );
  }
}
