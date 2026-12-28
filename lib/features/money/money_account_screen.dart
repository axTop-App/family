import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/money/money.dart';
import '../../core/money/money_admin.dart';
import '../../core/widgets/common.dart';
import '../admin/account_action.dart';
import 'money_book_sheet.dart';
import 'money_plan_sheet.dart';
import 'money_screen.dart' show MoneyEntryTile, planLine;

/// One account of the household: balance, plan and the latest bookings,
/// to book and to set the plan. Needs the open administration and the
/// network; [account] is what the list read, shown until the page read
/// anew.
class MoneyAccountScreen extends ConsumerStatefulWidget {
  const MoneyAccountScreen({super.key, required this.account});

  final HouseholdAccount account;

  @override
  ConsumerState<MoneyAccountScreen> createState() => _MoneyAccountScreenState();
}

class _MoneyAccountScreenState extends ConsumerState<MoneyAccountScreen> {
  late HouseholdAccount? _account = widget.account;
  List<MoneyEntry>? _entries;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final l = context.l10n;
    final admin = ref.read(moneyAdminProvider);
    final id = widget.account.userId;
    setState(() => _error = null);
    try {
      final (money, entries) = await withAdministration(
        ref,
        l,
        () async => (await admin.read(), await admin.entries(id)),
      );
      if (!mounted) return;
      setState(() {
        _account = money.accounts.where((a) => a.userId == id).firstOrNull;
        _entries = entries;
      });
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = adminErrorText(
          l,
          e,
          ref.read(adminUnlockProvider).stage,
          signedOut: l.moneyAdminNeedsAdmin,
        ),
      );
    }
  }

  Future<void> _book(HouseholdAccount account) async {
    if (await showMoneyBookSheet(context, account) == true && mounted) {
      await _load();
    }
  }

  Future<void> _plan(HouseholdAccount account) async {
    if (await showMoneyPlanSheet(context, account) == true && mounted) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final account = _account;
    final entries = _entries;
    final error = _error;

    return Scaffold(
      appBar: AppBar(title: Text(widget.account.name)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            if (error != null) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Text(
                  error,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AdminRetry(
                    onBack: _load,
                    retry: OutlinedButton(
                      onPressed: _load,
                      child: Text(l.retry),
                    ),
                  ),
                ),
              ),
            ] else if (account == null)
              // Closed meanwhile.
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  l.moneyAccountGone,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              )
            else ...[
              _AccountCard(
                account: account,
                locale: locale,
                onBook: () => _book(account),
                onPlan: account.former ? null : () => _plan(account),
              ),
              SectionHeader(l.moneyHistoryTitle),
              if (entries == null)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (entries.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                  child: Text(
                    l.moneyHistoryEmpty,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                )
              else
                for (final entry in entries)
                  MoneyEntryTile(entry: entry, account: account.account),
            ],
          ],
        ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.account,
    required this.locale,
    required this.onBook,
    required this.onPlan,
  });

  final HouseholdAccount account;
  final String locale;
  final VoidCallback onBook;

  /// `null` for a former member, who has no plan any more.
  final VoidCallback? onPlan;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final money = account.account;
    String amount(int minor) =>
        formatMoney(minor, money.digits, money.currency, locale);
    final plan = money.plan;
    final onPlan = this.onPlan;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              account.former
                  ? '${l.moneyAdminBalanceLabel} · ${l.moneyAdminFormer}'
                  : l.moneyAdminBalanceLabel,
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              amount(money.balance),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              plan == null
                  ? l.moneyAdminNoPlan
                  : planLine(context, plan, amount(plan.amount)),
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: onBook,
                  icon: const Icon(Icons.payments_outlined),
                  label: Text(
                    account.former ? l.moneyAdminDebit : l.moneyAdminBook,
                  ),
                ),
                if (onPlan != null)
                  OutlinedButton.icon(
                    onPressed: onPlan,
                    icon: const Icon(Icons.event_repeat_outlined),
                    label: Text(l.moneyPlanButton),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
