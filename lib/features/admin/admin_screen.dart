import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/admin/admin_unlock.dart';
import '../../core/admin/admin_vault.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/session.dart';
import '../../core/lock/app_lock.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/icon_tile.dart';
import '../../core/widgets/member_circle.dart';
import '../../l10n/app_localizations.dart';
import '../../core/look/clock.dart';

/// Until when the administration is open, as the hour and minute.
String adminOpenUntil(AppLocalizations l, DateTime until) =>
    l.adminOpenUntil(clockText(until, l.localeName));

/// What the person is told where a step of the administration did not
/// end with it open; `null` where they gave up.
String? adminFailureText(AppLocalizations l, AdminFailure failure) =>
    switch (failure) {
      AdminFailure.wrongPassword => l.adminErrorPassword,
      AdminFailure.wrongCode => l.errorSecondFactor,
      AdminFailure.tooMany => l.errorRateLimited,
      AdminFailure.passwordOff => l.adminErrorPasswordOff,
      AdminFailure.cannotSignIn => l.errorAccountCannotSignIn,
      AdminFailure.otherAccount => l.adminErrorOtherAccount,
      AdminFailure.offline => l.adminErrorOffline,
      AdminFailure.ended => l.adminErrorEnded,
      AdminFailure.keyGone => l.adminErrorKeyGone,
      AdminFailure.lockout => l.adminErrorLockout,
      // The person gave up; there is nothing to tell them.
      AdminFailure.canceled => null,
      AdminFailure.failed => l.errorGeneric,
    };

/// The line on "More" that leads to the administration and says where it
/// stands.
class AdminTile extends ConsumerStatefulWidget {
  const AdminTile({super.key});

  @override
  ConsumerState<AdminTile> createState() => _AdminTileState();
}

class _AdminTileState extends ConsumerState<AdminTile> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // No timer runs while the device sleeps.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.read(adminUnlockProvider.notifier).check(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final admin = ref.watch(adminUnlockProvider);
    final until = admin.until;
    return ListTile(
      leading: IconTile(
        admin.stage == AdminStage.open
            ? Icons.lock_open_outlined
            : Icons.admin_panel_settings_outlined,
      ),
      title: Text(l.adminTitle),
      subtitle: Text(switch (admin.stage) {
        AdminStage.none => l.adminTileNone,
        AdminStage.locked => l.adminTileLocked,
        AdminStage.open when admin.withApp => l.adminOpenWithApp,
        AdminStage.open => until == null ? '' : adminOpenUntil(l, until),
      }),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push('/more/admin'),
    );
  }
}

/// Where the person signs in with the password beside the device, unlocks
/// what the device keeps of it, and chooses for how long that holds.
/// Whether a fingerprint or face is enrolled that the system takes without
/// the lock of the device; asked again when the page comes back in sight.
final adminBiometricProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(adminVaultProvider).biometric(),
);

class AdminScreen extends ConsumerStatefulWidget {
  const AdminScreen({super.key});

  @override
  ConsumerState<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends ConsumerState<AdminScreen> {
  final _password = TextEditingController();
  final _code = TextEditingController();
  late final AppLifecycleListener _lifecycle;
  bool _busy = false;
  String? _error;

  AdminUnlock get _unlock => ref.read(adminUnlockProvider.notifier);

  @override
  void initState() {
    super.initState();
    // The device may have got a lock since the app last asked, as on the
    // way back from the settings of the system.
    _unlock.refresh();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _unlock.check();
        _unlock.refresh();
        // A fingerprint may have been enrolled in the settings meanwhile.
        ref.invalidate(adminBiometricProvider);
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  VaultPrompt get _keepPrompt => VaultPrompt(
    title: context.l10n.adminPromptKeepTitle,
    subtitle: context.l10n.adminPromptKeepSubtitle,
  );

  String? _words(AdminFailure failure) =>
      adminFailureText(context.l10n, failure);

  Future<void> _run(Future<AdminFailure?> Function() step) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final failure = await step();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = failure == null ? null : _words(failure);
    });
  }

  Future<void> _signIn() async {
    final password = _password.text;
    if (password.isEmpty) return;
    FocusScope.of(context).unfocus();
    final prompt = _keepPrompt;
    await _run(() => _unlock.signIn(password, prompt));
    _password.clear();
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (code.isEmpty) return;
    FocusScope.of(context).unfocus();
    final prompt = _keepPrompt;
    await _run(() => _unlock.verify(code, prompt));
    _code.clear();
  }

  Future<void> _open(String name) {
    final l = context.l10n;
    return _run(
      () => _unlock.unlock(
        VaultPrompt(title: l.adminPromptUnlockTitle, subtitle: name),
      ),
    );
  }

  Future<void> _setStrict(bool on, String name) {
    final l = context.l10n;
    return _run(
      () => _unlock.setStrict(
        on,
        VaultPrompt(title: l.adminStrictTitle, subtitle: name),
      ),
    );
  }

  Future<void> _signOut() async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final agreed = await confirmAction(
      context,
      title: l.adminSignOutConfirm,
      detail: l.adminSignOutDetail,
      confirm: l.adminSignOut,
    );
    if (!agreed || !mounted || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final ended = await _unlock.signOut(
      VaultPrompt(
        title: l.adminSignOut,
        subtitle: l.adminPromptSignOutSubtitle,
      ),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = ended == AdminSignOut.lockout ? l.adminErrorLockout : null;
    });
    final said = switch (ended) {
      AdminSignOut.done => l.adminSignedOut,
      AdminSignOut.notReached => l.adminSignedOutNotReached,
      AdminSignOut.canceled || AdminSignOut.lockout => null,
    };
    if (said != null) messenger.showSnackBar(SnackBar(content: Text(said)));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final session = ref.watch(authProvider).value;
    final admin = ref.watch(adminUnlockProvider);
    if (session == null) return const SizedBox.shrink();
    return Scaffold(
      appBar: AppBar(title: Text(l.adminTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          ...switch (admin.stage) {
            AdminStage.none when admin.codeAsked => _codeStep(),
            AdminStage.none => _passwordStep(session, admin),
            AdminStage.locked => _lockedStep(session),
            AdminStage.open => _openStep(session, admin),
          },
          const SizedBox(height: 24),
          const Divider(),
          _HoldChoice(
            minutes: admin.minutes,
            withApp: ref.watch(appLockProvider.select((lock) => lock.on)),
            strict: admin.strict,
            onChosen: (minutes) => _unlock.setMinutes(minutes),
          ),
          // Without a lock on the device the system asks for nothing.
          if (admin.ready == VaultReady.ok) ...[
            const SizedBox(height: 8),
            _StrictChoice(
              on: admin.strict,
              enrolled: ref.watch(adminBiometricProvider).value ?? false,
              open: admin.stage == AdminStage.open,
              onChanged: _busy
                  ? null
                  : (on) => _setStrict(on, session.account.user.displayName),
            ),
          ],
        ],
      ),
    );
  }

  Widget _quiet(String text) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }

  List<Widget> _errorLine() {
    final error = _error;
    if (error == null) return const [];
    return [
      const SizedBox(height: 12),
      Semantics(
        liveRegion: true,
        child: Text(
          error,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
    ];
  }

  Widget _button(String label, VoidCallback action, {IconData? icon}) {
    final child = _busy
        ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Text(label);
    return icon == null
        ? FilledButton(onPressed: _busy ? null : action, child: child)
        : FilledButton.icon(
            onPressed: _busy ? null : action,
            icon: Icon(icon),
            label: child,
          );
  }

  List<Widget> _passwordStep(Session session, AdminState admin) {
    final l = context.l10n;
    return [
      Text(l.adminIntro),
      const SizedBox(height: 12),
      _quiet(switch (admin.ready) {
        VaultReady.ok => admin.strict ? l.adminKeepOkStrict : l.adminKeepOk,
        VaultReady.noLock => l.adminKeepNoLock,
        VaultReady.unsupported => l.adminKeepUnsupported,
      }),
      const SizedBox(height: 20),
      Text(
        l.adminAccount(session.account.user.username),
        style: Theme.of(context).textTheme.titleSmall,
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _password,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        autofillHints: const [AutofillHints.password],
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          labelText: l.passwordLabel,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) => _signIn(),
      ),
      ..._errorLine(),
      const SizedBox(height: 20),
      _button(l.signIn, _signIn),
    ];
  }

  List<Widget> _codeStep() {
    final l = context.l10n;
    return [
      Text(l.secondFactorTitle, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      _quiet(l.secondFactorHelp),
      const SizedBox(height: 20),
      TextField(
        controller: _code,
        autofocus: true,
        autocorrect: false,
        autofillHints: const [AutofillHints.oneTimeCode],
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          labelText: l.secondFactorLabel,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) => _verify(),
      ),
      ..._errorLine(),
      const SizedBox(height: 20),
      _button(l.signIn, _verify),
      const SizedBox(height: 4),
      TextButton(
        onPressed: _busy
            ? null
            : () {
                _code.clear();
                setState(() => _error = null);
                _unlock.cancelCode();
              },
        child: Text(l.back),
      ),
    ];
  }

  List<Widget> _lockedStep(Session session) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return [
      const SizedBox(height: 8),
      Icon(Icons.lock_outline, size: 48, color: theme.colorScheme.primary),
      const SizedBox(height: 12),
      Text(
        l.adminLockedText,
        style: theme.textTheme.titleMedium,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 4),
      Text(
        ref.read(adminUnlockProvider).strict
            ? l.adminLockedHintStrict
            : l.adminLockedHint,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
        textAlign: TextAlign.center,
      ),
      ..._errorLine(),
      const SizedBox(height: 20),
      _button(
        l.adminUnlock,
        () => _open(session.account.user.displayName),
        icon: Icons.fingerprint,
      ),
      const SizedBox(height: 4),
      TextButton(
        onPressed: _busy ? null : _signOut,
        child: Text(l.adminSignOut),
      ),
    ];
  }

  List<Widget> _openStep(Session session, AdminState admin) {
    final l = context.l10n;
    // The account of the device is the one that signed in here, and it
    // follows a change of the profile at once.
    final user = session.account.user;
    final until = admin.until;
    return [
      Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            ListTile(
              leading: ExcludeSemantics(
                child: MemberCircle(
                  id: user.id,
                  color: parseHexColor(user.avatarColor),
                  child: Text(
                    user.displayName.isEmpty
                        ? '?'
                        : user.displayName.characters.first.toUpperCase(),
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
              title: Text(user.displayName),
              subtitle: Text(
                admin.admin ? l.adminOpenAdmin : l.adminOpenMember,
              ),
            ),
            if (admin.withApp || until != null)
              ListTile(
                leading: const Icon(Icons.lock_open_outlined),
                title: Text(
                  until == null ? l.adminOpenWithApp : adminOpenUntil(l, until),
                ),
                subtitle: Text(
                  !admin.kept
                      ? l.adminAfterNotKept
                      : admin.strict
                      ? l.adminAfterKeptStrict
                      : l.adminAfterKept,
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(l.adminMyProfile),
              subtitle: Text(l.adminMyProfileHint),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/more/admin/profile'),
            ),
            ListTile(
              leading: const Icon(Icons.password),
              title: Text(l.adminChangePassword),
              subtitle: Text(l.adminChangePasswordHint),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/more/admin/password'),
            ),
            ListTile(
              leading: const Icon(Icons.verified_user_outlined),
              title: Text(l.adminTwoFactor),
              subtitle: Text(l.adminTwoFactorHint),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/more/admin/two-factor'),
            ),
          ],
        ),
      ),
      // What the household has, only an admin sets.
      if (admin.admin) ...[
        const SizedBox(height: 12),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.toggle_on_outlined),
                title: Text(l.householdAreasTitle),
                subtitle: Text(l.householdAreasEntryHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/areas'),
              ),
              ListTile(
                leading: const Icon(Icons.manage_accounts_outlined),
                title: Text(l.membersTitle),
                subtitle: Text(l.membersEntryHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/members'),
              ),
              ListTile(
                leading: const Icon(Icons.verified_user_outlined),
                title: Text(l.twoFactorHouseholdTitle),
                subtitle: Text(l.twoFactorHouseholdEntryHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/household-two-factor'),
              ),
              ListTile(
                leading: const Icon(Icons.admin_panel_settings_outlined),
                title: Text(l.permTitle),
                subtitle: Text(l.permEntryHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/permissions'),
              ),
              ListTile(
                leading: const Icon(Icons.vaccines_outlined),
                title: Text(l.preventionTitle),
                subtitle: Text(l.preventionEntryHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/prevention-types'),
              ),
              ListTile(
                leading: const Icon(Icons.people_outline),
                title: Text(l.memberOrderTitle),
                subtitle: Text(l.memberOrderEntryHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/member-order'),
              ),
              ListTile(
                leading: const Icon(Icons.celebration_outlined),
                title: Text(l.holidaySetupTitle),
                subtitle: Text(l.holidaySetupEntryHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/holidays'),
              ),
              ListTile(
                leading: const Icon(Icons.public),
                title: Text(l.householdRegionTitle),
                subtitle: Text(l.householdRegionEntryHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/region'),
              ),
              ListTile(
                key: const ValueKey('admin household options'),
                leading: const Icon(Icons.tune),
                title: Text(l.householdOptionsTitle),
                subtitle: Text(l.householdOptionsEntryHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/options'),
              ),
              ListTile(
                leading: const Icon(Icons.wb_sunny_outlined),
                title: Text(l.weatherLocationTitle),
                subtitle: Text(l.weatherLocationEntryHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/weather'),
              ),
              ListTile(
                leading: const Icon(Icons.event_repeat_outlined),
                title: Text(l.calSyncTitle),
                subtitle: Text(l.calSyncEntryHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/calendar-sync'),
              ),
              ListTile(
                leading: const Icon(Icons.checklist_rtl_outlined),
                title: Text(l.remSyncTitle),
                subtitle: Text(l.remSyncEntryHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/reminder-sync'),
              ),
              ListTile(
                leading: const Icon(Icons.contacts_outlined),
                title: Text(l.carddavTitle),
                subtitle: Text(l.carddavEntryHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/carddav'),
              ),
              ListTile(
                leading: const Icon(Icons.restaurant_menu_outlined),
                title: Text(l.recipeProvTitle),
                subtitle: Text(l.recipeProvEntryHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/recipe-providers'),
              ),
              ListTile(
                leading: const Icon(Icons.tablet_outlined),
                title: Text(l.wallDispTitle),
                subtitle: Text(l.wallDispEntry),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/displays'),
              ),
              ListTile(
                key: const ValueKey('admin immich'),
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(l.immichTitle),
                subtitle: Text(l.immichEntry),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/immich'),
              ),
              ListTile(
                leading: const Icon(Icons.outgoing_mail),
                title: Text(l.smtpTitle),
                subtitle: Text(l.smtpEntry),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/email'),
              ),
              ListTile(
                leading: const Icon(Icons.notifications_active_outlined),
                title: Text(l.notifChTitle),
                subtitle: Text(l.notifChEntry),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/notification-channels'),
              ),
              ListTile(
                leading: const Icon(Icons.cloud_upload_outlined),
                title: Text(l.docStoreTitle),
                subtitle: Text(l.docStoreEntryHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/document-storage'),
              ),
              ListTile(
                leading: const Icon(Icons.inventory_2_outlined),
                title: Text(l.dmsTitle),
                subtitle: Text(l.dmsEntryHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/admin/dms'),
              ),
            ],
          ),
        ),
      ],
      ..._errorLine(),
      const SizedBox(height: 20),
      if (admin.kept) ...[
        FilledButton.tonalIcon(
          onPressed: _busy ? null : () => _unlock.lock(),
          icon: const Icon(Icons.lock_outline),
          label: Text(l.adminLockNow),
        ),
        const SizedBox(height: 4),
      ],
      TextButton(
        onPressed: _busy ? null : _signOut,
        child: Text(l.adminSignOut),
      ),
    ];
  }
}

/// For how long an unlocking holds; with the lock of the app, as long as
/// the app is unlocked, and nothing to choose.
class _HoldChoice extends StatelessWidget {
  const _HoldChoice({
    required this.minutes,
    required this.withApp,
    required this.strict,
    required this.onChosen,
  });

  final int minutes;
  final bool withApp;

  /// Only a fingerprint or face opens the administration: the lock of the
  /// app does not open it then.
  final bool strict;
  final ValueChanged<int> onChosen;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    if (withApp) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          Text(l.adminHoldTitle, style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Text(
            strict ? l.adminHoldWithAppStrict : l.adminHoldWithApp,
            key: const Key('admin hold with app'),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(l.adminHoldTitle, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Semantics(
          container: true,
          label: l.adminHoldTitle,
          child: Wrap(
            spacing: 8,
            children: [
              for (final choice in adminMinutesChoices)
                ChoiceChip(
                  label: Text(
                    choice == 60 ? l.adminHoldHour : l.adminHoldMinutes(choice),
                  ),
                  selected: choice == minutes,
                  onSelected: (_) => onChosen(choice),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          l.adminHoldHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Whether only a fingerprint or face counts for the administration, see
/// [AdminUnlock.setStrict]. Without one enrolled it cannot be turned on;
/// it can be turned off then only while the administration is [open].
class _StrictChoice extends StatelessWidget {
  const _StrictChoice({
    required this.on,
    required this.enrolled,
    required this.open,
    required this.onChanged,
  });

  final bool on;
  final bool enrolled;
  final bool open;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return SwitchListTile(
      key: const Key('admin strict'),
      contentPadding: EdgeInsets.zero,
      title: Text(l.adminStrictTitle),
      subtitle: Text(
        enrolled
            ? l.adminStrictHint
            : on
            ? l.adminStrictGone
            : l.adminStrictNone,
      ),
      value: on,
      onChanged: enrolled || (on && open) ? onChanged : null,
    );
  }
}
