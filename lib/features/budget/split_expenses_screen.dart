import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_exception.dart';
import '../../core/api/server_since.dart';
import '../../core/budget/budget.dart';
import '../../core/budget/budget_writer.dart';
import '../../core/look/clock.dart';
import '../../core/money/money.dart';
import '../../core/providers.dart';
import '../../core/time/clock.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'budget_actions.dart';
import 'budget_providers.dart';
import 'split_expense_form_screen.dart';
import 'split_income_sheet.dart';
import 'split_members_sheets.dart';
import 'split_receipts_field.dart';
import '../../core/widgets/search_field.dart';

/// Reads the shared expenses; `null` while nobody is signed in.
final splitReaderProvider = Provider<SplitReader?>((ref) {
  final api = ref.watch(apiClientProvider);
  return api == null ? null : SplitReader(api);
});

SplitReader _reader(Ref ref) {
  final reader = ref.watch(splitReaderProvider);
  if (reader == null) throw BudgetFailure.signedOut;
  return reader;
}

/// What the person is owed and owes over the active groups.
final splitDashboardProvider = FutureProvider.autoDispose<SplitDashboard>(
  (ref) => _reader(ref).dashboard(),
);

/// The groups of the person, the archived ones for `true`.
final splitGroupsProvider = FutureProvider.autoDispose
    .family<List<SplitGroup>, bool>(
      (ref, archived) => _reader(ref).groups(archived: archived),
    );

final splitMembersProvider = FutureProvider.autoDispose
    .family<List<SplitMember>, int>(
      (ref, group) => _reader(ref).members(group),
    );

/// Who can be in a group, those in it among them.
final splitCandidatesProvider = FutureProvider.autoDispose
    .family<List<SplitCandidate>, int>(
      (ref, group) => _reader(ref).candidates(group),
    );

final splitBalancesProvider = FutureProvider.autoDispose
    .family<SplitBalances, int>((ref, group) => _reader(ref).balances(group));

final splitRecurringProvider = FutureProvider.autoDispose
    .family<List<SplitRecurring>, int>(
      (ref, group) => _reader(ref).recurring(group),
    );

/// The currencies an expense may be in, read while a form is open.
final splitMetaProvider =
    FutureProvider.autoDispose<({List<String> currencies, String fallback})>(
      (ref) => _reader(ref).meta(),
    );

/// "10,00 €", with the places the server wrote; without a sign.
String splitMoneyText(AppLocalizations l, SplitMoney money) {
  final (:minor, :digits) = money.minor;
  return formatMoney(minor.abs(), digits, money.currency, l.localeName);
}

/// Several amounts, one per currency: "10,00 € · 5,00 US$".
String _join(AppLocalizations l, Iterable<SplitMoney> amounts) =>
    amounts.map((money) => splitMoneyText(l, money)).join(' · ');

String splitGroupTypeLabel(AppLocalizations l, String type) => switch (type) {
  'household' => l.splitTypeHousehold,
  'couple' => l.splitTypeCouple,
  'travel' => l.splitTypeTravel,
  'event' => l.splitTypeEvent,
  'shopping' => l.splitTypeShopping,
  _ => l.splitTypeGeneral,
};

IconData _typeIcon(String type) => switch (type) {
  'household' => Icons.home_outlined,
  'couple' => Icons.favorite_border,
  'travel' => Icons.flight_outlined,
  'event' => Icons.celebration_outlined,
  'shopping' => Icons.shopping_cart_outlined,
  _ => Icons.group_outlined,
};

String splitMethodLabel(AppLocalizations l, String method) => switch (method) {
  'exact' => l.splitMethodExact,
  'percentage' => l.splitMethodPercentage,
  'shares' => l.splitMethodShares,
  _ => l.splitMethodEqual,
};

/// A day as the web app shows it: without the year in the running one.
String _day(DateTime date, DateTime today) =>
    date.year == today.year ? numericDayMonth(date) : numericDate(date);

String _dayText(String? text, DateTime today) {
  final date = text == null ? null : DateTime.tryParse(text);
  if (date == null) return text ?? '';
  return _day(date.isUtc ? date.toLocal() : date, today);
}

/// What a failure to read says; the page's own words without a connection.
String splitReadFailureText(AppLocalizations l, Object error) =>
    _failure(l, error);

String _failure(AppLocalizations l, Object error) =>
    budgetFailureOf(error) == BudgetFailure.offline
    ? l.splitOffline
    : budgetFailureText(l, error);

bool _gone(Object? error) =>
    error is ApiException && error.kind == ApiErrorKind.notFound;

Widget _failed(BuildContext context, Object error, VoidCallback retry) {
  final l = context.l10n;
  return Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      children: [
        Text(_failure(l, error), textAlign: TextAlign.center),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: retry, child: Text(l.retry)),
      ],
    ),
  );
}

const _waiting = Padding(
  padding: EdgeInsets.all(32),
  child: Center(child: CircularProgressIndicator()),
);

/// The groups of the person and what they are owed and owe over all
/// active ones, as the panel of the web app shows them.
class SplitExpensesScreen extends ConsumerStatefulWidget {
  const SplitExpensesScreen({super.key});

  @override
  ConsumerState<SplitExpensesScreen> createState() =>
      _SplitExpensesScreenState();
}

class _SplitExpensesScreenState extends ConsumerState<SplitExpensesScreen> {
  bool _archived = false;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref
      ..invalidate(splitDashboardProvider)
      ..invalidate(splitGroupsProvider(_archived));
    await ref.read(splitGroupsProvider(_archived).future);
  }

  /// Files a group and opens it.
  Future<void> _addGroup() async {
    final id = await context.push<int>('/more/budget/split/group');
    if (id == null || !mounted) return;
    ref
      ..invalidate(splitDashboardProvider)
      ..invalidate(splitGroupsProvider(false));
    setState(() => _archived = false);
    unawaited(context.push('/more/budget/split/$id'));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final groups = ref.watch(splitGroupsProvider(_archived));
    final dashboard = _archived ? null : ref.watch(splitDashboardProvider);
    final error = groups.error ?? dashboard?.error;
    final ready =
        groups.hasValue &&
        !groups.hasError &&
        (dashboard == null || (dashboard.hasValue && !dashboard.hasError));
    return Scaffold(
      appBar: AppBar(title: Text(l.splitTitle)),
      floatingActionButton: ref.watch(budgetMayWriteProvider)
          ? FloatingActionButton(
              tooltip: l.splitAddGroup,
              onPressed: _addGroup,
              child: const Icon(Icons.group_add_outlined),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: false, label: Text(l.splitStatusActive)),
                  ButtonSegment(
                    value: true,
                    label: Text(l.splitStatusArchived),
                  ),
                ],
                selected: {_archived},
                showSelectedIcon: false,
                onSelectionChanged: (chosen) =>
                    setState(() => _archived = chosen.single),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: TextField(
                key: const ValueKey('split group search'),
                controller: _search,
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.search,
                decoration: searchDecoration(
                  context,
                  hint: l.splitSearchGroups,
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: MaterialLocalizations.of(context)
                              .deleteButtonTooltip,
                          icon: const Icon(Icons.clear),
                          onPressed: () => setState(_search.clear),
                        ),
                ),
              ),
            ),
            if (error != null)
              _failed(context, error, () {
                ref
                  ..invalidate(splitDashboardProvider)
                  ..invalidate(splitGroupsProvider(_archived));
              })
            else if (!ready)
              _waiting
            else ...[
              if (dashboard?.value case final totals?) _totals(context, totals),
              ..._groups(context, groups.value!),
            ],
          ],
        ),
      ),
    );
  }

  Widget _totals(BuildContext context, SplitDashboard totals) {
    final l = context.l10n;
    final lines = [
      if (totals.owed.isNotEmpty)
        '${l.splitYouAreOwed} ${_join(l, totals.owed)}',
      if (totals.owing.isNotEmpty) '${l.splitYouOwe} ${_join(l, totals.owing)}',
    ];
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: ListTile(
        leading: const Icon(Icons.account_balance_wallet_outlined),
        title: Text(l.splitAllGroups),
        subtitle: Text(lines.isEmpty ? l.splitBalanced : lines.join('\n')),
      ),
    );
  }

  List<Widget> _groups(BuildContext context, List<SplitGroup> groups) {
    final l = context.l10n;
    if (groups.isEmpty) {
      return [
        EmptyState(
          icon: Icons.group_outlined,
          title: _archived
              ? l.splitEmptyArchivedTitle
              : l.splitEmptyGroupsTitle,
        ),
      ];
    }
    final found = splitGroupsMatching(groups, _search.text);
    if (found.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: EmptyState(icon: Icons.search_off, title: l.splitNothingFound),
        ),
      ];
    }
    return [
      for (final group in found)
        ListTile(
          leading: Icon(
            _typeIcon(group.type),
            color: group.color == null ? null : parseHexColor(group.color!),
          ),
          title: Text(group.name),
          subtitle: Text(splitGroupLine(l, group)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/more/budget/split/${group.id}'),
        ),
    ];
  }
}

/// "Haushalt · 2 Mitglieder"; the type is left out where it is the name.
String splitGroupLine(AppLocalizations l, SplitGroup group) {
  final type = splitGroupTypeLabel(l, group.type);
  final count = l.splitMemberCount(group.memberCount);
  return type.toLowerCase() == group.name.trim().toLowerCase()
      ? count
      : '$type · $count';
}

/// A long list read in parts.
class _Paged<T> {
  List<T>? items;
  Map<String, String>? next;
  Object? error;
  bool busy = false;

  /// Counts the reads: what an older one brings back after a newer began
  /// is dropped.
  int generation = 0;
}

/// One group: what the person is owed or owes in it, who owes whom, the
/// expenses, what each paid, the categories and what happened.
class SplitGroupScreen extends ConsumerStatefulWidget {
  const SplitGroupScreen({required this.groupId, super.key});

  final int groupId;

  @override
  ConsumerState<SplitGroupScreen> createState() => _SplitGroupScreenState();
}

class _SplitGroupScreenState extends ConsumerState<SplitGroupScreen> {
  final _expenses = _Paged<SplitExpense>();
  final _activity = _Paged<SplitActivity>();

  /// The budget category the expenses are filtered by, `none` for those
  /// without; `null` for all of them.
  String? _category;

  Future<SplitPage<SplitExpense>> _readExpenses(
    SplitReader reader,
    Map<String, String>? after,
  ) => reader.expenses(widget.groupId, after: after, category: _category);

  @override
  void initState() {
    super.initState();
    _readAll();
  }

  void _readAll() {
    _more(_expenses, _readExpenses, (e) => e.id, reset: true);
    _more(
      _activity,
      (reader, after) {
        return reader.activity(widget.groupId, after: after, limit: 12);
      },
      (a) => a.id,
      reset: true,
    );
  }

  Future<void> _more<T>(
    _Paged<T> paged,
    Future<SplitPage<T>> Function(SplitReader, Map<String, String>?) read,
    int Function(T) id, {
    bool reset = false,
  }) async {
    // Reading from the start wins over a read going on, as when the
    // filter changed.
    if (paged.busy && !reset) return;
    final reader = ref.read(splitReaderProvider);
    if (reader == null) {
      setState(() => paged.error = BudgetFailure.signedOut);
      return;
    }
    final generation = ++paged.generation;
    bool current() => mounted && generation == paged.generation;
    setState(() {
      paged.busy = true;
      paged.error = null;
    });
    try {
      final page = await read(reader, reset ? null : paged.next);
      if (!current()) return;
      setState(() {
        final before = reset ? <T>[] : paged.items ?? <T>[];
        final seen = {for (final item in before) id(item)};
        paged
          ..items = [
            ...before,
            for (final item in page.items)
              if (seen.add(id(item))) item,
          ]
          ..next = page.next;
      });
    } on Exception catch (error) {
      if (current()) setState(() => paged.error = error);
    } finally {
      if (current()) setState(() => paged.busy = false);
    }
  }

  /// Filters the expenses by [category] and reads them again.
  void _setCategory(String? category) {
    if (category == _category) return;
    setState(() {
      _category = category;
      _expenses
        ..items = null
        ..next = null
        ..error = null;
    });
    _more(_expenses, _readExpenses, (e) => e.id, reset: true);
  }

  /// The categories of the group as chips, "Alle Kategorien" first.
  Future<void> _chooseCategory(
    List<String> offered,
    String Function(String? key) label,
  ) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      final l = context.l10n;
      Widget chip(String key, String text, String? value) => ChoiceChip(
        key: ValueKey('split category $key'),
        label: Text(text),
        selected: _category == value,
        onSelected: (_) {
          Navigator.of(context).pop();
          _setCategory(value);
        },
      );
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.splitCategoryLabel,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  chip('all', l.splitAllCategories, null),
                  for (final key in offered)
                    chip(key, label(key == 'none' ? null : key), key),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );

  /// Reads all again after a change went through.
  void _written() {
    ref
      ..invalidate(splitDashboardProvider)
      ..invalidate(splitGroupsProvider(false))
      ..invalidate(splitGroupsProvider(true))
      ..invalidate(splitBalancesProvider(widget.groupId))
      ..invalidate(splitRecurringProvider(widget.groupId));
    _readAll();
  }

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Whether the person may write in [group] at all.
  bool _writable(SplitGroup group) =>
      ref.watch(budgetMayWriteProvider) && !group.archived;

  Future<void> _add(SplitGroup group) async {
    final saved = await context.push<bool>(
      '/more/budget/split/${group.id}/expense',
    );
    if (saved == true && mounted) _written();
  }

  Future<void> _edit(SplitExpense expense) async {
    final saved = await context.push<bool>(
      '/more/budget/split/${widget.groupId}/expense',
      extra: expense,
    );
    if (saved == true && mounted) _written();
  }

  Future<void> _delete(SplitExpense expense) async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.splitExpenseDeleteTitle(expense.title),
      detail: l.splitExpenseDeleteDetail,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    final writer = ref.read(budgetWriterProvider);
    final failure = writer == null
        ? BudgetWriteFailure.signedOut
        : await writer.deleteSplitExpense(expense.id);
    if (!mounted) return;
    if (failure != null) {
      _snack(splitWriteFailureText(l, failure, action: true));
      return;
    }
    _snack(l.splitDeletedNamed(expense.title));
    _written();
  }

  Future<void> _reverse(SplitActivity entry) async {
    final l = context.l10n;
    final detail = l.splitReversePaymentConfirmDetail(
      entry.payerName ?? '',
      entry.payeeName ?? '',
      entry.money == null ? '' : splitMoneyText(l, entry.money!),
    );
    final income = entry.income;
    var removeIncome = false;
    if (income == null) {
      final sure = await confirmAction(
        context,
        title: l.splitReversePaymentConfirm,
        detail: detail,
        confirm: l.splitReversePayment,
        destructive: true,
      );
      if (!sure || !mounted) return;
    } else {
      final choice = await askSplitReverse(
        context,
        detail: detail,
        income: income,
      );
      if (choice == null || !mounted) return;
      removeIncome = choice.removeIncome;
    }
    final writer = ref.read(budgetWriterProvider);
    final (:failure, :kept) = writer == null
        ? (failure: BudgetWriteFailure.signedOut, kept: false)
        : await writer.reverseSplitSettlement(
            group: widget.groupId,
            settlement: entry.settlementId!,
            income: income,
            removeIncome: removeIncome,
          );
    if (!mounted) return;
    if (failure != null) {
      _snack(splitWriteFailureText(l, failure, action: true));
      // What the list says of the income is not what the server holds.
      if (failure == BudgetWriteFailure.incomeEdited ||
          failure == BudgetWriteFailure.incomeTied) {
        _written();
      }
      return;
    }
    _snack(
      kept && income != null
          ? l.splitIncomeKept(
              income.title,
              splitMoneyText(l, income.money),
              splitDateText(income.date),
            )
          : l.splitPaymentReversedDone,
    );
    _written();
  }

  /// Offers to book [payment] as income of who received it. [justSaved]
  /// where the payment was entered a moment ago: then nothing may read as
  /// if it had failed, and money for somebody without a budget here is not
  /// suggested as the person's own.
  Future<void> _income(SplitPayment payment, {bool justSaved = false}) async {
    final l = context.l10n;
    final reader = ref.read(splitReaderProvider);
    if (reader == null) return;
    final SplitIncomeDefaults defaults;
    try {
      defaults = await reader.incomeDefaults(widget.groupId, payment.payeeId);
    } on Exception catch (error) {
      if (!mounted) return;
      _snack(
        justSaved
            ? l.splitIncomeLoadFailed(l.splitIncomeAdd, l.splitActivity)
            : _failure(l, error),
      );
      return;
    }
    if (!mounted || (justSaved && defaults.ownerId != payment.payeeId)) return;
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SplitIncomeSheet(
        group: widget.groupId,
        payment: payment,
        defaults: defaults,
      ),
    );
    if (added != true || !mounted) return;
    _snack(l.splitIncomeAdded);
    _written();
  }

  /// The whole group as a file, for the share menu of the system.
  Future<void> _export(SplitGroup group, {required bool json}) async {
    final reader = ref.read(splitReaderProvider);
    if (reader == null) return;
    await shareBudgetFile(
      context,
      ref,
      read: () => reader.export(group.id, json: json),
      name: splitExportName(group, json: json),
      mime: json ? 'application/json' : 'text/csv',
      failed: context.l10n.splitExportFailed,
    );
  }

  Future<void> _settle(
    SplitGroup group,
    SplitBalances balances,
    List<SplitMember> members,
  ) async {
    final paid = await showModalBottomSheet<SplitPayment>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SplitPaymentSheet(
        group: group,
        debts: balances.debts,
        members: members,
        me: ref.read(budgetMeProvider),
      ),
    );
    if (paid == null || !mounted) return;
    _snack(context.l10n.splitPaymentSaved);
    _written();
    // Only a server that knows the step is asked for it.
    final since = ref.read(serverSinceProvider((2, 104)).future);
    if (paid.id > 0 && await since && mounted) {
      await _income(paid, justSaved: true);
    }
  }

  Future<void> _editGroup(SplitGroup group) async {
    final id = await context.push<int>(
      '/more/budget/split/${group.id}/edit',
      extra: group,
    );
    if (id == null || !mounted) return;
    _membersChanged(group);
  }

  void _membersChanged(SplitGroup group) {
    ref
      ..invalidate(splitMembersProvider(group.id))
      ..invalidate(splitCandidatesProvider(group.id));
    _written();
  }

  /// "Mitglied hinzufügen", and from there "Gast erstellen".
  Future<void> _addMember(SplitGroup group) async {
    final l = context.l10n;
    ref.invalidate(splitCandidatesProvider(group.id));
    final result = await showModalBottomSheet<SplitAddMemberResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => SplitAddMemberSheet(group: group),
    );
    if (result == null || !mounted) return;
    var added = result.added;
    if (result.guest) {
      added = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        useSafeArea: true,
        builder: (context) => SplitGuestSheet(group: group),
      );
      if (!mounted) return;
    }
    if (added == null) return;
    _snack(l.splitMemberAdded(added));
    _membersChanged(group);
  }

  /// Archives [group] after asking or, with [restore], takes it back.
  Future<void> _archive(SplitGroup group, {bool restore = false}) async {
    final l = context.l10n;
    if (!restore) {
      final sure = await confirmAction(
        context,
        title: l.splitArchiveGroupConfirm,
        confirm: l.splitArchiveGroup,
      );
      if (!sure || !mounted) return;
    }
    final writer = ref.read(budgetWriterProvider);
    final failure = writer == null
        ? BudgetWriteFailure.signedOut
        : await writer.archiveSplitGroup(group.id, restore: restore);
    if (!mounted) return;
    if (failure != null) {
      _snack(splitWriteFailureText(l, failure, action: true));
      return;
    }
    _written();
  }

  Future<void> _deleteGroup(SplitGroup group) async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.splitDeleteGroupConfirm,
      detail: l.splitDeleteGroupConfirmDetail,
      confirm: l.splitDeleteGroup,
      destructive: true,
    );
    if (!sure || !mounted) return;
    final writer = ref.read(budgetWriterProvider);
    final failure = writer == null
        ? BudgetWriteFailure.signedOut
        : await writer.deleteSplitGroup(group.id);
    if (!mounted) return;
    if (failure != null) {
      _snack(splitWriteFailureText(l, failure, action: true));
      return;
    }
    _snack(l.splitDeletedNamed(group.name));
    ref
      ..invalidate(splitDashboardProvider)
      ..invalidate(splitGroupsProvider(false))
      ..invalidate(splitGroupsProvider(true));
    if (context.canPop()) context.pop();
  }

  /// Opens the form for a new recurring expense or, with [series], for it.
  Future<void> _series(SplitGroup group, [SplitRecurring? series]) async {
    final saved = await context.push<bool>(
      '/more/budget/split/${group.id}/recurring',
      extra: series,
    );
    if (saved == true && mounted) _written();
  }

  /// Pauses [series] or lets it run again; asks first where dates were
  /// missed in the pause.
  Future<void> _toggle(SplitRecurring series) async {
    final l = context.l10n;
    String? missed;
    if (series.paused) {
      missed = 'skip';
      if (series.missedCount > 0) {
        missed = await askSplitMissed(
          context,
          title: l.splitRecurringMissedQuestion,
          detail: l.splitRecurringMissedDetail(
            series.missedCount,
            splitDateText(series.nextRun),
          ),
          skip: l.splitRecurringMissedSkip(splitDateText(series.resumeDate)),
          book: l.splitRecurringMissedBook(splitDateText(series.nextRun)),
        );
        if (missed == null || !mounted) return;
      }
    }
    final writer = ref.read(budgetWriterProvider);
    final failure = writer == null
        ? BudgetWriteFailure.signedOut
        : await writer.toggleSplitRecurring(series.id, missed: missed);
    if (!mounted) return;
    if (failure != null) {
      _snack(splitWriteFailureText(l, failure, action: true));
      return;
    }
    _written();
  }

  Future<void> _refresh() async {
    ref
      ..invalidate(splitGroupsProvider(false))
      ..invalidate(splitGroupsProvider(true))
      ..invalidate(splitMembersProvider(widget.groupId))
      ..invalidate(splitBalancesProvider(widget.groupId))
      ..invalidate(splitRecurringProvider(widget.groupId));
    _readAll();
    await ref.read(splitBalancesProvider(widget.groupId).future);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final id = widget.groupId;
    final active = ref.watch(splitGroupsProvider(false));
    SplitGroup? find(List<SplitGroup>? groups) =>
        groups?.where((g) => g.id == id).firstOrNull;
    var group = find(active.value);
    final archived = group == null && active.hasValue && !active.hasError
        ? ref.watch(splitGroupsProvider(true))
        : null;
    group ??= find(archived?.value);
    final balances = ref.watch(splitBalancesProvider(id));
    final members = ref.watch(splitMembersProvider(id));
    final lookedEverywhere =
        archived != null && archived.hasValue && !archived.hasError;
    final gone =
        (group == null && lookedEverywhere) ||
        _gone(balances.error) ||
        _gone(members.error);
    final error = active.error ?? archived?.error ?? balances.error;
    final runs =
        group != null &&
        !gone &&
        group.runs &&
        ref.watch(budgetMayWriteProvider);
    final manages = runs && !group.archived;
    // Whoever may read a group may take it along, an archived one too.
    final exports = ref.watch(serverSinceProvider((2, 104))).value ?? false;
    return Scaffold(
      appBar: AppBar(
        title: Text(group?.name ?? l.splitTitle),
        actions: [
          if (group != null && !gone && (manages || exports))
            PopupMenuButton<String>(
              tooltip: l.more,
              onSelected: (action) => switch (action) {
                'member' => _addMember(group!),
                'edit' => _editGroup(group!),
                'archive' => _archive(group!),
                'csv' => _export(group!, json: false),
                'json' => _export(group!, json: true),
                _ => _deleteGroup(group!),
              },
              itemBuilder: (context) => [
                if (manages) ...[
                  PopupMenuItem(value: 'member', child: Text(l.splitAddMember)),
                  PopupMenuItem(value: 'edit', child: Text(l.splitEditGroup)),
                ],
                if (exports) ...[
                  PopupMenuItem(value: 'csv', child: Text(l.splitExportCsv)),
                  PopupMenuItem(value: 'json', child: Text(l.splitExportJson)),
                ],
                if (manages) ...[
                  PopupMenuItem(
                    value: 'archive',
                    child: Text(l.splitArchiveGroup),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(l.splitDeleteGroup),
                  ),
                ],
              ],
            ),
        ],
      ),
      floatingActionButton:
          group != null && !gone && error == null && _writable(group)
          ? FloatingActionButton(
              tooltip: l.splitAddExpense,
              onPressed: () => _add(group!),
              child: const Icon(Icons.add),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          // Room below the last row, so that the button does not cover it.
          padding: const EdgeInsets.only(bottom: 96),
          children: gone
              ? [
                  EmptyState(
                    icon: Icons.group_off_outlined,
                    title: l.splitGroupGone,
                  ),
                ]
              : error != null
              ? [
                  _failed(context, error, () {
                    ref
                      ..invalidate(splitGroupsProvider(false))
                      ..invalidate(splitGroupsProvider(true))
                      ..invalidate(splitMembersProvider(id))
                      ..invalidate(splitBalancesProvider(id));
                    _readAll();
                  }),
                ]
              : group == null || balances.value == null
              ? const [_waiting]
              : _parts(context, group, balances.value!, members.value),
        ),
      ),
    );
  }

  List<Widget> _parts(
    BuildContext context,
    SplitGroup group,
    SplitBalances balances,
    List<SplitMember>? members,
  ) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final me = ref.watch(budgetMeProvider);
    final today = ref.watch(clockProvider);
    final categories = ref.watch(budgetHeldProvider).categories;
    String category(String? key) =>
        budgetCategoryLabel(l, categories, key ?? '');
    // What the group has expenses in, as the web app offers them; the one
    // chosen even where it has none any more.
    final offered = <String>{
      for (final item in balances.categories)
        item.category.isEmpty ? 'none' : item.category,
      ?_category,
    }.toList();
    String debt(SplitDebt debt) => debt.fromId == me
        ? l.splitDebtYouOwe(debt.toName)
        : debt.toId == me
        ? l.splitDebtOwesYou(debt.fromName)
        : l.splitDebtOwes(debt.fromName, debt.toName);
    final hint = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return [
      Card(
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: ListTile(
          leading: Icon(_typeIcon(group.type)),
          title: Text(
            splitOwnBalance(l, group, balances, me),
            style: theme.textTheme.titleMedium,
          ),
        ),
      ),
      ListTile(
        title: Text(
          [
            splitGroupTypeLabel(l, group.type),
            if (group.archived) l.splitStatusArchived,
          ].join(' · '),
        ),
        subtitle: Text(
          [
            group.description ?? l.splitGroupDefaultDescription,
            if (members != null && members.isNotEmpty)
              '${l.splitMembers}: ${members.map((m) => switch (m.role) {
                'admin' => '${m.name} (${l.splitRoleAdmin})',
                'guest' => '${m.name} (${l.splitRoleGuest})',
                _ => m.name,
              }).join(', ')}',
          ].join('\n'),
        ),
      ),
      if (group.archived && group.runs && ref.watch(budgetMayWriteProvider))
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              onPressed: () => _archive(group, restore: true),
              icon: const Icon(Icons.unarchive_outlined),
              label: Text(l.splitRestoreGroup),
            ),
          ),
        ),
      SectionHeader(
        l.splitBalances,
        trailing:
            _writable(group) &&
                members != null &&
                // A filter may hide what there is to settle.
                ((_expenses.items?.isNotEmpty ?? false) || _category != null)
            ? TextButton(
                onPressed: () => _settle(group, balances, members),
                child: Text(l.splitSettle),
              )
            : null,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
        child: Text(l.splitSimplified, style: hint),
      ),
      if (balances.debts.isEmpty)
        ListTile(title: Text(l.splitNoBalances))
      else
        for (final item in balances.debts)
          ListTile(
            title: Text(debt(item)),
            trailing: Text(
              splitMoneyText(l, item.money),
              style: theme.textTheme.titleSmall,
            ),
          ),
      SectionHeader(
        l.splitRecentExpenses,
        trailing: offered.length < 2 && _category == null
            ? null
            : IconButton(
                key: const ValueKey('split category filter'),
                tooltip: _category == null
                    ? l.splitCategoryFilter
                    : '${l.splitCategoryFilter}: '
                          '${category(_category == 'none' ? null : _category)}',
                isSelected: _category != null,
                onPressed: () => _chooseCategory(offered, category),
                icon: ExcludeSemantics(
                  child: Badge(
                    isLabelVisible: _category != null,
                    smallSize: 8,
                    child: const Icon(Icons.filter_list),
                  ),
                ),
              ),
      ),
      ..._list(
        context,
        _expenses,
        empty: _category == null
            ? l.splitNoExpenses
            : l.splitNoExpensesInCategory,
        row: (expense) => ListTile(
          title: Text(expense.title),
          subtitle: Text(
            [
              if (expense.payerName case final payer?) l.splitPaidByName(payer),
              _dayText(expense.date, today),
              category(expense.budgetCategory),
              if (expense.attachments > 0)
                l.splitReceiptsAttached(expense.attachments),
            ].join(' · '),
          ),
          trailing: Text(
            splitMoneyText(l, expense.money),
            style: theme.textTheme.titleSmall,
          ),
          onTap: () => _showExpense(context, group, expense, category),
        ),
        more: () => _more(_expenses, _readExpenses, (e) => e.id),
      ),
      if (balances.members.isNotEmpty) ...[
        SectionHeader(l.splitTotalsByMember),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text(l.splitTotalsByMemberHint, style: hint),
        ),
        for (final item in balances.members)
          ListTile(
            title: Text(item.name),
            subtitle: Text(l.splitOwnShare(splitMoneyText(l, item.share))),
            trailing: Text(
              splitMoneyText(l, item.paid),
              style: theme.textTheme.titleSmall,
            ),
          ),
      ],
      if (balances.categories.isNotEmpty) ...[
        SectionHeader(l.splitTotalsByCategory),
        for (final item in balances.categories)
          ListTile(
            title: Text(category(item.category)),
            trailing: Text(
              splitMoneyText(l, item.total),
              style: theme.textTheme.titleSmall,
            ),
          ),
      ],
      SectionHeader(
        l.splitRecurringTitle,
        trailing: _writable(group) && members != null
            ? TextButton(onPressed: () => _series(group), child: Text(l.add))
            : null,
      ),
      ..._recurring(context, group, members, category),
      SectionHeader(l.splitActivity),
      ..._list(
        context,
        _activity,
        empty: l.splitNoActivity,
        row: (entry) {
          final struck =
              entry.reversed ||
              (entry.expenseDeleted && entry.type != 'expense_deleted');
          final detail = splitActivityDetail(l, entry);
          return ListTile(
            title: Text(
              [
                splitActivityLabel(l, entry.type),
                if (entry.reversed)
                  l.splitPaymentReversed
                else if (struck)
                  l.splitExpenseDeleted,
              ].join(' · '),
              style: struck
                  ? const TextStyle(decoration: TextDecoration.lineThrough)
                  : null,
            ),
            subtitle: _withIncome(
              group,
              entry,
              [
                ?detail,
                '${entry.actorName ?? l.splitSystem} · '
                    '${_dayText(entry.createdAt, today)}',
                if (entry.income case final income?)
                  income.edited
                      ? l.splitIncomeLinkedEdited
                      : l.splitIncomeLinked
                else if (entry.incomeHidden)
                  l.splitIncomeLinked,
              ].join('\n'),
            ),
            trailing:
                entry.canReverse &&
                    !entry.reversed &&
                    entry.settlementId != null &&
                    _writable(group)
                ? TextButton(
                    onPressed: () => _reverse(entry),
                    child: Text(l.splitReversePayment),
                  )
                : null,
          );
        },
        more: () => _more(_activity, (reader, after) {
          return reader.activity(widget.groupId, after: after, limit: 12);
        }, (a) => a.id),
      ),
    ];
  }

  /// What an entry of the history says, and below it, where the payment it
  /// is about can become income, the way there.
  Widget _withIncome(SplitGroup group, SplitActivity entry, String text) {
    final l = context.l10n;
    final id = entry.settlementId;
    final money = entry.money;
    if (!entry.canAddIncome ||
        id == null ||
        money == null ||
        !_writable(group)) {
      return Text(text);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text),
        TextButton.icon(
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          onPressed: () => _income(
            SplitPayment(
              id: id,
              money: money,
              payeeId: entry.payeeId,
              payerName: entry.payerName ?? '',
              payeeName: entry.payeeName ?? '',
            ),
          ),
          icon: const Icon(Icons.savings_outlined, size: 18),
          label: Text(l.splitIncomeAdd),
        ),
      ],
    );
  }

  List<Widget> _recurring(
    BuildContext context,
    SplitGroup group,
    List<SplitMember>? members,
    String Function(String?) category,
  ) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final rows = ref.watch(splitRecurringProvider(group.id));
    if (rows.error case final error? when !rows.isLoading) {
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
          child: Text(
            _failure(l, error),
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: OutlinedButton(
            onPressed: () => ref.invalidate(splitRecurringProvider(group.id)),
            child: Text(l.retry),
          ),
        ),
      ];
    }
    final list = rows.value;
    if (list == null) return const [_waiting];
    if (list.isEmpty) return [ListTile(title: Text(l.splitRecurringEmpty))];
    final writable = _writable(group);
    return [
      for (final series in list)
        ListTile(
          title: Text(series.title),
          subtitle: Text(
            [
              splitFrequencyLabel(l, series.frequency),
              if (series.paused)
                l.splitRecurringPaused
              else
                '${l.splitRecurringNextDate}: '
                    '${splitDateText(series.nextRun)}',
              ?splitRecurringReason(l, series.blockedReason),
              if (series.failing) l.splitRecurringFailing,
            ].join('\n'),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                splitMoneyText(l, series.money),
                style: theme.textTheme.titleSmall,
              ),
              if (writable && series.canEdit)
                IconButton(
                  tooltip: series.paused
                      ? l.splitRecurringResume
                      : l.splitRecurringPause,
                  icon: Icon(
                    series.paused
                        ? Icons.play_arrow_outlined
                        : Icons.pause_outlined,
                  ),
                  onPressed: () => _toggle(series),
                ),
            ],
          ),
          onTap: writable && series.canEdit && members != null
              ? () => _series(group, series)
              : () => _showSeries(context, series, members, category),
        ),
    ];
  }

  void _showSeries(
    BuildContext context,
    SplitRecurring series,
    List<SplitMember>? members,
    String Function(String?) category,
  ) {
    final l = context.l10n;
    final names = {
      for (final m in members ?? <SplitMember>[]) m.userId: m.name,
    };
    final state = [
      if (series.paused) l.splitRecurringPaused,
      ?splitRecurringReason(l, series.blockedReason),
      if (series.failing) l.splitRecurringFailing,
    ].join(' · ');
    String value(String text) => switch (series.method) {
      'percentage' => '$text %',
      'exact' => '$text ${series.money.currency}',
      _ => text,
    }.replaceAll('.', ',');
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) {
        final theme = Theme.of(context);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(series.title, style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                splitMoneyText(l, series.money),
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              if (series.payerName case final payer?)
                Text(l.splitPaidByName(payer)),
              Text(
                '${l.splitInterval}: '
                '${splitFrequencyLabel(l, series.frequency)}',
              ),
              if (!series.paused)
                Text(
                  '${l.splitRecurringNextDate}: '
                  '${splitDateText(series.nextRun)}',
                ),
              if (state.isNotEmpty) Text('${l.splitStatus}: $state'),
              Text('${l.splitCategory}: ${category(series.budgetCategory)}'),
              Text('${l.splitMethod}: ${splitMethodLabel(l, series.method)}'),
              if (series.participants.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(l.splitParticipants, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                for (final user in series.participants)
                  Text(switch (series.values[user]) {
                    final text? => '${names[user] ?? ''}: ${value(text)}',
                    null => names[user] ?? '',
                  }),
              ],
              if (series.description case final notes?) ...[
                const SizedBox(height: 16),
                Text(l.splitNotes, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(notes),
              ],
            ],
          ),
        );
      },
    );
  }

  List<Widget> _list<T>(
    BuildContext context,
    _Paged<T> paged, {
    required String empty,
    required Widget Function(T) row,
    required VoidCallback more,
  }) {
    final l = context.l10n;
    final items = paged.items;
    return [
      if (items == null && paged.error == null)
        _waiting
      else if (items != null && items.isEmpty)
        ListTile(title: Text(empty))
      else if (items != null)
        for (final item in items) row(item),
      if (paged.error case final error?)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
          child: Text(
            _failure(l, error),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      if (items == null && paged.error != null || paged.next != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: OutlinedButton(
            onPressed: paged.busy
                ? null
                : items == null
                ? _readAll
                : more,
            child: Text(items == null ? l.retry : l.splitLoadMore),
          ),
        ),
    ];
  }

  void _showExpense(
    BuildContext context,
    SplitGroup group,
    SplitExpense expense,
    String Function(String?) category,
  ) {
    final l = context.l10n;
    final today = ref.read(clockProvider);
    final me = ref.read(budgetMeProvider);
    final mayChange =
        ref.read(budgetMayWriteProvider) &&
        !group.archived &&
        (expense.createdBy == me || group.runs);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) {
        final theme = Theme.of(context);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          // As wide as the sheet, so that the lines start at its edge.
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(expense.title, style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                splitMoneyText(l, expense.money),
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              if (expense.payerName case final payer?)
                Text(l.splitPaidByName(payer)),
              Text('${l.splitDate}: ${_dayText(expense.date, today)}'),
              Text('${l.splitCategory}: ${category(expense.budgetCategory)}'),
              Text('${l.splitMethod}: ${splitMethodLabel(l, expense.method)}'),
              if (expense.shares.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(l.splitParticipants, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                for (final share in expense.shares)
                  Text('${share.name}: ${splitMoneyText(l, share.money)}'),
              ],
              if (expense.description case final notes?) ...[
                const SizedBox(height: 16),
                Text(l.splitNotes, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(notes),
              ],
              if (expense.receipts.isNotEmpty) ...[
                const SizedBox(height: 16),
                SplitReceiptsList(receipts: expense.receipts),
              ] else if (expense.attachments > 0) ...[
                const SizedBox(height: 16),
                Text(l.splitReceiptsAttached(expense.attachments)),
              ],
              if (mayChange) ...[
                const SizedBox(height: 24),
                FilledButton.tonal(
                  onPressed: () {
                    Navigator.of(context).pop();
                    _edit(expense);
                  },
                  child: Text(l.budgetEdit),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    _delete(expense);
                  },
                  child: Text(l.delete),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Why the server does not book a recurring expense, in words.
String? splitRecurringReason(AppLocalizations l, String? reason) =>
    switch (reason) {
      'split_invalid' => l.splitRecurringReasonSplitInvalid,
      'not_a_member' => l.splitRecurringReasonNotAMember,
      'former_member' => l.splitRecurringReasonFormerMember,
      _ => null,
    };

/// What the person is owed or owes in [group], as the card of the web app
/// says it: the one debt by name where there is only one and it is theirs.
String splitOwnBalance(
  AppLocalizations l,
  SplitGroup group,
  SplitBalances balances,
  int? me,
) {
  if (balances.debts case [final debt]
      when debt.fromId == me || debt.toId == me) {
    final amount = splitMoneyText(l, debt.money);
    return debt.fromId == me
        ? '${l.splitDebtYouOwe(debt.toName)} $amount'
        : '${l.splitDebtOwesYou(debt.fromName)} $amount';
  }
  final mine = [
    for (final net in balances.nets)
      if (net.userId == me && !net.net.isZero) net.net,
  ];
  final owed = mine.where((net) => !net.isNegative);
  final owing = mine.where((net) => net.isNegative);
  return [
    if (owed.isNotEmpty)
      '${l.splitYouAreOwedInGroup(group.name)} ${_join(l, owed)}',
    if (owing.isNotEmpty)
      '${l.splitYouOweInGroup(group.name)} ${_join(l, owing)}',
    if (mine.isEmpty) l.splitBalancedInGroup(group.name),
  ].join('\n');
}

String splitActivityLabel(AppLocalizations l, String type) => switch (type) {
  'group_created' => l.splitActGroupCreated,
  'group_updated' => l.splitActGroupUpdated,
  'group_archived' => l.splitActGroupArchived,
  'group_unarchived' => l.splitActGroupUnarchived,
  'member_added' => l.splitActMemberAdded,
  'member_removed' => l.splitActMemberRemoved,
  'guest_created' => l.splitActGuestCreated,
  'expense_created' => l.splitActExpenseCreated,
  'expense_edited' => l.splitActExpenseEdited,
  'expense_deleted' => l.splitActExpenseDeleted,
  'comment_added' => l.splitActCommentAdded,
  'payment_registered' => l.splitActPaymentRegistered,
  'payment_reversed' => l.splitActPaymentReversed,
  'recurring_created' => l.splitActRecurringCreated,
  'recurring_paused' => l.splitActRecurringPaused,
  'recurring_auto_paused' => l.splitActRecurringAutoPaused,
  'recurring_resumed' => l.splitActRecurringResumed,
  'recurring_generated' => l.splitActRecurringGenerated,
  'recurring_edited' => l.splitActRecurringEdited,
  'recurring_deleted' => l.splitActRecurringDeleted,
  'ledger_restored' => l.splitActLedgerRestored,
  'ledger_removed' => l.splitActLedgerRemoved,
  _ => type,
};

const _titled = {
  'expense_created',
  'expense_edited',
  'expense_deleted',
  'comment_added',
  'recurring_created',
  'recurring_generated',
  'recurring_auto_paused',
  'recurring_edited',
  'recurring_deleted',
  'ledger_restored',
  'ledger_removed',
};

/// The line under an entry: who paid whom for a payment, the title and
/// amount for an expense; `null` for the rest.
String? splitActivityDetail(AppLocalizations l, SplitActivity entry) {
  if (entry.type == 'payment_registered') {
    final money = entry.money;
    if (entry.payerName == null || entry.payeeName == null || money == null) {
      return null;
    }
    return l.splitPaymentDetail(
      entry.payerName!,
      entry.payeeName!,
      splitMoneyText(l, money),
    );
  }
  if (!_titled.contains(entry.type)) return null;
  final title = entry.metadata['title'];
  final money = SplitMoney.of(
    entry.metadata['amount'],
    entry.metadata['currency'],
  );
  final parts = [
    if (title is String && title.trim().isNotEmpty) title,
    if (money != null) splitMoneyText(l, money),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}
