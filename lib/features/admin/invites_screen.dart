import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/look/clock.dart';
import '../../core/members/member_invites.dart';
import '../../core/widgets/common.dart';
import 'account_action.dart';
import 'invite_form_screen.dart';
import 'members_screen.dart';

/// The open invitations to the household; an admin issues and revokes them
/// with the administration.
class InvitesScreen extends ConsumerStatefulWidget {
  const InvitesScreen({super.key});

  @override
  ConsumerState<InvitesScreen> createState() => _InvitesScreenState();
}

class _InvitesScreenState extends ConsumerState<InvitesScreen> {
  List<MemberInvite>? _invites;

  /// Why the page could not load; `null` while it loads or once it did.
  String? _failed;
  bool _busy = false;

  MemberInvites get _service => ref.read(memberInvitesProvider);

  @override
  void initState() {
    super.initState();
    // The texts of the administration need the page in place first.
    unawaited(Future.microtask(_load));
  }

  String _errorText(AccountException e) => adminErrorText(
    context.l10n,
    e,
    ref.read(adminUnlockProvider).stage,
    signedOut: context.l10n.invitesNeedsAdmin,
  );

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final invites = await withAdministration(
        ref,
        context.l10n,
        _service.read,
      );
      if (mounted) setState(() => _invites = invites);
    } on AccountException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _issue() async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const InviteFormScreen()));
    if (mounted) await _load();
  }

  Future<void> _revoke(MemberInvite invite) async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.invitesRevokeTitle,
      detail: l.invitesRevokeDetail,
      confirm: l.invitesRevoke,
      destructive: true,
    );
    if (!sure || !mounted) return;
    setState(() => _busy = true);
    try {
      await withAdministration(ref, l, () => _service.revoke(invite.id));
      if (!mounted) return;
      setState(() => _invites = [...?_invites]..remove(invite));
      _say(l.invitesRevoked);
    } on AccountException catch (e) {
      if (mounted) _say(_errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final invites = _invites;
    return Scaffold(
      appBar: AppBar(title: Text(l.invitesTitle)),
      floatingActionButton: invites == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : _issue,
              icon: const Icon(Icons.add_link),
              label: Text(l.invitesAdd),
            ),
      body: switch ((invites, _failed)) {
        (_, final String failed) => AdminLoadFailed(
          text: failed,
          onRetry: _load,
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final List<MemberInvite> invites, _) => AbsorbPointer(
          absorbing: _busy,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Text(
                  l.invitesHint,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (invites.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(l.invitesEmpty),
                ),
              for (final invite in invites)
                ListTile(
                  leading: const Icon(Icons.mail_outline),
                  title: Text(invite.name ?? l.invitesUntitled),
                  subtitle: Text(
                    [
                      [
                        if (invite.username case final username?
                            when username != invite.name)
                          username,
                        familyRoleLabel(l, invite.familyRole),
                        if (invite.admin) l.membersAdmin,
                      ].join(' · '),
                      if (invite.expiresAt case final until?)
                        l.invitesExpires(
                          numericDate(until, FormatsScope.of(context)),
                        ),
                    ].join('\n'),
                  ),
                  isThreeLine: invite.expiresAt != null,
                  trailing: IconButton(
                    tooltip: l.invitesRevoke,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _revoke(invite),
                  ),
                ),
            ],
          ),
        ),
      },
    );
  }
}
