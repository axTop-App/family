import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/budget/budget.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_circle.dart';
import '../../l10n/app_localizations.dart';
import 'budget_actions.dart';
import 'budget_providers.dart';
import 'budget_receipts_section.dart';
import 'split_expenses_screen.dart' show splitGroupsProvider;

DateTime _day(String date) => DateTime.parse(date);

/// What marks an entry besides its amount: expected, subscription,
/// series, transfer.
List<String> budgetMarks(AppLocalizations l, BudgetEntry entry) => [
  if (entry.expected)
    l.budgetSubscription
  else if (entry.pending)
    l.budgetExpected,
  if (entry.series) l.budgetSeries,
  // Its amount is the share of a month, not what was paid.
  if (entry.seriesStart && entry.smoothed) l.budgetSmoothedBadge,
  if (entry.transfer) l.budgetTransfer,
];

/// One entry in a list: title, day and category, marks, amount.
class BudgetEntryTile extends ConsumerWidget {
  const BudgetEntryTile({
    super.key,
    required this.entry,
    this.withYear = false,
    this.onTap,
  });

  final BudgetEntry entry;

  /// What a tap does; the details of the entry where `null`.
  final VoidCallback? onTap;

  /// Whether the day names its year, as in a search over all months.
  final bool withYear;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final categories = ref.watch(budgetHeldProvider).categories;
    final currency = budgetCurrencyOf(ref, entry.accountId);
    final day = _day(entry.date);
    final marks = budgetMarks(l, entry);
    final muted = entry.pending;
    final amount = budgetAmountText(
      entry.cents,
      currency,
      l.localeName,
      sign: true,
      mills: entry.mills,
    );
    return ListTile(
      leading: Icon(
        entry.pending
            ? Icons.schedule
            : entry.income
            ? Icons.trending_up
            : Icons.trending_down,
        color: entry.income && !muted
            ? scheme.primary
            : scheme.onSurfaceVariant,
      ),
      title: Text(
        entry.detailsHidden || entry.title.isEmpty
            ? l.budgetPrivate
            : entry.title,
        style: muted ? TextStyle(color: scheme.onSurfaceVariant) : null,
      ),
      subtitle: Text(
        [
          withYear ? numericDate(day) : numericDayMonth(day),
          budgetCategoryLine(l, categories, entry),
          ...marks,
        ].join(' · '),
      ),
      trailing: Text(
        amount,
        style: theme.textTheme.titleSmall?.copyWith(
          color: muted
              ? scheme.onSurfaceVariant
              : entry.income
              ? scheme.primary
              : null,
          fontStyle: muted ? FontStyle.italic : null,
        ),
      ),
      onTap: onTap ?? () => showBudgetEntrySheet(context, entry),
    );
  }
}

/// The rhythm of a series. Only its first entry carries it: an occurrence
/// carries the defaults of the columns, "every month" for a yearly one too.
String _repeat(AppLocalizations l, BudgetEntry entry) => entry.occurrence
    ? l.budgetOccurrence
    : switch (entry.interval) {
        'weekly' => l.budgetRepeatWeeks(entry.intervalCount),
        'yearly' => l.budgetRepeatYears(entry.intervalCount),
        'monthly' => l.budgetRepeatMonths(entry.intervalCount),
        _ => l.budgetSeries,
      };

/// The circle of one of those responsible for an entry.
Widget budgetPersonCircle(BudgetPerson person, {double? radius}) =>
    MemberCircle(
      id: person.id,
      color: parseHexColor(person.color ?? ''),
      radius: radius,
      child: Text(person.name.isEmpty ? '?' : person.name.characters.first),
    );

/// "In geteilte Ausgaben übernehmen": a new shared expense filled with
/// [entry], in the one active group, in the group chosen where there are
/// several; without a group the shared expenses offer to make one. The
/// sheet closes first.
Future<void> handBudgetEntryToSplit(
  BuildContext context,
  WidgetRef ref,
  BudgetEntry entry,
) async {
  final l = context.l10n;
  final router = GoRouter.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final prefill = SplitPrefill(
    title: entry.title,
    cents: entry.cents.abs(),
    mills: entry.mills?.abs(),
    currency:
        ref.read(budgetHeldProvider).currencyOf(entry.accountId) ??
        ref.read(householdCurrencyProvider).value ??
        'EUR',
    date: entry.date,
    people: [for (final person in entry.responsible) person.id],
  );
  Navigator.of(context).pop();
  final List<SplitGroup> groups;
  try {
    groups = await container.read(splitGroupsProvider(false).future);
  } on Object catch (error) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(budgetFailureText(l, error))));
    return;
  }
  if (groups.isEmpty) {
    unawaited(router.push('/more/budget/split'));
    return;
  }
  var group = groups.length == 1 ? groups.single : null;
  if (group == null) {
    // The sheet is gone: the dialog stands over the page under it.
    final page = router.routerDelegate.navigatorKey.currentContext;
    if (page == null || !page.mounted) return;
    group = await showDialog<SplitGroup>(
      context: page,
      builder: (context) => SimpleDialog(
        title: Text(l.splitChooseGroup),
        children: [
          for (final group in groups)
            SimpleDialogOption(
              key: ValueKey('split choose ${group.id}'),
              onPressed: () => Navigator.pop(context, group),
              child: Text(group.name),
            ),
        ],
      ),
    );
  }
  if (group == null) return;
  unawaited(
    router.push('/more/budget/split/${group.id}/expense', extra: prefill),
  );
}

/// Everything the server names of [entry].
Future<void> showBudgetEntrySheet(
  BuildContext context,
  BudgetEntry entry, {
  ValueChanged<BudgetPerson>? onPerson,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => BudgetEntrySheet(entry: entry, onPerson: onPerson),
);

class BudgetEntrySheet extends ConsumerWidget {
  const BudgetEntrySheet({super.key, required this.entry, this.onPerson});

  final BudgetEntry entry;

  /// Narrows the list the sheet came from to one of those responsible,
  /// once the sheet is closed; where `null` they are only named.
  final ValueChanged<BudgetPerson>? onPerson;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final held = ref.watch(budgetHeldProvider);
    final personal = ref.watch(budgetModeProvider).value == 'personal';
    final currency = budgetCurrencyOf(ref, entry.accountId);
    final account = entry.accountId == null
        ? null
        : held.accounts[entry.accountId];
    final hidden = entry.detailsHidden;
    final editing = budgetEditing(ref, entry);

    Widget line(IconData icon, String label, String value) => ListTile(
      dense: true,
      leading: Icon(icon),
      title: Text(label),
      subtitle: Text(value, style: theme.textTheme.bodyLarge),
    );

    Widget hint(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text(
                hidden || entry.title.isEmpty ? l.budgetPrivate : entry.title,
                style: theme.textTheme.titleLarge,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                budgetAmountText(
                  entry.cents,
                  currency,
                  l.localeName,
                  sign: true,
                  mills: entry.mills,
                ),
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: entry.income && !entry.pending ? scheme.primary : null,
                ),
              ),
            ),
            if (entry.expected)
              hint(l.budgetSubscriptionHint)
            else if (entry.pending)
              hint(l.budgetExpectedHint),
            if (hidden) hint(l.budgetHiddenHint),
            const SizedBox(height: 8),
            line(
              Icons.event_outlined,
              l.budgetDetailDate,
              numericDate(_day(entry.date)),
            ),
            line(
              Icons.label_outline,
              l.budgetDetailCategory,
              budgetCategoryLine(l, held.categories, entry),
            ),
            ..._facts(
              account: account,
              currency: currency,
              held: held,
              hidden: hidden,
              line: line,
              context: context,
            ),
            if (personal && !entry.expected)
              line(
                Icons.visibility_outlined,
                l.budgetDetailVisibility,
                switch (entry.visibility) {
                  'private' => l.budgetVisibilityPrivate,
                  'shared_amount' => l.budgetVisibilitySharedAmount,
                  _ => l.budgetVisibilityShared,
                },
              ),
            if (!hidden && !entry.expected)
              switch (entry.receipts) {
                null => hint(l.budgetAttachmentsHidden),
                final receipts => BudgetReceiptsSection(
                  entry: entry,
                  receipts: receipts,
                  mayAttach: editing == BudgetEditing.change,
                ),
              },
            if (entry.loanId case final loan?)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.handshake_outlined),
                    label: Text(l.budgetLoanOpen),
                    onPressed: () {
                      final router = GoRouter.of(context);
                      Navigator.of(context).pop();
                      router.push('/more/budget/loans/$loan');
                    },
                  ),
                ),
              ),
            ..._actions(editing: editing, context: context, ref: ref),
          ],
        ),
      ),
    );
  }

  /// Where a transfer goes, the series, who is responsible and who created the entry.
  List<Widget> _facts({
    required String? account,
    required String currency,
    required BudgetHeld held,
    required bool hidden,
    required Widget Function(IconData, String, String) line,
    required BuildContext context,
  }) {
    final l = context.l10n;
    return [
      if (entry.transfer && entry.transferAccountId != null)
        line(
          Icons.swap_horiz,
          l.budgetTransfer,
          entry.income
              ? l.budgetDetailTransfer(
                  held.accounts[entry.transferAccountId] ?? '?',
                  account ?? '?',
                )
              : l.budgetDetailTransfer(
                  account ?? '?',
                  held.accounts[entry.transferAccountId] ?? '?',
                ),
        )
      else if (account != null && account.isNotEmpty)
        line(Icons.account_balance_outlined, l.budgetDetailAccount, account),
      if (entry.series)
        line(
          Icons.repeat,
          l.budgetSeries,
          [
            _repeat(l, entry),
            if (entry.seriesStart && entry.smoothed) l.budgetSmoothedShort,
            if (entry.seriesEnd case final end?)
              l.budgetSeriesUntil(numericDate(_day(end))),
          ].join(' · '),
        ),
      // What the period costs: the amount above is a month's share.
      if (entry.seriesStart && entry.smoothed)
        if (entry.fullCents case final full?)
          line(
            Icons.calendar_view_month_outlined,
            l.budgetSmoothedShort,
            l.budgetSmoothedAmount(
              budgetAmountText(
                entry.income ? full : -full,
                currency,
                l.localeName,
                sign: true,
              ),
            ),
          ),
      if (entry.responsible.isNotEmpty)
        ListTile(
          dense: true,
          leading: const Icon(Icons.people_outline),
          title: Text(l.budgetDetailResponsible),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final person in entry.responsible)
                  if (onPerson case final narrow?)
                    ActionChip(
                      key: ValueKey('budget responsible ${person.id}'),
                      avatar: budgetPersonCircle(person),
                      label: Text(person.name),
                      tooltip: l.budgetResponsibleFilterTo(person.name),
                      onPressed: () {
                        Navigator.of(context).pop();
                        narrow(person);
                      },
                    )
                  else
                    Chip(
                      avatar: budgetPersonCircle(person),
                      label: Text(person.name),
                    ),
              ],
            ),
          ),
        ),
      if (entry.creatorName != null && !hidden)
        line(Icons.person_outline, l.budgetDetailCreator, entry.creatorName!),
    ];
  }

  /// What can be done with the entry: book, change, delete, or why not.
  List<Widget> _actions({
    required BudgetEditing editing,
    required BuildContext context,
    required WidgetRef ref,
  }) {
    final l = context.l10n;
    return [
      if (editing == BudgetEditing.change)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (entry.pending)
                FilledButton.icon(
                  icon: const Icon(Icons.check),
                  label: Text(l.budgetBook),
                  onPressed: () async {
                    final booked = await bookBudgetEntry(context, entry);
                    if (booked && context.mounted) {
                      Navigator.of(context).pop();
                    }
                  },
                ),
              OutlinedButton.icon(
                icon: const Icon(Icons.edit_outlined),
                label: Text(l.budgetEdit),
                onPressed: () {
                  final router = GoRouter.of(context);
                  final messenger = ScaffoldMessenger.of(context);
                  final container = ProviderScope.containerOf(
                    context,
                    listen: false,
                  );
                  Navigator.of(context).pop();
                  if (entry.transfer) {
                    unawaited(
                      editBudgetTransfer(
                        router,
                        messenger,
                        container,
                        l,
                        entry,
                      ),
                    );
                  } else {
                    router.push('/more/budget/edit', extra: entry);
                  }
                },
              ),
              // The way from those responsible to what they owe:
              // nothing is made here, the expense is confirmed there.
              if (entry.responsible.isNotEmpty && !entry.transfer)
                OutlinedButton.icon(
                  key: const ValueKey('budget to split'),
                  icon: const Icon(Icons.call_split),
                  label: Text(l.budgetToSplit),
                  onPressed: () => handBudgetEntryToSplit(context, ref, entry),
                ),
              TextButton.icon(
                icon: const Icon(Icons.delete_outline),
                label: Text(l.delete),
                onPressed: () async {
                  final gone = await deleteBudgetEntry(context, ref, entry);
                  if (gone && context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
              ),
            ],
          ),
        ),
    ];
  }
}
