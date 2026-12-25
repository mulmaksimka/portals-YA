// Единый движок учебной сессии (INC-049, пакет «№49–52»).
//
// Описание учебной сессии и заданий. Модуль не пишет в Hive и не
// начисляет награды: запись в профиль и XP/монеты остаются
// обязанностью существующих сервисов завершения занятия.

enum LearningExerciseType {
  translation,
  multipleChoice,
  wordRecall,
  sentenceBuilding,
}

class LearningExercise {
  LearningExercise({
    required this.id,
    required this.type,
    required this.prompt,
    required List<String> expectedAnswers,
    List<String> choices = const <String>[],
    this.hint,
  })  : expectedAnswers = List<String>.unmodifiable(expectedAnswers),
        choices = List<String>.unmodifiable(choices) {
    if (id.trim().isEmpty) {
      throw ArgumentError.value(id, 'id');
    }

    if (prompt.trim().isEmpty) {
      throw ArgumentError.value(prompt, 'prompt');
    }

    if (this.expectedAnswers.isEmpty ||
        this.expectedAnswers.any((answer) => answer.trim().isEmpty)) {
      throw ArgumentError('Допустимые ответы не могут быть пустыми');
    }

    if (type == LearningExerciseType.multipleChoice) {
      if (this.choices.length < 2) {
        throw ArgumentError('Необходимо минимум два варианта ответа');
      }

      if (this.choices.any((choice) => choice.trim().isEmpty)) {
        throw ArgumentError('Обнаружен пустой вариант ответа');
      }
    }
  }

  final String id;

  final LearningExerciseType type;

  final String prompt;

  /// Допустимые ответы. Не использовать для показа подсказок.
  /// Список неизменяемый (FIX-049-03).
  final List<String> expectedAnswers;

  final List<String> choices;

  final String? hint;
}

class LearningSession {
  LearningSession({
    required this.id,
    required List<LearningExercise> exercises,
    DateTime? startedAt,
  })  : exercises = List<LearningExercise>.unmodifiable(exercises),
        startedAt = startedAt ?? DateTime.now() {
    if (id.trim().isEmpty) {
      throw ArgumentError.value(id, 'id', 'Не может быть пустым');
    }
    if (this.exercises.isEmpty) {
      throw ArgumentError.value(
        exercises,
        'exercises',
        'Сессия должна содержать хотя бы одно задание',
      );
    }
    if (this.exercises.map((e) => e.id).toSet().length !=
        this.exercises.length) {
      throw ArgumentError('ID заданий в сессии должны быть уникальными');
    }
  }

  final String id;
  final List<LearningExercise> exercises;
  final DateTime startedAt;
}
