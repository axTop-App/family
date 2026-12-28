import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../providers.dart';
import 'rewards_reader.dart';

/// The most points a reward may cost, and the most units it may have.
const maxRewardCost = 1000000;
const maxRewardQuantity = 1000000;

/// The longest name and description the web app takes.
const maxRewardName = 120;
const maxRewardDescription = 500;

/// The most UTF-16 units of a symbol the server keeps.
const maxRewardIconUnits = 8;

/// A reward as the administration reads it: also the hidden ones, and how
/// many units the household has.
class AdminReward {
  const AdminReward({
    required this.id,
    required this.name,
    required this.cost,
    this.icon,
    this.description,
    this.active = true,
    this.quantity,
    this.remaining,
  });

  final int id;
  final String name;
  final int cost;
  final String? icon;
  final String? description;
  final bool active;

  /// How many units the household has; `null` without a limit.
  final int? quantity;

  /// How many of them are left; `null` without a limit.
  final int? remaining;

  /// `null` where the row lacks what a reward needs.
  static AdminReward? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = json['id'];
    final name = json['name'];
    final cost = json['cost'];
    if (id is! int || name is! String || cost is! int) return null;
    String? text(Object? value) =>
        value is String && value.trim().isNotEmpty ? value : null;
    final active = json['is_active'];
    final quantity = json['quantity'];
    final remaining = json['remaining'];
    return AdminReward(
      id: id,
      name: name,
      cost: cost,
      icon: text(json['icon']),
      description: text(json['description']),
      active: active != 0 && active != false,
      quantity: quantity is int ? quantity : null,
      remaining: remaining is int ? remaining : null,
    );
  }
}

/// What the form holds of a reward.
class RewardDraft {
  const RewardDraft({
    required this.name,
    required this.cost,
    this.icon,
    this.description,
    this.quantity,
    this.active = true,
  });

  final String name;
  final int cost;
  final String? icon;
  final String? description;
  final int? quantity;
  final bool active;

  /// The body of `POST` and `PATCH`, everything named as the web app sends
  /// it: `null` empties.
  Map<String, Object?> toJson({required bool withActive}) => {
    'name': name.trim(),
    'cost': cost,
    'quantity': quantity,
    'icon': _orNull(icon),
    'description': _orNull(description),
    if (withActive) 'is_active': active,
  };

  static String? _orNull(String? text) {
    final trimmed = text?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}

/// Every reward of the household, the hidden ones too.
Future<List<AdminReward>> readAllRewards(ApiClient api) async {
  final answer = await api.get('/rewards/catalog', query: {'all': '1'});
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  if (data is! List) throw const ApiException(ApiErrorKind.protocol);
  return [for (final row in data) ?AdminReward.fromJson(row)];
}

AdminReward _rewardOf(Object? answer) {
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  final reward = AdminReward.fromJson(data);
  if (reward == null) throw const ApiException(ApiErrorKind.protocol);
  return reward;
}

bool _gone(ApiException e) => e.reason == 'rewards_reward_not_found';

/// Files [draft] as a new reward. [key] names the try: the same key with
/// the same draft files one.
Future<AdminReward> createReward(
  ApiClient api,
  RewardDraft draft, {
  required String key,
}) async => _rewardOf(
  await api.post(
    '/rewards/catalog',
    body: draft.toJson(withActive: false),
    idempotencyKey: key,
  ),
);

/// Changes the reward [id] to [draft]; `null` where it is gone.
Future<AdminReward?> updateReward(
  ApiClient api,
  int id,
  RewardDraft draft,
) async {
  try {
    return _rewardOf(
      await api.patch(
        '/rewards/catalog/$id',
        body: draft.toJson(withActive: true),
      ),
    );
  } on ApiException catch (e) {
    if (_gone(e)) return null;
    rethrow;
  }
}

/// Deletes the reward [id]; one that is gone already counts as deleted.
Future<void> deleteReward(ApiClient api, int id) async {
  try {
    await api.delete('/rewards/catalog/$id');
  } on ApiException catch (e) {
    if (!_gone(e)) rethrow;
  }
}

/// Reads and changes the rewards with the sign-in of the administration;
/// refusals come as [AccountException]. After a change the next sync reads
/// the rewards at once.
class RewardCatalogAdmin {
  RewardCatalogAdmin(this._ref);

  final Ref _ref;

  Future<T> _run<T>(Future<T> Function(ApiClient api) action) =>
      _ref.read(ownAccountProvider).administered(action);

  Future<void> _changed() async {
    await _ref.read(databaseProvider).writeMeta(rewardsDueKey, '1');
    _ref.read(accountSyncProvider)();
  }

  Future<List<AdminReward>> all() => _run(readAllRewards);

  Future<AdminReward> create(RewardDraft draft, {required String key}) async {
    final reward = await _run((api) => createReward(api, draft, key: key));
    await _changed();
    return reward;
  }

  /// `null` where the reward is gone.
  Future<AdminReward?> update(int id, RewardDraft draft) async {
    final reward = await _run((api) => updateReward(api, id, draft));
    await _changed();
    return reward;
  }

  Future<void> delete(int id) async {
    await _run((api) => deleteReward(api, id));
    await _changed();
  }
}

final rewardCatalogAdminProvider = Provider<RewardCatalogAdmin>(
  RewardCatalogAdmin.new,
);
