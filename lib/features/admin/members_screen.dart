import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/api/server_since.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/members/member_admin.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_circle.dart';
import '../../l10n/app_localizations.dart';
import 'account_action.dart';
import 'invites_screen.dart';
import 'profile_screen.dart' show PickProfilePicture;
import 'member_form_screen.dart';

/// The name of a role in the family.
String familyRoleLabel(AppLocalizations l, String role) => switch (role) {
  'dad' => l.familyRoleDad,
  'mom' => l.familyRoleMom,
  'parent' => l.familyRoleParent,
  'child' => l.familyRoleChild,
  'grandparent' => l.familyRoleGrandparent,
  'relative' => l.familyRoleRelative,
  _ => l.familyRoleOther,
};

/// The accounts of the household; an admin files, changes and removes them
/// with the administration.
class MembersScreen extends ConsumerStatefulWidget {
  const MembersScreen({super.key, this.pickPicture});

  /// Where the form takes a picture from, unless the system's camera or
  /// chooser; for tests.
  final PickProfilePicture? pickPicture;

  @override
  ConsumerState<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends ConsumerState<MembersScreen> {
  List<MemberAccount>? _accounts;

  /// Why the page could not load; `null` while it loads or once it did.
  String? _failed;

  MemberAdmin get _admin => ref.read(memberAdminProvider);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final accounts = await _admin.read();
      if (mounted) setState(() => _accounts = accounts);
    } on AccountException catch (e) {
      if (mounted) {
        setState(
          () => _failed = accountErrorText(
            context.l10n,
            e,
            ref.read(adminUnlockProvider).stage,
          ),
        );
      }
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _open([MemberAccount? account]) async {
    final said = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => MemberFormScreen(
          account: account,
          pickPicture: widget.pickPicture,
          others: [
            for (final other in _accounts ?? const <MemberAccount>[])
              if (other.id != account?.id && !other.former) other,
          ],
        ),
      ),
    );
    if (!mounted || said == null) return;
    _say(said);
    // The own account gave its admin role up: the page is no longer for
    // it. The administration below shows what was said.
    if (!ref.read(adminUnlockProvider).admin) {
      Navigator.of(context).pop();
      return;
    }
    await _load();
  }

  /// A former account comes back or goes for good; an older server only
  /// knows the latter.
  Future<void> _openFormer(MemberAccount account) async {
    final l = context.l10n;
    final comesBack = await ref
        .read(serverSinceProvider((2, 104)).future)
        .catchError((_) => false);
    if (!mounted) return;
    var back = false;
    if (comesBack) {
      final chosen = await showModalBottomSheet<bool>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(account.displayName),
                subtitle: Text(l.membersFormerHint),
              ),
              ListTile(
                key: const ValueKey('former reactivate'),
                leading: const Icon(Icons.restart_alt),
                title: Text(l.membersReactivate),
                onTap: () => Navigator.of(context).pop(true),
              ),
              ListTile(
                key: const ValueKey('former remove'),
                leading: const Icon(Icons.delete_outline),
                title: Text(l.membersRemove),
                onTap: () => Navigator.of(context).pop(false),
              ),
            ],
          ),
        ),
      );
      if (chosen == null || !mounted) return;
      back = chosen;
    }
    final said = back
        ? await reactivateMember(context, ref, account)
        : (await removeMember(context, ref, account))?.text;
    if (!mounted || said == null) return;
    _say(said);
    if (said != l.membersNeedsAdmin) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final own = ref.watch(authProvider).value?.account.user.id;
    final accounts = _accounts;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.membersTitle),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(builder: (_) => const InvitesScreen()),
            ),
            icon: const Icon(Icons.mail_outline),
            label: Text(l.invitesTitle),
          ),
        ],
      ),
      floatingActionButton: accounts == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _open,
              icon: const Icon(Icons.person_add_alt),
              label: Text(l.membersAdd),
            ),
      body: switch ((accounts, _failed)) {
        (_, final String failed) => AdminLoadFailed(
          text: failed,
          onRetry: _load,
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final List<MemberAccount> accounts, _) => RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              for (final account in accounts)
                ListTile(
                  leading: ExcludeSemantics(
                    child: Opacity(
                      opacity: account.former ? 0.5 : 1,
                      child: MemberCircle(
                        id: account.id,
                        color: parseHexColor(account.color ?? ''),
                        child: Text(
                          account.displayName.isEmpty
                              ? '?'
                              : account.displayName.characters.first
                                    .toUpperCase(),
                        ),
                      ),
                    ),
                  ),
                  title: Text(
                    account.id == own
                        ? '${account.displayName} · ${l.membersYou}'
                        : account.displayName,
                  ),
                  subtitle: Text(
                    [
                      account.username,
                      if (account.worker)
                        l.membersWorker
                      else
                        familyRoleLabel(l, account.familyRole),
                      if (account.admin) l.membersAdmin,
                      if (account.former) l.membersFormer,
                    ].join(' · '),
                  ),
                  trailing: account.former
                      ? null
                      : const Icon(Icons.chevron_right),
                  onTap: account.former
                      ? () => _openFormer(account)
                      : () => _open(account),
                ),
            ],
          ),
        ),
      },
    );
  }
}

/// Asks whether the former [account] shall come back and brings it back with
/// the administration; answers what to say afterwards, `null` where nobody
/// wanted it.
Future<String?> reactivateMember(
  BuildContext context,
  WidgetRef ref,
  MemberAccount account,
) async {
  final l = context.l10n;
  final sure = await confirmAction(
    context,
    title: l.membersReactivateTitle(account.displayName),
    // The household help never signs in.
    detail: account.worker
        ? null
        : l.membersReactivateDetail(account.displayName),
    confirm: l.membersReactivate,
  );
  if (!sure || !context.mounted) return null;
  return _administeredAnswer(
    ref,
    l,
    () => ref.read(memberAdminProvider).reactivate(account),
    done: l.membersReactivated(account.displayName),
  );
}

/// Asks whether the own arrangement of [account] shall go and takes it
/// away; answers as [reactivateMember].
Future<String?> resetMemberLayout(
  BuildContext context,
  WidgetRef ref,
  MemberAccount account,
) async {
  final l = context.l10n;
  final sure = await confirmAction(
    context,
    title: l.membersLayoutResetTitle(account.displayName),
    detail: l.membersLayoutResetDetail(account.displayName),
    confirm: l.membersLayoutReset,
  );
  if (!sure || !context.mounted) return null;
  return _administeredAnswer(
    ref,
    l,
    () => ref.read(memberAdminProvider).resetLayout(account),
    done: l.membersLayoutResetDone(account.displayName),
  );
}

/// Runs [action] with the administration and says [done], or what went
/// wrong.
Future<String> _administeredAnswer(
  WidgetRef ref,
  AppLocalizations l,
  Future<void> Function() action, {
  required String done,
}) async {
  try {
    await withAdministration(ref, l, action);
    return done;
  } on MemberRefusal catch (e) {
    return memberProblemText(l, e.problem);
  } on AccountException catch (e) {
    return adminErrorText(
      l,
      e,
      ref.read(adminUnlockProvider).stage,
      signedOut: l.membersNeedsAdmin,
    );
  }
}

/// Asks whether [account] shall go and removes it with the administration;
/// answers what to say afterwards and whether the account is gone from the
/// household, `null` where nobody wanted it.
Future<({String text, bool removed})?> removeMember(
  BuildContext context,
  WidgetRef ref,
  MemberAccount account,
) async {
  final l = context.l10n;
  final sure = await confirmAction(
    context,
    title: l.membersRemoveTitle(account.displayName),
    detail: l.membersRemoveDetail(account.displayName),
    confirm: l.membersRemove,
    destructive: true,
  );
  if (!sure || !context.mounted) return null;
  try {
    final removal = await withAdministration(
      ref,
      l,
      () => ref.read(memberAdminProvider).remove(account),
    );
    return (
      text: switch (removal.outcome) {
        MemberRemoval.deleted => l.membersDeleted(account.displayName),
        MemberRemoval.deactivated => [
          l.membersDeactivated(account.displayName),
          if (removal.openTasks > 0) l.membersOpenTasks(removal.openTasks),
        ].join(' '),
      },
      removed: true,
    );
  } on MemberRefusal catch (e) {
    return (text: memberProblemText(l, e.problem), removed: false);
  } on AccountException catch (e) {
    return (
      text: adminErrorText(
        l,
        e,
        ref.read(adminUnlockProvider).stage,
        signedOut: l.membersNeedsAdmin,
      ),
      removed: false,
    );
  }
}

/// What the app says where the server refused an account.
String memberProblemText(AppLocalizations l, MemberProblem problem) =>
    switch (problem) {
      MemberProblem.usernameInvalid => l.membersUsernameInvalid,
      MemberProblem.usernameTaken => l.membersUsernameTaken,
      MemberProblem.lastAdmin => l.membersLastAdmin,
      MemberProblem.lastSsoAdmin => l.membersLastSsoAdmin,
      MemberProblem.ownAccount => l.membersOwnAccount,
      MemberProblem.gone => l.membersGone,
      MemberProblem.alreadyActive => l.membersAlreadyActive,
      MemberProblem.homeAssistantInvalid => l.membersHaUserInvalid,
      MemberProblem.homeAssistantTaken => l.membersHaUserTaken,
      MemberProblem.homeAssistantNoPassword => l.membersHaUserNoPassword,
      MemberProblem.ssoEmailRequired => l.membersSsoEmailRequired,
      MemberProblem.ssoEmailAmbiguous => l.membersSsoEmailAmbiguous,
    };
