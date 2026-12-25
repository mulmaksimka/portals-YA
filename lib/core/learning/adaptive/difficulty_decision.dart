// Модель результатов адаптации (INC-053, пакет «№53–56»).

import 'learning_difficulty.dart';

enum DifficultyDecisionReason {
  insufficientData,
  stablePerformance,
  highAccuracy,
  lowAccuracy,
  consecutiveErrors,
  maximumReached,
  minimumReached,
}

class DifficultyDecision {
  const DifficultyDecision({
    required this.current,
    required this.recommended,
    required this.reason,
    required this.sampleSize,
    required this.accuracy,
  });

  final LearningDifficulty current;

  final LearningDifficulty recommended;

  final DifficultyDecisionReason reason;

  final int sampleSize;

  final double accuracy;

  bool get hasChanged => current != recommended;

  bool get increased => recommended.level > current.level;

  bool get decreased => recommended.level < current.level;

  int get accuracyPercent => (accuracy * 100).round();
}
