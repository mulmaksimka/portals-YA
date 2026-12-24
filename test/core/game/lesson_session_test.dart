// Тесты игровой сессии урока (файл №22 патча второго асистента).

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/game/lesson_result.dart';
import 'package:portals/core/game/lesson_session.dart';

void main() {
  late LessonSession session;
  late DateTime now;

  setUp(() {
    now = DateTime.utc(2026, 1, 1, 12);

    session = LessonSession(
      lessonId: 'lesson_001',
      questionIds: const ['q1', 'q2', 'q3'],
      clock: () => now,
    );
  });

  test('Новая сессия ожидает запуска', () {
    expect(session.status, LessonSessionStatus.ready);
    expect(session.progress, 0);
    expect(session.result, isNull);
  });

  test('После старта доступен первый вопрос', () {
    session.start();

    expect(session.isActive, isTrue);
    expect(session.currentQuestionId, 'q1');
  });

  test('Нельзя запустить сессию повторно', () {
    session.start();

    expect(session.start, throwsStateError);
  });

  test('Ответ на будущий вопрос отклоняется', () {
    session.start();

    final accepted = session.submitAnswer(
      questionId: 'q3',
      isCorrect: true,
    );

    expect(accepted, isFalse);
    expect(session.answeredQuestions, 0);
  });

  test('Двойное нажатие не учитывается дважды', () {
    session.start();

    session.submitAnswer(
      questionId: 'q1',
      isCorrect: true,
    );

    final duplicate = session.submitAnswer(
      questionId: 'q1',
      isCorrect: true,
    );

    expect(duplicate, isFalse);
    expect(session.correctAnswers, 1);
    expect(session.currentQuestionId, 'q2');
    expect(session.progress, closeTo(1 / 3, 0.001));
  });

  test('Идеальное прохождение даёт три звезды', () {
    session.start();

    for (final id in session.questionIds) {
      now = now.add(const Duration(seconds: 10));

      session.submitAnswer(
        questionId: id,
        isCorrect: true,
      );
    }

    expect(session.isCompleted, isTrue);
    expect(session.progress, 1);
    expect(session.result!.passed, isTrue);
    expect(session.result!.stars, LessonStars.gold);
    expect(session.result!.accuracyPercent, 100);
    expect(session.result!.duration, const Duration(seconds: 30));
  });

  test('Два ответа из трёх недостаточны для прохождения', () {
    session.start();

    session.submitAnswer(questionId: 'q1', isCorrect: true);
    session.submitAnswer(questionId: 'q2', isCorrect: true);
    session.submitAnswer(questionId: 'q3', isCorrect: false);

    expect(session.result!.passed, isFalse);
    expect(session.result!.stars, LessonStars.none);
    expect(session.result!.incorrectAnswers, 1);
  });

  test('Отменённая сессия не создаёт результат', () {
    session.start();
    session.cancel();

    expect(session.status, LessonSessionStatus.cancelled);
    expect(session.result, isNull);
    expect(
      session.submitAnswer(questionId: 'q1', isCorrect: true),
      isFalse,
    );
  });

  test('Повторяющиеся ID вопросов отклоняются', () {
    expect(
      () => LessonSession(
        lessonId: 'lesson_001',
        questionIds: const ['q1', 'q1'],
      ),
      throwsArgumentError,
    );
  });
}
