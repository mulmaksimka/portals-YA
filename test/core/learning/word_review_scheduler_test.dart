// Тесты интервального повторения (INC-052, пакет «№49–52»;
// дополнения FIX-052-01/03, пакет «№53–56»).
//
// Адаптация: package:portals; const перед WordReviewState снят по
// пакту FIX-052-01 (конструктор с телом валидации не может быть const).

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/learning/word_review.dart';

void main() {
  const scheduler = WordReviewScheduler();
  final now = DateTime.utc(2026, 1, 1);

  test('первый успешный повтор назначается через день', () {
    final next = scheduler.review(
      current: WordReviewState(wordId: 'word-1'),
      grade: RecallGrade.good,
      reviewedAt: now,
    );

    expect(next.repetitions, 1);
    expect(next.intervalDays, 1);
    expect(next.dueAt, now.add(const Duration(days: 1)));
  });

  test('оценка again сбрасывает серию повторений', () {
    final next = scheduler.review(
      current: WordReviewState(
        wordId: 'word-1',
        repetitions: 4,
        intervalDays: 30,
        ease: 2.5,
      ),
      grade: RecallGrade.again,
      reviewedAt: now,
    );

    expect(next.repetitions, 0);
    expect(next.intervalDays, 1);
    expect(next.dueAt, now.add(const Duration(days: 1)));
  });

  test('ease ограничивается снизу', () {
    final next = scheduler.review(
      current: WordReviewState(
        wordId: 'word-1',
        ease: 1.3,
      ),
      grade: RecallGrade.again,
      reviewedAt: now,
    );

    expect(next.ease, 1.3);
  });

  test('устаревший результат повторения отклоняется (FIX-052-03)', () {
    final state = WordReviewState(wordId: 'word-1', lastReviewedAt: now);

    expect(
      () => scheduler.review(
        current: state,
        grade: RecallGrade.good,
        reviewedAt: now.subtract(const Duration(days: 1)),
      ),
      throwsStateError,
    );
  });

  test('ease ограничивается сверху (FIX-052-01: валидация 1.3..3.5)', () {
    expect(
      () => WordReviewState(wordId: 'word-1', ease: 3.6),
      throwsArgumentError,
    );
  });
}
