import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/documents/dms_accounts.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'account_action.dart';
import 'dms_account_form_screen.dart';

/// What the pages say where the server refused a DMS account.
String dmsErrorText(AppLocalizations l, DmsException e) => switch (e.failure) {
  DmsFailure.fieldRequired => l.dmsFieldsMissing,
  DmsFailure.urlInvalid => l.dmsUrlInvalid,
  DmsFailure.exists => l.dmsExists,
  DmsFailure.gone => l.dmsGone,
  DmsFailure.alreadyLinked => l.dmsAlreadyLinked,
  DmsFailure.documentGone => l.dmsDocumentGone,
  DmsFailure.alreadyStored => l.dmsAlreadyStored,
  DmsFailure.documentMissing => l.documentFailGone,
  DmsFailure.unreachable => l.dmsSearchFailed,
  DmsFailure.storage => l.dmsStorageFailed,
};

/// What a test of the connection found, as a sentence.
String dmsCheckText(AppLocalizations l, DmsCheck check) => check.ok
    ? l.dmsTestOk
    : switch (check.detail) {
        final detail? => l.docStoreTestFailed(detail),
        null => l.dmsTestFail(check.status),
      };

/// The page "DMS": the document management systems of the household,
/// connected, tested and removed by an admin with the administration.
class DmsAccountsScreen extends ConsumerStatefulWidget {
  const DmsAccountsScreen({super.key});

  @override
  ConsumerState<DmsAccountsScreen> createState() => _DmsAccountsScreenState();
}

class _DmsAccountsScreenState extends ConsumerState<DmsAccountsScreen> {
  List<DmsAccount>? _accounts;
  String? _failed;
  bool _busy = false;

  DmsAccounts get _service => ref.read(dmsAccountsProvider);

  @override
  void initState() {
    super.initState();
    // The texts of the administration need the page in place first.
    unawaited(Future.microtask(_load));
  }

  String _errorText(Object e) => switch (e) {
    DmsException() => dmsErrorText(context.l10n, e),
    AccountException() => adminErrorText(
      context.l10n,
      e,
      ref.read(adminUnlockProvider).stage,
      signedOut: context.l10n.dmsNeedsAdmin,
    ),
    _ => '$e',
  };

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final accounts = await withAdministration(
        ref,
        context.l10n,
        _service.accounts,
      );
      if (mounted) setState(() => _accounts = accounts);
    } on DmsException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    } on AccountException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Runs [action] with the administration, one at a time, says what it
  /// answers or why it did not happen, and reads the page anew where the
  /// server changed something.
  Future<void> _act(Future<String> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    var changed = true;
    try {
      final said = await withAdministration(ref, context.l10n, action);
      if (mounted) _say(said);
    } on DmsException catch (e) {
      if (mounted) _say(_errorText(e));
    } on AccountException catch (e) {
      changed = false;
      if (mounted) _say(_errorText(e));
    }
    if (mounted) setState(() => _busy = false);
    if (changed && mounted) await _load();
  }

  Future<void> _test(DmsAccount account) {
    final l = context.l10n;
    return _act(() async => dmsCheckText(l, await _service.test(account)));
  }

  Future<void> _remove(DmsAccount account) async {
    if (_busy) return;
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.dmsRemoveConfirm,
      detail: l.dmsRemoveConfirmDetail,
      confirm: l.dmsRemove,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _act(() async {
      await _service.remove(account);
      return l.dmsRemoved;
    });
  }

  Future<void> _add() async {
    final said = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const DmsAccountFormScreen()),
    );
    if (!mounted) return;
    if (said != null) _say(said);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final accounts = _accounts;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.dmsTitle),
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      floatingActionButton: accounts == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : _add,
              icon: const Icon(Icons.add),
              label: Text(l.dmsAdd),
            ),
      body: switch ((accounts, _failed)) {
        (_, final String failed) => AdminLoadFailed(
          text: failed,
          onRetry: _load,
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final List<DmsAccount> accounts, _) => AbsorbPointer(
          absorbing: _busy,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Text(
                  l.dmsDescription,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (accounts.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(l.dmsNone),
                ),
              for (final account in accounts)
                _AccountCard(
                  account: account,
                  onTest: () => _test(account),
                  onRemove: () => _remove(account),
                ),
            ],
          ),
        ),
      },
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.account,
    required this.onTest,
    required this.onRemove,
  });

  final DmsAccount account;
  final VoidCallback onTest;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final check = account.lastCheck;
    final provider = switch (account.provider) {
      DmsProvider.paperless => l.dmsProviderPaperless,
      DmsProvider.papra => l.dmsProviderPapra,
    };
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: const Icon(Icons.inventory_2_outlined),
            title: Text(account.name),
            subtitle: Text(
              [
                account.url,
                provider,
                check == null
                    ? l.dmsNeverChecked
                    : l.dmsLastCheck(formatMoment(context, check)),
              ].join('\n'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Wrap(
              spacing: 4,
              children: [
                TextButton.icon(
                  onPressed: onTest,
                  icon: const Icon(Icons.power_outlined),
                  label: Text(l.dmsTest),
                ),
                TextButton(
                  onPressed: onRemove,
                  style: TextButton.styleFrom(foregroundColor: scheme.error),
                  child: Text(l.dmsRemove),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
