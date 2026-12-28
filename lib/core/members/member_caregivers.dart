import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_exception.dart';
import 'member_admin.dart';

/// Who may enter health data for whom, with the administration: the server
/// shows it to no device (measured: 403 `device_credential`).
class MemberCaregivers {
  MemberCaregivers(this._ref);

  final Ref _ref;

  OwnAccount get _account => _ref.read(ownAccountProvider);

  /// The caregivers of [subject].
  Future<Set<int>> of(int subject) async {
    final answer = await _account.administered(
      (api) => api.get('/health/caregivers'),
    );
    final data = answer is Map ? answer['data'] : null;
    final ids = data is Map ? data['$subject'] : null;
    return {
      if (ids is List)
        for (final id in ids)
          if (id is int) id,
    };
  }

  /// Makes [caregivers] exactly those who may enter for [subject]; an
  /// account removed meanwhile is [MemberProblem.gone].
  Future<void> set(int subject, Set<int> caregivers) =>
      _account.administered((api) async {
        try {
          await api.put(
            '/health/caregivers/$subject',
            body: {'caregiver_ids': caregivers.toList()..sort()},
          );
        } on ApiException catch (e) {
          throw MemberRefusal.of(e) ?? e;
        }
      });
}

final memberCaregiversProvider = Provider<MemberCaregivers>(
  MemberCaregivers.new,
);
