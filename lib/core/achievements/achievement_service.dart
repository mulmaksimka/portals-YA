// Сервис достижений (INC-056, пакет «№53–56»).
//
// Вычисляет факт выполнения условия по агрегированной статистике.
// Награду не выдаёт; факт показа и факт выдачи награды — разные
// состояния, хранение которых вводится только после сверки схемы.

import 'achievement_definition.dart';
import 'achievement_progress.dart';
import '../statistics/learning_statistics.dart';

class AchievementService {
  const AchievementService();

  List<AchievementProgress> evaluate({
    required Iterable<AchievementDefinition> definitions,
    required LearningStatistics statistics,
  }) {
    final List<AchievementProgress> result = <AchievementProgress>[];

    for (final AchievementDefinition definition in definitions) {
      final int current = _valueFor(definition.conditionType, statistics);

      result.add(
        AchievementProgress(
          definition: definition,
          currentValue: current,
        ),
      );
    }

    return List<AchievementProgress>.unmodifiable(result);
  }

  int _valueFor(
    AchievementConditionType type,
    LearningStatistics statistics,
  ) {
    switch (type) {
      case AchievementConditionType.completedSessions:
        return statistics.sessionsCompleted;
      case AchievementConditionType.correctAnswers:
        return statistics.correctAnswers;
      case AchievementConditionType.activeDays:
        return statistics.activeDays;
      case AchievementConditionType.currentStreak:
        return statistics.currentStreak;
      case AchievementConditionType.totalExercises:
        return statistics.totalExercises;
    }
  }
}
