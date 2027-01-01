import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/members/member_admin.dart';
import '../../core/members/member_invites.dart';
import '../../core/share/page_out.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import 'account_action.dart';
import 'members_screen.dart';

final _username = RegExp(r'^[a-zA-Z0-9._-]{3,64}$');

/// Issues an invitation and shows its link the one time it is known.
class InviteFormScreen extends ConsumerStatefulWidget {
  const InviteFormScreen({super.key});

  @override
  ConsumerState<InviteFormScreen> createState() => _InviteFormScreenState();
}

class _InviteFormScreenState extends ConsumerState<InviteFormScreen> {
  InviteDraft _draft = const InviteDraft();
  IssuedInvite? _issued;
  String? _usernameError;
  bool _saving = false;
  bool _closing = false;

  bool get _dirty =>
      _issued == null &&
      (_draft.displayName.isNotEmpty ||
          _draft.username.isNotEmpty ||
          _draft.email.isNotEmpty ||
          _draft.familyRole != 'other' ||
          !_draft.restricted ||
          _draft.admin);

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _create() async {
    final l = context.l10n;
    final username = _draft.username.trim();
    if (username.isNotEmpty && !_username.hasMatch(username)) {
      setState(() => _usernameError = l.membersUsernameInvalid);
      return;
    }
    setState(() => _saving = true);
    try {
      final issued = await withAdministration(
        ref,
        l,
        () => ref.read(memberInvitesProvider).issue(_draft),
      );
      if (mounted) setState(() => _issued = issued);
    } on MemberRefusal catch (e) {
      if (mounted) {
        setState(() => _usernameError = memberProblemText(l, e.problem));
      }
    } on AccountException catch (e) {
      if (mounted) {
        _say(
          adminErrorText(
            l,
            e,
            ref.read(adminUnlockProvider).stage,
            signedOut: l.invitesNeedsAdmin,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _share(IssuedInvite issued) async {
    final l = context.l10n;
    await ref
        .read(pageOutProvider)
        .shareText('${issued.link}', subject: l.invitesShareSubject);
  }

  Future<void> _copy(IssuedInvite issued) async {
    await Clipboard.setData(ClipboardData(text: '${issued.link}'));
    if (mounted) _say(context.l10n.invitesCopied);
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
    final issued = _issued;
    return FormGuard(
      canPop: !_saving && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.invitesAdd),
          actions: [
            if (issued == null)
              TextButton(
                onPressed: _saving ? null : _create,
                child: Text(l.invitesCreate),
              )
            else
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l.invitesDone),
              ),
          ],
        ),
        body: issued == null ? _form(context) : _link(context, issued),
      ),
    );
  }

  Widget _link(BuildContext context, IssuedInvite issued) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Text(l.invitesLinkTitle, style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SelectableText('${issued.link}'),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          l.invitesLinkOnce,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => _share(issued),
              icon: const Icon(Icons.share_outlined),
              label: Text(l.invitesShare),
            ),
            OutlinedButton.icon(
              onPressed: () => _copy(issued),
              icon: const Icon(Icons.copy_outlined),
              label: Text(l.invitesCopy),
            ),
          ],
        ),
        if (_draft.sendEmail && _draft.email.trim().isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(issued.emailSent ? l.invitesEmailSent : l.invitesEmailNotSent),
        ],
      ],
    );
  }

  Widget _form(BuildContext context) {
    final l = context.l10n;
    final hasEmail = _draft.email.trim().isNotEmpty;
    return AbsorbPointer(
      absorbing: _saving,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            l.invitesHint,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: l.membersDisplayName),
            onChanged: (text) =>
                setState(() => _draft = _draft.copyWith(displayName: text)),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _draft.familyRole,
            isExpanded: true,
            decoration: InputDecoration(labelText: l.membersFamilyRole),
            items: [
              for (final role in familyRoles)
                DropdownMenuItem(
                  value: role,
                  child: Text(familyRoleLabel(l, role)),
                ),
            ],
            onChanged: (role) =>
                setState(() => _draft = _draft.copyWith(familyRole: role)),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<bool>(
            initialValue: _draft.restricted,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: l.invitesPreset,
              helperText: _draft.restricted
                  ? l.invitesPresetRestrictedHint
                  : l.invitesPresetRoleHint,
              helperMaxLines: 4,
            ),
            items: [
              DropdownMenuItem(
                value: true,
                child: Text(l.invitesPresetRestricted),
              ),
              DropdownMenuItem(value: false, child: Text(l.invitesPresetRole)),
            ],
            onChanged: (restricted) => setState(
              () => _draft = _draft.copyWith(restricted: restricted),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            autocorrect: false,
            decoration: InputDecoration(
              labelText: l.membersUsername,
              helperText: l.invitesUsernameHint,
              helperMaxLines: 3,
              errorText: _usernameError,
              errorMaxLines: 3,
            ),
            onChanged: (text) => setState(() {
              _draft = _draft.copyWith(username: text);
              _usernameError = null;
            }),
          ),
          const SizedBox(height: 16),
          TextField(
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: InputDecoration(labelText: l.membersEmail),
            onChanged: (text) =>
                setState(() => _draft = _draft.copyWith(email: text)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.invitesSendEmail),
            value: hasEmail && _draft.sendEmail,
            onChanged: hasEmail
                ? (on) =>
                      setState(() => _draft = _draft.copyWith(sendEmail: on))
                : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.membersAdmin),
            subtitle: Text(l.membersAdminHint),
            value: _draft.admin,
            onChanged: (on) =>
                setState(() => _draft = _draft.copyWith(admin: on)),
          ),
        ],
      ),
    );
  }
}
