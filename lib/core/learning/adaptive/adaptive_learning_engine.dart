// Движок адаптивной сложности (INC-053, пакет «№53–56»).
//
// Работает локально и без интернета; не пишет в Hive и не меняет
// профиль. Ответы передаются от старых к новым; выборка должна
// содержать задания одного сопоставимого учебного навыка и уровня.

import 'difficulty_decision.dart';
import 'difficulty_policy.dart';
import 'learning_difficulty.dart';

class AdaptiveLearningEngine {
  AdaptiveLearningEngine({
    DifficultyPolicy? policy,
  }) : policy = policy ?? DifficultyPolicy();

  final DifficultyPolicy policy;

  /// Ответы передаются от старых к новым.
  ///
  /// Выборка должна содержать задания одного
  /// сопоставимого учебного навыка и уровня.
  DifficultyDecision evaluate({
    required LearningDifficulty current,
    required List<bool> recentAnswers,
  }) {
    final int start = recentAnswers.length > policy.windowSize
        ? recentAnswers.length - policy.windowSize
        : 0;

    final List<bool> sample = recentAnswers.sublist(start);

    final int count = sample.length;

    final int correct = sample.where((answer) => answer).length;

    final double accuracy = count == 0 ? 0.0 : correct / count;

    DifficultyDecision decision(
      LearningDifficulty recommended,
      DifficultyDecisionReason reason,
    ) {
      return DifficultyDecision(
        current: current,
        recommended: recommended,
        reason: reason,
        sampleSize: count,
        accuracy: accuracy,
      );
    }

    if (count < policy.minimumAttempts) {
      return decision(
        current,
        DifficultyDecisionReason.insufficientData,
      );
    }

    int consecutiveErrors = 0;

    for (final bool correctAnswer in sample.reversed) {
      if (correctAnswer) {
        break;
      }

      consecutiveErrors++;
    }

    if (consecutiveErrors >= policy.consecutiveErrorLimit) {
      // Причина описывает итог решения: если после снижения сложность
      // уже минимальная — минимум достигнут, иначе причина — серия
      // ошибок. Симметрично проверке максимума после повышения.
      final LearningDifficulty decreased = current.decrease();
      return decision(
        decreased,
        decreased.isMinimum
            ? DifficultyDecisionReason.minimumReached
            : DifficultyDecisionReason.consecutiveErrors,
      );
    }

    if (accuracy >= policy.increaseThreshold) {
      final LearningDifficulty increased = current.increase();
      return decision(
        increased,
        increased.isMaximum
            ? DifficultyDecisionReason.maximumReached
            : DifficultyDecisionReason.highAccuracy,
      );
    }

    if (accuracy < policy.decreaseThreshold) {
      final LearningDifficulty decreased = current.decrease();
      return decision(
        decreased,
        decreased.isMinimum
            ? DifficultyDecisionReason.minimumReached
            : DifficultyDecisionReason.lowAccuracy,
      );
    }

    return decision(
      current,
      DifficultyDecisionReason.stablePerformance,
    );
  }
}
