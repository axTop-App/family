import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/text/nfc.dart';
import '../../core/account/own_account.dart';
import '../../core/account/passkeys.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/api/server_since.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/look/clock.dart';
import '../../core/members/member_admin.dart';
import '../../core/members/member_caregivers.dart';
import '../../core/providers.dart';
import '../../core/widgets/color_dots.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/person_picture_row.dart';
import '../../core/widgets/square_photo_flow.dart';
import '../../l10n/app_localizations.dart';
import '../documents/documents_providers.dart';
import 'account_action.dart';
import 'members_screen.dart';
import 'profile_screen.dart' show PickProfilePicture;

final _username = RegExp(r'^[a-zA-Z0-9._-]{3,64}$');

/// Files a new account, or changes [account]; answers what the list says
/// afterwards.
class MemberFormScreen extends ConsumerStatefulWidget {
  const MemberFormScreen({
    super.key,
    this.account,
    this.pickPicture,
    this.others = const [],
  });

  final MemberAccount? account;

  /// The other active accounts, who may enter health data for [account].
  final List<MemberAccount> others;

  /// Where a picture comes from; the camera or the chooser of the system,
  /// unless a test says otherwise.
  final PickProfilePicture? pickPicture;

  @override
  ConsumerState<MemberFormScreen> createState() => _MemberFormScreenState();
}

class _MemberFormScreenState extends ConsumerState<MemberFormScreen> {
  late final MemberDraft _start = switch (widget.account) {
    final account? => MemberDraft.of(account),
    null => MemberDraft(username: '', displayName: '', color: ownColors.first),
  };
  late MemberDraft _draft = _start;
  late final _displayName = TextEditingController(text: _start.displayName);
  late final _usernameField = TextEditingController(text: _start.username);
  final _password = TextEditingController();
  late final _phone = TextEditingController(text: _start.phone);
  late final _email = TextEditingController(text: _start.email);
  final _homeAssistant = TextEditingController();

  String? _usernameError;
  String? _passwordError;
  String? _nameError;
  String? _homeAssistantError;

  /// The user of Home Assistant the account is bound to, as read when the
  /// form opened: empty for none, `null` while not read and where the
  /// server does not sign in with Home Assistant. Then the form has no
  /// field for it and "Speichern" says nothing of it.
  String? _bound;

  /// Whether the account has no password, read the same way; `null` where
  /// the server has no SSO or does not say, and then the form has no switch
  /// for it.
  bool? _hadSsoOnly;

  bool _signInRead = false;

  bool get _ssoOnly => _hadSsoOnly != null && _draft.ssoOnly;
  String? _emailError;
  bool _saving = false;
  bool _closing = false;
  bool _picking = false;

  /// Who may enter health data for the account, as loaded and as chosen;
  /// `null` until loaded, and then "Speichern" leaves it alone.
  Set<int>? _caregiversStart;
  Set<int>? _caregivers;
  String? _caregiversFailed;

  bool get _new => widget.account == null;

  bool get _caregiving =>
      widget.account != null &&
      !widget.account!.former &&
      widget.others.isNotEmpty;

  /// Whether passkeys are set up on the server: a new password and the
  /// sign-out on all devices then take the member's along.
  bool _passkeys = false;

  @override
  void initState() {
    super.initState();
    // The texts of the administration need the page in place first.
    unawaited(Future.microtask(_readWithAdministration));
    if (!_new) unawaited(_readPasskeys());
  }

  /// What only the administration is told, one after the other: where it
  /// locked itself, the system asks once.
  Future<void> _readWithAdministration() async {
    if (_caregiving) await _loadCaregivers();
    if (mounted) await _readSignIn(ask: _caregiversFailed == null);
  }

  /// Reads how the account signs in, once. With [ask] a locked
  /// administration is opened first; not where the person just said no.
  Future<void> _readSignIn({required bool ask}) async {
    if (_signInRead) return;
    final l = context.l10n;
    final admin = ref.read(memberAdminProvider);
    Future<MemberSignIn?> fetch() => admin.signInOf(widget.account);
    MemberSignIn? signIn;
    try {
      signIn = await (ask ? withAdministration(ref, l, fetch) : fetch());
    } on AccountException {
      // Not read, it stays as it is: no field.
      return;
    } on MemberRefusal {
      return;
    }
    if (!mounted) return;
    _signInRead = true;
    if (signIn == null) return;
    final bound = signIn.homeAssistantUser;
    final ssoOnly = signIn.ssoOnly;
    setState(() {
      _bound = bound;
      _hadSsoOnly = ssoOnly;
      if (bound != null) _homeAssistant.text = bound;
      _draft = _draft.copyWith(homeAssistantUser: bound, ssoOnly: ssoOnly);
    });
  }

  Future<void> _readPasskeys() async {
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    final enabled = await passkeysEnabled(api);
    if (mounted && enabled) setState(() => _passkeys = true);
  }

  Future<void> _loadCaregivers() async {
    final account = widget.account;
    if (account == null) return;
    setState(() => _caregiversFailed = null);
    final l = context.l10n;
    try {
      final ids = await withAdministration(
        ref,
        l,
        () => ref.read(memberCaregiversProvider).of(account.id),
      );
      if (!mounted) return;
      setState(() {
        _caregiversStart = ids;
        _caregivers = {...ids};
      });
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(
        () => _caregiversFailed = adminErrorText(
          l,
          e,
          ref.read(adminUnlockProvider).stage,
          signedOut: l.membersNeedsAdmin,
        ),
      );
    }
  }

  bool get _caregiversChanged {
    final start = _caregiversStart;
    final now = _caregivers;
    return start != null &&
        now != null &&
        (start.length != now.length || !start.containsAll(now));
  }

  @override
  void dispose() {
    for (final field in [
      _displayName,
      _usernameField,
      _password,
      _phone,
      _email,
      _homeAssistant,
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  bool get _dirty =>
      _draft.username != _start.username ||
      _draft.displayName != _start.displayName ||
      _draft.password.isNotEmpty ||
      _draft.familyRole != _start.familyRole ||
      _draft.color != _start.color ||
      _draft.admin != _start.admin ||
      _draft.phone != _start.phone ||
      _draft.email != _start.email ||
      _draft.birthDate != _start.birthDate ||
      _draft.picture != _start.picture ||
      (_bound != null && _draft.homeAssistantId != _bound) ||
      (_hadSsoOnly != null && _draft.ssoOnly != _hadSsoOnly) ||
      _caregiversChanged;

  Future<void> _pickPicture(PhotoFrom from) async {
    if (_picking || _saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _picking = true);
    String? picture;
    try {
      picture = await (widget.pickPicture ?? _pickFromDevice)(context, from);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
    // Given up or failed: the picture that was there stays.
    if (picture case final chosen? when mounted) {
      setState(() => _draft = _draft.copyWith(picture: () => chosen));
    }
  }

  Future<String?> _pickFromDevice(BuildContext context, PhotoFrom from) =>
      pickSquarePhoto(
        context,
        source: ref.read(documentSourceProvider),
        encoder: ref.read(jpegEncoderProvider),
        from: from,
      );

  Widget _pictureRow(BuildContext context) => PersonPictureRow(
    pictureKey: const Key('member-picture'),
    picture: _draft.picture,
    name: _draft.displayName.trim(),
    color: _draft.color ?? ownColors.first,
    busy: _picking || _saving,
    onPick: _pickPicture,
    onRemove: () =>
        setState(() => _draft = _draft.copyWith(picture: () => null)),
  );

  /// What does not fit before anything is sent, per field.
  bool _check() {
    final l = context.l10n;
    final password = _draft.password;
    setState(() {
      _nameError = _draft.displayName.trim().isEmpty
          ? l.membersNameMissing
          : null;
      _usernameError = _username.hasMatch(_draft.username.trim())
          ? null
          : l.membersUsernameInvalid;
      _passwordError = _ssoOnly
          ? null
          : _new && password.isEmpty
          ? l.membersPasswordMissing
          : _hadSsoOnly == true && password.isEmpty
          ? l.membersSsoOnlyNeedsPassword
          : password.isNotEmpty && passwordTooShort(password)
          ? l.membersPasswordShort
          : null;
      // A new account nothing is bound to is found by its address alone.
      // Of another one the server knows more than it tells.
      _emailError =
          _new &&
              _ssoOnly &&
              _draft.homeAssistantId.isEmpty &&
              _draft.email.trim().isEmpty
          ? l.membersSsoEmailRequired
          : null;
      _homeAssistantError = _bound == null || _draft.homeAssistantFits
          ? null
          : l.membersHaUserInvalid;
    });
    return _nameError == null &&
        _usernameError == null &&
        _passwordError == null &&
        _emailError == null &&
        _homeAssistantError == null;
  }

  Future<void> _save() async {
    if (_saving || !_check()) return;
    final l = context.l10n;
    final admin = ref.read(memberAdminProvider);
    final auth = ref.read(authProvider.notifier);
    final before = widget.account;
    // Nobody but another admin gives the own role back: the person is
    // asked first.
    final givesUp = before != null && admin.givesOwnRoleUp(before, _draft);
    if (givesUp) {
      final sure = await confirmAction(
        context,
        title: l.membersGiveUpTitle,
        detail: l.membersGiveUpDetail,
        confirm: l.membersGiveUp,
        destructive: true,
      );
      if (!sure || !mounted) return;
    }
    if (before != null &&
        _ssoOnly &&
        _hadSsoOnly == false &&
        before.id == ref.read(authProvider).value?.account.user.id) {
      final sure = await confirmAction(
        context,
        title: l.membersSsoOwnTitle,
        detail: l.membersSsoOwnDetail,
        confirm: l.membersSsoOwnConfirm,
        destructive: true,
      );
      if (!sure || !mounted) return;
    }
    setState(() => _saving = true);
    try {
      // Kept apart from the account, as the web app does: it belongs to the
      // health area.
      Future<void> saveCaregivers() async {
        final caregivers = _caregivers;
        if (before == null || caregivers == null || !_caregiversChanged) return;
        await withAdministration(
          ref,
          l,
          () => ref.read(memberCaregiversProvider).set(before.id, caregivers),
        );
      }

      // Without the admin role the account may not set them any more.
      if (givesUp) await saveCaregivers();
      MemberAccount kept;
      var deviceLeft = false;
      try {
        kept = await withAdministration(
          ref,
          l,
          () => before == null
              ? admin.add(_draft)
              : admin.change(
                  before,
                  _draft,
                  bound: _bound,
                  hadSsoOnly: _hadSsoOnly,
                ),
        );
      } on MemberDeviceLeft catch (e) {
        kept = e.kept;
        deviceLeft = true;
      }
      if (!givesUp) await saveCaregivers();
      if (!mounted) return;
      if (deviceLeft) {
        await _deviceLeft(l);
        // The server no longer knows this device: back to the sign-in,
        // with everything the device holds.
        await auth.sessionEnded();
        return;
      }
      setState(() => _closing = true);
      Navigator.of(context).pop(
        givesUp
            ? l.membersGivenUp
            : _new
            ? l.membersAdded(kept.displayName)
            : l.membersUpdated(kept.displayName),
      );
    } on MemberRefusal catch (e) {
      if (!mounted) return;
      switch (e.problem) {
        case MemberProblem.usernameInvalid || MemberProblem.usernameTaken:
          setState(() => _usernameError = memberProblemText(l, e.problem));
        case MemberProblem.homeAssistantInvalid ||
            MemberProblem.homeAssistantTaken ||
            MemberProblem.homeAssistantNoPassword:
          setState(() => _homeAssistantError = memberProblemText(l, e.problem));
        case MemberProblem.ssoEmailRequired || MemberProblem.ssoEmailAmbiguous:
          setState(() => _emailError = memberProblemText(l, e.problem));
          _say(memberProblemText(l, e.problem));
        default:
          _say(memberProblemText(l, e.problem));
      }
    } on AccountException catch (e) {
      if (mounted) {
        _say(
          adminErrorText(
            l,
            e,
            ref.read(adminUnlockProvider).stage,
            signedOut: l.membersNeedsAdmin,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deviceLeft(AppLocalizations l) => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      title: Text(l.membersDeviceLeftTitle),
      content: Text(l.membersDeviceLeftText),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.passwordDeviceLeftConfirm),
        ),
      ],
    ),
  );

  Future<void> _remove() async {
    final account = widget.account;
    if (account == null) return;
    final l = context.l10n;
    final said = await removeMember(context, ref, account);
    if (!mounted || said == null) return;
    if (said == l.membersDeleted(account.displayName) ||
        said == l.membersDeactivated(account.displayName)) {
      setState(() => _closing = true);
      Navigator.of(context).pop(said);
    } else {
      _say(said);
    }
  }

  Future<void> _resetLayout(MemberAccount account) async {
    setState(() => _saving = true);
    try {
      final said = await resetMemberLayout(context, ref, account);
      if (mounted && said != null) _say(said);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _signOut(MemberAccount account) async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.membersSignOutTitle(account.displayName),
      detail: [
        l.membersSignOutDetail(account.displayName),
        if (_passkeys) l.membersSignOutPasskeys(account.displayName),
      ].join(' '),
      confirm: l.membersSignOut,
      destructive: true,
    );
    if (!sure || !mounted) return;
    setState(() => _saving = true);
    try {
      await withAdministration(
        ref,
        l,
        () => ref.read(memberAdminProvider).signOutEverywhere(account),
      );
      if (mounted) _say(l.membersSignedOut(account.displayName));
    } on MemberRefusal catch (e) {
      if (mounted) _say(memberProblemText(l, e.problem));
    } on AccountException catch (e) {
      if (mounted) {
        _say(
          adminErrorText(
            l,
            e,
            ref.read(adminUnlockProvider).stage,
            signedOut: l.membersNeedsAdmin,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _caregiversField(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final chosen = _caregivers;
    return Column(
      key: const Key('member-caregivers'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.membersCaregivers, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        if (_caregiversFailed case final failed?) ...[
          Text(failed),
          TextButton(onPressed: _readWithAdministration, child: Text(l.retry)),
        ] else if (chosen == null)
          const LinearProgressIndicator()
        else
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final other in widget.others)
                FilterChip(
                  label: Text(other.displayName),
                  selected: chosen.contains(other.id),
                  onSelected: (on) => setState(
                    () => on ? chosen.add(other.id) : chosen.remove(other.id),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 4),
        Text(l.membersCaregiversHint, style: muted),
      ],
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
    Navigator.of(context).pop();
  }

  Future<void> _chooseBirthday() async {
    final now = DateTime.now();
    final chosen = await showDatePicker(
      context: context,
      initialDate: _draft.birthYearUnknown
          ? null
          : _draft.birthDate ?? DateTime(now.year - 10, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: now,
      initialEntryMode: DatePickerEntryMode.input,
    );
    if (chosen == null || !mounted) return;
    setState(() => _draft = _draft.copyWith(birthDate: () => chosen));
  }

  String _birthdayText(DateTime day) => _draft.birthYearUnknown
      ? DateFormat.MMMMd(context.l10n.localeName).format(day)
      : numericDate(day, FormatsScope.of(context));

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final own = ref.watch(authProvider).value?.account.user.id;
    final account = widget.account;
    final ownAccount = account != null && account.id == own;
    final birthday = _draft.birthDate;
    return PopScope(
      canPop: !_saving && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_new ? l.membersNewTitle : l.membersEditTitle),
          actions: [
            if (account != null && !ownAccount)
              IconButton(
                tooltip: l.membersRemove,
                icon: const Icon(Icons.delete_outline),
                onPressed: _saving ? null : _remove,
              ),
            TextButton(onPressed: _saving ? null : _save, child: Text(l.save)),
          ],
        ),
        body: AbsorbPointer(
          absorbing: _saving,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _pictureRow(context),
              const SizedBox(height: 16),
              TextField(
                controller: _displayName,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: l.membersDisplayName,
                  errorText: _nameError,
                ),
                onChanged: (text) =>
                    setState(() => _draft = _draft.copyWith(displayName: text)),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _usernameField,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: l.membersUsername,
                  helperText: l.membersUsernameHint,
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
              ..._signInFields(ownAccount: ownAccount),
              ..._profileFields(
                ownAccount: ownAccount,
                birthday: birthday,
                account: account,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// How the member signs in: single sign-on, password and what the account is bound to.
  List<Widget> _signInFields({required bool ownAccount}) {
    final l = context.l10n;
    return [
      if (_hadSsoOnly != null) ...[
        SwitchListTile(
          key: const ValueKey('member sso only'),
          contentPadding: EdgeInsets.zero,
          title: Text(l.membersSsoOnly),
          subtitle: Text(
            _new ? l.membersSsoOnlyHint : l.membersSsoOnlyEditHint,
          ),
          value: _draft.ssoOnly,
          onChanged: (on) => setState(() {
            if (on) _password.clear();
            _draft = _draft.copyWith(ssoOnly: on, password: on ? '' : null);
            _passwordError = null;
            _emailError = null;
          }),
        ),
        const SizedBox(height: 16),
      ],
      if (!_ssoOnly) ...[
        TextField(
          controller: _password,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: _new ? l.membersPassword : l.membersNewPassword,
            helperText: _new
                ? l.membersPasswordHint
                : _hadSsoOnly == true
                ? l.membersPasswordHint
                : _passkeys
                ? l.membersNewPasswordPasskeysHint
                : l.membersNewPasswordHint,
            helperMaxLines: 3,
            errorText: _passwordError,
          ),
          onChanged: (text) => setState(() {
            _draft = _draft.copyWith(password: text);
            _passwordError = null;
          }),
        ),
        const SizedBox(height: 16),
      ],
      // Only where the server signs in with Home Assistant, and
      // once the administration has read what the account is
      // bound to.
      if (_bound case final bound?) ...[
        TextField(
          key: const ValueKey('member ha user'),
          controller: _homeAssistant,
          autocorrect: false,
          enableSuggestions: false,
          maxLength: 32,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]')),
          ],
          decoration: InputDecoration(
            labelText: l.membersHaUser,
            helperText: l.membersHaUserHint,
            helperMaxLines: 6,
            errorText: _homeAssistantError,
            errorMaxLines: 3,
            counterText: '',
          ),
          onChanged: (text) => setState(() {
            _draft = _draft.copyWith(homeAssistantUser: text);
            _homeAssistantError = null;
          }),
        ),
        // Measured: the server ends every sign-in that came
        // through a binding it changes or undoes.
        if (bound.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              // Its devices go too, this one with them: only the
              // sign-in of the administration that asks stays.
              ownAccount
                  ? l.membersHaUserSignsOutOwn
                  : l.membersHaUserSignsOut(_draft.displayName.trim()),
              key: const ValueKey('member ha signs out'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        const SizedBox(height: 16),
      ],
    ];
  }

  /// Role, colour, birthday and what else the household keeps of the member.
  List<Widget> _profileFields({
    required bool ownAccount,
    required DateTime? birthday,
    required MemberAccount? account,
  }) {
    final l = context.l10n;
    return [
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
      ColorDots(
        tones: ownColors,
        chosen: _draft.color ?? ownColors.first,
        label: l.holidayColor,
        onChosen: (tone) =>
            setState(() => _draft = _draft.copyWith(color: tone)),
      ),
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(l.membersAdmin),
        subtitle: Text(ownAccount ? l.membersAdminOwn : l.membersAdminHint),
        value: _draft.admin,
        onChanged: (on) => setState(() => _draft = _draft.copyWith(admin: on)),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _phone,
        keyboardType: TextInputType.phone,
        decoration: InputDecoration(labelText: l.membersPhone),
        onChanged: (text) =>
            setState(() => _draft = _draft.copyWith(phone: text)),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: l.membersEmail,
          errorText: _emailError,
          errorMaxLines: 3,
        ),
        onChanged: (text) => setState(() {
          _draft = _draft.copyWith(email: text);
          _emailError = null;
        }),
      ),
      const SizedBox(height: 16),
      InkWell(
        onTap: _chooseBirthday,
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: l.membersBirthday,
            helperText: l.membersContactHint,
            helperMaxLines: 3,
            suffixIcon: birthday == null
                ? const Icon(Icons.event_outlined)
                : IconButton(
                    tooltip: l.membersBirthdayClear,
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(
                      () => _draft = _draft.copyWith(birthDate: () => null),
                    ),
                  ),
          ),
          child: Text(
            birthday == null ? l.membersBirthdayNone : _birthdayText(birthday),
          ),
        ),
      ),
      if (_caregiving) ...[
        const SizedBox(height: 24),
        _caregiversField(context),
      ],
      if (account != null &&
          (ref.watch(serverSinceProvider((2, 102))).value ?? false)) ...[
        const SizedBox(height: 24),
        OutlinedButton.icon(
          key: const ValueKey('member layout reset'),
          onPressed: () => _resetLayout(account),
          icon: const Icon(Icons.restart_alt),
          label: Text(l.membersLayoutReset),
        ),
      ],
      if (account != null && !ownAccount) ...[
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: () => _signOut(account),
          icon: const Icon(Icons.logout),
          label: Text(l.membersSignOut),
        ),
        const SizedBox(height: 4),
        Text(
          l.membersSignOutHint,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    ];
  }
}
