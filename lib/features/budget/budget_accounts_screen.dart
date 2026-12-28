import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/budget/budget.dart';
import '../../core/look/clock.dart';
import '../../core/time/clock.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'budget_providers.dart';
import 'budget_screen.dart';

/// How the web app names a kind of account.
String budgetAccountTypeLabel(AppLocalizations l, String type) =>
    switch (type) {
      'checking' => l.budgetAccountTypeChecking,
      'savings' => l.budgetAccountTypeSavings,
      'cash' => l.budgetAccountTypeCash,
      'credit' => l.budgetAccountTypeCredit,
      'investment' => l.budgetAccountTypeInvestment,
      _ => l.budgetAccountTypeOther,
    };

/// The tone of the budget, as the web app's `--module-budget`.
Color budgetModuleTone(ColorScheme scheme) =>
    scheme.brightness == Brightness.dark
    ? const Color(0xFF2DD4BF)
    : const Color(0xFF0F766E);

/// The colour of an account in the colours of the app: one of the tones
/// the web app offers, light or dark as the page is, a `#RRGGBB` from
/// before them, and without one the tone of the budget.
Color budgetAccountTone(ColorScheme scheme, String? color) {
  final dark = scheme.brightness == Brightness.dark;
  final tone = budgetAccountToneValues[color];
  if (tone != null) return Color(dark ? tone.$2 : tone.$1);
  final module = budgetModuleTone(scheme);
  return color == null || color.isEmpty
      ? module
      : parseHexColor(color, fallback: module);
}

IconData budgetAccountIcon(String type) => switch (type) {
  'checking' => Icons.account_balance_outlined,
  'savings' => Icons.savings_outlined,
  'cash' => Icons.payments_outlined,
  'credit' => Icons.credit_card,
  'investment' => Icons.trending_up,
  _ => Icons.account_balance_wallet_outlined,
};

/// An amount of [account] in its currency, the budget's where it has none.
String budgetAccountAmount(
  WidgetRef ref,
  AppLocalizations l,
  BudgetAccount account,
  int cents,
) => budgetAmountText(
  cents,
  account.currency ?? ref.watch(householdCurrencyProvider).value ?? 'EUR',
  l.localeName,
);

/// "Konten": what all active accounts hold together, then each account.
/// Readable without a connection as of the last sync.
class BudgetAccountsScreen extends ConsumerStatefulWidget {
  const BudgetAccountsScreen({super.key});

  @override
  ConsumerState<BudgetAccountsScreen> createState() =>
      _BudgetAccountsScreenState();
}

class _BudgetAccountsScreenState extends ConsumerState<BudgetAccountsScreen> {
  bool _archived = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final held = ref.watch(budgetHeldProvider);
    final mayWrite = ref.watch(budgetMayWriteProvider);
    final all = held.accountList;
    final anyArchived = all.any((a) => a.archived);
    final shown = [
      for (final account in all)
        if (_archived || !account.archived) account,
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(l.budgetAccounts),
        actions: [
          if (anyArchived)
            IconButton(
              tooltip: _archived
                  ? l.budgetAccountsHideArchived
                  : l.budgetAccountsShowArchived,
              isSelected: _archived,
              icon: const Icon(Icons.archive_outlined),
              selectedIcon: const Icon(Icons.unarchive_outlined),
              onPressed: () => setState(() => _archived = !_archived),
            ),
        ],
      ),
      floatingActionButton: mayWrite
          ? FloatingActionButton(
              tooltip: l.budgetAccountNew,
              onPressed: () => context.push('/more/budget/accounts/new'),
              child: const Icon(Icons.add),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () async {
          try {
            await ref.read(budgetRefreshProvider)();
          } on Exception {
            // The sync says why in its own place.
          }
        },
        child: ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            _WorthCard(worth: held.worth),
            if (all.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  children: [
                    Text(
                      l.budgetAccountsEmpty,
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    if (mayWrite) ...[
                      const SizedBox(height: 8),
                      Text(
                        l.budgetAccountsEmptyHint,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                ),
              )
            else
              for (final account in shown)
                BudgetAccountTile(
                  account: account,
                  onTap: () => showBudgetAccountSheet(context, account),
                ),
          ],
        ),
      ),
    );
  }
}

class _WorthCard extends ConsumerWidget {
  const _WorthCard({required this.worth});

  final BudgetWorth? worth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final currency = ref.watch(householdCurrencyProvider).value ?? 'EUR';
    final worth = this.worth ?? const BudgetWorth(total: 0);
    // "As of today" only holds for what was read today: without a
    // connection the accounts are those of the last sync.
    final now = ref.watch(clockProvider);
    final read = ref.watch(budgetReadAtProvider).value?.toLocal();
    final asOf =
        read == null ||
            (read.year == now.year &&
                read.month == now.month &&
                read.day == now.day)
        ? null
        : read;
    final total = worth.total;
    final String value;
    final String note;
    if (total == null) {
      value = [
        for (final part in worth.byCurrency)
          budgetAmountText(part.amount, part.currency, l.localeName),
      ].join(' · ');
      note = l.budgetNetWorthPerCurrency;
    } else {
      final text = budgetAmountText(total, currency, l.localeName);
      value = worth.approx ? '≈ $text' : text;
      final at = DateTime.tryParse(worth.ratesAt ?? '');
      note = worth.approx && at != null
          ? l.budgetNetWorthApprox(numericDate(at.toLocal()))
          : asOf == null
          ? l.budgetNetWorthNote
          : l.budgetNetWorthAsOf(numericDate(asOf));
    }
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.budgetNetWorth, style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: (total ?? 0) < 0 ? theme.colorScheme.error : null,
              ),
            ),
            const SizedBox(height: 4),
            Text(note, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// An account in the list: its kind, for a credit card bank and what is
/// left of the limit, and what it holds.
class BudgetAccountTile extends ConsumerWidget {
  const BudgetAccountTile({required this.account, this.onTap, super.key});

  final BudgetAccount account;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final available = account.availableLimit;
    final details = [
      budgetAccountTypeLabel(l, account.type),
      if (account.credit && account.creditBank != null) account.creditBank!,
      if (account.credit && available != null)
        l.budgetAccountAvailable(
          budgetAccountAmount(ref, l, account, available),
        ),
      if (account.archived) l.budgetAccountArchived,
    ];
    return ListTile(
      leading: Icon(
        budgetAccountIcon(account.type),
        color: budgetAccountTone(theme.colorScheme, account.color),
      ),
      title: Text(account.name),
      subtitle: Text(details.join(' · ')),
      trailing: Text(
        budgetAccountAmount(ref, l, account, account.balance),
        style: theme.textTheme.titleSmall?.copyWith(
          color: account.alarming ? theme.colorScheme.error : null,
        ),
      ),
      onTap: onTap,
    );
  }
}

Future<void> showBudgetAccountSheet(
  BuildContext context,
  BudgetAccount account,
) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => BudgetAccountSheet(account: account),
);

/// What an account is: its kind, what it holds and held at the start, for
/// a credit card bank and limit; the way to its entries and, where the
/// person may write, to change it.
class BudgetAccountSheet extends ConsumerWidget {
  const BudgetAccountSheet({required this.account, super.key});

  final BudgetAccount account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final mayWrite = ref.watch(budgetMayWriteProvider);
    Widget line(IconData icon, String label, String value, {Color? tone}) =>
        ListTile(
          dense: true,
          leading: Icon(icon, color: tone),
          title: Text(label),
          subtitle: Text(value),
        );
    final limit = account.creditLimit;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                account.name,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            line(
              budgetAccountIcon(account.type),
              l.budgetAccountType,
              budgetAccountTypeLabel(l, account.type),
              tone: budgetAccountTone(
                Theme.of(context).colorScheme,
                account.color,
              ),
            ),
            line(
              Icons.payments_outlined,
              l.budgetBalance,
              budgetAccountAmount(ref, l, account, account.balance),
            ),
            line(
              Icons.flag_outlined,
              l.budgetAccountStartingBalance,
              budgetAccountAmount(ref, l, account, account.startingBalance),
            ),
            if (account.credit && account.creditBank != null)
              line(
                Icons.account_balance_outlined,
                l.budgetAccountBank,
                account.creditBank!,
              ),
            if (account.credit && limit != null)
              line(
                Icons.credit_card,
                l.budgetAccountLimit,
                budgetAccountAmount(ref, l, account, limit),
              ),
            if (account.archived)
              ListTile(
                dense: true,
                leading: const Icon(Icons.archive_outlined),
                title: Text(l.budgetAccountArchived),
              ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.list),
                    label: Text(l.budgetAccountStatement),
                    onPressed: () {
                      final router = GoRouter.of(context);
                      Navigator.of(context).pop();
                      router.push('/more/budget/accounts/${account.id}');
                    },
                  ),
                  if (mayWrite)
                    FilledButton.icon(
                      icon: const Icon(Icons.edit_outlined),
                      label: Text(l.budgetEdit),
                      onPressed: () {
                        final router = GoRouter.of(context);
                        Navigator.of(context).pop();
                        router.push('/more/budget/accounts/${account.id}/edit');
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The entries of one account, month by month, with their sums. Read with
/// a connection only.
class BudgetStatementScreen extends ConsumerWidget {
  const BudgetStatementScreen({required this.accountId, super.key});

  final int accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final name = ref.watch(budgetHeldProvider).accounts[accountId];
    return Scaffold(
      appBar: AppBar(title: Text(name ?? l.budgetAccounts)),
      body: name == null
          ? Padding(
              padding: const EdgeInsets.all(32),
              child: Text(l.budgetAccountGone, textAlign: TextAlign.center),
            )
          : BudgetMonthView(account: accountId),
    );
  }
}
