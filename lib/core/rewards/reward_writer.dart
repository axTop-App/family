import 'dart:async';

import 'package:drift/drift.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../db/database.dart';
import 'reward_failure.dart';
import 'rewards_reader.dart';

// Redeeming a reward and taking a request back go to the server at once,
// and not through the queue of waiting changes: whether the points are
// enough and a unit is left is decided by the server at the moment it is
// asked. Without a connection nothing is noted.

sealed class RedeemOutcome {
  const RedeemOutcome();
}

/// The server filed the request. [request] is as it answered: open, or
/// fulfilled at once where the household asks nobody to agree.
final class Redeemed extends RedeemOutcome {
  const Redeemed(this.request);
  final RewardRequestRow request;
}

/// Nothing was sent: it is still open what became of an earlier request,
/// and until the rewards are read again no further one is made.
final class RedeemHeld extends RedeemOutcome {
  const RedeemHeld();
}

/// The request was not filed, or it is not known whether it was
/// ([RewardFailure.unanswered]).
final class NotRedeemed extends RedeemOutcome {
  const NotRedeemed(this.failure);
  final RewardFailure failure;
}

sealed class WithdrawOutcome {
  const WithdrawOutcome();
}

/// The request is taken back and its points are with the person again.
final class Withdrawn extends WithdrawOutcome {
  const Withdrawn();
}

/// Nothing was sent, see [RedeemHeld].
final class WithdrawHeld extends WithdrawOutcome {
  const WithdrawHeld();
}

/// The answer was missing, and reading the rewards again showed that the
/// server never got the request: it is open as before and may be taken back
/// once more.
final class WithdrawLost extends WithdrawOutcome {
  const WithdrawLost();
}

final class NotWithdrawn extends WithdrawOutcome {
  const NotWithdrawn(this.failure);
  final RewardFailure failure;
}

/// What the note of an unanswered try says while taking request [id] back
/// is on its way. Redeeming notes its key there.
String withdrawMark(int id) => 'cancel:$id';

sealed class UndoOutcome {
  const UndoOutcome();
}

/// The request is open again and its points are bound again.
final class WithdrawUndone extends UndoOutcome {
  const WithdrawUndone();
}

/// Nothing was sent, see [RedeemHeld].
final class UndoHeld extends UndoOutcome {
  const UndoHeld();
}

/// The answer was missing, and reading the rewards again showed the request
/// still taken back.
final class UndoLost extends UndoOutcome {
  const UndoLost();
}

final class NotUndone extends UndoOutcome {
  const NotUndone(this.failure);
  final RewardFailure failure;
}

/// The note while taking back the withdrawal of request [id] is on its way.
String undoMark(int id) => 'reopen:$id';

class RewardWriter {
  RewardWriter({
    required this.api,
    required this.db,
    required this.userId,
    required this.refresh,
    required this.refreshRights,
    required this.sessionEnded,
  });

  final ApiClient api;
  final AppDatabase db;

  /// The signed-in account, whose points a request takes.
  final int userId;

  /// Reads the rewards again right now and completes when that run is
  /// through, whether it got them or not.
  final Future<void> Function() refresh;

  /// Reads again what the account may do.
  final Future<void> Function() refreshRights;

  /// The server no longer accepts the sign-in.
  final Future<void> Function() sessionEnded;

  // ------------------------------------------------------------- redeeming

  /// Asks the server for the reward [itemId], for the signed-in person.
  ///
  /// [key] names this try. The same key with the same [note] may be sent as
  /// often as it takes: the server files one request and takes the points
  /// once.
  Future<RedeemOutcome> redeem({
    required int itemId,
    required String key,
    String? note,
  }) async {
    if (!await _mark(key)) return const RedeemHeld();
    final Object? answer;
    try {
      answer = await api.post(
        '/rewards/redemptions',
        body: {'catalog_id': itemId, 'note': ?note},
        idempotencyKey: key,
      );
    } on ApiException catch (error) {
      return NotRedeemed(await _failed(error, key));
    }
    final request = _requestOf(answer);
    if (request == null) {
      // The server said yes in words the app cannot read. What it filed
      // comes with the next read; until then the question stays open.
      unawaited(refresh());
      return const NotRedeemed(RewardFailure.unanswered);
    }

    final kept = await db.transaction(() async {
      final before = await _request(request.id);
      final first =
          await (db.select(db.rewardRequests)
                ..orderBy([(r) => OrderingTerm.asc(r.position)])
                ..limit(1))
              .getSingleOrNull();
      // Before all others, where the server lists the newest open one.
      final row = request.copyWith(
        position: before?.position ?? (first?.position ?? 0) - 1,
      );
      await db.into(db.rewardRequests).insertOnConflictUpdate(row);
      // A request the device already held came with a read, and with it
      // the balance that follows from it.
      if (before == null) await _addPoints(-request.cost);
      await _settle(key);
      return row;
    });
    unawaited(refresh());
    return Redeemed(kept);
  }

  // ----------------------------------------------------------- taking back

  /// Takes the person's own open request back. The server books its points
  /// back at once.
  Future<WithdrawOutcome> withdraw(int requestId) async {
    final mark = withdrawMark(requestId);
    if (!await _mark(mark)) return const WithdrawHeld();
    final Object? answer;
    try {
      answer = await api.patch(
        '/rewards/redemptions/$requestId',
        body: {'action': 'cancel'},
      );
    } on ApiException catch (error) {
      final failure = rewardFailureOf(error);
      if (failure != RewardFailure.unanswered) {
        return NotWithdrawn(await _failed(error, mark));
      }
      // The answer is missing, not the outcome: the server knows it. Once
      // the rewards are read again, the request says what became of it.
      await refresh();
      if (await db.readMeta(rewardsUnsettledKey) == mark) {
        return const NotWithdrawn(RewardFailure.unanswered);
      }
      final now = await _request(requestId);
      return switch (now?.status) {
        'cancelled' => const Withdrawn(),
        'pending' => const WithdrawLost(),
        null => const NotWithdrawn(RewardFailure.requestGone),
        _ => const NotWithdrawn(RewardFailure.alreadyDecided),
      };
    }

    final answered = _requestOf(answer);
    await db.transaction(() async {
      final before = await _request(requestId);
      // Still open on the device: the points come back with this answer.
      // Otherwise a read was faster and brought both already.
      if (before != null && before.status == 'pending') {
        final cost = answered?.cost ?? before.cost;
        await db
            .update(db.rewardRequests)
            .replace(
              answered?.copyWith(position: before.position) ??
                  before.copyWith(status: 'cancelled'),
            );
        await _addPoints(cost);
      }
      await _settle(mark);
    });
    unawaited(refresh());
    return const Withdrawn();
  }

  /// Takes the person's own withdrawal of [requestId] back, within ten
  /// minutes of it: the request is open again, its points bound again.
  Future<UndoOutcome> undoWithdraw(int requestId) async {
    final mark = undoMark(requestId);
    if (!await _mark(mark)) return const UndoHeld();
    final Object? answer;
    try {
      answer = await api.patch(
        '/rewards/redemptions/$requestId',
        body: {'action': 'reopen'},
      );
    } on ApiException catch (error) {
      if (error.reason == 'rewards_redemption_open') {
        // Open already: what was wanted.
        await _settle(mark);
        await refresh();
        return const WithdrawUndone();
      }
      final failure = rewardFailureOf(error);
      if (failure != RewardFailure.unanswered) {
        return NotUndone(await _failed(error, mark));
      }
      await refresh();
      if (await db.readMeta(rewardsUnsettledKey) == mark) {
        return const NotUndone(RewardFailure.unanswered);
      }
      final now = await _request(requestId);
      return switch (now?.status) {
        'pending' => const WithdrawUndone(),
        'cancelled' => const UndoLost(),
        null => const NotUndone(RewardFailure.requestGone),
        _ => const NotUndone(RewardFailure.alreadyDecided),
      };
    }

    final answered = _requestOf(answer);
    await db.transaction(() async {
      final before = await _request(requestId);
      // Still taken back on the device: the points go with this answer.
      // Otherwise a read was faster and brought both already.
      if (before != null && before.status == 'cancelled') {
        final cost = answered?.cost ?? before.cost;
        await db
            .update(db.rewardRequests)
            .replace(
              answered?.copyWith(position: before.position) ??
                  before.copyWith(status: 'pending'),
            );
        await _addPoints(-cost);
      }
      await _settle(mark);
    });
    unawaited(refresh());
    return const WithdrawUndone();
  }

  // --------------------------------------------------------------- helpers

  /// Notes that a request is on its way. `false` when another one is still
  /// unanswered; the same one may be tried again.
  Future<bool> _mark(String mark) {
    return db.transaction(() async {
      final standing = await db.readMeta(rewardsUnsettledKey);
      if (standing != null && standing != mark) return false;
      if (standing == null) await db.writeMeta(rewardsUnsettledKey, mark);
      return true;
    });
  }

  /// It is known what became of the request [mark] stands for. Also tells
  /// a read that is on its way that the device is ahead of its answers.
  Future<void> _settle(String mark) async {
    if (await db.readMeta(rewardsUnsettledKey) == mark) {
      await (db.delete(
        db.meta,
      )..where((m) => m.key.equals(rewardsUnsettledKey))).go();
    }
    final touched = int.tryParse(await db.readMeta(rewardsTouchedKey) ?? '');
    await db.writeMeta(rewardsTouchedKey, '${(touched ?? 0) + 1}');
  }

  /// What every failure sets in motion besides its message. Returns the
  /// case, for the caller to tell the person.
  Future<RewardFailure> _failed(ApiException error, String mark) async {
    final failure = rewardFailureOf(error);
    if (!outcomeIsOpen(failure)) {
      // Nothing was sent, or the server said no: nothing is open.
      await db.transaction(() async {
        if (await db.readMeta(rewardsUnsettledKey) == mark) {
          await (db.delete(
            db.meta,
          )..where((m) => m.key.equals(rewardsUnsettledKey))).go();
        }
      });
    }
    if (failure == RewardFailure.signedOut) await sessionEnded();
    if (rewardRightsAreStale(failure)) await refreshRights();
    if (rewardsAreStale(failure)) unawaited(refresh());
    return failure;
  }

  RewardRequestRow? _requestOf(Object? answer) => requestFromJson(
    answer is Map<String, dynamic> ? answer['data'] : null,
    position: 0,
  );

  Future<RewardRequestRow?> _request(int id) => (db.select(
    db.rewardRequests,
  )..where((r) => r.id.equals(id))).getSingleOrNull();

  /// The one sum the device does itself: what the server has just booked
  /// for this account. The read that follows puts right what it may have
  /// booked otherwise.
  Future<void> _addPoints(int points) async {
    final own = await (db.select(
      db.rewardStandings,
    )..where((s) => s.userId.equals(userId))).getSingleOrNull();
    if (own == null) return;
    await db
        .update(db.rewardStandings)
        .replace(own.copyWith(balance: own.balance + points));
  }
}
