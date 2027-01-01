import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../admin/admin_unlock.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/auth_api.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';
import '../sync/sync_controller.dart';
import 'member_order.dart';

/// The roles a member has in the family, as the server knows them.
const familyRoles = [
  'dad',
  'mom',
  'parent',
  'child',
  'grandparent',
  'relative',
  'other',
];

/// An account of the household as `GET /auth/users` names it.
class MemberAccount {
  const MemberAccount({
    required this.id,
    required this.username,
    required this.displayName,
    this.color,
    this.admin = false,
    this.familyRole = 'other',
    this.phone,
    this.email,
    this.birthDate,
    this.birthYearUnknown = false,
    this.former = false,
    this.worker = false,
    this.sortOrder,
    this.picture,
  });

  static MemberAccount? of(Object? row) {
    if (row is! Map<String, dynamic>) return null;
    final id = row['id'];
    final username = row['username'];
    if (id is! int || username is! String) return null;
    final birth = row['birth_date'];
    return MemberAccount(
      id: id,
      username: username,
      displayName: row['display_name'] as String? ?? username,
      color: row['avatar_color'] as String?,
      admin: row['role'] == 'admin',
      familyRole: row['family_role'] as String? ?? 'other',
      phone: row['phone'] as String?,
      email: row['email'] as String?,
      birthDate: birth is String ? DateTime.tryParse(birth) : null,
      birthYearUnknown: row['birth_year_unknown'] == true,
      former: row['deactivated_at'] != null,
      worker: row['is_worker'] == true,
      sortOrder: row['sort_order'] as int?,
      picture: switch (row['avatar_data']) {
        final String data when data.isNotEmpty => data,
        _ => null,
      },
    );
  }

  final int id;
  final String username;
  final String displayName;
  final String? color;
  final bool admin;
  final String familyRole;
  final String? phone;
  final String? email;

  /// The birthday; of [birthYearUnknown] only day and month count.
  final DateTime? birthDate;
  final bool birthYearUnknown;

  /// Removed, but kept because entries name the account.
  final bool former;

  /// An account of the household help, not of the family.
  final bool worker;
  final int? sortOrder;

  /// The picture as the server keeps it, a data URL.
  final String? picture;
}

/// The accounts in the order the web app lists them: the active ones in
/// the household's order, then by name, the former ones at the end.
List<MemberAccount> inListOrder(Iterable<MemberAccount> accounts) {
  int byOrder(MemberAccount a, MemberAccount b) {
    final first = a.sortOrder;
    final second = b.sortOrder;
    if (first != null && second != null && first != second) {
      return first.compareTo(second);
    }
    if (first != null && second == null) return -1;
    if (first == null && second != null) return 1;
    return a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
  }

  return [
    ...accounts.where((a) => !a.former).toList()..sort(byOrder),
    ...accounts.where((a) => a.former).toList()..sort(byOrder),
  ];
}

/// What the form for an account holds.
class MemberDraft {
  const MemberDraft({
    required this.username,
    required this.displayName,
    this.password = '',
    this.familyRole = 'other',
    this.color,
    this.admin = false,
    this.phone = '',
    this.email = '',
    this.birthDate,
    this.birthYearUnknown = false,
    this.picture,
    this.homeAssistantUser = '',
    this.ssoOnly = false,
  });

  factory MemberDraft.of(MemberAccount account) => MemberDraft(
    username: account.username,
    displayName: account.displayName,
    familyRole: account.familyRole,
    color: account.color,
    admin: account.admin,
    phone: account.phone ?? '',
    email: account.email ?? '',
    birthDate: account.birthDate,
    birthYearUnknown: account.birthYearUnknown,
    picture: account.picture,
  );

  final String username;
  final String displayName;

  /// A new password; empty where it stays.
  final String password;
  final String familyRole;
  final String? color;
  final bool admin;
  final String phone;
  final String email;
  final DateTime? birthDate;
  final bool birthYearUnknown;

  /// The picture, a data URL; `null` where there is none.
  final String? picture;

  /// The user of Home Assistant the account is bound to, as typed. A
  /// device is not told it: the form reads it with the administration.
  final String homeAssistantUser;

  /// Whether the account has no password and only gets in through SSO.
  final bool ssoOnly;

  static final _homeAssistantId = RegExp(r'^[0-9a-f]{32}$');

  /// [homeAssistantUser] as the server keeps it: without space, in small
  /// letters.
  String get homeAssistantId => homeAssistantUser.trim().toLowerCase();

  /// Whether [homeAssistantUser] is empty or an ID as Home Assistant
  /// gives it: 32 of digits and `a` to `f`.
  bool get homeAssistantFits =>
      homeAssistantId.isEmpty || _homeAssistantId.hasMatch(homeAssistantId);

  MemberDraft copyWith({
    String? username,
    String? displayName,
    String? password,
    String? familyRole,
    String? color,
    bool? admin,
    String? phone,
    String? email,
    DateTime? Function()? birthDate,
    String? Function()? picture,
    String? homeAssistantUser,
    bool? ssoOnly,
  }) => MemberDraft(
    username: username ?? this.username,
    displayName: displayName ?? this.displayName,
    password: password ?? this.password,
    familyRole: familyRole ?? this.familyRole,
    color: color ?? this.color,
    admin: admin ?? this.admin,
    phone: phone ?? this.phone,
    email: email ?? this.email,
    birthDate: birthDate == null ? this.birthDate : birthDate(),
    // A birthday chosen anew has its year.
    birthYearUnknown: birthDate == null && birthYearUnknown,
    picture: picture == null ? this.picture : picture(),
    homeAssistantUser: homeAssistantUser ?? this.homeAssistantUser,
    ssoOnly: ssoOnly ?? this.ssoOnly,
  );

  static String _day(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  static String? _blank(String text) =>
      text.trim().isEmpty ? null : text.trim();

  /// Everything, for a new account.
  Map<String, Object?> get body => {
    'username': username.trim(),
    'display_name': displayName.trim(),
    // One or the other: the server refuses both.
    if (ssoOnly) 'sso_only': true else 'password': password,
    'family_role': familyRole,
    'avatar_color': ?color,
    'system_admin': admin,
    'phone': _blank(phone),
    'email': _blank(email),
    'birth_date': birthDate == null ? null : _day(birthDate!),
    'avatar_data': ?picture,
    // Only where one is given: a server that does not sign in with Home
    // Assistant refuses an ID.
    if (homeAssistantId.isNotEmpty) 'homeassistant_user_id': homeAssistantId,
  };

  /// What differs from [before]; empty where nothing does. [bound] is the
  /// user of Home Assistant the account is bound to as the administration
  /// read it, empty for none; without it the form had no such field and
  /// nothing is said of it. An emptied field undoes the binding. [hadSsoOnly]
  /// is whether the account had no password, read the same way; without it
  /// nothing is said of that.
  Map<String, Object?> changes(
    MemberAccount before, {
    String? bound,
    bool? hadSsoOnly,
  }) {
    final sso = hadSsoOnly != null && ssoOnly;
    final birthChanged =
        birthDate != before.birthDate ||
        birthYearUnknown != before.birthYearUnknown;
    return {
      if (username.trim() != before.username) 'username': username.trim(),
      if (displayName.trim() != before.displayName)
        'display_name': displayName.trim(),
      if (password.isNotEmpty && !sso) 'password': password,
      if (hadSsoOnly != null && ssoOnly != hadSsoOnly) 'sso_only': ssoOnly,
      if (familyRole != before.familyRole) 'family_role': familyRole,
      if (color != null && color != before.color) 'avatar_color': color,
      if (admin != before.admin) 'system_admin': admin,
      if (_blank(phone) != before.phone) 'phone': _blank(phone),
      if (_blank(email) != before.email) 'email': _blank(email),
      if (picture != before.picture) 'avatar_data': picture,
      if (bound != null && homeAssistantId != bound)
        'homeassistant_user_id': homeAssistantId.isEmpty
            ? null
            : homeAssistantId,
      if (birthChanged) ...{
        'birth_date': birthDate == null ? null : _day(birthDate!),
        'birth_year_unknown': false,
      },
    };
  }
}

/// A change of the own account went through, the server ended this device
/// with it, and the device could not sign in anew. [kept] is the account
/// as the server keeps it.
class MemberDeviceLeft implements Exception {
  const MemberDeviceLeft(this.kept);

  final MemberAccount kept;
}

/// How an account signs in, as its form needs it, on a server with SSO.
class MemberSignIn {
  const MemberSignIn({this.homeAssistantUser, this.ssoOnly});

  /// The user of Home Assistant the account is bound to, empty for none;
  /// `null` where the server does not sign in with Home Assistant.
  final String? homeAssistantUser;

  /// Whether the account has no password; `null` where the server does not
  /// say.
  final bool? ssoOnly;
}

/// Why the server did not take an account as it was sent.
enum MemberProblem {
  /// The user name is not 3 to 64 of letters, digits, `.`, `-`, `_`.
  usernameInvalid,

  /// Another account has the user name.
  usernameTaken,

  /// It would leave the household without an admin.
  lastAdmin,

  /// It would leave the household without an admin linked to SSO, while
  /// nobody signs in with a password.
  lastSsoAdmin,

  /// The own account cannot be removed.
  ownAccount,

  /// Another admin brought the account back meanwhile.
  alreadyActive,

  /// Another admin removed the account meanwhile.
  gone,

  /// The ID is not what Home Assistant gives its users.
  homeAssistantInvalid,

  /// Another account is bound to that user of Home Assistant.
  homeAssistantTaken,

  /// The account has no password: without the binding nobody could sign
  /// in to it.
  homeAssistantNoPassword,

  /// Without a password and without an e-mail address the first sign-in
  /// through SSO would not find the account.
  ssoEmailRequired,

  /// Another member has the e-mail address too.
  ssoEmailAmbiguous,
}

class MemberRefusal implements Exception {
  const MemberRefusal(this.problem);

  /// The refusal a form can name, or `null` for any other.
  static MemberRefusal? of(ApiException e) {
    final problem = switch (e.reason) {
      'members_username_invalid' => MemberProblem.usernameInvalid,
      'members_username_taken' => MemberProblem.usernameTaken,
      'last_admin' => MemberProblem.lastAdmin,
      'last_sso_admin' => MemberProblem.lastSsoAdmin,
      'own_account' => MemberProblem.ownAccount,
      'members_member_not_found' => MemberProblem.gone,
      'members_ha_user_id_invalid' => MemberProblem.homeAssistantInvalid,
      'members_ha_user_id_taken' => MemberProblem.homeAssistantTaken,
      'members_ha_unlink_no_password' => MemberProblem.homeAssistantNoPassword,
      'members_sso_email_required' => MemberProblem.ssoEmailRequired,
      'members_sso_email_ambiguous' => MemberProblem.ssoEmailAmbiguous,
      'account_already_active' => MemberProblem.alreadyActive,
      _ when e.statusCode == 404 => MemberProblem.gone,
      _ => null,
    };
    return problem == null ? null : MemberRefusal(problem);
  }

  final MemberProblem problem;
}

/// What the server did with an account it was asked to remove.
enum MemberRemoval {
  deleted,

  /// Entries name the account: it stays as a former one.
  deactivated,
}

/// Reads, files, changes and removes the accounts of the household. Every
/// device reads them; only the session of an admin changes them (measured:
/// 403 `device_credential` for a device, 403 `admin_required` for a
/// member).
class MemberAdmin {
  MemberAdmin(this._ref);

  final Ref _ref;

  Future<List<MemberAccount>> read() async {
    final api = _ref.read(apiClientProvider);
    if (api == null) throw const AccountException(AccountFailure.ended);
    try {
      final answer = await api.get('/auth/users');
      final data = answer is Map<String, dynamic> ? answer['data'] : null;
      return inListOrder([
        if (data is List)
          for (final row in data) ?MemberAccount.of(row),
      ]);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const AccountException(AccountFailure.ended);
      }
      throw AccountException.of(e);
    }
  }

  /// How [account] signs in, for its form (`null` for a new one); `null`
  /// where the server has no SSO. It is read with the administration: a
  /// device is told neither the binding nor whether there is a password
  /// (measured).
  Future<MemberSignIn?> signInOf(MemberAccount? account) async {
    final device = _ref.read(apiClientProvider);
    if (device == null) return null;
    final bool homeAssistant;
    try {
      final ways = await device.get('/auth/oidc/config');
      if (ways is! Map<String, dynamic> || ways['enabled'] != true) return null;
      homeAssistant = ways['provider'] == 'homeassistant';
    } on ApiException {
      return null;
    }
    if (account == null) {
      return MemberSignIn(
        homeAssistantUser: homeAssistant ? '' : null,
        ssoOnly: false,
      );
    }
    final answer = await _send((api) => api.get('/auth/users'));
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is! List) return null;
    for (final row in data) {
      if (row is! Map<String, dynamic> || row['id'] != account.id) continue;
      final id = row['homeassistant_user_id'];
      return MemberSignIn(
        // A server that does not name the field does not take it either.
        homeAssistantUser:
            homeAssistant && row.containsKey('homeassistant_user_id')
            ? (id is String ? id : '')
            : null,
        ssoOnly: switch (row['sso_only']) {
          final bool on => on,
          final num on => on != 0,
          _ => null,
        },
      );
    }
    return null;
  }

  /// Runs [action] with the administration; a refusal the form can name
  /// becomes a [MemberRefusal].
  Future<Object?> _send(Future<Object?> Function(ApiClient api) action) =>
      _ref.read(ownAccountProvider).administered((api) async {
        try {
          return await action(api);
        } on ApiException catch (e) {
          throw MemberRefusal.of(e) ?? e;
        }
      });

  Future<void> _followed() async {
    await _ref.read(memberOrderProvider).refresh();
    unawaited(_ref.read(syncProvider.notifier).syncNow());
  }

  MemberAccount _account(Object? answer, MemberAccount fallback) {
    final user = answer is Map<String, dynamic> ? answer['user'] : null;
    return MemberAccount.of(user) ?? fallback;
  }

  /// Files a new account; answers it as the server keeps it.
  Future<MemberAccount> add(MemberDraft draft) async {
    final answer = await _send(
      (api) => api.post('/auth/users', body: draft.body),
    );
    await _followed();
    return _account(
      answer,
      MemberAccount(
        id: 0,
        username: draft.username,
        displayName: draft.displayName,
      ),
    );
  }

  /// Sends what [draft] changes of [before]; nothing where nothing does.
  /// [bound] and [hadSsoOnly] as at [MemberDraft.changes]. Where the change ends the devices
  /// of the own account and this one could not sign in anew, the change
  /// went through all the same: [MemberDeviceLeft].
  Future<MemberAccount> change(
    MemberAccount before,
    MemberDraft draft, {
    String? bound,
    bool? hadSsoOnly,
  }) async {
    final changes = draft.changes(before, bound: bound, hadSsoOnly: hadSsoOnly);
    if (changes.isEmpty) return before;
    Future<Object?> send(ApiClient api) async {
      try {
        return await api.patch('/auth/users/${before.id}', body: changes);
      } on ApiException catch (e) {
        throw MemberRefusal.of(e) ?? e;
      }
    }

    final account = _ref.read(ownAccountProvider);
    final own = before.id == _ref.read(authProvider).value?.account.user.id;
    // Measured: a new password, and a binding to Home Assistant changed or
    // undone, end every device of the account. Of the own account only the
    // sign-in that asks stays, which is the administration: this device
    // signs in anew with it at once.
    final endsOwnDevices =
        own &&
        (changes.containsKey('password') ||
            changes['sso_only'] == true ||
            (changes.containsKey('homeassistant_user_id') &&
                (bound ?? '').isNotEmpty));
    final Object? answer;
    if (endsOwnDevices) {
      final (value, left) = await account.signingInAnew(send);
      if (left) throw MemberDeviceLeft(_account(value, before));
      answer = value;
    } else {
      answer = await account.administered(send);
    }
    if (givesOwnRoleUp(before, draft)) await _roleGivenUp();
    await _followed();
    return _account(answer, before);
  }

  /// Whether [draft] takes the admin role from the account the device is
  /// signed in as.
  bool givesOwnRoleUp(MemberAccount before, MemberDraft draft) =>
      before.admin &&
      !draft.admin &&
      before.id == _ref.read(authProvider).value?.account.user.id;

  /// The own account is no admin any more: the open administration and
  /// the device read again what it may do (measured: the sign-in of the
  /// administration stays, and admin routes answer 403 from now on).
  Future<void> _roleGivenUp() async {
    await _ref.read(adminUnlockProvider.notifier).reread();
    final device = _ref.read(apiClientProvider);
    if (device == null) return;
    try {
      final account = await fetchAccount(device);
      await _ref.read(authProvider.notifier).updateAccount(account);
    } on ApiException {
      // The next sync reads it.
    }
  }

  /// Ends every sign-in of [account], its devices and browsers alike; the
  /// server asks for a browser-style session, which the administration is.
  Future<void> signOutEverywhere(MemberAccount account) => _send(
    (api) =>
        api.post('/auth/users/${account.id}/devices/sign-out', body: const {}),
  );

  /// Brings a former account back as a member (since v2.104.0). What ended
  /// with it, sign-ins, feeds and reminders, stays ended.
  Future<void> reactivate(MemberAccount account) async {
    await _send(
      (api) => api.post('/auth/users/${account.id}/reactivate', body: const {}),
    );
    await _followed();
  }

  /// Takes [account]'s own arrangement away: the overview, the order of the
  /// menu, the places of the bar and the hidden areas (since v2.102.0). Its
  /// rights stay.
  Future<void> resetLayout(MemberAccount account) async {
    await _send(
      (api) => api.post(
        '/preferences/users/${account.id}/reset-layout',
        body: const {},
      ),
    );
    await _followed();
  }

  /// Removes [account], and says how many open tasks a deactivated one still
  /// has; a server before v2.104.0 does not count them.
  Future<({MemberRemoval outcome, int openTasks})> remove(
    MemberAccount account,
  ) async {
    final answer = await _send(
      (api) => api.delete('/auth/users/${account.id}'),
    );
    await _followed();
    final data = answer is Map<String, dynamic> ? answer : const {};
    final open = data['open_tasks'];
    return (
      outcome: data['outcome'] == 'deactivated'
          ? MemberRemoval.deactivated
          : MemberRemoval.deleted,
      openTasks: open is int ? open : 0,
    );
  }
}

final memberAdminProvider = Provider<MemberAdmin>(MemberAdmin.new);
