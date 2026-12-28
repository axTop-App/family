import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/money/money.dart';
import '../../core/money/money_failure.dart';
import '../../core/widgets/area_scaffold.dart';
import '../../core/widgets/common.dart';
import '../rewards/reward_words.dart' show momentOfStamp;
import '../rewards/rewards_widgets.dart';
import 'money_providers.dart';
import 'money_sheet.dart';

/// The pocket money of the signed-in person: balance and plan, their
/// requests, and the entries of the account. Everything on it comes from
/// the device; a sync brings it in line with the server.
class MoneyScreen extends ConsumerStatefulWidget {
  const MoneyScreen({super.key});

  @override
  ConsumerState<MoneyScreen> createState() => _MoneyScreenState();
}

class _MoneyScreenState extends ConsumerState<MoneyScreen> {
  /// The request that is being taken back right now.
  int? _cancelling;

  void _ask(MoneyAccount account, MoneyRequestKind kind) {
    final writer = ref.read(moneyWriterProvider);
    if (writer == null) return;
    showMoneySheet(
      context,
      account: account,
      kind: kind,
      send: ({required kind, required minor, required key, note}) =>
          writer.request(
            kind: kind,
            minor: minor,
            digits: account.digits,
            key: key,
            note: note,
          ),
    );
  }

  Future<void> _cancel(MoneyAccount account, MoneyRequest request) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final writer = ref.read(moneyWriterProvider);
    if (writer == null) return;
    // No question first: the message offers the way back, as the web app
    // does.
    setState(() => _cancelling = request.id);
    final failure = await writer.cancel(request, digits: account.digits);
    if (mounted) setState(() => _cancelling = null);
    // The sign-in screen says itself why it shows.
    if (failure == MoneyFailure.signedOut) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            failure == null ? l.moneyCancelled : moneyFailureText(l, failure),
          ),
          persist: false,
          duration: failure == null
              ? const Duration(seconds: 6)
              : const Duration(milliseconds: 4000),
          action: failure == null
              ? SnackBarAction(
                  label: l.undo,
                  onPressed: () async {
                    final failure = await writer.reopen(
                      request,
                      digits: account.digits,
                    );
                    if (failure == MoneyFailure.signedOut) return;
                    messenger
                      ..clearSnackBars()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(
                            failure == null
                                ? l.rewardWithdrawUndone
                                : moneyFailureText(l, failure),
                          ),
                        ),
                      );
                  },
                )
              : null,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final canWrite =
        ref.watch(authProvider).value?.canWrite('rewards') ?? false;
    return AreaScaffold(
      module: 'rewards',
      rows: moneyArea,
      title: l.moneyTitle,
      builder: (context) {
        final book = ref.watch(moneyBookProvider) ?? MoneyBook.of(const []);
        final account = book.account;
        if (account == null) {
          return AreaEmpty(
            icon: Icons.savings_outlined,
            title: l.moneyNoAccountTitle,
            description: l.moneyNoAccountBody,
          );
        }
        return MoneyView(
          book: book,
          canWrite: canWrite,
          cancelling: _cancelling,
          onAsk: (kind) => _ask(account, kind),
          onCancel: (request) => _cancel(account, request),
        );
      },
    );
  }
}

/// The page for an account that has pocket money, from what it is given.
class MoneyView extends StatelessWidget {
  const MoneyView({
    super.key,
    required this.book,
    required this.canWrite,
    required this.onAsk,
    required this.onCancel,
    this.cancelling,
  });

  /// Has an account.
  final MoneyBook book;
  final bool canWrite;
  final void Function(MoneyRequestKind kind) onAsk;
  final void Function(MoneyRequest request) onCancel;

  /// The request that is being taken back right now.
  final int? cancelling;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final account = book.account!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    String money(int minor) =>
        formatMoney(minor, account.digits, account.currency, locale);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        if (!canWrite)
          RewardNotice(
            icon: Icons.visibility_outlined,
            text: l.moneyReadOnlyNotice,
          ),
        Card(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.moneyBalanceLabel,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  money(account.balance),
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (account.plan case final plan?) ...[
                  const SizedBox(height: 8),
                  Text(
                    planLine(context, plan, money(plan.amount)),
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ],
                if (canWrite) ...[
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        // Nothing to take where nothing is.
                        onPressed: account.balance > 0
                            ? () => onAsk(MoneyRequestKind.withdrawal)
                            : null,
                        icon: const Icon(Icons.north_east),
                        label: Text(l.moneyWithdrawal),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => onAsk(MoneyRequestKind.deposit),
                        icon: const Icon(Icons.south_west),
                        label: Text(l.moneyDeposit),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        if (book.open.isNotEmpty) ...[
          SectionHeader(l.moneyOpenRequestsTitle),
          for (final request in book.open)
            _RequestTile(
              request: request,
              amount: money(request.amount),
              busy: cancelling == request.id,
              onCancel: canWrite && cancelling == null
                  ? () => onCancel(request)
                  : null,
            ),
        ],
        if (book.decided.isNotEmpty)
          Theme(
            // No lines around the folded section.
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.fromLTRB(20, 8, 12, 0),
              title: Text(
                l.moneyDecidedRequestsTitle(book.decided.length),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              children: [
                for (final request in book.decided)
                  _RequestTile(request: request, amount: money(request.amount)),
              ],
            ),
          ),
        SectionHeader(l.moneyHistoryTitle),
        if (book.entries.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Text(
              l.moneyHistoryEmpty,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
        for (final entry in book.entries)
          MoneyEntryTile(entry: entry, account: account),
        if (book.entriesFull)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text(
              l.rewardsHistoryOlder,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

/// One booking: what it was, when, by whom, and the amount with its sign.
class MoneyEntryTile extends StatelessWidget {
  const MoneyEntryTile({super.key, required this.entry, required this.account});

  final MoneyEntry entry;

  /// Whose currency the amount is in.
  final MoneyAccount account;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListTile(
      title: Text(entry.reason ?? l.moneyEntryKind(entry.kind.name)),
      subtitle: Text(
        [
          if (momentOfStamp(entry.createdAt) case final at?)
            formatMoment(context, at),
          ?entry.actor,
        ].join(' · '),
      ),
      trailing: Text(
        formatMoneyDelta(
          entry.delta,
          account.digits,
          account.currency,
          Localizations.localeOf(context).toLanguageTag(),
        ),
        style: theme.textTheme.titleMedium?.copyWith(
          color: entry.delta < 0 ? scheme.error : scheme.primary,
        ),
      ),
    );
  }
}

/// "2,00 € jede Woche · nächste Gutschrift am Mo., 30. Nov.", or "pausiert"
/// in the place of the day.
String planLine(BuildContext context, MoneyPlan plan, String amount) {
  final l = context.l10n;
  final locale = Localizations.localeOf(context).toLanguageTag();
  final next = parseDay(plan.nextDay);
  return [
    plan.monthly ? l.moneyPlanMonthly(amount) : l.moneyPlanWeekly(amount),
    if (plan.paused)
      l.moneyPlanPaused
    else if (next != null)
      l.moneyPlanNext(DateFormat.MMMEd(locale).format(next)),
  ].join(' · ');
}

/// One request: which way the money goes, how much, when, with which note,
/// and how far it got.
class _RequestTile extends StatelessWidget {
  const _RequestTile({
    required this.request,
    required this.amount,
    this.onCancel,
    this.busy = false,
  });

  final MoneyRequest request;
  final String amount;

  /// `null` where taking back is not offered.
  final VoidCallback? onCancel;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final open = request.state == MoneyRequestState.open;
    final asked = momentOfStamp(request.createdAt);
    final decidedAt = momentOfStamp(request.decidedAt);
    final note = request.note;
    final stateLine = open
        ? '${l.moneyRequestState(request.state.name)} · '
              '${l.rewardRequestWaiting}'
        : [
            l.moneyRequestState(request.state.name),
            ?request.decidedBy,
            if (decidedAt != null) formatMoment(context, decidedAt),
          ].join(' · ');
    final stateColor = switch (request.state) {
      MoneyRequestState.accepted => scheme.primary,
      MoneyRequestState.rejected => scheme.error,
      _ => muted,
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            backgroundColor: scheme.secondaryContainer,
            foregroundColor: scheme.onSecondaryContainer,
            child: Icon(
              request.kind == MoneyRequestKind.withdrawal
                  ? Icons.north_east
                  : Icons.south_west,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.moneyRequestLine(request.kind.name, amount),
                  style: theme.textTheme.bodyLarge,
                ),
                if (asked != null)
                  Text(
                    l.rewardRequestedOn(formatMoment(context, asked)),
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                if (note != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('„$note“', style: theme.textTheme.bodyMedium),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    stateLine,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: stateColor,
                    ),
                  ),
                ),
                if (open && (onCancel != null || busy))
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: busy ? null : onCancel,
                      child: Text(l.rewardWithdraw),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The way from the overview of the rewards to the pocket money: the
/// balance, for an account that has one.
class MoneyCard extends StatelessWidget {
  const MoneyCard({super.key, required this.account, required this.onTap});

  final MoneyAccount account;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: const Icon(Icons.savings_outlined),
        title: Text(l.moneyTitle),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              formatMoney(
                account.balance,
                account.digits,
                account.currency,
                locale,
              ),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
}
