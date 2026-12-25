// Повторение ошибок (INC-051, пакет «№49–52»).
//
// Builder не хранит данные и не пишет в Hive. Записи передаются из
// существующего источника истории попыток; если такого источника нет,
// новый Hive-формат не вводится до согласования схемы.

class ErrorReviewItem {
  const ErrorReviewItem({
    required this.exerciseId,
    required this.prompt,
    required this.expectedAnswers,
    required this.lastWrongAnswer,
    required this.wrongAttempts,
    required this.lastAttemptAt,
  });

  final String exerciseId;
  final String prompt;
  final List<String> expectedAnswers;
  final String lastWrongAnswer;
  final int wrongAttempts;
  final DateTime lastAttemptAt;
}

class ErrorReviewBuilder {
  const ErrorReviewBuilder();

  List<ErrorReviewItem> build({
    required Iterable<LearningExerciseRecord> records,
  }) {
    final Map<String, List<LearningExerciseRecord>> grouped =
        <String, List<LearningExerciseRecord>>{};

    for (final LearningExerciseRecord record in records) {
      grouped
          .putIfAbsent(
            record.exerciseId,
            () => <LearningExerciseRecord>[],
          )
          .add(record);
    }

    final List<ErrorReviewItem> result = <ErrorReviewItem>[];

    for (final List<LearningExerciseRecord> history in grouped.values) {
      if (history.isEmpty) {
        continue;
      }

      LearningExerciseRecord latest = history.first;

      for (final LearningExerciseRecord record in history.skip(1)) {
        if (!record.attemptedAt.isBefore(latest.attemptedAt)) {
          latest = record;
        }
      }

      // Последняя попытка успешна: ошибка считается исправленной.
      if (latest.isCorrect) {
        continue;
      }

      final int wrongAttempts =
          history.where((record) => !record.isCorrect).length;

      result.add(
        ErrorReviewItem(
          exerciseId: latest.exerciseId,
          prompt: latest.prompt,
          expectedAnswers: List<String>.unmodifiable(
            latest.expectedAnswers,
          ),
          lastWrongAnswer: latest.answer,
          wrongAttempts: wrongAttempts,
          lastAttemptAt: latest.attemptedAt,
        ),
      );
    }

    result.sort((a, b) {
      final int byTime = b.lastAttemptAt.compareTo(a.lastAttemptAt);

      if (byTime != 0) {
        return byTime;
      }

      return a.exerciseId.compareTo(b.exerciseId);
    });

    return List<ErrorReviewItem>.unmodifiable(result);
  }

}

class LearningExerciseRecord {
  const LearningExerciseRecord({
    required this.exerciseId,
    required this.prompt,
    required this.answer,
    required this.expectedAnswers,
    required this.isCorrect,
    required this.attemptedAt,
  });

  final String exerciseId;
  final String prompt;
  final String answer;
  final List<String> expectedAnswers;
  final bool isCorrect;
  final DateTime attemptedAt;
}
