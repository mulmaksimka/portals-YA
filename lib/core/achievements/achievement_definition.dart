// Каталог достижений (INC-056, пакет «№53–56»).
//
// Разделяются: факт выполнения условия, отображение достижения и
// выдача награды. Сервис достижений награды не выдаёт — любое
// начисление проходит через единый reward-event registry.

enum AchievementConditionType {
  completedSessions,
  correctAnswers,
  activeDays,
  currentStreak,
  totalExercises,
}

class AchievementDefinition {
  AchievementDefinition({
    required this.id,
    required this.title,
    required this.description,
    required this.conditionType,
    required this.threshold,
  }) {
    if (id.trim().isEmpty) {
      throw ArgumentError.value(id, 'id');
    }

    if (threshold <= 0) {
      throw ArgumentError.value(threshold, 'threshold');
    }
  }

  final String id;
  final String title;
  final String description;
  final AchievementConditionType conditionType;
  final int threshold;
}
