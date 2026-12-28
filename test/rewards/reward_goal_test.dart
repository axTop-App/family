import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/rewards/reward_goal.dart';

/// The next goal of a balance, by the rule of the web app.
void main() {
  var nextId = 1;
  RewardItemRow item(String name, int cost, {int? remaining}) => RewardItemRow(
    id: nextId++,
    name: name,
    cost: cost,
    remaining: remaining,
    position: nextId,
  );

  group('the way to the next reward', () {
    test('a goal in sight: the cheapest reward the points are not enough '
        'for', () {
      final goal = nextRewardGoal(28, [
        item('Kinoabend', 50),
        item('Länger aufbleiben', 20),
        item('Ausflug', 200),
      ]);

      expect(goal, isA<GoalAhead>());
      final ahead = goal as GoalAhead;
      expect(ahead.target.name, 'Kinoabend');
      expect(ahead.missing, 22);
      // A good half of the bar.
      expect(ahead.percent, 56);
    });

    test('everything within reach', () {
      final goal = nextRewardGoal(60, [
        item('Kinoabend', 50),
        item('Länger aufbleiben', 20),
      ]);

      expect(goal, isA<GoalReached>());
    });

    test('a balance exactly at the price of the dearest reward has reached '
        'it', () {
      final goal = nextRewardGoal(50, [
        item('Kinoabend', 50),
        item('Länger aufbleiben', 20),
      ]);

      expect(goal, isA<GoalReached>());
    });

    test('a sold out reward is no goal, although it is the only one the '
        'points are not enough for', () {
      final goal = nextRewardGoal(28, [
        item('Länger aufbleiben', 20),
        item('Kinoabend', 50, remaining: 0),
      ]);

      expect(goal, isA<GoalReached>());
    });

    test('a sold out reward is passed over for the next one', () {
      final goal = nextRewardGoal(28, [
        item('Eis essen', 30, remaining: 0),
        item('Kinoabend', 50, remaining: 2),
      ]) as GoalAhead;

      expect(goal.target.name, 'Kinoabend');
      expect(goal.missing, 22);
    });

    test('no rewards: no goal and no bar', () {
      expect(nextRewardGoal(28, const []), isNull);
    });

    test('nothing but sold out rewards: no goal', () {
      final goal = nextRewardGoal(5, [
        item('Eis essen', 10, remaining: 0),
        item('Kinoabend', 50, remaining: 0),
      ]);

      expect(goal, isNull);
    });

    test('a balance below zero counts honestly from there and leaves the '
        'bar empty', () {
      final goal = nextRewardGoal(-5, [item('Ausflug', 60)]) as GoalAhead;

      expect(goal.missing, 65);
      expect(goal.percent, 0);
    });

    test('no points yet: the cheapest reward, an empty bar', () {
      final goal = nextRewardGoal(0, [
        item('Kinoabend', 50),
        item('Länger aufbleiben', 20),
      ]) as GoalAhead;

      expect(goal.target.name, 'Länger aufbleiben');
      expect(goal.missing, 20);
      expect(goal.percent, 0);
    });

    test('of two rewards at the same price the one listed first is the '
        'goal', () {
      final goal = nextRewardGoal(10, [
        item('Zuerst', 20),
        item('Danach', 20),
      ]) as GoalAhead;

      expect(goal.target.name, 'Zuerst');
    });

    test('the bar is rounded to whole percent, as in the web app', () {
      final almost = nextRewardGoal(199, [item('Ausflug', 200)]) as GoalAhead;
      final third = nextRewardGoal(1, [item('Klein', 3)]) as GoalAhead;

      expect(almost.percent, 100);
      expect(almost.missing, 1);
      expect(third.percent, 33);
    });
  });

  test('a reward can be had unless every unit is given away', () {
    expect(isRedeemable(item('Ohne Grenze', 10)), isTrue);
    expect(isRedeemable(item('Noch eine', 10, remaining: 1)), isTrue);
    expect(isRedeemable(item('Vergriffen', 10, remaining: 0)), isFalse);
  });
}
