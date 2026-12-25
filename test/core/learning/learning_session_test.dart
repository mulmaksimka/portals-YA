// Дополнительные тесты движка сессии (INC-049).
//
// Пакет «№49–52» задаёт только минимальный набор тестов; здесь —
// валидация конструкторов и переходов состояния, документированная
// в коде модулей. Сериализация и интеграция с сервисом занятия
// остаются за следующими пакетами.

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/learning/answer_checker.dart';
import 'package:portals/core/learning/answer_normalizer.dart';
import 'package:portals/core/learning/learning_session.dart';
import 'package:portals/core/learning/learning_session_state.dart';
import 'package:portals/core/learning/learning_session_engine.dart';

void main() {
  final exercise1 = LearningExercise(
    id: 'ex-1',
    type: LearningExerciseType.translation,
    prompt: 'Как будет «привет» по-английски?',
    expectedAnswers: <String>['hello'],
  );
  final exercise2 = LearningExercise(
    id: 'ex-2',
    type: LearningExerciseType.multipleChoice,
    prompt: 'Выберите перевод слова «кот»',
    expectedAnswers: <String>['cat'],
    choices: <String>['cat', 'dog'],
  );
  final session = LearningSession(
    id: 'lesson-1',
    exercises: <LearningExercise>[exercise1, exercise2],
    startedAt: DateTime.utc(2026, 12, 25),
  );
  const engine = LearningSessionEngine(AnswerChecker(AnswerNormalizer()));

  test('сессия валидирует идентификатор и задания', () {
    expect(
      () => LearningSession(id: '  ', exercises: <LearningExercise>[exercise1]),
      throwsArgumentError,
    );
    expect(
      () => LearningSession(id: 's', exercises: const <LearningExercise>[]),
      throwsArgumentError,
    );
    expect(
      () => LearningSession(
        id: 's',
        exercises: <LearningExercise>[exercise1, exercise1],
      ),
      throwsArgumentError,
    );
  });

  test('движок засчитывает ответы и завершает сессию', () {
    var state = engine.start(session);

    expect(state.currentIndex, 0);
    expect(state.isComplete, isFalse);

    state = engine.submit(
      state: state,
      expectedSessionId: 'lesson-1',
      expectedExerciseId: 'ex-1',
      answer: ' HELLO! ',
      submittedAt: DateTime.utc(2026, 12, 25, 10),
    );
    expect(state.correctCount, 1);
    expect(state.currentIndex, 1);
    expect(state.isComplete, isFalse);

    state = engine.submit(
      state: state,
      expectedSessionId: 'lesson-1',
      expectedExerciseId: 'ex-2',
      answer: 'cat',
      submittedAt: DateTime.utc(2026, 12, 25, 11),
    );
    expect(state.isComplete, isTrue);
    expect(state.currentExercise, isNull);
    expect(state.correctCount, 2);
  });

  test('ответы вне текущего задания и в завершённой сессии запрещены', () {
    var state = engine.start(session);

    expect(
      () => state.record(
        ExerciseAttempt(
          exerciseId: 'ex-2',
          rawAnswer: 'cat',
          isCorrect: true,
          submittedAt: DateTime.utc(2026, 12, 25, 10),
        ),
      ),
      throwsStateError,
    );

    state = engine.submit(
      state: state,
      expectedSessionId: 'lesson-1',
      expectedExerciseId: 'ex-1',
      answer: 'hello',
      submittedAt: DateTime.utc(2026, 12, 25, 10),
    );
    state = engine.submit(
      state: state,
      expectedSessionId: 'lesson-1',
      expectedExerciseId: 'ex-2',
      answer: 'cat',
      submittedAt: DateTime.utc(2026, 12, 25, 11),
    );

    expect(
      () => engine.submit(
        state: state,
        expectedSessionId: 'lesson-1',
        expectedExerciseId: 'ex-2',
        answer: 'cat',
      ),
      throwsStateError,
    );
  });

  test('повторная отправка не меняет состояние сессии (FIX-049-02)', () {
    var state = engine.start(session);
    state = engine.submit(
      state: state,
      expectedSessionId: 'lesson-1',
      expectedExerciseId: 'ex-1',
      answer: 'hello',
      submittedAt: DateTime.utc(2026, 12, 25, 10),
    );

    // Устаревшее событие UI: ответ прежнего задания отклоняется.
    expect(
      () => engine.submit(
        state: state,
        expectedSessionId: 'lesson-1',
        expectedExerciseId: 'ex-1',
        answer: 'hello',
        submittedAt: DateTime.utc(2026, 12, 25, 10),
      ),
      throwsStateError,
    );

    // Ответ другой сессии отклоняется.
    expect(
      () => engine.submit(
        state: state,
        expectedSessionId: 'other-lesson',
        expectedExerciseId: 'ex-2',
        answer: 'cat',
      ),
      throwsStateError,
    );

    expect(state.currentIndex, 1);
    expect(state.attempts.length, 1);
  });
}
