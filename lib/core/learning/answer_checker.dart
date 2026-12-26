// Проверка ответа (INC-050, пакет «№49–52»).
//
// Точное сравнение после нормализации; пустой ответ не засчитывается.
// Подключение к существующей проверке ответов LessonSession (isCorrect
// вычисляется на экранах отдельно) не выполнялось в этом пакете —
// формат уроков не меняется.

import 'answer_normalizer.dart';

// Потребители AnswerChecker неизбежно создают AnswerNormalizer —
// без экспорта импорт файла разбивался на два рядом (ловушка
// шага 79 с HiveProfileStore).
export 'answer_normalizer.dart';

class AnswerCheckResult {
  const AnswerCheckResult({
    required this.isCorrect,
    required this.normalizedAnswer,
  });

  final bool isCorrect;
  final String normalizedAnswer;
}

class AnswerChecker {
  const AnswerChecker(this.normalizer);

  final AnswerNormalizer normalizer;

  AnswerCheckResult check({
    required String answer,
    required List<String> acceptedAnswers,
  }) {
    final normalizedAnswer = normalizer.normalize(answer);

    final accepted = acceptedAnswers
        .map(normalizer.normalize)
        .where((value) => value.isNotEmpty)
        .toSet();

    return AnswerCheckResult(
      isCorrect: normalizedAnswer.isNotEmpty &&
          accepted.contains(normalizedAnswer),
      normalizedAnswer: normalizedAnswer,
    );
  }
}
