import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_exception.dart';
import '../providers.dart';
import 'member_pictures.dart';

/// Why the server refuses an order that does not name the members it has:
/// someone joined or left meanwhile.
const _otherMembers = {
  'incomplete_order',
  'not_a_household_member',
  'duplicate_member',
  'invalid_order',
};

/// The one order of the household's members. Only the session of an admin
/// sets it (measured: 403 `device_credential` for every device, 403
/// `admin_required` for a member).
class MemberOrder {
  MemberOrder(this._ref);

  final Ref _ref;

  /// Reads the members anew with the device, where it can; keeps what it
  /// held where it cannot.
  Future<void> refresh() async {
    final api = _ref.read(apiClientProvider);
    if (api == null) return;
    try {
      await pullMembers(api, _ref.read(databaseProvider));
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) rethrow;
    }
  }

  /// Sends [order], the numbers of all members, with the administration;
  /// the device keeps what the server answers. `false` where the members
  /// were others by then: the device holds them anew instead.
  Future<bool> save(List<int> order) async {
    final db = _ref.read(databaseProvider);
    final (answer, saved) = await _ref
        .read(ownAccountProvider)
        .administered<(Object?, bool)>((api) async {
          try {
            final answer = await api.patch(
              '/family/members/reorder',
              body: {'order': order},
            );
            return (answer, true);
          } on ApiException catch (e) {
            if (!_otherMembers.contains(e.reason)) rethrow;
            return (await api.get('/family/members'), false);
          }
        });
    await keepMembers(db, answer);
    return saved;
  }
}

final memberOrderProvider = Provider<MemberOrder>(MemberOrder.new);
