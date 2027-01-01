import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/documents/dms_accounts.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import 'account_action.dart';
import 'dms_accounts_screen.dart';

/// Connects a DMS; answers what the page says afterwards. A refusal shows
/// under the form, which stays open.
class DmsAccountFormScreen extends ConsumerStatefulWidget {
  const DmsAccountFormScreen({super.key});

  @override
  ConsumerState<DmsAccountFormScreen> createState() =>
      _DmsAccountFormScreenState();
}

class _DmsAccountFormScreenState extends ConsumerState<DmsAccountFormScreen> {
  var _provider = DmsProvider.paperless;
  final _name = TextEditingController();
  final _url = TextEditingController();
  final _org = TextEditingController();
  final _token = TextEditingController();
  String? _error;
  bool _saving = false;
  bool _closing = false;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _org.dispose();
    _token.dispose();
    super.dispose();
  }

  DmsDraft get _draft => DmsDraft(
    provider: _provider,
    name: _name.text,
    url: _url.text,
    org: _org.text,
    token: _token.text,
  );

  bool get _dirty =>
      [_name, _url, _org, _token].any((field) => field.text.isNotEmpty);

  Future<void> _connect() async {
    if (_saving) return;
    final l = context.l10n;
    final draft = _draft;
    if (!draft.complete) {
      setState(() => _error = l.dmsFieldsMissing);
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      final service = ref.read(dmsAccountsProvider);
      await withAdministration(ref, l, () => service.add(draft));
      if (!mounted) return;
      setState(() => _closing = true);
      Navigator.of(context).pop(l.dmsConnected);
    } on DmsException catch (e) {
      if (mounted) setState(() => _error = dmsErrorText(l, e));
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = adminErrorText(
          l,
          e,
          ref.read(adminUnlockProvider).stage,
          signedOut: l.dmsNeedsAdmin,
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
    TextField field(
      TextEditingController controller,
      String label, {
      TextInputType? type,
      bool secret = false,
      int? max,
      String? hint,
    }) => TextField(
      controller: controller,
      keyboardType: type,
      obscureText: secret,
      autocorrect: false,
      enableSuggestions: false,
      maxLength: max,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        counterText: '',
      ),
      onChanged: (_) => setState(() {}),
    );
    return FormGuard(
      canPop: !_saving && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.dmsAdd),
          actions: [
            TextButton(
              onPressed: _saving ? null : _connect,
              child: Text(l.add),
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
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              DropdownButtonFormField<DmsProvider>(
                initialValue: _provider,
                // Closing the menu would give the focus back to a field
                // typed in before and open the keyboard.
                onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
                decoration: InputDecoration(labelText: l.dmsProvider),
                items: [
                  DropdownMenuItem(
                    value: DmsProvider.paperless,
                    child: Text(l.dmsProviderPaperless),
                  ),
                  DropdownMenuItem(
                    value: DmsProvider.papra,
                    child: Text(l.dmsProviderPapra),
                  ),
                ],
                onChanged: (provider) =>
                    setState(() => _provider = provider ?? _provider),
              ),
              const SizedBox(height: 16),
              field(_name, l.dmsName, max: 200),
              const SizedBox(height: 16),
              field(
                _url,
                l.dmsBaseUrl,
                type: TextInputType.url,
                max: 500,
                hint: 'https://...',
              ),
              if (_provider == DmsProvider.papra) ...[
                const SizedBox(height: 16),
                field(_org, l.dmsOrgId, max: 200),
              ],
              const SizedBox(height: 16),
              field(_token, l.dmsToken, secret: true, max: 500),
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
