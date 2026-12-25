// Нормализация ответа (INC-050, пакет «№49–52»; FIX-050-01,
// пакет «№53–56»).
//
// Проверка намеренно точная после нормализации: не принимаются
// опечатки и «умное» сопоставление. Допустимые варианты ответа
// должны быть явно перечислены в данных задания. Для упражнений,
// где проверяется пунктуация, регистр или точное написание,
// использовать режим strict.

enum AnswerNormalizationMode {
  strict,
  standard,
}

class AnswerNormalizer {
  const AnswerNormalizer({
    this.mode = AnswerNormalizationMode.standard,
  });

  final AnswerNormalizationMode mode;

  String normalize(String input) {
    String value = input.trim();

    if (value.isEmpty) {
      return '';
    }

    if (mode == AnswerNormalizationMode.strict) {
      return value;
    }

    value = value.toLowerCase();

    value = value
        .replaceAll('\u2018', "'")
        .replaceAll('\u2019', "'")
        .replaceAll('\u02BC', "'");

    value = value.replaceAll(
      RegExp(r'\s+'),
      ' ',
    );

    // Удаляем только конечную пунктуацию предложения.
    // Не удаляем знаки +, -, %, # и внутренние апострофы.
    value = value.replaceFirst(
      RegExp(r'[.!?]+$'),
      '',
    );

    return value.trim();
  }
}
