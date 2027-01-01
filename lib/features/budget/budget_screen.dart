import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/server_since.dart';
import '../../core/budget/budget.dart';
import '../../core/db/database.dart' show MemberRow;
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/time/clock.dart';
import '../../core/widgets/area_scaffold.dart';
import '../../core/widgets/common.dart';
import 'budget_conversion_note.dart';
import 'budget_entry_sheet.dart';
import 'budget_actions.dart';
import 'budget_providers.dart';
import '../../l10n/app_localizations.dart';
import '../tasks/tasks_screen.dart' show membersProvider;

/// "Budget": one month with its sums and entries.
class BudgetScreen extends ConsumerWidget {
  const BudgetScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final mayWrite = ref.watch(budgetMayWriteProvider);
    return AreaScaffold(
      floatingActionButton: mayWrite
          ? FloatingActionButton(
              tooltip: l.budgetNew,
              onPressed: () => context.push('/more/budget/new'),
              child: const Icon(Icons.add),
            )
          : null,
      module: budgetArea,
      title: l.moduleBudget,
      menu: [
        (
          label: l.budgetAccounts,
          onTap: () => context.push('/more/budget/accounts'),
        ),
        (
          label: l.budgetSearch,
          onTap: () => context.push('/more/budget/search'),
        ),
        (label: l.budgetPlan, onTap: () => context.push('/more/budget/plan')),
        (
          label: l.budgetCategories,
          onTap: () => context.push('/more/budget/categories'),
        ),
        (label: l.budgetLoans, onTap: () => context.push('/more/budget/loans')),
        (
          label: l.budgetSubscriptions,
          onTap: () => context.push('/more/budget/subscriptions'),
        ),
        (label: l.splitTitle, onTap: () => context.push('/more/budget/split')),
        (label: l.budgetStats, onTap: () => context.push('/more/budget/stats')),
        if (mayWrite &&
            (ref.watch(serverSinceProvider((2, 104))).value ?? false))
          (
            label: l.budgetImportTitle,
            onTap: () => context.push('/more/budget/import'),
          ),
        (label: l.budgetExport, onTap: () => exportBudgetMonth(context, ref)),
        (
          label: l.budgetExportRange,
          onTap: () => exportBudgetRange(context, ref),
        ),
      ],
      builder: (context) => const BudgetMonthView(),
    );
  }
}

/// The month shown, its sums and entries. The running month comes from the
/// device, the others are read while they are shown.
class BudgetMonthView extends ConsumerStatefulWidget {
  const BudgetMonthView({this.account, super.key});

  /// The account whose entries alone are shown; read with a connection
  /// only.
  final int? account;

  @override
  ConsumerState<BudgetMonthView> createState() => _BudgetMonthViewState();
}

class _BudgetMonthViewState extends ConsumerState<BudgetMonthView> {
  /// The month of a statement, `YYYY-MM`; `null` for the one the device
  /// holds. The budget page keeps its month in [budgetShownMonthProvider],
  /// where its menu finds it.
  String? _month;

  /// The category the list is narrowed to.
  String? _category;

  /// The subcategory of [_category] the list is narrowed to: its key, or
  /// `''` for the entries without one; `null` for all.
  String? _sub;

  /// The one responsible the list is narrowed to. Kept over a change of
  /// month, as in the web app, with the name it had: a month that names
  /// them nowhere still labels the chip.
  BudgetPerson? _person;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final held = ref.watch(budgetHeldProvider);
    final personal = ref.watch(budgetModeProvider).value == 'personal';
    final scope = ref.watch(budgetScopeProvider);
    final current =
        held.month?.month ??
        budgetMonthOf(ref.watch(clockProvider), held.startDay);
    final account = widget.account;
    final month =
        (account == null ? ref.watch(budgetShownMonthProvider) : _month) ??
        current;
    final heldMonth = held.month;
    final AsyncValue<BudgetMonth> shown = account != null
        ? ref.watch(budgetAccountMonthProvider((month, scope, account)))
        : heldMonth != null &&
              heldMonth.month == month &&
              heldMonth.scope == scope
        ? AsyncData(heldMonth)
        : ref.watch(budgetMonthProvider((month, scope)));

    void go(String? to) {
      final shown = to == current ? null : to;
      if (account == null) {
        ref.read(budgetShownMonthProvider.notifier).set(shown);
      }
      setState(() {
        _month = shown;
        _category = null;
        _sub = null;
      });
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        if (personal && account == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SegmentedButton<BudgetScope>(
              segments: [
                ButtonSegment(
                  value: BudgetScope.mine,
                  label: Text(l.budgetScopeMine),
                ),
                ButtonSegment(
                  value: BudgetScope.household,
                  label: Text(l.budgetScopeHousehold),
                ),
              ],
              selected: {scope ?? BudgetScope.mine},
              onSelectionChanged: (choice) {
                setState(() {
                  _category = null;
                  _sub = null;
                });
                chooseBudgetScope(ref, choice.first);
              },
            ),
          ),
        BudgetMonthBar(
          month: month,
          startDay: shown.value?.summary.startDay ?? held.startDay,
          onPrevious: () => go(budgetMonthShift(month, -1)),
          onNext: () => go(budgetMonthShift(month, 1)),
          onCurrent: month == current ? null : () => go(null),
        ),
        ...switch (shown) {
          AsyncData(:final value) => _monthParts(
            context,
            value,
            held,
            // What the month before came to; no word where it cannot be read.
            (account != null
                    ? ref.watch(
                        budgetAccountMonthProvider((
                          budgetMonthShift(month, -1),
                          scope,
                          account,
                        )),
                      )
                    : ref.watch(
                        budgetMonthProvider((
                          budgetMonthShift(month, -1),
                          scope,
                        )),
                      ))
                .value
                ?.summary,
          ),
          AsyncError(:final error) => [
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Text(
                    // The device holds no statement: its running month is
                    // no help here.
                    account != null &&
                            budgetFailureOf(error) == BudgetFailure.offline
                        ? l.budgetAccountStatementOffline
                        : budgetFailureText(l, error),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => account != null
                        ? ref.invalidate(
                            budgetAccountMonthProvider((month, scope, account)),
                          )
                        : ref.invalidate(budgetMonthProvider((month, scope))),
                    child: Text(l.retry),
                  ),
                ],
              ),
            ),
          ],
          _ => [
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
        },
      ],
    );
  }

  List<Widget> _monthParts(
    BuildContext context,
    BudgetMonth month,
    BudgetHeld held,
    BudgetSummary? previous,
  ) {
    final l = context.l10n;
    final present = <String>[];
    for (final entry in month.entries) {
      if (!present.contains(entry.category)) present.add(entry.category);
    }
    final category = present.contains(_category) ? _category : null;
    final person = _person;
    // A category in several subcategories shows what each comes to and
    // lets the list be narrowed to one.
    final subs = category == null
        ? const <SubcategorySum>[]
        : subcategorySums(
            month.entries,
            category,
            cents: (entry) => held.householdCents(entry) ?? 0,
          );
    final subShown = subs.length > 1;
    final sub = subShown && subs.any((row) => (row.key ?? '') == _sub)
        ? _sub
        : null;
    final byAmount = ref.watch(budgetSortAmountProvider).value ?? false;
    final narrowed = [
      for (final entry in month.entries)
        if ((category == null || entry.category == category) &&
            (sub == null || inSubcategory(entry, sub.isEmpty ? null : sub)) &&
            (person == null ||
                entry.responsible.any((someone) => someone.id == person.id)))
          entry,
    ];
    final entries = byAmount ? sortLedgerByAmount(narrowed) : narrowed;
    final currency = ref.watch(householdCurrencyProvider).value ?? 'EUR';
    final anyResponsible = month.entries.any(
      (entry) => entry.responsible.isNotEmpty,
    );
    final grouped = ref.watch(budgetGroupResponsibleProvider).value ?? false;
    final members = [
      for (final member in ref.watch(membersProvider).value ?? <MemberRow>[])
        member.id,
    ];
    Widget tile(BudgetEntry entry) => BudgetEntryTile(
      entry: entry,
      onTap: () => showBudgetEntrySheet(
        context,
        entry,
        onPerson: (person) => setState(() => _person = person),
      ),
    );
    return [
      _SummaryCard(summary: month.summary, previous: previous),
      if (anyResponsible || person != null || month.entries.length > 1)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: [
              if (month.entries.length > 1)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    key: const ValueKey('budget sort amount'),
                    avatar: const Icon(Icons.sort),
                    label: Text(l.budgetSortAmount),
                    tooltip: l.budgetSortLabel,
                    selected: byAmount,
                    showCheckmark: false,
                    onSelected: (on) =>
                        setBudgetSwitch(ref, budgetSortAmountKey, on: on),
                  ),
                ),
              if (anyResponsible)
                FilterChip(
                  key: const ValueKey('budget group responsible'),
                  avatar: const Icon(Icons.people_outline),
                  label: Text(l.budgetGroupByResponsible),
                  selected: grouped,
                  showCheckmark: false,
                  onSelected: (on) =>
                      setBudgetSwitch(ref, budgetGroupResponsibleKey, on: on),
                ),
              if (person != null) ...[
                const SizedBox(width: 8),
                InputChip(
                  key: const ValueKey('budget responsible filter'),
                  avatar: budgetPersonCircle(person),
                  label: Text(person.name),
                  deleteButtonTooltipMessage: l.budgetClearResponsibleFilter,
                  onDeleted: () => setState(() => _person = null),
                ),
              ],
            ],
          ),
        ),
      if (present.length > 1)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              for (final key in [null, ...present])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(
                      key == null
                          ? l.budgetAllCategories
                          : budgetCategoryLabel(l, held.categories, key),
                    ),
                    selected: key == category,
                    onSelected: (_) => setState(() {
                      _category = key;
                      _sub = null;
                    }),
                  ),
                ),
            ],
          ),
        ),
      if (subShown)
        SingleChildScrollView(
          key: const ValueKey('budget subcategories'),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(l.budgetSubAll),
                  selected: sub == null,
                  onSelected: (_) => setState(() => _sub = null),
                ),
              ),
              for (final row in subs)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    key: ValueKey('budget sub ${row.key ?? ''}'),
                    label: Text(
                      '${row.key == null ? l.budgetSubNone : held.categories[category]?.subcategories[row.key] ?? row.key!} · '
                      '${_subSum(l, held, month, category!, row, currency)}',
                    ),
                    selected: sub == (row.key ?? ''),
                    onSelected: (_) => setState(() => _sub = row.key ?? ''),
                  ),
                ),
            ],
          ),
        ),
      if (entries.isEmpty)
        Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            person != null
                ? l.budgetFilterEmptyTitle(person.name)
                : l.budgetMonthEmpty,
            textAlign: TextAlign.center,
          ),
        )
      else if (grouped && anyResponsible)
        for (final group in groupBudgetByResponsible(
          entries,
          order: members,
        )) ...[
          ListTile(
            dense: true,
            leading: group.person == null
                ? const Icon(Icons.person_off_outlined)
                : budgetPersonCircle(group.person!, radius: 14),
            title: Text(
              group.person?.name ?? l.budgetResponsibleNobody,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            trailing: Text('${group.entries.length}'),
          ),
          for (final entry in group.entries) tile(entry),
        ]
      else
        for (final entry in entries) tile(entry),
    ];
  }
}

/// The month shown, with the way to the one before, the one after and the
/// running one.
class BudgetMonthBar extends StatelessWidget {
  const BudgetMonthBar({
    super.key,
    required this.month,
    this.startDay = budgetFirstDay,
    required this.onPrevious,
    required this.onNext,
    required this.onCurrent,
  });

  final String month;

  /// The day the months start on. Where it is not the first, the days the
  /// month covers stand below its name.
  final int startDay;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback? onCurrent;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final label = DateFormat.yMMMM(l.localeName).format(budgetMonthDate(month));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          IconButton(
            tooltip: l.budgetPreviousMonth,
            onPressed: onPrevious,
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: BudgetMonthName(
              label,
              days: startDay == budgetFirstDay
                  ? null
                  : budgetMonthDays(month, startDay),
            ),
          ),
          if (onCurrent != null)
            IconButton(
              tooltip: l.budgetThisMonth,
              onPressed: onCurrent,
              icon: const Icon(Icons.today_outlined),
            ),
          IconButton(
            tooltip: l.budgetNextMonth,
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}

/// The name of a month (or a year), with the [days] it covers below where
/// they are not those of the calendar.
class BudgetMonthName extends StatelessWidget {
  const BudgetMonthName(this.label, {super.key, this.days});

  final String label;
  final BudgetDays? days;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        if (days case (:final first, :final last))
          Text(
            '${numericDate(first)} – ${numericDate(last)}',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

/// What [row] comes to: the sum in [currency], and next to it what no rate
/// puts into it.
String _subSum(
  AppLocalizations l,
  BudgetHeld held,
  BudgetMonth month,
  String category,
  SubcategorySum row,
  String currency,
) {
  final lacking = <String, int>{};
  var count = 0;
  for (final entry in month.entries) {
    if (entry.category != category || !inSubcategory(entry, row.key)) continue;
    if (held.householdCents(entry) != null) continue;
    final own = held.currencyOf(entry.accountId) ?? currency;
    lacking[own] = (lacking[own] ?? 0) + entry.cents;
    count++;
  }
  return [
    if (count < row.count)
      budgetAmountText(row.cents, currency, l.localeName, sign: true),
    for (final MapEntry(key: own, value: cents) in lacking.entries)
      budgetAmountText(cents, own, l.localeName, sign: true),
  ].join(' · ');
}

class _SummaryCard extends ConsumerWidget {
  const _SummaryCard({required this.summary, this.previous});

  final BudgetSummary summary;

  /// The month before, where it could be read.
  final BudgetSummary? previous;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final currency = ref.watch(householdCurrencyProvider).value ?? 'EUR';
    String money(int cents, {bool sign = false}) =>
        budgetAmountText(cents, currency, l.localeName, sign: sign);

    Widget figure(String label, String value, {Color? color}) => Expanded(
      child: Semantics(
        container: true,
        child: Column(
          children: [
            Text(label, style: theme.textTheme.labelMedium),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );

    String monthName(String month) =>
        DateFormat.MMM(l.localeName).format(DateTime.parse('$month-01'));

    String trend(int now, int before, String month) {
      final name = monthName(month);
      return now == before
          ? l.budgetTrendSame(name)
          : l.budgetTrendDelta(money(now - before, sign: true), name);
    }

    final pending = summary.pendingIncome + summary.pendingExpenses;
    final expensesOnly = ref.watch(budgetExpensesOnlyProvider).value ?? false;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilterChip(
                key: const ValueKey('budget expenses only'),
                avatar: const Icon(Icons.receipt_long_outlined),
                label: Text(l.budgetExpensesOnly),
                tooltip: l.budgetExpensesOnlyHint,
                selected: expensesOnly,
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                onSelected: (on) =>
                    setBudgetSwitch(ref, budgetExpensesOnlyKey, on: on),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (!expensesOnly)
                  figure(
                    l.budgetIncome,
                    money(summary.income),
                    color: theme.colorScheme.primary,
                  ),
                figure(l.budgetExpenses, money(summary.expenses)),
                if (!expensesOnly)
                  figure(l.budgetBalance, money(summary.balance, sign: true)),
              ],
            ),
            // Against the month before: the amounts of the card, with a
            // sign and without a colour, since a change is no warning.
            if (previous case final before?) ...[
              const SizedBox(height: 12),
              Text(
                key: const ValueKey('budget trend'),
                [
                  l.budgetTrendExpenses(
                    // As amounts, like the figure of the card and the web
                    // app: "+72 €" says that more was spent, though the
                    // server names what was spent as a negative sum.
                    trend(
                      summary.expenses.abs(),
                      before.expenses.abs(),
                      before.month,
                    ),
                  ),
                  if (!expensesOnly)
                    l.budgetTrendIncome(
                      trend(summary.income, before.income, before.month),
                    ),
                ].join(' · '),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            for (final note in {
              budgetConversionText(l, summary.conversion),
              if (previous case final before?)
                budgetPreviousConversionText(
                  l,
                  before.conversion,
                  (text) => '${monthName(before.month)}: $text',
                  current: summary.conversion,
                ),
              if (summary.pendingCount > 0)
                budgetConversionText(l, summary.pendingConversion),
            })
              BudgetConversionNote(
                note,
                padding: const EdgeInsets.only(top: 12),
              ),
            // Moves between accounts are neither income nor expense.
            if (summary.transfersOut > 0 || summary.transfersIn > 0) ...[
              const SizedBox(height: 12),
              Text(
                [
                  l.budgetTransfers,
                  if (summary.transfersOut > 0)
                    '${l.budgetTransfersOut} ${money(summary.transfersOut)}',
                  if (summary.transfersIn > 0)
                    '${l.budgetTransfersIn} ${money(summary.transfersIn)}',
                ].join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (summary.pendingCount > 0) ...[
              const SizedBox(height: 12),
              Text(
                l.budgetPendingLine(
                  summary.pendingCount,
                  money(pending, sign: true),
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
