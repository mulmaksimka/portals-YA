// Единая модель результата урока (файл №19 патча второго асистента):
// выбор перевода, составление предложения, аудирование, ввод слова,
// грамматика, повторение лексики.

/// Итоговое количество звёзд за урок.
enum LessonStars {
  none(0),
  bronze(1),
  silver(2),
  gold(3);

  const LessonStars(this.value);

  final int value;
}

/// Результат прохождения урока.
class LessonResult {
  LessonResult({
    required String lessonId,
    required this.totalQuestions,
    required this.correctAnswers,
    required this.duration,
    required DateTime completedAt,
  })  : lessonId = lessonId.trim(),
        completedAt = completedAt.toUtc() {
    if (this.lessonId.isEmpty) {
      throw ArgumentError.value(lessonId, 'lessonId');
    }

    if (totalQuestions <= 0) {
      throw ArgumentError.value(
        totalQuestions,
        'totalQuestions',
      );
    }

    if (correctAnswers < 0 || correctAnswers > totalQuestions) {
      throw ArgumentError.value(
        correctAnswers,
        'correctAnswers',
      );
    }

    if (duration.isNegative) {
      throw ArgumentError.value(duration, 'duration');
    }
  }

  final String lessonId;
  final int totalQuestions;
  final int correctAnswers;
  final Duration duration;
  final DateTime completedAt;

  /// Количество ошибочных ответов.
  int get incorrectAnswers => totalQuestions - correctAnswers;

  /// Точность от 0.0 до 1.0.
  double get accuracy => correctAnswers / totalQuestions;

  /// Процент для отображения в интерфейсе.
  int get accuracyPercent => (accuracy * 100).floor();

  /// Минимальная точность для прохождения урока — 70%.
  bool get passed => correctAnswers * 100 >= totalQuestions * 70;

  /// Урок без ошибок.
  bool get isPerfect => correctAnswers == totalQuestions;

  /// Количество заработанных звёзд.
  LessonStars get stars {
    if (correctAnswers * 100 >= totalQuestions * 95) {
      return LessonStars.gold;
    }

    if (correctAnswers * 100 >= totalQuestions * 85) {
      return LessonStars.silver;
    }

    if (passed) return LessonStars.bronze;

    return LessonStars.none;
  }

  Map<String, Object> toMap() {
    return <String, Object>{
      'lessonId': lessonId,
      'totalQuestions': totalQuestions,
      'correctAnswers': correctAnswers,
      'durationMs': duration.inMilliseconds,
      'completedAt': completedAt.toIso8601String(),
    };
  }

  static LessonResult? fromMap(Object? raw) {
    if (raw is! Map) return null;

    final id = raw['lessonId'];
    final total = raw['totalQuestions'];
    final correct = raw['correctAnswers'];
    final milliseconds = raw['durationMs'];
    final completed = raw['completedAt'];

    if (id is! String ||
        total is! int ||
        correct is! int ||
        milliseconds is! int ||
        completed is! String) {
      return null;
    }

    final DateTime? date = DateTime.tryParse(completed);
    if (date == null) return null;

    try {
      return LessonResult(
        lessonId: id,
        totalQuestions: total,
        correctAnswers: correct,
        duration: Duration(milliseconds: milliseconds),
        completedAt: date,
      );
    } on ArgumentError {
      return null;
    }
  }
}
