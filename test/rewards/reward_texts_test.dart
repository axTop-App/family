import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/rewards/reward_texts.dart';

/// What an entry of the history and a request come to, before a screen puts
/// it into words.
void main() {
  RewardEntryRow entry(
    String type,
    int delta, {
    String? reason,
    int? taskId,
    int? requestId,
    int? decayDays,
    int? basePoints,
  }) => RewardEntryRow(
    id: 1,
    userId: 4,
    userName: 'Kind',
    delta: delta,
    type: type,
    reason: reason,
    taskId: taskId,
    requestId: requestId,
    decayDays: decayDays,
    basePoints: basePoints,
    createdAt: '2026-11-26T20:06:34Z',
  );

  group('the reason of an entry', () {
    test('a finished task: its title', () {
      final text = entryTextOf(
        entry('earn', 7, reason: 'Müll rausbringen', taskId: 43),
      );

      expect(text.kind, EntryKind.taskDone);
      expect(text.subject, 'Müll rausbringen');
      expect(text.lateCut, isFalse);
    });

    test('a task that was opened again', () {
      final text = entryTextOf(
        entry('reversal', -7, reason: 'Müll rausbringen', taskId: 43),
      );

      expect(text.kind, EntryKind.taskReopened);
      expect(text.subject, 'Müll rausbringen');
    });

    test('a bonus without a text', () {
      final text = entryTextOf(entry('bonus', 10));

      expect(text.kind, EntryKind.bonus);
      expect(text.subject, isNull);
    });

    test('a bonus with a text', () {
      final text = entryTextOf(entry('bonus', 10, reason: 'Fürs Helfen'));

      expect(text.kind, EntryKind.bonus);
      expect(text.subject, 'Fürs Helfen');
    });

    test('points an admin took', () {
      final text = entryTextOf(entry('adjust', -5, reason: '  '));

      expect(text.kind, EntryKind.adjustment);
      // A text of nothing but space is none.
      expect(text.subject, isNull);
    });

    test('a reward that was requested: its name', () {
      final text = entryTextOf(
        entry('redeem', -20, reason: 'Länger aufbleiben', requestId: 8),
      );

      expect(text.kind, EntryKind.redeemed);
      expect(text.subject, 'Länger aufbleiben');
    });

    test('the points of a request that fell through come back', () {
      final text = entryTextOf(
        entry('reversal', 20, reason: 'Länger aufbleiben', requestId: 8),
      );

      expect(text.kind, EntryKind.pointsBack);
      expect(text.subject, 'Länger aufbleiben');
    });

    test('a private task of somebody else: finished, without a title', () {
      final text = entryTextOf(entry('earn', 4));

      expect(text.kind, EntryKind.taskDone);
      expect(text.subject, isNull);
    });

    test('a kind the app does not know keeps what the server says', () {
      final named = entryTextOf(entry('gift', 3, reason: 'Geschenk'));
      final bare = entryTextOf(entry('gift', 3));

      expect(named.kind, EntryKind.other);
      expect(named.subject, 'Geschenk');
      expect(bare.kind, EntryKind.other);
      expect(bare.subject, isNull);
    });

    test('a reversal that is neither of the two the app knows is not '
        'guessed at', () {
      final odd = entryTextOf(entry('reversal', 5, reason: 'Sonderfall'));

      expect(odd.kind, EntryKind.other);
      expect(odd.subject, 'Sonderfall');
    });
  });

  group('late decay in the history', () {
    test('two days late: the full value and the days', () {
      final text = entryTextOf(
        entry(
          'earn',
          3,
          reason: 'Zu spät erledigt',
          taskId: 47,
          decayDays: 2,
          basePoints: 5,
        ),
      );

      expect(text.kind, EntryKind.taskDone);
      expect(text.lateCut, isTrue);
      expect(text.fullPoints, 5);
      expect(text.daysLate, 2);
    });

    test('on time: nothing of the kind', () {
      final text = entryTextOf(
        entry('earn', 5, reason: 'Pünktlich', taskId: 48),
      );

      expect(text.lateCut, isFalse);
      expect(text.fullPoints, isNull);
      expect(text.daysLate, isNull);
    });

    test('only what really cost points is said', () {
      final half = entryTextOf(entry('earn', 5, taskId: 48, decayDays: 2));
      final none = entryTextOf(
        entry('earn', 5, taskId: 48, decayDays: 2, basePoints: 5),
      );
      final other = entryTextOf(entry('bonus', 3, decayDays: 2, basePoints: 5));

      expect(half.lateCut, isFalse);
      expect(none.lateCut, isFalse);
      expect(other.lateCut, isFalse);
    });
  });

  group('the state of a request', () {
    test('every state the server knows', () {
      expect(requestStateOf('pending', null), RequestState.open);
      expect(requestStateOf('fulfilled', null), RequestState.fulfilled);
      expect(requestStateOf('rejected', null), RequestState.rejected);
      expect(requestStateOf('cancelled', null), RequestState.cancelled);
    });

    test('rejected because no unit was left', () {
      expect(
        requestStateOf('rejected', 'out_of_stock'),
        RequestState.rejectedSoldOut,
      );
      // The reason only says something about a rejection.
      expect(
        requestStateOf('fulfilled', 'out_of_stock'),
        RequestState.fulfilled,
      );
    });

    test('a rejection for a reason the app does not know is a '
        'rejection', () {
      expect(
        requestStateOf('rejected', 'something_new'),
        RequestState.rejected,
      );
    });

    test('a state the app does not know', () {
      expect(requestStateOf('on_hold', null), RequestState.unknown);
      expect(requestStateOf('', null), RequestState.unknown);
    });

    test('the points are back after a rejection and after taking it '
        'back', () {
      expect(pointsReturned(RequestState.rejected), isTrue);
      expect(pointsReturned(RequestState.rejectedSoldOut), isTrue);
      expect(pointsReturned(RequestState.cancelled), isTrue);
      expect(pointsReturned(RequestState.open), isFalse);
      expect(pointsReturned(RequestState.fulfilled), isFalse);
      expect(pointsReturned(RequestState.unknown), isFalse);
    });
  });
}
