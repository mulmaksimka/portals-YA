// Состояние прохождения учебной сессии (INC-049, пакет «№49–52»).
//
// Неизменяемое состояние: методы возвращают новое состояние, а не
// мутируют текущее. Состояние хранит только попытки и позицию в
// сессии — запись в профиль выполняется сервисами завершения.

import 'learning_session.dart';

enum SessionStatus {
  active,
  completed,
}

class ExerciseAttempt {
  const ExerciseAttempt({
    required this.exerciseId,
    required this.rawAnswer,
    required this.isCorrect,
    required this.submittedAt,
    this.normalizedAnswer,
  });

  final String exerciseId;
  final String rawAnswer;
  final String? normalizedAnswer;
  final bool isCorrect;
  final DateTime submittedAt;
}

class LearningSessionState {
  LearningSessionState({
    required this.session,
    this.currentIndex = 0,
    List<ExerciseAttempt> attempts = const <ExerciseAttempt>[],
    this.status = SessionStatus.active,
  }) : attempts = List<ExerciseAttempt>.unmodifiable(attempts) {
    if (currentIndex < 0 || currentIndex > session.exercises.length) {
      throw RangeError.range(
        currentIndex,
        0,
        session.exercises.length,
        'currentIndex',
      );
    }
  }

  final LearningSession session;
  final int currentIndex;
  final List<ExerciseAttempt> attempts;
  final SessionStatus status;

  bool get isComplete => status == SessionStatus.completed;

  LearningExercise? get currentExercise {
    if (isComplete || currentIndex >= session.exercises.length) {
      return null;
    }
    return session.exercises[currentIndex];
  }

  int get correctCount => attempts.where((a) => a.isCorrect).length;

  LearningSessionState record(ExerciseAttempt attempt) {
    if (isComplete) {
      throw StateError('Нельзя отвечать в завершённой сессии');
    }

    final exercise = currentExercise;
    if (exercise == null || exercise.id != attempt.exerciseId) {
      throw StateError('Ответ относится не к текущему заданию');
    }

    final nextIndex = currentIndex + 1;
    return LearningSessionState(
      session: session,
      currentIndex: nextIndex,
      attempts: <ExerciseAttempt>[...attempts, attempt],
      status: nextIndex >= session.exercises.length
          ? SessionStatus.completed
          : SessionStatus.active,
    );
  }
}
