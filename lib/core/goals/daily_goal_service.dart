// D-03 / DEC-019 (принято владельцем 26.12.2026): этот файл — УЧЕБНЫЙ контур
// целей (INC-055): только вычисление прогресса, без записи в Hive и наград.
// Игровое ядро ежедневной цели — lib/core/game/daily_goal_service.dart.
// Объединение контуров (В2) — отдельный билет после стабилизации B (D-02).
// Переименование LearningDailyGoalService — только при следующем касании этого
// контура. normalizedDay (локальная полночь) на UI и в награды не выводить;
// день продукта — CalendarPolicy.reviewDay (UTC epoch-day).

// Сервис ежедневной цели (INC-055, пакет «№53–56»).
//
// ТОЛЬКО вычисляет прогресс; не пишет в Hive и не начисляет награды.
//
// Адаптация имени: класс пакета DailyGoalService переименован в
// LearningDailyGoalService, потому что имя DailyGoalService занято
// существующей системой целей lib/core/game/daily_goal_service.dart
// (запись в профиль). Поведение пакета сохранено.
//
// Параметр now из API пакета убран (пакет допускает: «в текущей
// версии не используется, можно убрать до появления логики
// автоматического создания целей»).

import 'daily_goal.dart';
import 'daily_goal_progress.dart';
import '../statistics/learning_activity_record.dart';

class LearningDailyGoalService {
  const LearningDailyGoalService();

  DailyGoalProgress calculate({
    required DailyGoal goal,
    required Iterable<LearningActivityRecord> records,
  }) {
    final DateTime day = goal.normalizedDay;

    final Iterable<LearningActivityRecord> dayRecords =
        records.where((record) {
      final DateTime recordDay = record.activityDay;

      return recordDay == day;
    });

    int current = 0;

    for (final LearningActivityRecord record in dayRecords) {
      switch (goal.type) {
        case DailyGoalType.exercises:
          current += record.totalExercises;
        case DailyGoalType.correctAnswers:
          current += record.correctAnswers;
        case DailyGoalType.minutes:
          current +=
              record.completedAt.difference(record.startedAt).inMinutes;
      }
    }

    return DailyGoalProgress(
      goal: goal,
      current: current,
    );
  }
}
