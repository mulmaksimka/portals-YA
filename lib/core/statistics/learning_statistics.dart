// Агрегированная статистика (INC-054, пакет «№53–56»).

import 'statistics_period.dart';

class LearningStatistics {
  const LearningStatistics({
    required this.period,
    required this.sessionsCompleted,
    required this.totalExercises,
    required this.correctAnswers,
    required this.wrongAnswers,
    required this.activeDays,
    required this.currentStreak,
    required this.longestStreak,
  });

  final StatisticsPeriod period;
  final int sessionsCompleted;
  final int totalExercises;
  final int correctAnswers;
  final int wrongAnswers;
  final int activeDays;
  final int currentStreak;
  final int longestStreak;

  double get accuracy {
    if (totalExercises == 0) {
      return 0;
    }

    return correctAnswers / totalExercises;
  }

  double get averageExercisesPerSession {
    if (sessionsCompleted == 0) {
      return 0;
    }

    return totalExercises / sessionsCompleted;
  }

  int get accuracyPercent => (accuracy * 100).round();
}
