// Движок учебной сессии (INC-049, пакет «№49–52»).
//
// Превращает ответы пользователя в попытки, проверяя их через
// AnswerChecker. Состояние провайдерами не дублируется: сессия
// подключается к существующему сервису занятия без второго
// источника прогресса.

import 'answer_checker.dart';
import 'learning_session.dart';
import 'learning_session_state.dart';

class LearningSessionEngine {
  const LearningSessionEngine(this.answerChecker);

  final AnswerChecker answerChecker;

  LearningSessionState start(LearningSession session) {
    return LearningSessionState(session: session);
  }

  LearningSessionState submit({
    required LearningSessionState state,
    required String expectedSessionId,
    required String expectedExerciseId,
    required String answer,
    DateTime? submittedAt,
  }) {
    if (state.session.id != expectedSessionId) {
      throw StateError('Ответ относится к другой учебной сессии');
    }

    if (state.isComplete) {
      throw StateError('Учебная сессия уже завершена');
    }

    final LearningExercise? exercise = state.currentExercise;

    if (exercise == null) {
      throw StateError('В сессии нет активного задания');
    }

    if (exercise.id != expectedExerciseId) {
      throw StateError('Ответ относится к предыдущему заданию');
    }

    if (answer.trim().isEmpty) {
      throw ArgumentError.value(answer, 'answer', 'Пустой ответ недопустим');
    }

    final AnswerCheckResult result = answerChecker.check(
      answer: answer,
      acceptedAnswers: exercise.expectedAnswers,
    );

    return state.record(
      ExerciseAttempt(
        exerciseId: exercise.id,
        rawAnswer: answer,
        normalizedAnswer: result.normalizedAnswer,
        isCorrect: result.isCorrect,
        submittedAt: submittedAt ?? DateTime.now(),
      ),
    );
  }
}
