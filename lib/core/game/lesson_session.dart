// Игровая механика прохождения урока (файл №20 патча второго асистента).
//
// Класс управляет последовательностью вопросов, ответами, прогрессом и
// завершением сессии. Не зависит от Flutter, Riverpod или Hive, поэтому
// тестируется отдельно и используется на разных экранах. Значение
// isCorrect должен вычислять отдельный проверяющий модуль упражнения.

import 'lesson_result.dart';

/// Состояние прохождения урока.
enum LessonSessionStatus {
  ready,
  active,
  completed,
  cancelled,
}

/// Зафиксированный ответ игрока.
class LessonAnswer {
  const LessonAnswer({
    required this.questionId,
    required this.isCorrect,
    required this.answeredAt,
  });

  final String questionId;
  final bool isCorrect;
  final DateTime answeredAt;
}

/// Управляет одним прохождением урока.
class LessonSession {
  LessonSession({
    required String lessonId,
    required List<String> questionIds,
    DateTime Function()? clock,
  })  : lessonId = lessonId.trim(),
        questionIds = List<String>.unmodifiable(
          questionIds.map((id) => id.trim()),
        ),
        _clock = clock ?? DateTime.now {
    if (this.lessonId.isEmpty) {
      throw ArgumentError.value(lessonId, 'lessonId');
    }

    if (this.questionIds.isEmpty) {
      throw ArgumentError('Урок должен содержать вопросы.');
    }

    if (this.questionIds.any((id) => id.isEmpty)) {
      throw ArgumentError('Обнаружен пустой ID вопроса.');
    }

    if (this.questionIds.toSet().length != this.questionIds.length) {
      throw ArgumentError('ID вопросов должны быть уникальны.');
    }
  }

  final String lessonId;
  final List<String> questionIds;
  final DateTime Function() _clock;

  final List<LessonAnswer> _answers = <LessonAnswer>[];
  LessonSessionStatus _status = LessonSessionStatus.ready;
  DateTime? _startedAt;
  LessonResult? _result;

  LessonSessionStatus get status => _status;

  int get totalQuestions => questionIds.length;

  int get answeredQuestions => _answers.length;

  int get correctAnswers =>
      _answers.where((answer) => answer.isCorrect).length;

  int get incorrectAnswers => answeredQuestions - correctAnswers;

  double get progress => answeredQuestions / totalQuestions;

  bool get isCompleted => _status == LessonSessionStatus.completed;

  bool get isActive => _status == LessonSessionStatus.active;

  List<LessonAnswer> get answers =>
      List<LessonAnswer>.unmodifiable(_answers);

  LessonResult? get result => _result;

  String? get currentQuestionId {
    if (!isActive || answeredQuestions >= totalQuestions) {
      return null;
    }

    return questionIds[answeredQuestions];
  }

  /// Начинает прохождение урока.
  void start() {
    if (_status != LessonSessionStatus.ready) {
      throw StateError('Сессия уже была запущена.');
    }

    _startedAt = _clock().toUtc();
    _status = LessonSessionStatus.active;
  }

  /// Принимает ответ только на текущий вопрос.
  ///
  /// Повторная отправка предыдущего ответа игнорируется.
  bool submitAnswer({
    required String questionId,
    required bool isCorrect,
  }) {
    if (!isActive) return false;

    final id = questionId.trim();
    if (id != currentQuestionId) return false;

    final now = _clock().toUtc();
    _answers.add(
      LessonAnswer(
        questionId: id,
        isCorrect: isCorrect,
        answeredAt: now,
      ),
    );

    if (answeredQuestions == totalQuestions) {
      _finish(now);
    }

    return true;
  }

  /// Прерывает незавершённый урок.
  void cancel() {
    if (!isActive) return;

    _status = LessonSessionStatus.cancelled;
  }

  void _finish(DateTime finishedAt) {
    final Duration elapsed = finishedAt.difference(_startedAt!);

    _result = LessonResult(
      lessonId: lessonId,
      totalQuestions: totalQuestions,
      correctAnswers: correctAnswers,
      duration: elapsed.isNegative ? Duration.zero : elapsed,
      completedAt: finishedAt,
    );

    _status = LessonSessionStatus.completed;
  }
}
