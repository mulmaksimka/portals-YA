// Тест достижений (INC-056, пакет «№53–56»).
//
// Импорты модулей дописаны при адаптации.

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/achievements/achievement_definition.dart';
import 'package:portals/core/achievements/achievement_service.dart';
import 'package:portals/core/achievements/default_achievements.dart';
import 'package:portals/core/statistics/learning_statistics.dart';
import 'package:portals/core/statistics/statistics_period.dart';

void main() {
  test('определяет выполненное достижение', () {
    const service = AchievementService();

    final result = service.evaluate(
      definitions: <AchievementDefinition>[
        AchievementDefinition(
          id: 'first-session',
          title: 'Первый шаг',
          description: 'Завершите сессию',
          conditionType: AchievementConditionType.completedSessions,
          threshold: 1,
        ),
      ],
      statistics: const LearningStatistics(
        period: StatisticsPeriod.allTime,
        sessionsCompleted: 1,
        totalExercises: 10,
        correctAnswers: 8,
        wrongAnswers: 2,
        activeDays: 1,
        currentStreak: 1,
        longestStreak: 1,
      ),
    );

    expect(result, hasLength(1));
    expect(result.first.isCompleted, isTrue);
    expect(result.first.remaining, 0);
  });

  // Дополнительный тест: каталог по умолчанию и частичный прогресс.
  test('каталог по умолчанию: невыполненные показывают оставшийся путь', () {
    const service = AchievementService();

    final result = service.evaluate(
      definitions: defaultAchievements,
      statistics: const LearningStatistics(
        period: StatisticsPeriod.allTime,
        sessionsCompleted: 3,
        totalExercises: 42,
        correctAnswers: 30,
        wrongAnswers: 12,
        activeDays: 4,
        currentStreak: 2,
        longestStreak: 3,
      ),
    );

    expect(result, hasLength(5));
    final firstSession =
        result.firstWhere((item) => item.definition.id == 'first_session');
    expect(firstSession.isCompleted, isTrue);
    final hundred = result.firstWhere((item) => item.definition.id == 'hundred_correct');
    expect(hundred.isCompleted, isFalse);
    expect(hundred.remaining, 70);
    expect(hundred.ratio, closeTo(0.30, 0.001));
  });
}
