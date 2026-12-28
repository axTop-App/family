import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/admin/admin_vault.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/money/money.dart';
import '../../core/money/money_admin.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_circle.dart';
import '../admin/account_action.dart';
import '../admin/admin_screen.dart' show adminFailureText;
import '../tasks/tasks_screen.dart' show initialsOf;
import 'money_screen.dart' show planLine;

/// The pocket money of every account in the household, as the
/// administration reads it; `null` while it is not open for an admin.
/// Nothing of it stays on the device.
final householdMoneyProvider = FutureProvider.autoDispose<HouseholdMoney?>((
  ref,
) {
  final open = ref.watch(
    adminUnlockProvider.select(
      (admin) => admin.stage == AdminStage.open && admin.admin,
    ),
  );
  if (!open) return null;
  return ref.read(moneyAdminProvider).read();
});

/// "Taschengeld" on the overview of the rewards for an admin: every
/// account with its balance, as the web app shows parents above the
/// points. Only the administration reads them; where it is locked or not
/// signed in, the card offers the way there.
class HouseholdMoneyCard extends ConsumerWidget {
  const HouseholdMoneyCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final admin = ref.watch(adminUnlockProvider);
    // The server does not let this sign-in act as an admin.
    if (admin.stage == AdminStage.open && !admin.admin) {
      return const SizedBox.shrink();
    }
    final money = ref.watch(householdMoneyProvider);

    void again() => ref.invalidate(householdMoneyProvider);

    Future<void> manage() async {
      await context.push('/more/rewards/accounts');
      again();
    }

    Future<void> show(HouseholdAccount account) async {
      await context.push('/more/rewards/accounts/account', extra: account);
      again();
    }

    Future<void> unlock() async {
      final messenger = ScaffoldMessenger.of(context);
      final name = ref.read(authProvider).value?.account.user.displayName;
      final failure = await ref
          .read(adminUnlockProvider.notifier)
          .unlock(
            VaultPrompt(title: l.adminPromptUnlockTitle, subtitle: name ?? ''),
          );
      final said = failure == null ? null : adminFailureText(l, failure);
      if (said == null) return;
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(said)));
    }

    Widget text(String words) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Text(words, style: muted),
    );

    Widget button(Widget child) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Align(alignment: Alignment.centerLeft, child: child),
    );

    Widget card(List<Widget> children, {bool manages = false}) => Card(
      key: const Key('household money'),
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: const Icon(Icons.savings_outlined),
            title: Text(l.moneyTitle),
            trailing: manages
                ? TextButton(
                    onPressed: manage,
                    child: Text(l.moneyHouseholdManage),
                  )
                : null,
          ),
          ...children,
        ],
      ),
    );

    switch (admin.stage) {
      case AdminStage.locked:
        return card([
          text(l.moneyHouseholdLocked),
          button(
            FilledButton.tonalIcon(
              onPressed: unlock,
              icon: const Icon(Icons.fingerprint),
              label: Text(l.adminUnlock),
            ),
          ),
        ]);
      case AdminStage.none:
        return card([
          text(l.moneyHouseholdLocked),
          button(
            FilledButton.tonal(
              onPressed: () async {
                await context.push('/more/admin');
                again();
              },
              child: Text(l.adminSignInAction),
            ),
          ),
        ]);
      case AdminStage.open:
        break;
    }

    switch (money) {
      case AsyncError(:final error):
        final said = error is AccountException
            ? adminErrorText(
                l,
                error,
                admin.stage,
                signedOut: l.moneyAdminNeedsAdmin,
              )
            : l.errorGeneric;
        return card([
          text(said),
          button(OutlinedButton(onPressed: again, child: Text(l.retry))),
        ]);
      case AsyncData(value: final household?):
        if (household.accounts.isEmpty) {
          if (household.candidates.isEmpty) return const SizedBox.shrink();
          return card([text(l.moneyHouseholdEmpty)], manages: true);
        }
        return card([
          for (final account in household.accounts)
            _AccountLine(account: account, onTap: () => show(account)),
          const SizedBox(height: 4),
        ], manages: true);
      default:
        return card([
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: LinearProgressIndicator(),
          ),
        ]);
    }
  }
}

/// One account: who, the plan, the balance.
class _AccountLine extends StatelessWidget {
  const _AccountLine({required this.account, required this.onTap});

  final HouseholdAccount account;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final money = account.account;
    String amount(int minor) =>
        formatMoney(minor, money.digits, money.currency, locale);
    final plan = money.plan;
    return ListTile(
      key: Key('household money ${account.userId}'),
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
      trailing: Text(amount(money.balance), style: theme.textTheme.titleMedium),
      onTap: onTap,
    );
  }
}
