import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/contacts/carddav_accounts.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import 'account_action.dart';
import 'carddav_screen.dart';

/// Connects a CardDAV account, or with [account] changes one; answers what
/// the page says afterwards. A refusal shows under the form, which stays
/// open.
class CarddavAccountFormScreen extends ConsumerStatefulWidget {
  const CarddavAccountFormScreen({
    super.key,
    this.account,
    this.accounts = const [],
  });

  final CarddavAccount? account;

  /// The accounts connected so far, to name a second one with the same
  /// address and user before the server fails on it.
  final List<CarddavAccount> accounts;

  @override
  ConsumerState<CarddavAccountFormScreen> createState() =>
      _CarddavAccountFormScreenState();
}

class _CarddavAccountFormScreenState
    extends ConsumerState<CarddavAccountFormScreen> {
  late final _name = TextEditingController(text: widget.account?.name);
  late final _url = TextEditingController(text: widget.account?.url);
  late final _username = TextEditingController(text: widget.account?.username);
  final _password = TextEditingController();
  String? _error;
  bool _saving = false;
  bool _closing = false;

  bool get _editing => widget.account != null;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  CarddavDraft get _draft => CarddavDraft(
    name: _name.text,
    url: _url.text,
    username: _username.text,
    password: _password.text,
  );

  bool get _dirty {
    final account = widget.account;
    return _name.text != (account?.name ?? '') ||
        _url.text != (account?.url ?? '') ||
        _username.text != (account?.username ?? '') ||
        _password.text.isNotEmpty;
  }

  Future<void> _save() async {
    if (_saving) return;
    final l = context.l10n;
    final draft = _draft;
    final account = widget.account;
    if (!draft.complete(editing: _editing)) {
      setState(() => _error = l.caldavFieldsMissing);
      return;
    }
    if (draft.clashes(widget.accounts, except: account?.id)) {
      setState(() => _error = l.caldavDuplicate);
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      final service = ref.read(carddavAccountsProvider);
      await withAdministration(
        ref,
        l,
        () => account == null
            ? service.add(draft)
            : service.update(account, draft),
      );
      if (!mounted) return;
      setState(() => _closing = true);
      Navigator.of(context).pop(_editing ? l.carddavUpdated : l.carddavAdded);
    } on CarddavException catch (e) {
      if (mounted) setState(() => _error = carddavErrorText(l, e));
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = adminErrorText(
          l,
          e,
          ref.read(adminUnlockProvider).stage,
          signedOut: l.carddavNeedsAdmin,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final error = _error;
    final hint = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return FormGuard(
      canPop: !_saving && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_editing ? l.carddavEdit : l.carddavAdd),
          actions: [
            TextButton(
              onPressed: _saving ? null : _save,
              child: Text(_editing ? l.save : l.add),
            ),
          ],
          bottom: _saving
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(4),
                  child: LinearProgressIndicator(),
                )
              : null,
        ),
        body: AbsorbPointer(
          absorbing: _saving,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              TextField(
                controller: _name,
                maxLength: 100,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: l.caldavName,
                  hintText: l.carddavNamePlaceholder,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _url,
                keyboardType: TextInputType.url,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: l.carddavUrl,
                  hintText: l.carddavUrlPlaceholder,
                  helperText: l.carddavUrlHint,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _username,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: l.caldavUsername,
                  counterText: '',
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _password,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                maxLength: 4096,
                decoration: InputDecoration(
                  labelText: l.caldavPassword,
                  helperText: [
                    if (_editing) l.carddavPasswordKeep,
                    l.caldavPasswordHint,
                  ].join('\n'),
                  helperMaxLines: 4,
                  counterText: '',
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 16),
              Text(l.carddavTrustHint, style: hint),
              if (error != null) ...[
                const SizedBox(height: 16),
                Text(
                  error,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
