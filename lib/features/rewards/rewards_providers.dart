import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/db/database.dart';
import '../../core/providers.dart';
import '../../core/rewards/reward_writer.dart';
import '../../core/rewards/rewards_reader.dart';
import '../../core/sync/sync_controller.dart';

/// Everybody who takes part, in the order of the server.
final rewardStandingsProvider = StreamProvider<List<RewardStandingRow>>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(
    db.rewardStandings,
  )..orderBy([(s) => OrderingTerm.asc(s.position)])).watch();
});

/// The rewards the household offers, in the order of the server.
final rewardItemsProvider = StreamProvider<List<RewardItemRow>>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(
    db.rewardItems,
  )..orderBy([(i) => OrderingTerm.asc(i.position)])).watch();
});

/// The signed-in person's own requests: open ones first, then the newest.
final rewardRequestsProvider = StreamProvider<List<RewardRequestRow>>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(
    db.rewardRequests,
  )..orderBy([(r) => OrderingTerm.asc(r.position)])).watch();
});

/// The latest entries of the household, the newest first.
final rewardEntriesProvider = StreamProvider<List<RewardEntryRow>>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.rewardEntries)..orderBy([
        (e) => OrderingTerm.desc(e.createdAt),
        (e) => OrderingTerm.desc(e.id),
      ]))
      .watch();
});

/// What the device knows about the rewards besides their rows.
typedef RewardsState = ({
  /// Whether the rewards were read at least once.
  bool loaded,

  /// How many requests for rewards are open in the whole household.
  int householdPending,

  /// Whether an admin has to agree to a request; `null` while the device
  /// does not know.
  bool? requireApproval,

  /// The note of a request whose outcome is still open; `null` without one.
  String? unsettled,
});

final rewardsStateProvider = StreamProvider<RewardsState>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where(
        (m) => m.key.isIn(const [
          rewardsReadAtKey,
          rewardsPendingCountKey,
          rewardsRequireApprovalKey,
          rewardsUnsettledKey,
        ]),
      ))
      .watch()
      .map((rows) {
        final values = {for (final row in rows) row.key: row.value};
        final approval = values[rewardsRequireApprovalKey];
        return (
          loaded: values.containsKey(rewardsReadAtKey),
          householdPending:
              int.tryParse(values[rewardsPendingCountKey] ?? '') ?? 0,
          requireApproval: approval == null ? null : approval == '1',
          unsettled: values[rewardsUnsettledKey],
        );
      })
      .distinct();
});

/// The signed-in person's own points as the device holds them; `null` for
/// an account that does not take part or may not read the rewards.
final ownPointsProvider = Provider<int?>((ref) {
  final session = ref.watch(authProvider).value;
  if (session == null || !session.canRead('rewards')) return null;
  final me = session.account.user.id;
  for (final row in ref.watch(rewardStandingsProvider).value ?? const []) {
    if (row.userId == me) return row.balance;
  }
  return null;
});

/// Redeems rewards and takes requests back; `null` while nobody is signed
/// in.
final rewardWriterProvider = Provider<RewardWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  final me = ref.watch(
    authProvider.select((session) => session.value?.account.user.id),
  );
  if (api == null || me == null) return null;
  return RewardWriter(
    api: api,
    db: ref.watch(databaseProvider),
    userId: me,
    refresh: () => ref.read(syncProvider.notifier).syncNow(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});
