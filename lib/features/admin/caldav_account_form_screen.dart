import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/calendar/caldav_accounts.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import 'account_action.dart';
import 'calendar_sync_screen.dart';

/// Connects a CalDAV account, changes [account], or with [apple] connects
/// the Apple calendar; answers
/// what the page says afterwards. The server tries the connection first, so
/// a refusal of the foreign server shows here, under the form, as in the web
/// app.
class CaldavAccountFormScreen extends ConsumerStatefulWidget {
  const CaldavAccountFormScreen({super.key, this.apple = false, this.account});

  /// The account to change; its password stays where none is typed.
  final CaldavAccount? account;

  /// The Apple calendar: no name, the address of iCloud filled in, the
  /// fields named as Apple names them.
  final bool apple;

  /// Where iCloud answers CalDAV.
  static const icloud = 'https://caldav.icloud.com';

  @override
  ConsumerState<CaldavAccountFormScreen> createState() =>
      _CaldavAccountFormScreenState();
}

class _CaldavAccountFormScreenState
    extends ConsumerState<CaldavAccountFormScreen> {
  late final _name = TextEditingController(text: widget.account?.name);
  late final _url = TextEditingController(text: _urlBefore);
  late final _username = TextEditingController(text: widget.account?.username);
  final _password = TextEditingController();
  String? _error;
  bool _saving = false;
  bool _closing = false;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  String get _urlBefore =>
      widget.account?.url ??
      (widget.apple ? CaldavAccountFormScreen.icloud : '');

  CaldavDraft get _draft => CaldavDraft(
    name: _name.text,
    url: _url.text,
    username: _username.text,
    password: _password.text,
  );

  bool get _dirty =>
      _name.text != (widget.account?.name ?? '') ||
      _username.text != (widget.account?.username ?? '') ||
      _password.text.isNotEmpty ||
      _url.text != _urlBefore;

  Future<void> _connect() async {
    if (_saving) return;
    final l = context.l10n;
    final draft = _draft;
    final apple = widget.apple;
    final account = widget.account;
    if (!(apple
        ? draft.completeForApple
        : account != null
        ? draft.completeForChange
        : draft.complete)) {
      setState(() => _error = l.caldavFieldsMissing);
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      final service = ref.read(caldavAccountsProvider);
      await withAdministration(
        ref,
        l,
        () => apple
            ? service.connectApple(draft)
            : account != null
            ? service.change(account, draft)
            : service.connect(draft),
      );
      if (!mounted) return;
      setState(() => _closing = true);
      Navigator.of(context).pop(
        apple
            ? l.appleConnected
            : account != null
            ? l.caldavUpdated
            : l.caldavAdded,
      );
    } on CaldavException catch (e) {
      if (mounted) setState(() => _error = caldavErrorText(l, e));
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = adminErrorText(
          l,
          e,
          ref.read(adminUnlockProvider).stage,
          signedOut: l.calSyncNeedsAdmin,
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
    return FormGuard(
      canPop: !_saving && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.apple
                ? l.appleConnect
                : widget.account != null
                ? l.caldavEdit
                : l.caldavAdd,
          ),
          actions: [
            TextButton(
              onPressed: _saving ? null : _connect,
              child: Text(
                widget.apple
                    ? l.appleConnectAction
                    : widget.account != null
                    ? l.save
                    : l.add,
              ),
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
              if (!widget.apple)
                TextField(
                  controller: _name,
                  maxLength: 100,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: l.caldavName,
                    hintText: l.caldavNamePlaceholder,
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
                  labelText: l.caldavUrl,
                  hintText: l.caldavUrlPlaceholder,
                  helperText: l.caldavUrlHint,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _username,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: widget.apple
                    ? TextInputType.emailAddress
                    : TextInputType.text,
                maxLength: widget.apple ? 254 : null,
                decoration: InputDecoration(
                  labelText: widget.apple ? l.appleIdLabel : l.caldavUsername,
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
                  labelText: widget.apple
                      ? l.applePasswordLabel
                      : l.caldavPassword,
                  helperText: widget.apple
                      ? l.applePasswordHint
                      : widget.account != null
                      ? l.caldavPasswordKeepHint
                      : l.caldavPasswordHint,
                  helperMaxLines: 2,
                  counterText: '',
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _connect(),
              ),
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
