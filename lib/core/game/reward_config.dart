/// Значения наград для игровых действий (файл №16 патча второго асистента).
///
/// Экраны и сценарии не должны задавать суммы самостоятельно: они
/// выбирают тип события и передают награду в RewardService.

library;

import 'reward_service.dart';

/// Тип действия, за которое игрок получает награду.
enum RewardActivity {
  lessonCompleted,
  questCompleted,
  wordLearned,
  dailyGoalCompleted,
}

/// Базовые награды MVP.
///
/// Это конфигурация игрового баланса, а не окончательные значения.
/// Перед релизом их нужно проверить на темпе прохождения контента.
abstract final class RewardConfig {
  static const Map<RewardActivity, Reward> _rewards =
      <RewardActivity, Reward>{
    RewardActivity.lessonCompleted: Reward(
      xp: 25,
      coins: 10,
    ),
    RewardActivity.questCompleted: Reward(
      xp: 40,
      coins: 15,
    ),
    RewardActivity.wordLearned: Reward(
      xp: 5,
      coins: 1,
    ),
    RewardActivity.dailyGoalCompleted: Reward(
      xp: 20,
      coins: 5,
    ),
  };

  static Reward forActivity(RewardActivity activity) {
    return _rewards[activity]!;
  }

  /// Возвращает награду урока с множителем за первый результат.
  ///
  /// Множитель применяется только к начислению опыта и монет.
  static Reward lessonReward({
    required bool firstCompletion,
  }) {
    final Reward base = forActivity(
      RewardActivity.lessonCompleted,
    );

    if (!firstCompletion) {
      return const Reward(xp: 0, coins: 0);
    }

    return base;
  }
}
