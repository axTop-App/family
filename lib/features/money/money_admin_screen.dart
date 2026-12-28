import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/money/money.dart';
import '../../core/money/money_admin.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_circle.dart';
import '../admin/account_action.dart';
import '../tasks/tasks_screen.dart' show initialsOf;
import 'money_book_sheet.dart';
import 'money_plan_sheet.dart';
import 'money_screen.dart' show planLine;

/// Every account of pocket money in the household: book, open, close.
/// Needs the open administration of an admin and the network.
class MoneyAdminScreen extends ConsumerStatefulWidget {
  const MoneyAdminScreen({super.key});

  @override
  ConsumerState<MoneyAdminScreen> createState() => _MoneyAdminScreenState();
}

class _MoneyAdminScreenState extends ConsumerState<MoneyAdminScreen> {
  HouseholdMoney? _money;
  String? _error;
  bool _loading = true;

  /// The account being opened or closed right now.
  int? _busy;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  String _said(AccountException e) => adminErrorText(
    context.l10n,
    e,
    ref.read(adminUnlockProvider).stage,
    signedOut: context.l10n.moneyAdminNeedsAdmin,
  );

  void _tell(ScaffoldMessengerState messenger, String text) => messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _load() async {
    final l = context.l10n;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final money = await withAdministration(
        ref,
        l,
        () => ref.read(moneyAdminProvider).read(),
      );
      if (!mounted) return;
      setState(() {
        _money = money;
        _loading = false;
      });
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _said(e);
        _loading = false;
      });
    }
  }

  Future<void> _book(HouseholdAccount account) async {
    final booked = await showMoneyBookSheet(context, account);
    if (booked == true && mounted) await _load();
  }

  Future<void> _plan(HouseholdAccount account) async {
    final saved = await showMoneyPlanSheet(context, account);
    if (saved == true && mounted) await _load();
  }

  /// The page of the account; what changed there shows here on return.
  Future<void> _show(HouseholdAccount account) async {
    await context.push('/more/rewards/accounts/account', extra: account);
    if (mounted) await _load();
  }

  Future<void> _open(List<MoneyCandidate> candidates) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final chosen = await showDialog<MoneyCandidate>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l.moneyAdminOpenTitle),
        children: [
          for (final candidate in candidates)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(candidate),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              child: Text(candidate.name),
            ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() => _busy = chosen.id);
    try {
      await withAdministration(
        ref,
        l,
        () => ref.read(moneyAdminProvider).open(chosen.id),
      );
      if (!mounted) return;
      _tell(messenger, l.moneyAdminOpened(chosen.name));
    } on AccountException catch (e) {
      if (!mounted) return;
      _tell(messenger, _said(e));
    }
    if (!mounted) return;
    setState(() => _busy = null);
    await _load();
  }

  Future<void> _close(HouseholdAccount account) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final sure = await confirmAction(
      context,
      title: l.moneyAdminCloseTitle(account.name),
      detail: l.moneyAdminCloseBody,
      confirm: l.moneyAdminClose,
    );
    if (!sure || !mounted) return;
    setState(() => _busy = account.userId);
    try {
      final closed = await withAdministration(
        ref,
        l,
        () => ref.read(moneyAdminProvider).close(account.userId),
      );
      if (!mounted) return;
      _tell(
        messenger,
        closed ? l.moneyAdminClosed(account.name) : l.moneyAdminNotEmpty,
      );
    } on AccountException catch (e) {
      if (!mounted) return;
      _tell(messenger, _said(e));
    }
    if (!mounted) return;
    setState(() => _busy = null);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final money = _money;
    final candidates = money?.candidates ?? const <MoneyCandidate>[];

    return Scaffold(
      appBar: AppBar(title: Text(l.moneyAdminTitle)),
      floatingActionButton: _error == null && candidates.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: _busy == null ? () => _open(candidates) : null,
              icon: const Icon(Icons.add),
              label: Text(l.moneyAdminOpen),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          // Pulling down reads again, also with a short page.
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 8, bottom: 96),
          children: [
            if (_loading && money == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error case final error?) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Text(error, style: muted),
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
            ] else if (money == null || money.accounts.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(l.moneyAdminNone, style: muted),
              )
            else
              for (final account in money.accounts)
                _AccountTile(
                  account: account,
                  busy: _busy == account.userId,
                  onOpen: () => _show(account),
                  onBook: () => _book(account),
                  onPlan: account.former ? null : () => _plan(account),
                  onClose: account.closable ? () => _close(account) : null,
                ),
          ],
        ),
      ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.account,
    required this.busy,
    required this.onOpen,
    required this.onBook,
    required this.onPlan,
    required this.onClose,
  });

  final HouseholdAccount account;
  final bool busy;
  final VoidCallback onOpen;
  final VoidCallback onBook;
  final VoidCallback? onPlan;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final money = account.account;
    String amount(int minor) =>
        formatMoney(minor, money.digits, money.currency, locale);
    final plan = money.plan;
    final onClose = this.onClose;
    final onPlan = this.onPlan;
    return ListTile(
      leading: MemberCircle(
        id: account.userId,
        color: parseHexColor(account.color),
        child: Text(
          initialsOf(account.name),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      title: Text(
        account.former
            ? '${account.name} · ${l.moneyAdminFormer}'
            : account.name,
      ),
      subtitle: Text(
        plan == null
            ? l.moneyAdminNoPlan
            : planLine(context, plan, amount(plan.amount)),
      ),
      onTap: busy ? null : onOpen,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(amount(money.balance), style: theme.textTheme.titleMedium),
          if (busy)
            const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            PopupMenuButton<String>(
              tooltip: l.more,
              onSelected: (choice) => switch (choice) {
                'close' => onClose?.call(),
                'plan' => onPlan?.call(),
                _ => onBook(),
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'book',
                  child: Text(
                    account.former ? l.moneyAdminDebit : l.moneyAdminBook,
                  ),
                ),
                if (onPlan != null)
                  PopupMenuItem(value: 'plan', child: Text(l.moneyPlanButton)),
                if (onClose != null)
                  PopupMenuItem(value: 'close', child: Text(l.moneyAdminClose)),
              ],
            ),
        ],
      ),
    );
  }
}
