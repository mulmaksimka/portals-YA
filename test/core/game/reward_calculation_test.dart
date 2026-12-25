// Тесты чистых вычислений баланса наград (INC-045).

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/game/reward_calculation.dart';
import 'package:portals/core/game/reward_balance_policy.dart';

void main() {
  test('расчёт XP и монет возвращает старые, новые значения и прирост', () {
    final update = RewardCalculation.calculate(
      currentXp: 100,
      currentCoins: 40,
      rewardXp: 25,
      rewardCoins: 10,
    );

    expect(update.oldXp, 100);
    expect(update.newXp, 125);
    expect(update.oldCoins, 40);
    expect(update.newCoins, 50);
    expect(update.gainedXp, 25);
    expect(update.gainedCoins, 10);
  });

  test('отрицательное начисление отклоняется ArgumentError-ом до записи', () {
    expect(
      () => RewardCalculation.calculate(
        currentXp: 100,
        currentCoins: 40,
        rewardXp: -1,
        rewardCoins: 0,
      ),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('переполнение отклоняется ArgumentError-ом до записи', () {
    expect(
      () => RewardCalculation.calculate(
        currentXp: RewardBalancePolicy.maxBalance,
        currentCoins: 0,
        rewardXp: 1,
        rewardCoins: 0,
      ),
      throwsA(isA<ArgumentError>()),
    );
  });
}
