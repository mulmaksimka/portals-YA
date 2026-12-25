/// Чистые вычисления баланса наград (INC-045, файл №11).
///
/// Не читает Hive и не выполняет запись: только валидация и
/// арифметика. Логика начисления живёт в единственном месте, а
/// хранилище лишь применяет результат.
library;

import 'reward_balance_policy.dart';

abstract final class RewardCalculation {
  /// Вычисляет новые балансы XP и монет для одной награды.
  static RewardBalanceUpdate calculate({
    required int currentXp,
    required int currentCoins,
    required int rewardXp,
    required int rewardCoins,
  }) {
    final int updatedXp = RewardBalancePolicy.checkedAdd(
      currentXp,
      rewardXp,
      name: 'xp',
    );
    final int updatedCoins = RewardBalancePolicy.checkedAdd(
      currentCoins,
      rewardCoins,
      name: 'coins',
    );
    return RewardBalanceUpdate(
      oldXp: currentXp,
      newXp: updatedXp,
      oldCoins: currentCoins,
      newCoins: updatedCoins,
    );
  }
}

/// Результат чистого вычисления награды: старое и новое значение
/// обоих ресурсов. Создаётся без хранилища, поэтому пригоден и для
/// предпросмотра награды в UI.
class RewardBalanceUpdate {
  const RewardBalanceUpdate({
    required this.oldXp,
    required this.newXp,
    required this.oldCoins,
    required this.newCoins,
  });

  final int oldXp;
  final int newXp;
  final int oldCoins;
  final int newCoins;

  int get gainedXp => newXp - oldXp;

  int get gainedCoins => newCoins - oldCoins;
}
