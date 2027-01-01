import 'dart:convert';

import '../../l10n/app_localizations.dart';
import '../areas/area_store.dart';
import '../db/database.dart';
import '../money/money.dart' show moneyArea;
import '../rewards/rewards_reader.dart';
import 'reminder_notifier.dart';
import 'reminder_origins.dart';

// What the server tells browsers and channels about requests for rewards
// and pocket money: one that waits tells the administrators, a decision
// tells who asked. A device is sent nothing; it finds out by comparing what
// it read last with what it reads now.

/// The kinds these notifications carry where a reminder names its area.
const rewardRequestKind = 'reward_request';
const rewardDecisionKind = 'reward_decision';

/// Where the device keeps what it knew when it looked last.
const rewardNoticesKey = 'reward_notices';

/// The numbers of the notifications, below zero and below those of the
/// daily summary: one for all that waits, one for each request decided.
const rewardRequestNoticeId = -1000000;
int rewardDecisionNoticeId(int request) => rewardRequestNoticeId - 1 - request;

/// A request of the account, for a reward or for money.
typedef OwnRequest = ({int id, String kind, String status, String? decidedBy});

/// What the device knew: how many requests of others waited, and what came
/// of each of its own (`fulfilled`, `rejected`; empty while nothing did).
class RewardsSeen {
  const RewardsSeen({this.waiting = 0, this.told = const {}});

  static RewardsSeen? decode(String? kept) {
    if (kept == null) return null;
    final Object? data;
    try {
      data = jsonDecode(kept);
    } on FormatException {
      return null;
    }
    if (data is! Map<String, dynamic>) return null;
    final told = data['told'];
    return RewardsSeen(
      waiting: data['waiting'] is int ? data['waiting'] as int : 0,
      told: {
        if (told is Map<String, dynamic>)
          for (final MapEntry(:key, :value) in told.entries)
            if (value is String) ?int.tryParse(key): value,
      },
    );
  }

  final int waiting;
  final Map<int, String> told;

  String encode() => jsonEncode({
    'waiting': waiting,
    'told': {for (final MapEntry(:key, :value) in told.entries) '$key': value},
  });
}

/// What there is to say, and what the device knows from now on.
typedef RewardNews = ({
  RewardsSeen seen,
  int? waiting,
  List<OwnRequest> decided,
});

/// Compares [seen] with what stands now: [waiting] requests of others, and
/// the [own] ones. Nothing is said the first time, nothing of what
/// [myName] decided, and no outcome twice.
RewardNews rewardNews({
  required RewardsSeen? seen,
  required int waiting,
  required List<OwnRequest> own,
  required String myName,
}) {
  final decided = <OwnRequest>[];
  final told = <int, String>{};
  for (final request in own) {
    final before = seen?.told[request.id] ?? '';
    final now = const ['fulfilled', 'rejected'].contains(request.status)
        ? request.status
        // Taken back or withdrawn: the outcome told before stays told.
        : before;
    told[request.id] = now;
    if (seen != null &&
        now != before &&
        request.decidedBy != null &&
        request.decidedBy != myName) {
      decided.add(request);
    }
  }
  return (
    seen: RewardsSeen(waiting: waiting, told: told),
    waiting: seen != null && waiting > seen.waiting ? waiting : null,
    decided: decided,
  );
}

/// The requests of the account as the device holds them; `null` where it
/// has not read the rewards.
Future<({List<OwnRequest> own, int waiting})?> readOwnRequests(
  AppDatabase db,
) async {
  if (await db.readMeta(rewardsReadAtKey) == null) return null;
  final rewards = await db.select(db.rewardRequests).get();
  final household = int.tryParse(
    await db.readMeta(rewardsPendingCountKey) ?? '',
  );
  final mine = rewards.where((r) => r.status == 'pending').length;
  return (
    own: [
      for (final row in rewards)
        (
          id: row.id,
          kind: 'reward',
          status: row.status,
          decidedBy: row.decidedByName,
        ),
      for (final row in await AreaStore(db).read(moneyArea))
        // Only a request has a status, the account and its entries do not.
        if ((row['id'], row['kind'], row['status']) case (
          final int id,
          final String kind,
          final String status,
        ))
          (
            id: id,
            kind: kind,
            status: status,
            decidedBy: switch (row['decided_by_name']) {
              final String name => name,
              _ => null,
            },
          ),
    ],
    // The server counts those of the whole household.
    waiting: switch ((household ?? 0) - mine) {
      final others when others > 0 => others,
      _ => 0,
    },
  );
}

/// The notification about [count] requests that wait for a decision.
ReminderNotification rewardRequestNotice(
  AppLocalizations l,
  int count,
  DateTime now,
) => _notice(
  l,
  rewardRequestNoticeId,
  rewardRequestKind,
  l.rewardNoticeWaiting(count),
  now,
);

/// The notification about what came of the account's own [request]. It says
/// neither amount nor reward: it can stand on a lock screen.
ReminderNotification rewardDecisionNotice(
  AppLocalizations l,
  OwnRequest request,
  DateTime now,
) => _notice(
  l,
  rewardDecisionNoticeId(request.id),
  rewardDecisionKind,
  switch ((request.kind, request.status)) {
    ('withdrawal', 'fulfilled') => l.rewardNoticeWithdrawalApproved,
    ('withdrawal', _) => l.rewardNoticeWithdrawalRejected,
    ('deposit', 'fulfilled') => l.rewardNoticeDepositApproved,
    ('deposit', _) => l.rewardNoticeDepositRejected,
    (_, 'fulfilled') => l.rewardNoticeApproved,
    _ => l.rewardNoticeRejected,
  },
  now,
);

ReminderNotification _notice(
  AppLocalizations l,
  int id,
  String kind,
  String body,
  DateTime now,
) => ReminderNotification.of(
  PlannedReminderRow(
    id: id,
    entityType: kind,
    entityId: 0,
    entityTitle: '',
    firesAt: now,
    title: l.moduleRewards,
    body: body,
    locale: l.localeName,
    channel: ReminderChannel.household.name,
    target: '/rewards',
    state: '',
  ),
);
