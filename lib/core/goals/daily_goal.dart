// D-03 / DEC-019 (принято владельцем 26.12.2026): модель цели учебного контура
// (INC-055). Вычисление прогресса — LearningDailyGoalService
// (lib/core/goals/daily_goal_service.dart); запись в профиль и награды —
// только в игровом ядре lib/core/game/daily_goal_service.dart. Объединение
// контуров (В2) — отдельное решение после стабилизации B (D-02).

// Модель цели (INC-055, пакет «№53–56»).
//
// На этапе INC-055 реализуется только цель по количеству заданий;
// типы correctAnswers/minutes добавлены в модель заранее, чтобы
// позднее расширять поведение без изменения базовой модели.

enum DailyGoalType {
  exercises,
  correctAnswers,
  minutes,
}

class DailyGoal {
  DailyGoal({
    required this.id,
    required this.type,
    required this.target,
    required this.day,
  }) {
    if (id.trim().isEmpty) {
      throw ArgumentError.value(id, 'id');
    }

    if (target <= 0) {
      throw ArgumentError.value(target, 'target');
    }
  }

  final String id;
  final DailyGoalType type;
  final int target;
  final DateTime day;

  DateTime get normalizedDay =>
      DateTime(day.year, day.month, day.day);
}
