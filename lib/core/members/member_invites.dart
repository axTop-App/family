import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_exception.dart';
import 'member_admin.dart';

/// An open invitation to the household, as `GET /auth/invites` names it.
class MemberInvite {
  const MemberInvite({
    required this.id,
    this.displayName,
    this.username,
    this.email,
    this.familyRole = 'other',
    this.admin = false,
    this.expiresAt,
  });

  static MemberInvite? of(Object? row) {
    if (row is! Map<String, dynamic>) return null;
    final id = row['id'];
    if (id is! int) return null;
    final expires = row['expires_at'];
    String? text(Object? value) =>
        value is String && value.trim().isNotEmpty ? value : null;
    return MemberInvite(
      id: id,
      displayName: text(row['display_name']),
      username: text(row['username']),
      email: text(row['email']),
      familyRole: row['family_role'] as String? ?? 'other',
      admin: row['role'] == 'admin',
      expiresAt: expires is int
          ? DateTime.fromMillisecondsSinceEpoch(expires)
          : expires is String
          ? DateTime.tryParse(expires)?.toLocal()
          : null,
    );
  }

  final int id;
  final String? displayName;
  final String? username;
  final String? email;
  final String familyRole;
  final bool admin;
  final DateTime? expiresAt;

  /// What names the invitation, where anything does.
  String? get name => displayName ?? username ?? email;
}

/// What the form for a new invitation holds; everything may stay empty.
class InviteDraft {
  const InviteDraft({
    this.displayName = '',
    this.username = '',
    this.email = '',
    this.familyRole = 'other',
    this.restricted = true,
    this.sendEmail = false,
    this.admin = false,
  });

  final String displayName;
  final String username;
  final String email;
  final String familyRole;

  /// Whether health, budget and documents start locked, instead of what the
  /// role's profile allows.
  final bool restricted;
  final bool sendEmail;
  final bool admin;

  InviteDraft copyWith({
    String? displayName,
    String? username,
    String? email,
    String? familyRole,
    bool? restricted,
    bool? sendEmail,
    bool? admin,
  }) => InviteDraft(
    displayName: displayName ?? this.displayName,
    username: username ?? this.username,
    email: email ?? this.email,
    familyRole: familyRole ?? this.familyRole,
    restricted: restricted ?? this.restricted,
    sendEmail: sendEmail ?? this.sendEmail,
    admin: admin ?? this.admin,
  );

  Map<String, Object?> get body => {
    'display_name': displayName.trim(),
    'username': username.trim(),
    'email': email.trim(),
    'family_role': familyRole,
    'permission_preset': restricted ? 'restricted' : 'role',
    'system_admin': admin,
    'send_email': sendEmail && email.trim().isNotEmpty,
  };
}

/// A new invitation and the one moment its link is known.
class IssuedInvite {
  const IssuedInvite({
    required this.invite,
    required this.link,
    required this.emailSent,
  });

  final MemberInvite invite;
  final Uri link;
  final bool emailSent;
}

/// The address that opens an invitation of [server] in a browser, as the
/// web app forms it.
Uri joinLink(Uri server, String token) {
  final base = server.path.endsWith('/')
      ? server.path.substring(0, server.path.length - 1)
      : server.path;
  return server.replace(path: '$base/join', queryParameters: {'token': token});
}

/// Reads, issues and revokes invitations, all with the administration: the
/// server shows them to no device (measured: 403 `device_credential`).
class MemberInvites {
  MemberInvites(this._ref);

  final Ref _ref;

  Future<List<MemberInvite>> read() async {
    final answer = await _ref
        .read(ownAccountProvider)
        .administered((api) => api.get('/auth/invites'));
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final rows = data is Map<String, dynamic> ? data['invites'] : null;
    return [
      if (rows is List)
        for (final row in rows) ?MemberInvite.of(row),
    ];
  }

  Future<IssuedInvite> issue(InviteDraft draft) async {
    final (answer, server) = await _ref.read(ownAccountProvider).administered((
      api,
    ) async {
      try {
        return (await api.post('/auth/invites', body: draft.body), api.server);
      } on ApiException catch (e) {
        throw MemberRefusal.of(e) ?? e;
      }
    });
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final made = data is Map<String, dynamic> ? data : const {};
    final token = made['token'];
    if (token is! String) {
      throw const AccountException(AccountFailure.refused);
    }
    return IssuedInvite(
      invite: MemberInvite.of(made['invite']) ?? const MemberInvite(id: 0),
      link: joinLink(server, token),
      emailSent: made['email_sent'] == true,
    );
  }

  /// Revokes the invitation [id]; one that is gone already counts as done.
  Future<void> revoke(int id) =>
      _ref.read(ownAccountProvider).administered((api) async {
        try {
          await api.delete('/auth/invites/$id');
        } on ApiException catch (e) {
          if (e.statusCode != 404) rethrow;
        }
      });
}

final memberInvitesProvider = Provider<MemberInvites>(MemberInvites.new);
