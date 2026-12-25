// Тесты проверки и нормализации ответа (INC-050, пакет «№49–52»;
// дополнение FIX-050-01, пакет «№53–56»).
//
// Адаптация: package:portals (в пакете package:portals_eng).

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/learning/answer_checker.dart';
import 'package:portals/core/learning/answer_normalizer.dart';

void main() {
  const checker = AnswerChecker(AnswerNormalizer());

  test('нормализует регистр, пробелы и конечную пунктуацию', () {
    final result = checker.check(
      answer: '  HELLO!  ',
      acceptedAnswers: <String>['hello'],
    );

    expect(result.isCorrect, isTrue);
    expect(result.normalizedAnswer, 'hello');
  });

  test('не удаляет апостроф внутри слова', () {
    final result = checker.check(
      answer: "don't",
      acceptedAnswers: <String>['do not'],
    );

    expect(result.isCorrect, isFalse);
  });

  test('пустой ответ не засчитывается', () {
    final result = checker.check(
      answer: '  ',
      acceptedAnswers: <String>['hello'],
    );

    expect(result.isCorrect, isFalse);
  });

  test('значимые символы не удаляются (FIX-050-01)', () {
    const strictNormalizer = AnswerNormalizer(
      mode: AnswerNormalizationMode.strict,
    );

    // «100%» больше не превращается в «100»: знак по краям сохраняется.
    expect(strictNormalizer.normalize('100%'), '100%');
    expect(checker.check(answer: '100%', acceptedAnswers: ['100%']).isCorrect, isTrue);
    expect(checker.check(answer: '100%', acceptedAnswers: ['100']).isCorrect, isFalse);
    // Внутренний апостроф сохраняется: dont не равен don't.
    expect(checker.check(answer: "don't", acceptedAnswers: ['dont']).isCorrect, isFalse);
  });
}
