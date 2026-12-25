// Запись статистики (INC-054, пакет «№53–56»).
//
// Неизменяемая запись завершённой учебной сессии; источник данных —
// адаптер к текущему репозиторию истории, сервис Hive не читает.

class LearningActivityRecord {
  LearningActivityRecord({
    required this.id,
    required this.startedAt,
    required this.completedAt,
    required this.totalExercises,
    required this.correctAnswers,
  }) {
    if (id.trim().isEmpty) {
      throw ArgumentError.value(id, 'id');
    }

    if (totalExercises < 0) {
      throw ArgumentError.value(totalExercises, 'totalExercises');
    }

    if (correctAnswers < 0 || correctAnswers > totalExercises) {
      throw ArgumentError.value(correctAnswers, 'correctAnswers');
    }

    if (completedAt.isBefore(startedAt)) {
      throw ArgumentError('completedAt не может быть раньше startedAt');
    }
  }

  final String id;
  final DateTime startedAt;
  final DateTime completedAt;
  final int totalExercises;
  final int correctAnswers;

  int get wrongAnswers => totalExercises - correctAnswers;

  double get accuracy {
    if (totalExercises == 0) {
      return 0;
    }

    return correctAnswers / totalExercises;
  }

  DateTime get activityDay =>
      DateTime(completedAt.year, completedAt.month, completedAt.day);
}
