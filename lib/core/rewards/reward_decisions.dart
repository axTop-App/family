import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../providers.dart';
import 'rewards_reader.dart';

/// An open request of somebody in the household, as the administration
/// reads it.
class HouseholdRequest {
  const HouseholdRequest({
    required this.id,
    required this.userId,
    required this.person,
    required this.color,
    required this.name,
    required this.cost,
    this.kind = 'reward',
    this.currency = 'EUR',
    this.digits = 2,
    this.note,
    this.balance,
    this.at,
  });

  factory HouseholdRequest.fromJson(Map<String, dynamic> json) =>
      HouseholdRequest(
        id: (json['id'] as num).toInt(),
        userId: (json['user_id'] as num).toInt(),
        person: json['user_name'] as String? ?? '',
        color: json['user_color'] as String? ?? '#6C3AED',
        name: json['reward_name'] as String? ?? '',
        cost: (json['cost'] as num?)?.toInt() ?? 0,
        kind: json['kind'] as String? ?? 'reward',
        currency: json['currency'] as String? ?? 'EUR',
        digits: (json['minor_unit'] as num?)?.toInt() ?? 2,
        note: switch (json['note']) {
          final String note when note.trim().isNotEmpty => note.trim(),
          _ => null,
        },
        balance: (json['user_balance'] as num?)?.toInt(),
        at: DateTime.tryParse(json['created_at'] as String? ?? ''),
      );

  final int id;
  final int userId;
  final String person;
  final String color;

  /// The reward asked for; for money the server's word for the kind.
  final String name;

  /// Points, or for money the amount in the smallest unit.
  final int cost;

  /// `reward`, `withdrawal` or `deposit`.
  final String kind;

  /// The currency of a request for money and its decimal places.
  final String currency;
  final int digits;

  final String? note;

  /// The person's points with this request's points already taken, or for
  /// money the balance now.
  final int? balance;
  final DateTime? at;

  bool get money => kind != 'reward';
  bool get withdrawal => kind == 'withdrawal';
}

/// What came of a decision.
enum Decision {
  /// As asked.
  done,

  /// No unit of the reward was left: the server rejected the request and
  /// booked the points back.
  soldOut,

  /// Somebody decided it meanwhile.
  alreadyDecided,

  /// The request is gone.
  gone,

  /// The balance no longer covers a withdrawal; the request stays open.
  notCovered,

  /// A deposit would make the balance too large; the request stays open.
  tooLarge,

  /// The account of the pocket money is deactivated; the server withdrew
  /// the request.
  deactivated,
}

/// What came of taking a decision back.
enum Reopened {
  /// The request is open again, the balance as before.
  done,

  /// More than ten minutes went by.
  expired,

  /// Only who decided may take it back.
  notAllowed,

  /// The points or the money are spent meanwhile.
  notCovered,

  /// The request is open already.
  open,

  /// The request is gone.
  gone,
}

/// The open requests of everybody, for rewards and for pocket money, with
/// the administration: a device does not see other people's money.
Future<List<HouseholdRequest>> readHouseholdRequests(ApiClient api) async {
  final answer = await api.get(
    '/rewards/redemptions',
    query: {'status': 'pending', 'kind': 'all'},
  );
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  return [
    if (data is List)
      for (final row in data.whereType<Map<String, dynamic>>())
        if (row['status'] == 'pending') HouseholdRequest.fromJson(row),
  ];
}

/// Fulfils or rejects [request] with the administration.
Future<Decision> decideHouseholdRequest(
  ApiClient api,
  HouseholdRequest request, {
  required bool fulfill,
}) async {
  try {
    await api.patch(
      '/rewards/redemptions/${request.id}',
      body: {'action': fulfill ? 'fulfill' : 'reject'},
    );
    return Decision.done;
  } on ApiException catch (e) {
    switch (e.reason) {
      case 'out_of_stock':
        return Decision.soldOut;
      case 'rewards_redemption_decided':
        return Decision.alreadyDecided;
      case 'rewards_redemption_not_found':
        return Decision.gone;
      case 'insufficient_funds':
        return Decision.notCovered;
      case 'balance_too_large':
        return Decision.tooLarge;
      case 'account_deactivated':
        return Decision.deactivated;
    }
    rethrow;
  }
}

/// Takes the decision about [request] back.
Future<Reopened> reopenHouseholdRequest(
  ApiClient api,
  HouseholdRequest request,
) async {
  try {
    await api.patch(
      '/rewards/redemptions/${request.id}',
      body: {'action': 'reopen'},
    );
    return Reopened.done;
  } on ApiException catch (e) {
    switch (e.reason) {
      case 'rewards_reopen_expired':
        return Reopened.expired;
      case 'rewards_reopen_not_allowed':
        return Reopened.notAllowed;
      case 'insufficient_funds' || 'insufficient_points':
        return Reopened.notCovered;
      case 'rewards_redemption_open':
        return Reopened.open;
      case 'rewards_redemption_not_found':
        return Reopened.gone;
    }
    rethrow;
  }
}

/// Reads and decides the household's requests; refusals come as
/// [AccountException]. After a decision the device's rewards are read
/// again.
class RewardDecisions {
  RewardDecisions(this._ref);

  final Ref _ref;

  Future<List<HouseholdRequest>> open() =>
      _ref.read(ownAccountProvider).administered(readHouseholdRequests);

  Future<Decision> decide(
    HouseholdRequest request, {
    required bool fulfill,
  }) async {
    final decision = await _ref
        .read(ownAccountProvider)
        .administered(
          (api) => decideHouseholdRequest(api, request, fulfill: fulfill),
        );
    await _changed();
    return decision;
  }

  Future<Reopened> reopen(HouseholdRequest request) async {
    final reopened = await _ref
        .read(ownAccountProvider)
        .administered((api) => reopenHouseholdRequest(api, request));
    await _changed();
    return reopened;
  }

  /// Points, stock, money and the count of open requests changed on the
  /// server: the next sync reads the rewards at once.
  Future<void> _changed() async {
    await _ref.read(databaseProvider).writeMeta(rewardsDueKey, '1');
    _ref.read(accountSyncProvider)();
  }
}

final rewardDecisionsProvider = Provider<RewardDecisions>(RewardDecisions.new);
