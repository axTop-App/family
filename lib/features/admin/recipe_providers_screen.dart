import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/recipes/recipe_providers.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'account_action.dart';
import 'recipe_provider_form_screen.dart';

/// The sentence of the app for a case the server names; never the
/// server's own words, as in the web app. [status] for a run the service
/// answered with an error.
String recipeProviderText(
  AppLocalizations l,
  RecipeProviderFailure failure, {
  int? status,
}) => switch (failure) {
  RecipeProviderFailure.gone => l.recipeProvErrGone,
  RecipeProviderFailure.urlInvalid => l.recipeProvErrUrl,
  RecipeProviderFailure.externalUrlInvalid => l.recipeProvErrExternalUrl,
  RecipeProviderFailure.privateNetwork => l.recipeProvErrPrivate,
  RecipeProviderFailure.connectionFailed => l.recipeProvErrConnection,
  RecipeProviderFailure.exists => l.recipeProvErrExists,
  RecipeProviderFailure.syncAuth => l.recipeProvErrSyncAuth,
  RecipeProviderFailure.syncWrongUrl => l.recipeProvErrSyncWrongUrl,
  RecipeProviderFailure.syncStatus when status != null =>
    l.recipeProvErrSyncStatus(status),
  RecipeProviderFailure.syncTimeout => l.recipeProvErrSyncTimeout,
  RecipeProviderFailure.syncUnreachable => l.recipeProvErrSyncUnreachable,
  RecipeProviderFailure.syncCertificate => l.recipeProvErrSyncCertificate,
  RecipeProviderFailure.syncBadResponse => l.recipeProvErrSyncBadResponse,
  RecipeProviderFailure.syncStatus ||
  RecipeProviderFailure.syncUnknown => l.recipeProvErrSyncUnknown,
};

String recipeServiceLabel(RecipeService service) => switch (service) {
  RecipeService.mealie => 'Mealie',
  RecipeService.tandoor => 'Tandoor',
};

/// The page "Rezeptdienste": the Mealie and Tandoor accounts recipes are
/// mirrored from.
class RecipeProvidersScreen extends ConsumerStatefulWidget {
  const RecipeProvidersScreen({super.key});

  @override
  ConsumerState<RecipeProvidersScreen> createState() =>
      _RecipeProvidersScreenState();
}

class _RecipeProvidersScreenState extends ConsumerState<RecipeProvidersScreen> {
  List<RecipeProvider>? _accounts;
  String? _failed;
  bool _busy = false;

  RecipeProviders get _service => ref.read(recipeProvidersProvider);

  @override
  void initState() {
    super.initState();
    // The texts of the administration need the page in place first.
    unawaited(Future.microtask(_load));
  }

  String _errorText(Object e) => switch (e) {
    RecipeProviderException() => recipeProviderText(context.l10n, e.failure),
    AccountException() => adminErrorText(
      context.l10n,
      e,
      ref.read(adminUnlockProvider).stage,
      signedOut: context.l10n.recipeProvNeedsAdmin,
    ),
    _ => '$e',
  };

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final accounts = await withAdministration(
        ref,
        context.l10n,
        _service.status,
      );
      if (mounted) setState(() => _accounts = accounts);
    } on RecipeProviderException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    } on AccountException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Runs [action] with the administration, one at a time, says what it
  /// answers or why it did not happen and reads the page anew where the
  /// server was reached. [failed] words a failed run.
  Future<void> _act(Future<String> Function() action, {String? failed}) async {
    if (_busy) return;
    setState(() => _busy = true);
    var reached = true;
    try {
      final said = await withAdministration(ref, context.l10n, action);
      if (mounted) _say(said);
    } on RecipeProviderException catch (e) {
      if (mounted) {
        final gone = e.failure == RecipeProviderFailure.gone;
        _say(failed != null && !gone ? failed : _errorText(e));
      }
    } on AccountException catch (e) {
      reached = e.failure != AccountFailure.offline;
      if (mounted) _say(_errorText(e));
    }
    if (mounted) setState(() => _busy = false);
    if (reached && mounted) await _load();
  }

  Future<void> _sync(RecipeProvider account) {
    final l = context.l10n;
    return _act(() async {
      await _service.sync(account);
      return l.recipeProvSynced;
    }, failed: l.recipeProvSyncFailed);
  }

  Future<void> _toggle(RecipeProvider account) {
    final l = context.l10n;
    return _act(() async {
      await _service.setEnabled(account, enabled: !account.enabled);
      return l.recipeProvUpdated;
    });
  }

  Future<void> _remove(RecipeProvider account) async {
    if (_busy) return;
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.caldavDisconnectTitle(account.name),
      detail: l.recipeProvDeleteDetail(account.recipes),
      confirm: l.recipeProvDelete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _act(() async {
      await _service.remove(account);
      return l.recipeProvDeleted;
    });
  }

  Future<void> _editLink(RecipeProvider account) async {
    if (_busy) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _LinkDialog(account: account, service: _service),
    );
    if (saved != true || !mounted) return;
    _say(context.l10n.recipeProvUpdated);
    await _load();
  }

  Future<void> _add() async {
    final said = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const RecipeProviderFormScreen()),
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
        title: Text(l.recipeProvTitle),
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
              label: Text(l.recipeProvAdd),
            ),
      body: switch ((accounts, _failed)) {
        (_, final String failed) => AdminLoadFailed(
          text: failed,
          onRetry: _load,
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final List<RecipeProvider> accounts, _) => AbsorbPointer(
          absorbing: _busy,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Text(
                  l.recipeProvDescription,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (accounts.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(l.recipeProvEmpty),
                ),
              for (final account in accounts)
                _AccountCard(
                  account: account,
                  onSync: () => _sync(account),
                  onLink: () => _editLink(account),
                  onToggle: () => _toggle(account),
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
    required this.onSync,
    required this.onLink,
    required this.onToggle,
    required this.onRemove,
  });

  final RecipeProvider account;
  final VoidCallback onSync;
  final VoidCallback onLink;
  final VoidCallback onToggle;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final last = account.lastSync;
    final failure = account.failure;
    // As the web app words it, and a disabled account says so.
    final connected = failure == null && last != null;
    final status = !account.enabled
        ? l.recipeProvDisabled
        : connected
        ? l.caldavConnected
        : l.recipeProvNotConnected;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: Icon(
              Icons.restaurant_menu_outlined,
              color: failure != null
                  ? scheme.error
                  : connected && account.enabled
                  ? scheme.primary
                  : scheme.onSurfaceVariant,
            ),
            title: Text(account.name),
            subtitle: Text(
              [
                status,
                recipeServiceLabel(account.service),
                if (last != null)
                  l.caldavLastSync(formatMoment(context, last))
                else
                  l.caldavNeverSynced,
                account.url,
              ].join('\n'),
            ),
            isThreeLine: true,
          ),
          if (failure != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                l.recipeProvLastError(
                  recipeProviderText(l, failure, status: account.failureStatus),
                ),
                style: TextStyle(color: scheme.error),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Wrap(
              spacing: 4,
              children: [
                TextButton.icon(
                  onPressed: onSync,
                  icon: const Icon(Icons.sync),
                  label: Text(l.caldavSyncNow),
                ),
                TextButton(
                  onPressed: onLink,
                  child: Text(l.recipeProvEditLink),
                ),
                TextButton(
                  onPressed: onToggle,
                  child: Text(
                    account.enabled ? l.recipeProvDisable : l.recipeProvEnable,
                  ),
                ),
                TextButton(
                  onPressed: onRemove,
                  style: TextButton.styleFrom(foregroundColor: scheme.error),
                  child: Text(l.recipeProvDelete),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Changes where the "open in" links of [account] lead; answers `true`
/// once saved. A refusal shows in the dialog, which stays open.
class _LinkDialog extends ConsumerStatefulWidget {
  const _LinkDialog({required this.account, required this.service});

  final RecipeProvider account;
  final RecipeProviders service;

  @override
  ConsumerState<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends ConsumerState<_LinkDialog> {
  late final _url = TextEditingController(text: widget.account.externalUrl);
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final l = context.l10n;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await withAdministration(
        ref,
        l,
        () => widget.service.setExternalUrl(widget.account, _url.text),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on RecipeProviderException catch (e) {
      if (mounted) setState(() => _error = recipeProviderText(l, e.failure));
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = adminErrorText(
          l,
          e,
          ref.read(adminUnlockProvider).stage,
          signedOut: l.recipeProvNeedsAdmin,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final error = _error;
    return AlertDialog(
      title: Text(l.recipeProvEditLink),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: l.recipeProvExternalUrl,
                hintText: 'https://cook.example.com',
                helperText: l.recipeProvExternalUrlHint(
                  recipeServiceLabel(widget.account.service),
                ),
                helperMaxLines: 6,
              ),
              onSubmitted: (_) => _save(),
            ),
            if (error != null) ...[
              const SizedBox(height: 12),
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        TextButton(onPressed: _saving ? null : _save, child: Text(l.save)),
      ],
    );
  }
}
