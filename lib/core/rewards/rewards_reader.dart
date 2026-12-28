import '../api/api_exception.dart';
import '../db/database.dart';

// Points and rewards as the device keeps them. The server keeps the books;
// the device reads three answers and brings its four tables in line with
// them. Nothing here adds points up.

/// When the rewards were read last. Without the entry they never were.
const rewardsReadAtKey = 'rewards_read_at';

/// How many requests for rewards are open in the whole household.
const rewardsPendingCountKey = 'rewards_pending_count';

/// Whether an admin has to agree to a request: `1` or `0`, as `/preferences`
/// said last. Without the entry the device does not know.
const rewardsRequireApprovalKey = 'rewards_require_approval';

/// Set while it is not known what became of a request that was sent: the key
/// of that try. As long as it stands nothing else is redeemed or taken back,
/// and the rewards are read at the next chance. The read that finds it
/// unchanged removes it: the device then shows what the server keeps.
const rewardsUnsettledKey = 'rewards_unsettled';

/// Counts the times the device wrote the answer of the server into its
/// tables itself. A read that began before such a write would put an older
/// state over it; it compares this number and gives way.
const rewardsTouchedKey = 'rewards_touched';

/// Set when a sync sent the finishing or reopening of a task, so that the
/// points that follow from it are read at once.
const rewardsDueKey = 'rewards_due';

/// The points the household gives a new task that names none.
const taskDefaultPointsKey = 'task_default_points';

/// As many of the latest entries as one answer of the server holds.
const rewardEntryLimit = 500;

/// What the three reading routes answered, as rows of the device.
class RewardsRead {
  const RewardsRead({
    required this.standings,
    required this.items,
    required this.requests,
    required this.entries,
    required this.pendingCount,
  });

  /// Throws an [ApiException] of the kind `protocol` for an answer that is
  /// not what a Yuvomi server sends.
  factory RewardsRead.parse({
    required Object? overview,
    required Object? requests,
    required Object? entries,
  }) {
    final data = overview is Map<String, dynamic> ? overview['data'] : null;
    if (data is! Map<String, dynamic>) {
      throw const ApiException(ApiErrorKind.protocol);
    }
    final balances = data['balances'];
    final catalog = data['catalog'];
    if (balances is! List || catalog is! List) {
      throw const ApiException(ApiErrorKind.protocol);
    }
    final pending = data['pendingCount'];
    return RewardsRead(
      standings: [
        for (final (index, json) in balances.indexed) ?_standing(json, index),
      ],
      items: [for (final (index, json) in catalog.indexed) ?_item(json, index)],
      requests: [
        for (final (index, json) in _rows(requests).indexed)
          ?requestFromJson(json, position: index),
      ],
      entries: [for (final json in _rows(entries)) ?_entry(json)],
      pendingCount: pending is int ? pending : 0,
    );
  }

  final List<RewardStandingRow> standings;
  final List<RewardItemRow> items;
  final List<RewardRequestRow> requests;
  final List<RewardEntryRow> entries;
  final int pendingCount;
}

List<dynamic> _rows(Object? answer) {
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  if (data is! List) throw const ApiException(ApiErrorKind.protocol);
  return data;
}

String? _text(Object? value) {
  if (value is! String) return null;
  return value.trim().isEmpty ? null : value;
}

RewardStandingRow? _standing(Object? json, int position) {
  if (json is! Map<String, dynamic>) return null;
  final id = json['id'];
  final balance = json['balance'];
  if (id is! int || balance is! int) return null;
  return RewardStandingRow(
    userId: id,
    name: json['display_name'] as String? ?? '',
    color: json['avatar_color'] as String? ?? '#6C3AED',
    balance: balance,
    position: position,
  );
}

RewardItemRow? _item(Object? json, int position) {
  if (json is! Map<String, dynamic>) return null;
  final id = json['id'];
  final cost = json['cost'];
  if (id is! int || cost is! int) return null;
  final remaining = json['remaining'];
  return RewardItemRow(
    id: id,
    name: json['name'] as String? ?? '',
    cost: cost,
    icon: _text(json['icon']),
    description: _text(json['description']),
    remaining: remaining is int ? remaining : null,
    position: position,
  );
}

/// A request for a reward as the list of the server and the answers to
/// redeeming and taking back name it; `null` for anything else, also for a
/// request for pocket money, which the app does not show.
RewardRequestRow? requestFromJson(Object? json, {required int position}) {
  if (json is! Map<String, dynamic>) return null;
  final id = json['id'];
  final cost = json['cost'];
  final status = json['status'];
  final created = json['created_at'];
  if (id is! int || cost is! int || status is! String || created is! String) {
    return null;
  }
  final kind = json['kind'];
  if (kind != null && kind != 'reward') return null;
  final item = json['catalog_id'];
  return RewardRequestRow(
    id: id,
    itemId: item is int ? item : null,
    name: json['reward_name'] as String? ?? '',
    icon: _text(json['reward_icon']),
    cost: cost,
    status: status,
    note: _text(json['note']),
    decisionReason: _text(json['decision_reason']),
    decidedAt: _text(json['decided_at']),
    decidedByName: _text(json['decided_by_name']),
    createdAt: created,
    position: position,
  );
}

RewardEntryRow? _entry(Object? json) {
  if (json is! Map<String, dynamic>) return null;
  final id = json['id'];
  final user = json['user_id'];
  final delta = json['delta'];
  final created = json['created_at'];
  if (id is! int || user is! int || delta is! int || created is! String) {
    return null;
  }
  int? number(String field) => switch (json[field]) {
    final int value => value,
    _ => null,
  };
  return RewardEntryRow(
    id: id,
    userId: user,
    userName: json['user_name'] as String? ?? '',
    delta: delta,
    type: json['type'] as String? ?? '',
    reason: _text(json['reason']),
    taskId: number('task_id'),
    requestId: number('redemption_id'),
    decayDays: number('decay_days'),
    basePoints: number('base_points'),
    note: _text(json['note']),
    createdAt: created,
  );
}

/// Brings the four tables in line with what was [read]: what is new comes
/// in, what changed is replaced, what the server no longer names goes. A row
/// is only written when it differs, so a read that found nothing new leaves
/// every screen alone. Call inside a transaction.
Future<void> keepRewards(AppDatabase db, RewardsRead read) async {
  final standings = {
    for (final row in await db.select(db.rewardStandings).get())
      row.userId: row,
  };
  for (final row in read.standings) {
    final before = standings.remove(row.userId);
    if (before == null) {
      await db.into(db.rewardStandings).insert(row);
    } else if (before != row) {
      await db.update(db.rewardStandings).replace(row);
    }
  }
  if (standings.isNotEmpty) {
    await (db.delete(
      db.rewardStandings,
    )..where((s) => s.userId.isIn(standings.keys))).go();
  }

  final items = {
    for (final row in await db.select(db.rewardItems).get()) row.id: row,
  };
  for (final row in read.items) {
    final before = items.remove(row.id);
    if (before == null) {
      await db.into(db.rewardItems).insert(row);
    } else if (before != row) {
      await db.update(db.rewardItems).replace(row);
    }
  }
  if (items.isNotEmpty) {
    await (db.delete(db.rewardItems)..where((i) => i.id.isIn(items.keys))).go();
  }

  final requests = {
    for (final row in await db.select(db.rewardRequests).get()) row.id: row,
  };
  for (final row in read.requests) {
    final before = requests.remove(row.id);
    if (before == null) {
      await db.into(db.rewardRequests).insert(row);
    } else if (before != row) {
      await db.update(db.rewardRequests).replace(row);
    }
  }
  if (requests.isNotEmpty) {
    await (db.delete(
      db.rewardRequests,
    )..where((r) => r.id.isIn(requests.keys))).go();
  }

  final entries = {
    for (final row in await db.select(db.rewardEntries).get()) row.id: row,
  };
  for (final row in read.entries) {
    final before = entries.remove(row.id);
    if (before == null) {
      await db.into(db.rewardEntries).insert(row);
    } else if (before != row) {
      await db.update(db.rewardEntries).replace(row);
    }
  }
  if (entries.isNotEmpty) {
    await (db.delete(
      db.rewardEntries,
    )..where((e) => e.id.isIn(entries.keys))).go();
  }

  final pending = '${read.pendingCount}';
  if (await db.readMeta(rewardsPendingCountKey) != pending) {
    await db.writeMeta(rewardsPendingCountKey, pending);
  }
}

/// Takes the rewards off the device: the account may not read them, or not
/// any more. What the household has set (approval, default points) is not
/// part of the rewards and stays. Call inside a transaction.
Future<void> forgetRewards(AppDatabase db) async {
  // Only where there is something to take away, so that no screen is told
  // of a change that is none.
  if (await db.readMeta(rewardsReadAtKey) == null &&
      await db.readMeta(rewardsUnsettledKey) == null &&
      await db.readMeta(rewardsDueKey) == null) {
    return;
  }
  await db.delete(db.rewardStandings).go();
  await db.delete(db.rewardItems).go();
  await db.delete(db.rewardRequests).go();
  await db.delete(db.rewardEntries).go();
  await (db.delete(db.meta)..where(
        (m) => m.key.isIn(const [
          rewardsReadAtKey,
          rewardsPendingCountKey,
          rewardsUnsettledKey,
          rewardsTouchedKey,
          rewardsDueKey,
        ]),
      ))
      .go();
}
