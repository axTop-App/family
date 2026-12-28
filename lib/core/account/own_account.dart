import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../text/nfc.dart';
import '../admin/admin_unlock.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/auth_api.dart';
import '../auth/auth_controller.dart';
import '../members/member_pictures.dart';
import '../providers.dart';
import '../sync/sync_controller.dart';
import 'two_factor.dart';

/// The longest name, phone number and e-mail address the server takes for
/// an account, and the shortest password.
const ownNameMax = 128;
const ownPhoneMax = 100;
const ownEmailMax = 200;
const ownPasswordMin = 8;

/// The colours an account can be given, as the web app offers them.
const ownColors = [
  '#78808C',
  '#3B82F6',
  '#16A34A',
  '#D97706',
  '#059669',
  '#D946EF',
  '#EF4444',
  '#0891B2',
  '#EA580C',
  '#EC4899',
];

/// The longest picture the server takes, in characters of its data URL.
const ownPictureMax = 768 * 1024;

/// The server fetches a picture for the saved e-mail address from a
/// service like Gravatar, once, when asked.
class GravatarOffer {
  const GravatarOffer({this.host});

  /// From the answer of `/auth/me`; `null` where the server does not offer
  /// it.
  static GravatarOffer? fromMe(Map<String, dynamic> me) {
    if (me['gravatarAvailable'] != true) return null;
    final host = me['gravatarHost'];
    return GravatarOffer(
      host: host is String && host.trim().isNotEmpty ? host.trim() : null,
    );
  }

  /// The name of the service; `null` where the server does not say it.
  final String? host;
}

/// The own account as the server holds it, read with the sign-in of the
/// administration.
class OwnProfile {
  const OwnProfile({
    required this.id,
    required this.username,
    required this.displayName,
    required this.avatarColor,
    this.avatarData,
    this.phone,
    this.email,
    this.birthDate,
    this.birthYearUnknown = false,
    this.gravatar,
  });

  /// From `user` of `/auth/me` or of the answer to a change. [gravatar]
  /// comes from beside it in `/auth/me`.
  factory OwnProfile.fromJson(
    Map<String, dynamic> user, {
    GravatarOffer? gravatar,
  }) {
    String? text(String field) {
      final value = user[field];
      return value is String && value.trim().isNotEmpty ? value : null;
    }

    final born = DateTime.tryParse(text('birth_date') ?? '');
    return OwnProfile(
      id: user['id'] as int,
      username: user['username'] as String? ?? '',
      displayName: user['display_name'] as String? ?? '',
      avatarColor: user['avatar_color'] as String? ?? ownColors[7],
      avatarData: text('avatar_data'),
      phone: text('phone'),
      email: text('email'),
      birthDate: born == null
          ? null
          : DateTime.utc(born.year, born.month, born.day),
      birthYearUnknown: born != null && user['birth_year_unknown'] == true,
      gravatar: gravatar,
    );
  }

  final int id;
  final String username;
  final String displayName;
  final String avatarColor;

  /// The picture as a data URL; `null` where there is none.
  final String? avatarData;
  final String? phone;
  final String? email;

  /// The day in UTC. Where the year is not known, the server keeps 2000.
  final DateTime? birthDate;
  final bool birthYearUnknown;

  /// Whether and from where the server fetches a picture; `null` where it
  /// does not.
  final GravatarOffer? gravatar;
}

/// What the person entered on the page of the profile.
class OwnProfileDraft {
  const OwnProfileDraft({
    required this.displayName,
    required this.avatarColor,
    this.avatarData,
    this.phone = '',
    this.email = '',
    this.birthDate,
    this.birthYearUnknown = false,
  });

  final String displayName;
  final String avatarColor;

  /// The picture as a data URL; `null` for none.
  final String? avatarData;
  final String phone;
  final String email;
  final DateTime? birthDate;
  final bool birthYearUnknown;

  /// The body for `PATCH /auth/me/profile`: only what differs from
  /// [before], because the server leaves alone what is not named. Empty
  /// where nothing changed.
  Map<String, dynamic> changes(OwnProfile before) {
    final body = <String, dynamic>{};
    final name = displayName.trim();
    if (name != before.displayName) body['display_name'] = name;
    if (avatarColor.toLowerCase() != before.avatarColor.toLowerCase()) {
      body['avatar_color'] = avatarColor;
    }
    // `null` takes the picture away; the server refuses an empty text.
    if (avatarData != before.avatarData) body['avatar_data'] = avatarData;
    // An empty text takes the entry away.
    if (phone.trim() != (before.phone ?? '')) body['phone'] = phone.trim();
    if (email.trim() != (before.email ?? '')) body['email'] = email.trim();

    final born = birthDate;
    final was = before.birthDate;
    final unknown = born != null && birthYearUnknown;
    final sameDay =
        born?.month == was?.month &&
        born?.day == was?.day &&
        (born == null) == (was == null);
    // Without a year only day and month say whether it is another day.
    final same =
        sameDay &&
        unknown == before.birthYearUnknown &&
        (unknown || born?.year == was?.year);
    if (!same) {
      body['birth_date'] = born == null ? null : _day(born);
      if (born != null) body['birth_year_unknown'] = unknown;
    }
    return body;
  }
}

String _day(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// Why a change of the own account did not happen.
enum AccountFailure {
  /// The administration is not open (any more).
  locked,

  /// No answer from the server; trying again later can work.
  offline,

  /// The server no longer knows the sign-in of the administration.
  ended,

  /// The e-mail address belongs to another account.
  emailTaken,

  /// The current password is not right.
  wrongPassword,

  /// The password is changed, but this device could not sign in anew: the
  /// server ended its sign-in with the old password.
  deviceLeft,

  /// The server did not fetch a picture from the service it names;
  /// [AccountException.reason] says why.
  gravatar,

  /// The code of the second factor is not right (any more).
  invalidCode,

  /// Too many tries in a short time: waiting a minute helps.
  tooManyTries,

  /// The household wants the second factor: it cannot be switched off.
  twoFactorRequired,

  /// The second factor stands otherwise than the page thought: it is to
  /// be read again.
  twoFactorStale,

  /// Only members of the household may sign in a device.
  notMember,

  /// The server said no for another reason; [AccountException.detail] may
  /// carry its words.
  refused,
}

/// The reasons the server gives where it does not fetch a picture.
const gravatarReasons = {
  'no_email',
  'gravatar_disabled',
  'gravatar_not_found',
  'gravatar_unreachable',
  'gravatar_too_large',
  'gravatar_not_image',
  'gravatar_rate_limited',
  'gravatar_stale',
  'not_a_household_member',
};

class AccountException implements Exception {
  const AccountException(this.failure, [this.detail, this.reason]);

  factory AccountException.of(ApiException e) {
    if (e.kind == ApiErrorKind.unauthorized) {
      return const AccountException(AccountFailure.ended);
    }
    if (e.kind == ApiErrorKind.rateLimited) {
      return const AccountException(AccountFailure.tooManyTries);
    }
    if (e.isTransient) return const AccountException(AccountFailure.offline);
    return switch (e.reason) {
      'email_in_use' => const AccountException(AccountFailure.emailTaken),
      'wrong_password' => const AccountException(AccountFailure.wrongPassword),
      'invalid_code' => const AccountException(AccountFailure.invalidCode),
      'required' => const AccountException(AccountFailure.twoFactorRequired),
      'already_enabled' ||
      'no_pending_setup' ||
      'not_enabled' => const AccountException(AccountFailure.twoFactorStale),
      'not_a_household_member' => const AccountException(
        AccountFailure.notMember,
      ),
      _ => AccountException(AccountFailure.refused, e.message),
    };
  }

  final AccountFailure failure;
  final String? detail;

  /// For [AccountFailure.gravatar]: the reason the server gave, one of
  /// [gravatarReasons].
  final String? reason;

  @override
  String toString() => 'AccountException(${failure.name}, $detail, $reason)';
}

/// What does not fit at one field of the form for a new password.
enum PasswordProblem { missing, tooShort, mismatch }

/// What is missing or does not fit in the form for a new password, per
/// field, all at once, as the web app checks it. Empty when it can be sent.
/// The server counts the composed form of the text, and so does the app.
Map<String, PasswordProblem> passwordProblems(
  String current,
  String next,
  String again,
) => {
  if (current.isEmpty) 'current': PasswordProblem.missing,
  if (next.isEmpty)
    'next': PasswordProblem.missing
  else if (nfc(next).length < ownPasswordMin)
    'next': PasswordProblem.tooShort,
  if (again.isEmpty)
    'again': PasswordProblem.missing
  else if (next != again)
    'again': PasswordProblem.mismatch,
};

Map<String, dynamic> _userOf(dynamic answer) {
  final user = answer is Map<String, dynamic> ? answer['user'] : null;
  if (user is! Map<String, dynamic> || user['id'] is! int) {
    throw const ApiException(ApiErrorKind.protocol);
  }
  return user;
}

/// Reads the own account. [api] is the client of the open administration.
Future<OwnProfile> readOwnProfile(ApiClient api) async {
  final me = await api.get('/auth/me');
  return OwnProfile.fromJson(
    _userOf(me),
    gravatar: GravatarOffer.fromMe(me as Map<String, dynamic>),
  );
}

/// Sends [changes] (see [OwnProfileDraft.changes]) and answers the account
/// as the server holds it afterwards. [gravatar] is what the server said
/// of the service when the account was read: the answer does not say it.
Future<OwnProfile> saveOwnProfile(
  ApiClient api,
  Map<String, dynamic> changes, {
  GravatarOffer? gravatar,
}) async => OwnProfile.fromJson(
  _userOf(await api.patch('/auth/me/profile', body: changes)),
  gravatar: gravatar,
);

/// Asks the server to fetch the picture for [email], the saved address,
/// and to keep it as the picture of the account; answers the account
/// afterwards. The server refuses where the address it holds is another.
Future<OwnProfile> fetchGravatar(
  ApiClient api,
  String email, {
  GravatarOffer? gravatar,
}) async {
  final answer = await api.post(
    '/auth/me/avatar/gravatar',
    body: {'email': email.trim()},
  );
  final user = answer is Map<String, dynamic> ? answer['data'] : null;
  return OwnProfile.fromJson(_userOf({'user': user}), gravatar: gravatar);
}

/// Sets a new password. The server then ends every other sign-in of the
/// account and every device, this one included; the sign-in of [api] stays.
Future<void> changeOwnPassword(
  ApiClient api, {
  required String current,
  required String next,
}) => api.patch(
  '/auth/me/password',
  body: {'current_password': current, 'new_password': next},
);

/// The name this device carries on the server, read with its own
/// credential; `null` where the server does not say.
Future<String?> currentDeviceName(ApiClient device) async {
  try {
    final answer = await device.get('/auth/devices');
    final list = answer is Map<String, dynamic> ? answer['data'] : null;
    if (list is! List) return null;
    for (final entry in list) {
      if (entry is Map<String, dynamic> && entry['current'] == true) {
        final name = entry['name'];
        return name is String && name.trim().isNotEmpty ? name : null;
      }
    }
    return null;
  } on ApiException {
    return null;
  }
}

/// Signs this device in anew with the sign-in of the administration and
/// answers its new credential.
Future<String> renewDeviceCredential(
  ApiClient api, {
  required String deviceName,
  required String deviceId,
  required String platform,
}) async {
  final answer = await api.post(
    '/auth/devices',
    body: {'name': deviceName, 'platform': platform, 'device_id': deviceId},
  );
  final credential = answer is Map<String, dynamic>
      ? answer['credential']
      : null;
  if (credential is! String || credential.isEmpty) {
    throw const ApiException(ApiErrorKind.protocol);
  }
  return credential;
}

final ownAccountProvider = Provider<OwnAccount>(OwnAccount.new);

/// Asks for what brings the device in line once the account changed on the
/// server: a sync.
final accountSyncProvider = Provider<void Function()>(
  (ref) =>
      () => ref.read(syncProvider.notifier).request(),
);

/// The own account, read and changed with the sign-in of the
/// administration. Every failure is an [AccountException].
class OwnAccount {
  OwnAccount(this._ref);

  final Ref _ref;

  Future<T> _run<T>(Future<T> Function(ApiClient api) action) async {
    try {
      return await _ref.read(adminUnlockProvider.notifier).run(action);
    } on AdminClosed catch (e) {
      throw AccountException(
        e.ended ? AccountFailure.ended : AccountFailure.locked,
      );
    } on ApiException catch (e) {
      throw AccountException.of(e);
    }
  }

  /// Runs [action] with the sign-in of the administration, its refusals
  /// as [AccountException].
  Future<T> administered<T>(Future<T> Function(ApiClient api) action) =>
      _run(action);

  Future<OwnProfile> read() => _run(readOwnProfile);

  /// Sends what [draft] changes of [before]; nothing where nothing
  /// changed. Afterwards the app shows the new name and colour at once.
  Future<OwnProfile> save(OwnProfile before, OwnProfileDraft draft) async {
    final changes = draft.changes(before);
    if (changes.isEmpty) return before;
    final after = await _run(
      (api) => saveOwnProfile(api, changes, gravatar: before.gravatar),
    );
    await _showNow(after);
    return after;
  }

  /// Lets the server fetch the picture for the saved address of [before]
  /// and keep it; answers the account afterwards. A refusal for a reason
  /// of the fetch, or because there were too many, is
  /// [AccountFailure.gravatar].
  Future<OwnProfile> importGravatar(OwnProfile before) async {
    final email = before.email;
    if (email == null) {
      throw const AccountException(AccountFailure.gravatar, null, 'no_email');
    }
    final OwnProfile after;
    try {
      after = await _ref
          .read(adminUnlockProvider.notifier)
          .run((api) => fetchGravatar(api, email, gravatar: before.gravatar));
    } on AdminClosed catch (e) {
      throw AccountException(
        e.ended ? AccountFailure.ended : AccountFailure.locked,
      );
    } on ApiException catch (e) {
      final reason = e.reason;
      if (reason != null && gravatarReasons.contains(reason)) {
        throw AccountException(AccountFailure.gravatar, e.message, reason);
      }
      if (e.kind == ApiErrorKind.rateLimited) {
        throw AccountException(
          AccountFailure.gravatar,
          e.message,
          'gravatar_rate_limited',
        );
      }
      throw AccountException.of(e);
    }
    await _showNow(after);
    return after;
  }

  /// The device reads its account again, and the members and contacts,
  /// which the server brought in line, follow with the next sync. The own
  /// picture shows everywhere at once.
  Future<void> _showNow(OwnProfile after) async {
    await keepMemberPicture(_ref.read(databaseProvider), {
      'id': after.id,
      'display_name': after.displayName,
      'avatar_color': after.avatarColor,
      'avatar_data': after.avatarData,
    });
    final device = _ref.read(apiClientProvider);
    if (device == null) return;
    try {
      final account = await fetchAccount(device);
      await _ref.read(authProvider.notifier).updateAccount(account);
    } on ApiException {
      // The next sync reads it.
    }
    _ref.read(accountSyncProvider)();
  }

  /// Sets a new password. The server ends every device of the account with
  /// it, so this one signs in anew at once, with the sign-in of the
  /// administration, and keeps what it holds. Where that fails,
  /// [AccountFailure.deviceLeft] says that the password is changed all the
  /// same.
  Future<void> changePassword({
    required String current,
    required String next,
  }) async {
    final (_, left) = await _signingInAnew(
      (api) => changeOwnPassword(api, current: current, next: next),
    );
    if (left) throw const AccountException(AccountFailure.deviceLeft);
  }

  /// As [_signingInAnew], for a change of the own account another page
  /// sends: an admin gives the own account a new password in "Mitglieder",
  /// or changes what it is bound to.
  Future<(T, bool)> signingInAnew<T>(
    Future<T> Function(ApiClient api) change,
  ) => _signingInAnew(change);

  /// Runs [change], after which the server has ended every device of the
  /// account, and signs this device in anew at once, with the same sign-in
  /// of the administration, keeping what it holds. Answers what [change]
  /// answered and whether the device could not sign in anew; a failure of
  /// [change] itself is thrown.
  Future<(T, bool)> _signingInAnew<T>(
    Future<T> Function(ApiClient api) change,
  ) async {
    // Asked while the credential of the device still holds.
    final device = _ref.read(apiClientProvider);
    final name = device == null ? null : await currentDeviceName(device);
    final deviceId = await _ref.read(sessionStoreProvider).deviceId();
    late T value;
    var changed = false;
    try {
      await _ref
          .read(authProvider.notifier)
          .replaceCredential(
            () => _run((api) async {
              value = await change(api);
              changed = true;
              return renewDeviceCredential(
                api,
                deviceName: name ?? 'Android',
                deviceId: deviceId,
                platform: Platform.isIOS ? 'ios' : 'android',
              );
            }),
          );
    } on AccountException {
      if (!changed) rethrow;
      return (value, true);
    }
    return (value, false);
  }

  Future<TwoFactorStatus> twoFactor() => _run(readTwoFactor);

  /// A new secret for the authenticator app; nothing is on before
  /// [enableTwoFactor].
  Future<TwoFactorSetup> setUpTwoFactor() => _run(beginTwoFactor);

  /// Switches the second factor on with [code] and answers the recovery
  /// codes. The server ends every device of the account with it, so this
  /// one signs in anew at once; where that fails, the codes come all the
  /// same, with [TwoFactorEnabled.deviceLeft].
  Future<TwoFactorEnabled> enableTwoFactor(String code) async {
    final (codes, left) = await _signingInAnew(
      (api) => confirmTwoFactor(api, code),
    );
    return TwoFactorEnabled(codes, deviceLeft: left);
  }

  Future<List<String>> renewTwoFactorCodes(String code) =>
      _run((api) => renewRecoveryCodes(api, code));

  Future<TwoFactorStatus> disableTwoFactor(String code) =>
      _run((api) => disableTwoFactorOf(api, code));
}
