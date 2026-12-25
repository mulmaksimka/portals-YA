// Тест ежедневной цели (INC-055, пакет «№53–56»).
//
// Класс пакета DailyGoalService переименован в LearningDailyGoalService:
// имя DailyGoalService занято существующей системой целей
// lib/core/game/daily_goal_service.dart (адаптация шага 66).

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/goals/daily_goal.dart';
import 'package:portals/core/goals/daily_goal_service.dart';
import 'package:portals/core/statistics/learning_activity_record.dart';

void main() {
  test('суммирует упражнения только за нужный день', () {
    const service = LearningDailyGoalService();

    final goal = DailyGoal(
      id: 'goal-2026-01-10',
      type: DailyGoalType.exercises,
      target: 20,
      day: DateTime(2026, 1, 10),
    );

    final progress = service.calculate(
      goal: goal,
      records: <LearningActivityRecord>[
        LearningActivityRecord(
          id: 'session-1',
          startedAt: DateTime(2026, 1, 10, 10),
          completedAt: DateTime(2026, 1, 10, 10, 15),
          totalExercises: 8,
          correctAnswers: 7,
        ),
        LearningActivityRecord(
          id: 'session-2',
          startedAt: DateTime(2026, 1, 9, 10),
          completedAt: DateTime(2026, 1, 9, 10, 15),
          totalExercises: 100,
          correctAnswers: 100,
        ),
      ],
    );

    expect(progress.current, 8);
    expect(progress.remaining, 12);
    expect(progress.isCompleted, isFalse);
  });

  // Дополнительный тест: цель по правильным ответам и длительности.
  test('учитывает тип цели: правильные ответы и минуты', () {
    const service = LearningDailyGoalService();
    final goalAnswers = DailyGoal(
      id: 'goal-correct',
      type: DailyGoalType.correctAnswers,
      target: 5,
      day: DateTime(2026, 1, 10),
    );
    final goalMinutes = DailyGoal(
      id: 'goal-minutes',
      type: DailyGoalType.minutes,
      target: 10,
      day: DateTime(2026, 1, 10),
    );

    final record = LearningActivityRecord(
      id: 'session-1',
      startedAt: DateTime(2026, 1, 10, 10),
      completedAt: DateTime(2026, 1, 10, 10, 12),
      totalExercises: 8,
      correctAnswers: 6,
    );

    expect(
      service.calculate(goal: goalAnswers, records: [record]).isCompleted,
      isTrue,
    );
    expect(
      service.calculate(goal: goalMinutes, records: [record]).current,
      12,
    );
  });
}
