import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../providers.dart';
import 'rewards_reader.dart';

/// The most points a new task may start with, as the server allows.
const maxDefaultTaskPoints = 10000;

/// The household's settings of the rewards that only an admin changes.
const requireApprovalSetting = 'rewards_require_approval';
const lateDecaySetting = 'tasks_late_decay_enabled';
const defaultPointsSetting = 'tasks_default_points';

/// A member of the household and whether they collect points.
class RewardParticipant {
  const RewardParticipant({
    required this.id,
    required this.name,
    required this.color,
    required this.enabled,
    required this.balance,
  });

  final int id;
  final String name;
  final String color;
  final bool enabled;
  final int balance;

  RewardParticipant withEnabled(bool enabled) => RewardParticipant(
    id: id,
    name: name,
    color: color,
    enabled: enabled,
    balance: balance,
  );

  static RewardParticipant? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = json['id'];
    final name = json['display_name'];
    if (id is! int || name is! String) return null;
    final color = json['avatar_color'];
    final balance = json['balance'];
    return RewardParticipant(
      id: id,
      name: name,
      color: color is String ? color : '#8E8E93',
      enabled: json['enabled'] == true || json['enabled'] == 1,
      balance: balance is int ? balance : 0,
    );
  }
}

/// How the household gives points.
class RewardSettings {
  const RewardSettings({
    required this.requireApproval,
    required this.lateDecay,
    required this.defaultPoints,
  });

  /// As the web app reads `/preferences`: approval unless it says no, late
  /// decay only where it says yes.
  factory RewardSettings.fromPreferences(Map<String, dynamic> data) {
    final points = data[defaultPointsSetting];
    return RewardSettings(
      requireApproval: data[requireApprovalSetting] != false,
      lateDecay: data[lateDecaySetting] == true,
      defaultPoints: points is int ? points : 0,
    );
  }

  final bool requireApproval;
  final bool lateDecay;
  final int defaultPoints;
}

/// Who may take part, and the settings.
typedef RewardSetupRead = ({
  List<RewardParticipant> participants,
  RewardSettings settings,
});

Future<RewardSetupRead> readRewardSetup(ApiClient api) async {
  final members = await api.get('/rewards/participants');
  final preferences = await api.get('/preferences');
  final list = members is Map<String, dynamic> ? members['data'] : null;
  final data = preferences is Map<String, dynamic>
      ? preferences['data'] ?? preferences
      : null;
  if (list is! List || data is! Map<String, dynamic>) {
    throw const ApiException(ApiErrorKind.protocol);
  }
  return (
    participants: [for (final row in list) ?RewardParticipant.fromJson(row)],
    settings: RewardSettings.fromPreferences(data),
  );
}

/// Reads and changes who takes part and how points are given, with the
/// sign-in of the administration; refusals come as [AccountException].
/// After a change the next sync reads the rewards and the tasks.
class RewardSetup {
  RewardSetup(this._ref);

  final Ref _ref;

  Future<T> _run<T>(Future<T> Function(ApiClient api) action) =>
      _ref.read(ownAccountProvider).administered(action);

  Future<void> _changed() async {
    await _ref.read(databaseProvider).writeMeta(rewardsDueKey, '1');
    _ref.read(accountSyncProvider)();
  }

  Future<RewardSetupRead> read() => _run(readRewardSetup);

  Future<void> enrol(int userId, {required bool enabled}) async {
    await _run(
      (api) =>
          api.put('/rewards/participants/$userId', body: {'enabled': enabled}),
    );
    await _changed();
  }

  /// Sets one of the household's settings: [requireApprovalSetting] and
  /// [lateDecaySetting] take a `bool`, [defaultPointsSetting] an `int`.
  Future<void> save(String setting, Object value) async {
    await _run((api) => api.put('/preferences', body: {setting: value}));
    await _changed();
  }

  /// How many open tasks stand on exactly [points].
  Future<int> affected(int points) => _run((api) async {
    final answer = await api.get(
      '/tasks/points/affected',
      query: {'points': '$points'},
    );
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final count = data is Map<String, dynamic> ? data['count'] : null;
    return count is int ? count : 0;
  });

  /// Moves the open tasks on [from] points to [to]; how many it moved.
  Future<int> rebase(int from, int to) async {
    final moved = await _run((api) async {
      final answer = await api.post(
        '/tasks/points/rebase',
        body: {'from': from, 'to': to},
      );
      final data = answer is Map<String, dynamic> ? answer['data'] : null;
      final updated = data is Map<String, dynamic> ? data['updated'] : null;
      return updated is int ? updated : 0;
    });
    await _changed();
    return moved;
  }
}

final rewardSetupProvider = Provider<RewardSetup>(RewardSetup.new);
