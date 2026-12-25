// Тест адаптивной сложности (INC-053, пакет «№53–56»).
//
// Импорты модулей дописаны при адаптации: в пакете тест приведён
// без import-строк.

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/learning/adaptive/adaptive_learning_engine.dart';
import 'package:portals/core/learning/adaptive/difficulty_decision.dart';
import 'package:portals/core/learning/adaptive/difficulty_policy.dart';
import 'package:portals/core/learning/adaptive/learning_difficulty.dart';

void main() {
  test('не меняет уровень при недостатке данных', () {
    final engine = AdaptiveLearningEngine();

    final result = engine.evaluate(
      current: LearningDifficulty.elementary,
      recentAnswers: <bool>[
        true,
        true,
        true,
      ],
    );

    expect(result.recommended, LearningDifficulty.elementary);

    expect(result.reason, DifficultyDecisionReason.insufficientData);
  });

  test('повышает уровень при высокой точности', () {
    final engine = AdaptiveLearningEngine();

    final result = engine.evaluate(
      current: LearningDifficulty.elementary,
      recentAnswers: List<bool>.filled(
        10,
        true,
      ),
    );

    expect(result.recommended, LearningDifficulty.intermediate);

    expect(result.increased, isTrue);
  });

  test('снижает уровень после серии ошибок', () {
    final engine = AdaptiveLearningEngine();

    final result = engine.evaluate(
      current: LearningDifficulty.intermediate,
      recentAnswers: <bool>[
        true,
        true,
        true,
        true,
        false,
        false,
        false,
        false,
        false,
        false,
      ],
    );

    expect(result.recommended, LearningDifficulty.elementary);

    expect(result.decreased, isTrue);
  });

  test('не выходит выше максимального уровня', () {
    final engine = AdaptiveLearningEngine();

    final result = engine.evaluate(
      current: LearningDifficulty.expert,
      recentAnswers: List<bool>.filled(
        10,
        true,
      ),
    );

    expect(result.recommended, LearningDifficulty.expert);

    expect(result.reason, DifficultyDecisionReason.maximumReached);
  });

  // Дополнительный тест: окно выборки и валидация политики.
  test('окно учитывает только последние ответы, политика валидируется', () {
    final engine = AdaptiveLearningEngine();

    // 18 неверных + 10 верных последних: окно 20 → accuracy 0.5
    // — ниже decreaseThreshold (0.55), стабильная серия прервана.
    final answers = <bool>[...List<bool>.filled(18, false),
      ...List<bool>.filled(10, true)];
    final result = engine.evaluate(
      current: LearningDifficulty.elementary,
      recentAnswers: answers,
    );

    expect(result.sampleSize, 20);
    expect(
      result.recommended,
      LearningDifficulty.foundation,
      reason: '0.5 < 0.55 → снижение до минимума',
    );
    expect(result.reason, DifficultyDecisionReason.minimumReached);

    expect(
      () => DifficultyPolicy(minimumAttempts: 21, windowSize: 20),
      throwsArgumentError,
    );
    expect(
      () => DifficultyPolicy(increaseThreshold: 0.5, decreaseThreshold: 0.6),
      throwsArgumentError,
    );
  });
}
