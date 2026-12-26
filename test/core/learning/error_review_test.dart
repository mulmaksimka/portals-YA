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


  test('микс legacy и wordId exerciseId попадает в одну группу (A3-06 2б)', () {
    final DateTime t1 = DateTime(2026, 1, 1, 10);
    final DateTime t2 = DateTime(2026, 1, 1, 11);
    final List<ErrorReviewItem> items = const ErrorReviewBuilder().build(
      records: <LearningExerciseRecord>[
        LearningExerciseRecord(
          exerciseId: 'cat',
          prompt: 'Переводите «кот»',
          answer: 'собака',
          expectedAnswers: const <String>['кот'],
          isCorrect: false,
          attemptedAt: t1,
        ),
        LearningExerciseRecord(
          exerciseId: '1:cat',
          prompt: 'Переводите «кот»',
          answer: 'пёс',
          expectedAnswers: const <String>['кот'],
          isCorrect: false,
          attemptedAt: t2,
        ),
      ],
    );

    // Обе записи схлопываются в одну ошибку:exerciseId нормализуется
    // к английскому написанию, физической миграции истории нет.
    expect(items, hasLength(1));
    expect(items.single.prompt, 'Переводите «кот»');
    expect(items.single.exerciseId, '1:cat');
    expect(items.single.wrongAttempts, 2);
  });

  test('записи с wordId разных уровней группируются по en (A3-06 2б)', () {
    final DateTime t1 = DateTime(2026, 1, 1, 10);
    final DateTime t2 = DateTime(2026, 1, 1, 11);
    final List<ErrorReviewItem> items = const ErrorReviewBuilder().build(
      records: <LearningExerciseRecord>[
        LearningExerciseRecord(
          exerciseId: '1:cat',
          prompt: 'Переводите «кот»',
          answer: 'собака',
          expectedAnswers: const <String>['кот'],
          isCorrect: false,
          attemptedAt: t1,
        ),
        LearningExerciseRecord(
          exerciseId: '2:cat',
          prompt: 'Переводите «кот»',
          answer: 'пёс',
          expectedAnswers: const <String>['кот'],
          isCorrect: false,
          attemptedAt: t2,
        ),
      ],
    );

    // Нормализация ведёт к en-части: уровни не создают дублей ошибок.
    expect(items, hasLength(1));
    expect(items.single.wrongAttempts, 2);
  });
}
