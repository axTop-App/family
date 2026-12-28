import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'own_account.dart';

/// Whether one member of the household has a second factor.
class FactorOfMember {
  const FactorOfMember({
    required this.userId,
    required this.name,
    required this.enabled,
  });

  final int userId;
  final String name;
  final bool enabled;
}

/// Who in the household has a second factor, and whether everyone must.
class TwoFactorHousehold {
  const TwoFactorHousehold({required this.members, required this.required});

  static TwoFactorHousehold of(Object? answer) {
    final body = answer is Map<String, dynamic> ? answer : const {};
    final rows = body['data'];
    return TwoFactorHousehold(
      required: body['required'] == true,
      members: [
        if (rows is List)
          for (final row in rows)
            if (row is Map<String, dynamic> && row['user_id'] is int)
              FactorOfMember(
                userId: row['user_id'] as int,
                name: '${row['display_name'] ?? ''}',
                enabled: row['enabled'] == true,
              ),
      ],
    );
  }

  final List<FactorOfMember> members;
  final bool required;
}

/// Reads the overview and switches the requirement, both with the
/// administration: the server shows neither to a device (measured: 403
/// `device_credential`).
class TwoFactorHouseholdService {
  TwoFactorHouseholdService(this._ref);

  final Ref _ref;

  Future<TwoFactorHousehold> read() async => TwoFactorHousehold.of(
    await _ref
        .read(ownAccountProvider)
        .administered((api) => api.get('/auth/2fa/overview')),
  );

  /// Sets whether everyone must have a second factor; answers what the
  /// server holds afterwards.
  Future<bool> require(bool required) async {
    final answer = await _ref
        .read(ownAccountProvider)
        .administered(
          (api) => api.put('/auth/2fa/require', body: {'required': required}),
        );
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    return data is Map<String, dynamic> ? data['required'] == true : required;
  }
}

final twoFactorHouseholdProvider = Provider<TwoFactorHouseholdService>(
  TwoFactorHouseholdService.new,
);
