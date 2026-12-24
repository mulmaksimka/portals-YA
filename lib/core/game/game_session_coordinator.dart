// Координатор завершения учебной сессии (файл №27 патча второго
// асистента).
//
// Адаптация под проект: опыт — xp (xpReward вместо experienceReward).
//
// Координатор проверяет результат сессии, определяет успешность
// прохождения и передаёт сохранение прогресса в
// GameProgressRepository. Баланс, список завершённых уроков и
// ежедневная цель обновляются одним вызовом репозитория.
//
// Порог прохождения и размеры наград задаются явно при создании
// координатора (продуктовых значений по умолчанию нет). Незавершённая
// или неуспешная сессия оставляет прогресс без изменений. Повторное
// прохождение использует поведение репозитория: награда только за
// первое завершение урока. Отдельная награда за ежедневную цель пока
// не начисляется — её нужно включать в ту же операцию сохранения
// после исправления репозитория.

import 'game_progress_repository.dart';
import 'game_progress_snapshot.dart';

/// Итог одной учебной сессии.
///
/// Значения должны поступать из движка упражнений.
/// Координатор проверяет их согласованность перед сохранением.
class LessonSessionResult {
  LessonSessionResult({
    required String lessonId,
    required this.totalQuestions,
    required this.answeredQuestions,
    required this.correctAnswers,
  }) : lessonId = lessonId.trim() {
    if (this.lessonId.isEmpty) {
      throw ArgumentError.value(
        lessonId,
        'lessonId',
        'Идентификатор урока не может быть пустым.',
      );
    }

    if (totalQuestions <= 0) {
      throw ArgumentError.value(
        totalQuestions,
        'totalQuestions',
        'Число заданий должно быть положительным.',
      );
    }

    if (answeredQuestions < 0 ||
        answeredQuestions > totalQuestions) {
      throw ArgumentError.value(
        answeredQuestions,
        'answeredQuestions',
        'Число ответов должно находиться в пределах урока.',
      );
    }

    if (correctAnswers < 0 ||
        correctAnswers > answeredQuestions) {
      throw ArgumentError.value(
        correctAnswers,
        'correctAnswers',
        'Число правильных ответов превышает число ответов.',
      );
    }
  }

  final String lessonId;
  final int totalQuestions;
  final int answeredQuestions;
  final int correctAnswers;

  bool get isFinished => answeredQuestions == totalQuestions;

  double get accuracy => correctAnswers / totalQuestions;

  bool passes(int minimumCorrectPercent) {
    if (minimumCorrectPercent < 0 ||
        minimumCorrectPercent > 100) {
      throw ArgumentError.value(
        minimumCorrectPercent,
        'minimumCorrectPercent',
        'Порог должен находиться в диапазоне от 0 до 100.',
      );
    }

    return isFinished &&
        correctAnswers * 100 >=
            totalQuestions * minimumCorrectPercent;
  }
}

/// Настройки награды за первое успешное прохождение.
///
/// Настройки задаются приложением и не берутся из результата сессии.
class LessonCompletionPolicy {
  LessonCompletionPolicy({
    required this.minimumCorrectPercent,
    required this.xpReward,
    required this.coinsReward,
  }) {
    if (minimumCorrectPercent < 0 ||
        minimumCorrectPercent > 100) {
      throw ArgumentError.value(
        minimumCorrectPercent,
        'minimumCorrectPercent',
      );
    }

    if (xpReward < 0) {
      throw ArgumentError.value(
        xpReward,
        'xpReward',
      );
    }

    if (coinsReward < 0) {
      throw ArgumentError.value(
        coinsReward,
        'coinsReward',
      );
    }
  }

  final int minimumCorrectPercent;
  final int xpReward;
  final int coinsReward;
}

enum LessonCompletionStatus {
  unfinished,
  failed,
  passed,
}

/// Результат обработки сессии.
///
/// Статус passed означает успешный результат ответов.
/// При повторном прохождении дополнительная награда может отсутствовать.
class LessonCompletionOutcome {
  const LessonCompletionOutcome({
    required this.status,
    required this.session,
    required this.progress,
  });

  final LessonCompletionStatus status;
  final LessonSessionResult session;

  /// Состояние, возвращённое репозиторием.
  final GameProgressSnapshot progress;
}

class GameSessionCoordinator {
  GameSessionCoordinator({
    required GameProgressRepository repository,
    required LessonCompletionPolicy policy,
  })  : _repository = repository,
        _policy = policy;

  final GameProgressRepository _repository;
  final LessonCompletionPolicy _policy;

  Future<LessonCompletionOutcome> finishLesson(
    LessonSessionResult session, {
    DateTime? at,
  }) async {
    if (!session.isFinished) {
      return LessonCompletionOutcome(
        status: LessonCompletionStatus.unfinished,
        session: session,
        progress: await _repository.load(),
      );
    }

    if (!session.passes(_policy.minimumCorrectPercent)) {
      return LessonCompletionOutcome(
        status: LessonCompletionStatus.failed,
        session: session,
        progress: await _repository.load(),
      );
    }

    final GameProgressSnapshot progress =
        await _repository.completeLesson(
      lessonId: session.lessonId,
      xpReward: _policy.xpReward,
      coinsReward: _policy.coinsReward,
      at: at,
    );

    return LessonCompletionOutcome(
      status: LessonCompletionStatus.passed,
      session: session,
      progress: progress,
    );
  }
}
