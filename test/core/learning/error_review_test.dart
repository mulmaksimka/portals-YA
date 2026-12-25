// Дополнительные тесты повторения ошибок (INC-051).

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/learning/error_review.dart';

void main() {
  const builder = ErrorReviewBuilder();
  final t1 = DateTime.utc(2026, 12, 25, 10);
  final t2 = DateTime.utc(2026, 12, 25, 11);
  final t3 = DateTime.utc(2026, 12, 25, 12);

  test('группирует ошибки по заданиям и сортирует по последней попытке', () {
    final items = builder.build(records: <LearningExerciseRecord>[
      LearningExerciseRecord(
        exerciseId: 'ex-1',
        prompt: 'Переводите «кот»',
        answer: 'dog',
        expectedAnswers: const <String>['cat'],
        isCorrect: false,
        attemptedAt: t2,
      ),
      LearningExerciseRecord(
        exerciseId: 'ex-2',
        prompt: 'Переводите «собака»',
        answer: 'doge',
        expectedAnswers: const <String>['dog'],
        isCorrect: false,
        attemptedAt: t3,
      ),
      LearningExerciseRecord(
        exerciseId: 'ex-1',
        prompt: 'Переводите «кот»',
        answer: 'kat',
        expectedAnswers: const <String>['cat'],
        isCorrect: false,
        attemptedAt: t1,
      ),
    ]);

    expect(items.length, 2);
    // ex-2 — последняя неверная попытка позже, значит первым в списке.
    expect(items.first.exerciseId, 'ex-2');
    expect(items.first.wrongAttempts, 1);

    final ex1 = items.last;
    expect(ex1.exerciseId, 'ex-1');
    expect(ex1.wrongAttempts, 2);
    // Последняя неверная попытка — та, что позже по времени.
    expect(ex1.lastWrongAnswer, 'dog');
    expect(ex1.lastAttemptAt, t2);
  });

  test('задания без неверных попыток не попадают в повторение', () {
    final items = builder.build(records: <LearningExerciseRecord>[
      LearningExerciseRecord(
        exerciseId: 'ex-1',
        prompt: 'Переводите «кот»',
        answer: 'cat',
        expectedAnswers: const <String>['cat'],
        isCorrect: true,
        attemptedAt: t1,
      ),
    ]);

    expect(items, isEmpty);
  });

  test('исправленная ошибка исчезает из повторения (FIX-051-01)', () {
    final items = builder.build(records: <LearningExerciseRecord>[
      LearningExerciseRecord(
        exerciseId: 'ex-1',
        prompt: 'Переводите «кот»',
        answer: 'dog',
        expectedAnswers: const <String>['cat'],
        isCorrect: false,
        attemptedAt: t1,
      ),
      LearningExerciseRecord(
        exerciseId: 'ex-1',
        prompt: 'Переводите «кот»',
        answer: 'cat',
        expectedAnswers: const <String>['cat'],
        isCorrect: true,
        attemptedAt: t2,
      ),
      LearningExerciseRecord(
        exerciseId: 'ex-2',
        prompt: 'Переводите «собака»',
        answer: 'doge',
        expectedAnswers: const <String>['dog'],
        isCorrect: false,
        attemptedAt: t3,
      ),
    ]);

    // ex-1: последняя попытка успешна — задание не в списке ошибок.
    expect(items.length, 1);
    expect(items.first.exerciseId, 'ex-2');
    expect(items.first.lastAttemptAt, t3);
  });
}
