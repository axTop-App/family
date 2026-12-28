import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/rewards/reward_rules.dart';

/// Where "redeem" is offered, and what stands in the way where it is not.
void main() {
  RewardItemRow item(int cost, {int? remaining}) => RewardItemRow(
    id: 1,
    name: 'Länger aufbleiben',
    cost: cost,
    remaining: remaining,
    position: 0,
  );

  Redeemability at(
    RewardItemRow item, {
    int? balance = 28,
    bool canWrite = true,
    bool unsettled = false,
    bool forOthers = false,
  }) => redeemabilityOf(
    item: item,
    balance: balance,
    canWrite: canWrite,
    unsettled: unsettled,
    forOthers: forOthers,
  );

  group('an admin redeems for others', () {
    test('offered without own points, nothing named as missing', () {
      final result = at(item(50), balance: null, forOthers: true);

      expect(result.allowed, isTrue);
      expect(result.missing, 0);
    });

    test('offered although the own points are not enough', () {
      final result = at(item(50), balance: 28, forOthers: true);

      expect(result.allowed, isTrue);
      expect(result.missing, 0);
    });

    test('offered while the own last request is unanswered', () {
      expect(at(item(20), unsettled: true, forOthers: true).allowed, isTrue);
    });

    test('not offered when sold out', () {
      final result = at(item(20, remaining: 0), forOthers: true);

      expect(result.block, RedeemBlock.soldOut);
    });

    test('not offered without the right to write', () {
      final result = at(
        item(20),
        balance: null,
        canWrite: false,
        forOthers: true,
      );

      expect(result.allowed, isFalse);
    });
  });

  group('what can be redeemed', () {
    test('the points are enough', () {
      final result = at(item(20));

      expect(result.allowed, isTrue);
      expect(result.block, isNull);
      expect(result.missing, 0);
    });

    test('exactly enough', () {
      expect(at(item(20), balance: 20).allowed, isTrue);
    });

    test('the points are not enough: the number that is missing', () {
      final result = at(item(50));

      expect(result.allowed, isFalse);
      expect(result.block, RedeemBlock.tooFewPoints);
      expect(result.missing, 22);
    });

    test('sold out although the points are enough', () {
      final result = at(item(20, remaining: 0));

      expect(result.allowed, isFalse);
      expect(result.block, RedeemBlock.soldOut);
      expect(result.missing, 0);
    });

    test('a unit is left', () {
      expect(at(item(20, remaining: 1)).allowed, isTrue);
    });
  });

  group('every reason', () {
    test('the account does not take part', () {
      final result = at(item(20), balance: null);

      expect(result.block, RedeemBlock.notParticipating);
      // Without points of its own nothing is missing either.
      expect(result.missing, 0);
    });

    test('the account may only read', () {
      final result = at(item(20), canWrite: false);

      expect(result.block, RedeemBlock.readOnly);
    });

    test('the account may only read and is short of points: both are '
        'said', () {
      final result = at(item(50), canWrite: false);

      expect(result.block, RedeemBlock.readOnly);
      expect(result.missing, 22);
    });

    test('the last request is still unanswered', () {
      final result = at(item(20), unsettled: true);

      expect(result.allowed, isFalse);
      expect(result.block, RedeemBlock.unsettled);
    });

    test('too few points weigh more than an unanswered request', () {
      final result = at(item(50), unsettled: true);

      expect(result.block, RedeemBlock.tooFewPoints);
      expect(result.missing, 22);
    });

    test('sold out weighs more than too few points', () {
      final result = at(item(50, remaining: 0));

      expect(result.block, RedeemBlock.soldOut);
      expect(result.missing, 22);
    });

    test('a balance below zero is short by the whole way', () {
      final result = at(item(60), balance: -5);

      expect(result.block, RedeemBlock.tooFewPoints);
      expect(result.missing, 65);
    });
  });
}
