// Тесты политики баланса наград (INC-043).

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/game/reward_balance_policy.dart';

void main() {
  group('RewardBalancePolicy.validateAmount', () {
    test('отрицательное значение отклоняется', () {
      expect(
        () => RewardBalancePolicy.validateAmount(-1, name: 'xp'),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('значение выше максимума отклоняется', () {
      expect(
        () => RewardBalancePolicy.validateAmount(
          RewardBalancePolicy.maxBalance + 1,
          name: 'coins',
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('граничные значения проходят (0 и максимум)', () {
      RewardBalancePolicy.validateAmount(0, name: 'xp');
      RewardBalancePolicy.validateAmount(RewardBalancePolicy.maxBalance, name: 'xp');
    });
  });

  group('RewardBalancePolicy.checkedAdd', () {
    test('складывает без переполнения', () {
      expect(
        RewardBalancePolicy.checkedAdd(10, 5, name: 'xp'),
        15,
      );
    });

    test('повреждённый текущий баланс (отрицательный) — ошибка данных', () {
      expect(
        () => RewardBalancePolicy.checkedAdd(-5, 1, name: 'xp'),
        throwsA(isA<RewardBalanceCorruptedException>()),
      );
    });

    test('повреждённый текущий баланс (выше максимума) — ошибка данных', () {
      expect(
        () => RewardBalancePolicy.checkedAdd(
          RewardBalancePolicy.maxBalance + 1,
          1,
          name: 'xp',
        ),
        throwsA(isA<RewardBalanceCorruptedException>()),
      );
    });

    test('переполнение отклоняется ArgumentError-ом до записи', () {
      expect(
        () => RewardBalancePolicy.checkedAdd(
          RewardBalancePolicy.maxBalance,
          1,
          name: 'xp',
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('Balance + reward <= max проходит', () {
      expect(
        RewardBalancePolicy.checkedAdd(
          RewardBalancePolicy.maxBalance - 1,
          1,
          name: 'coins',
        ),
        RewardBalancePolicy.maxBalance,
      );
    });
  });

  group('RewardBalancePolicy.decodeBalance', () {
    test('допустимый int читается', () {
      expect(RewardBalancePolicy.decodeBalance(7, name: 'xp'), 7);
    });

    test('не-int считается повреждением', () {
      expect(
        () => RewardBalancePolicy.decodeBalance('bad', name: 'xp'),
        throwsA(isA<RewardBalanceCorruptedException>()),
      );
      expect(
        () => RewardBalancePolicy.decodeBalance(3.5, name: 'xp'),
        throwsA(isA<RewardBalanceCorruptedException>()),
      );
    });

    test('отрицательное значение считается повреждением', () {
      expect(
        () => RewardBalancePolicy.decodeBalance(-5, name: 'xp'),
        throwsA(isA<RewardBalanceCorruptedException>()),
      );
    });

    test('значение выше максимума считается повреждением', () {
      expect(
        () => RewardBalancePolicy.decodeBalance(
          RewardBalancePolicy.maxBalance + 1,
          name: 'xp',
        ),
        throwsA(isA<RewardBalanceCorruptedException>()),
      );
    });
  });
}
