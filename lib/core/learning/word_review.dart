// Интервальное повторение слов (INC-052, пакет «№49–52»).
//
// Базовая политика расписания SM-2. Модуль сам ничего не записывает:
// сериализация и сверка с существующим хранилищем слов отложены
// до согласования формата dueAt/интервала.

enum RecallGrade {
  again,
  hard,
  good,
  easy,
}

class WordReviewState {
  WordReviewState({
    required this.wordId,
    this.repetitions = 0,
    this.intervalDays = 0,
    this.ease = 2.5,
    this.dueAt,
    this.lastReviewedAt,
  }) {
    if (wordId.trim().isEmpty) {
      throw ArgumentError.value(wordId, 'wordId');
    }
    if (repetitions < 0) {
      throw ArgumentError.value(repetitions, 'repetitions');
    }
    if (intervalDays < 0) {
      throw ArgumentError.value(intervalDays, 'intervalDays');
    }
    if (!ease.isFinite || ease < 1.3 || ease > 3.5) {
      throw ArgumentError.value(ease, 'ease');
    }
  }

  final String wordId;
  final int repetitions;
  final int intervalDays;
  final double ease;
  final DateTime? dueAt;
  final DateTime? lastReviewedAt;

  bool isDue(DateTime now) => dueAt == null || !dueAt!.isAfter(now);
}

class WordReviewScheduler {
  const WordReviewScheduler();

  WordReviewState review({
    required WordReviewState current,
    required RecallGrade grade,
    required DateTime reviewedAt,
  }) {
    final DateTime? previousReview = current.lastReviewedAt;

    if (previousReview != null && reviewedAt.isBefore(previousReview)) {
      throw StateError('Нельзя применить устаревший результат повторения');
    }

    final nextEase = _updatedEase(current.ease, grade);

    if (grade == RecallGrade.again) {
      return WordReviewState(
        wordId: current.wordId,
        repetitions: 0,
        intervalDays: 1,
        ease: nextEase,
        dueAt: reviewedAt.add(const Duration(days: 1)),
        lastReviewedAt: reviewedAt,
      );
    }

    final nextRepetitions = current.repetitions + 1;
    final int nextInterval;

    if (nextRepetitions == 1) {
      nextInterval = 1;
    } else if (nextRepetitions == 2) {
      nextInterval = 6;
    } else {
      final multiplier = switch (grade) {
        RecallGrade.hard => 1.2,
        RecallGrade.good => nextEase,
        RecallGrade.easy => nextEase + 0.3,
        RecallGrade.again => 1.0, // обработано выше
      };
      // Адаптация: int.clamp возвращает num, приведение к int требуется
      // для корректной компиляции (каркас из пакета — без toInt()).
      nextInterval =
          (current.intervalDays * multiplier).round().clamp(1, 3650).toInt();
    }

    return WordReviewState(
      wordId: current.wordId,
      repetitions: nextRepetitions,
      intervalDays: nextInterval,
      ease: nextEase,
      dueAt: reviewedAt.add(Duration(days: nextInterval)),
      lastReviewedAt: reviewedAt,
    );
  }

  double _updatedEase(double ease, RecallGrade grade) {
    final adjustment = switch (grade) {
      RecallGrade.again => -0.20,
      RecallGrade.hard => -0.15,
      RecallGrade.good => 0.0,
      RecallGrade.easy => 0.15,
    };

    // Адаптация: double.clamp возвращает num, приведение к double
    // требуется для корректной компиляции (каркас из пакета).
    return (ease + adjustment).clamp(1.3, 3.5).toDouble();
  }
}
