// Регрессионные тесты моделей целей (PRE-CI-001, FIX-A04).
//
// Новые находки FIX-A04-N1/N2: DailyGoal и DailyGoalProgress имели
// генеративные const-конструкторы с исполняемым телом (аналог
// REVIEW-001/002). const снят, runtime-валидация фиксируется тестами.

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/goals/daily_goal.dart';
import 'package:portals/core/goals/daily_goal_progress.dart';

void main() {
  group('DailyGoal: валидация конструктора', () {
    test('принимает корректные данные', () {
      final DailyGoal goal = DailyGoal(
        id: 'daily_exercises',
        type: DailyGoalType.exercises,
        target: 3,
        day: DateTime(2026, 12, 25),
      );

      expect(goal.id, 'daily_exercises');
      expect(goal.target, 3);
    });

    test('пустой ID отклоняется', () {
      expect(
        () => DailyGoal(
          id: '',
          type: DailyGoalType.exercises,
          target: 3,
          day: DateTime(2026, 12, 25),
        ),
        throwsArgumentError,
      );
    });

    test('нулевой и отрицательный порог отклоняются', () {
      for (final int target in <int>[0, -1]) {
        expect(
          () => DailyGoal(
            id: 'daily_exercises',
            type: DailyGoalType.exercises,
            target: target,
            day: DateTime(2026, 12, 25),
          ),
          throwsArgumentError,
        );
      }
    });

    test('ID из пробелов отклоняется', () {
      expect(
        () => DailyGoal(
          id: '   ',
          type: DailyGoalType.exercises,
          target: 3,
          day: DateTime(2026, 12, 25),
        ),
        throwsArgumentError,
      );
    });
  });

  group('DailyGoalProgress: валидация конструктора', () {
    test('принимает корректные данные: прогресс', () {
      final DailyGoalProgress progress = DailyGoalProgress(
        goal: DailyGoal(
          id: 'daily_exercises',
          type: DailyGoalType.exercises,
          target: 3,
          day: DateTime(2026, 12, 25),
        ),
        current: 2,
      );

      expect(progress.isCompleted, isFalse);
      expect(progress.remaining, 1);
      expect(progress.ratio, closeTo(2 / 3, 0.0001));
    });

    test('current = 0 принимается; current больше target фиксируется как завершённая', () {
      final DailyGoal goal = DailyGoal(
        id: 'daily_exercises',
        type: DailyGoalType.exercises,
        target: 3,
        day: DateTime(2026, 12, 25),
      );

      final DailyGoalProgress zero = DailyGoalProgress(goal: goal, current: 0);
      expect(zero.isCompleted, isFalse);
      expect(zero.remaining, 3);
      expect(zero.ratio, closeTo(0.0, 0.0001));

      final DailyGoalProgress over = DailyGoalProgress(goal: goal, current: 7);
      expect(over.isCompleted, isTrue);
      expect(over.remaining, 0);
      expect(over.ratio, 1.0);
    });

    test('отрицательный current отклоняется', () {
      expect(
        () => DailyGoalProgress(
          goal: DailyGoal(
            id: 'daily_exercises',
            type: DailyGoalType.exercises,
            target: 3,
            day: DateTime(2026, 12, 25),
          ),
          current: -1,
        ),
        throwsArgumentError,
      );
    });
  });
}
