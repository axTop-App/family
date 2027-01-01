import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/budget/budget.dart';
import '../../core/budget/budget_writer.dart';
import '../../core/widgets/color_dots.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import 'budget_accounts_screen.dart';
import 'budget_providers.dart';

/// Files a new account or changes, archives or deletes the one numbered
/// [accountId]. With a connection only.
class BudgetAccountFormScreen extends ConsumerStatefulWidget {
  const BudgetAccountFormScreen({this.accountId, super.key});

  final int? accountId;

  @override
  ConsumerState<BudgetAccountFormScreen> createState() =>
      _BudgetAccountFormScreenState();
}

class _BudgetAccountFormScreenState
    extends ConsumerState<BudgetAccountFormScreen> {
  final _key = const Uuid().v4();
  BudgetAccount? _account;
  BudgetAccountDraft _initial = const BudgetAccountDraft();
  BudgetAccountDraft _draft = const BudgetAccountDraft();
  bool _ready = false;
  bool _saving = false;
  bool _closing = false;
  bool _showFault = false;
  BudgetWriteFailure? _failure;

  bool get _dirty => _draft != _initial;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final id = widget.accountId;
    if (id == null) return;
    for (final account in ref.read(budgetHeldProvider).accountList) {
      if (account.id == id) {
        _account = account;
        _initial = _draft = BudgetAccountDraft.of(account);
      }
    }
  }

  void _change(BudgetAccountDraft Function(BudgetAccountDraft) change) =>
      setState(() => _draft = change(_draft));

  /// Sends [send] and leaves the form where it went through.
  Future<void> _run(
    Future<BudgetWriteFailure?> Function(BudgetWriter writer) send, {
    String? done,
  }) async {
    final writer = ref.read(budgetWriterProvider);
    if (writer == null) {
      setState(() => _failure = BudgetWriteFailure.signedOut);
      return;
    }
    setState(() {
      _saving = true;
      _failure = null;
    });
    final failure = await send(writer);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _failure = failure;
      _closing = failure == null;
    });
    if (failure != null) return;
    final messenger = ScaffoldMessenger.of(context);
    if (context.canPop()) context.pop(true);
    if (done != null) messenger.showSnackBar(SnackBar(content: Text(done)));
  }

  Future<void> _save() async {
    if (_draft.fault != null) {
      setState(() => _showFault = true);
      return;
    }
    final account = _account;
    final body = budgetAccountBody(_draft);
    await _run(
      (writer) => account == null
          ? writer.createAccount(body, key: _key)
          : writer.updateAccount(account.id, body),
    );
  }

  Future<void> _archive(BudgetAccount account) {
    final l = context.l10n;
    return _run(
      (writer) =>
          writer.updateAccount(account.id, {'archived': !account.archived}),
      done: account.archived
          ? l.budgetAccountRestoredDone
          : l.budgetAccountArchivedDone,
    );
  }

  Future<void> _delete(BudgetAccount account) async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.budgetAccountDeleteTitle(account.name),
      detail: account.entryCount > 0
          ? l.budgetAccountDeleteEntries(account.entryCount)
          : l.budgetAccountDeleteEmpty,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _run(
      (writer) => writer.deleteAccount(account.id),
      done: l.budgetAccountDeleted(account.name),
    );
  }

  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (!sure || !mounted) return;
    setState(() => _closing = true);
    if (context.canPop()) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final account = _account;
    final missing = widget.accountId != null && account == null;
    return FormGuard(
      canPop: _closing || !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.accountId == null ? l.budgetAccountNew : l.budgetAccountEdit,
          ),
          actions: [
            if (_saving)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else if (!missing)
              TextButton(onPressed: _save, child: Text(l.save)),
          ],
        ),
        body: missing
            ? Padding(
                padding: const EdgeInsets.all(32),
                child: Text(l.budgetAccountGone, textAlign: TextAlign.center),
              )
            : AbsorbPointer(absorbing: _saving, child: _fields(context)),
      ),
    );
  }

  Widget _fields(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final draft = _draft;
    final fault = _showFault ? draft.fault : null;
    final account = _account;
    final failure = _failure;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        if (failure != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              budgetWriteFailureText(l, failure),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        TextFormField(
          initialValue: draft.name,
          maxLength: budgetAccountNameMax,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: l.budgetAccountName,
            hintText: l.budgetAccountNameHint,
            border: const OutlineInputBorder(),
            errorText: fault == BudgetAccountFault.name
                ? l.budgetAccountFaultName
                : null,
          ),
          onChanged: (text) => _change((d) => d.copyWith(name: text)),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: draft.type,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: l.budgetAccountType,
            border: const OutlineInputBorder(),
          ),
          items: [
            for (final type in budgetAccountTypes)
              DropdownMenuItem(
                value: type,
                child: Row(
                  children: [
                    Icon(budgetAccountIcon(type), size: 20),
                    const SizedBox(width: 12),
                    Text(budgetAccountTypeLabel(l, type)),
                  ],
                ),
              ),
          ],
          onChanged: (type) {
            if (type != null) _change((d) => d.copyWith(type: type));
          },
        ),
        const SizedBox(height: 16),
        TextFormField(
          initialValue: draft.balance,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          decoration: InputDecoration(
            labelText: l.budgetAccountStartingBalance,
            helperText: l.budgetAccountStartingHint,
            helperMaxLines: 3,
            border: const OutlineInputBorder(),
            errorText: fault == BudgetAccountFault.balance
                ? l.budgetAccountFaultBalance
                : null,
          ),
          onChanged: (text) => _change((d) => d.copyWith(balance: text)),
        ),
        if (draft.type == 'credit') ...[
          const SizedBox(height: 16),
          TextFormField(
            initialValue: draft.bank,
            maxLength: budgetAccountNameMax,
            decoration: InputDecoration(
              labelText: l.budgetAccountBank,
              border: const OutlineInputBorder(),
            ),
            onChanged: (text) => _change((d) => d.copyWith(bank: text)),
          ),
          const SizedBox(height: 8),
          TextFormField(
            initialValue: draft.limit,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: l.budgetAccountLimit,
              helperText: l.budgetAccountLimitHint,
              helperMaxLines: 3,
              border: const OutlineInputBorder(),
              errorText: fault == BudgetAccountFault.limit
                  ? l.budgetAccountFaultLimit
                  : null,
            ),
            onChanged: (text) => _change((d) => d.copyWith(limit: text)),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          l.budgetAccountColor,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        // As in the web app: its seven tones and none of one's own; a
        // colour from before them stays as a dot until another is chosen.
        ColorDots(
          key: const ValueKey('account colour'),
          tones: budgetAccountTones,
          chosen: draft.color,
          label: l.budgetAccountColor,
          noneLabel: l.budgetAccountColorDefault,
          nonePaint: budgetModuleTone(theme.colorScheme),
          paint: (tone) => budgetAccountToneValues.containsKey(tone)
              ? budgetAccountTone(theme.colorScheme, tone)
              : null,
          names: {
            budgetAccountTones[0]: l.budgetColorTeal,
            budgetAccountTones[1]: l.budgetColorBlue,
            budgetAccountTones[2]: l.budgetColorViolet,
            budgetAccountTones[3]: l.budgetColorMagenta,
            budgetAccountTones[4]: l.budgetColorOrange,
            budgetAccountTones[5]: l.budgetColorGreen,
            budgetAccountTones[6]: l.budgetColorOcher,
          },
          onChosen: (tone) => _change((d) => d.copyWith(color: tone)),
        ),
        if (account != null) ...[
          const SizedBox(height: 24),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                icon: Icon(
                  account.archived
                      ? Icons.unarchive_outlined
                      : Icons.archive_outlined,
                ),
                label: Text(
                  account.archived
                      ? l.budgetAccountRestore
                      : l.budgetAccountArchive,
                ),
                onPressed: () => _archive(account),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
                icon: const Icon(Icons.delete_outline),
                label: Text(l.delete),
                onPressed: () => _delete(account),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
