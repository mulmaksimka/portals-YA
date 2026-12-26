// Повторение ошибок (INC-051, пакет «№49–52»).
//
// Builder не хранит данные и не пишет в Hive. Записи передаются из
// существующего источника истории попыток; если такого источника нет,
// новый Hive-формат не вводится до согласования схемы.
//
// A3-06 этап 2б: exerciseId записей переезжает с англ. написания на
// wordId («<level>:<en>»). Исторические записи с legacy exerciseId
// физически не мигрируются: при группировке Builder нормализует
// exerciseId к английскому написанию (enFromWordId), поэтому записи
// «cat» и «1:cat» попадают в одну группу повторения ошибок.

import '../../data/content/word_id.dart';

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
      // A3-06 этап 2б: упражнение группируется по английскому написанию.
      // exerciseId может быть wordId («1:cat») или legacy en («cat») —
      // обе формы нормализуются к одному ключу.
      final String key = enFromWordId(record.exerciseId) ?? record.exerciseId;
      grouped
          .putIfAbsent(
            key,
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

      final String keyA = enFromWordId(a.exerciseId) ?? a.exerciseId;
      final String keyB = enFromWordId(b.exerciseId) ?? b.exerciseId;
      return keyA.compareTo(keyB);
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
