import 'dart:math';

import '../../../core/learning/answer_checker.dart';
import '../../../data/content/village_models.dart';

/// Сборка вариантов ответа: правильный перевод плюс уникальные
/// отвлекающие из пула. Устойчива к пулам меньше optionCount:
/// недостающие варианты не добираются в бесконечном цикле.
List<String> _buildOptions({
  required String correct,
  required List<SprintWord> pool,
  required int optionCount,
  required Random rnd,
}) {
  final Set<String> seen = <String>{correct};
  final List<String> distractors = <String>[
    for (final SprintWord word in pool)
      if (seen.add(word.ru)) word.ru,
  ]..shuffle(rnd);
  final int needed = optionCount - 1;
  // optionCount <= 1 (и любой некорректный <= 0) — только правильный
  // вариант, без RangeError.
  if (needed <= 0) {
    return <String>[correct];
  }
  final List<String> limited = distractors.length < needed
      ? distractors
      : distractors.sublist(0, needed);
  final List<String> options = <String>[correct, ...limited]..shuffle(rnd);
  return options;
}

/// Проверка выбранного варианта через единый проверяющий модуль
/// ответа (INC-050). Принятый ответ — текст правильного варианта.
///
/// Ранее каждый экран сравнивал индексы (`index == correctIndex`).
/// Текстовое сравнение через AnswerChecker эквивалентно ему:
/// сборщики вариантов (_buildOptions) исключают дубликаты через
/// Set, поэтому «нормализуемо совпасть» могут только строково
/// одинаковые варианты. Подсветка правильного ответа на экранах
/// по-прежнему рисуется по correctIndex и не зависит от проверки.
bool isTrainingChoiceCorrect({
  required List<String> options,
  required int correctIndex,
  required int selectedIndex,
}) {
  // Индексы вне диапазона (выбор ещё не сделан или время истекло —
  // -1) означают «неверный ответ», а не исключение: ветка build
  // экранов вызывает эту проверку и после timeUp.
  if (correctIndex < 0 ||
      correctIndex >= options.length ||
      selectedIndex < 0 ||
      selectedIndex >= options.length) {
    return false;
  }
  final AnswerCheckResult result = const AnswerChecker(
    AnswerNormalizer(),
  ).check(
    answer: options[selectedIndex],
    acceptedAnswers: <String>[options[correctIndex]],
  );

  return result.isCorrect;
}

/// Раунд тренировки: слово и варианты перевода.
class TrainingRound {
  const TrainingRound({
    required this.word,
    required this.options,
    required this.correctIndex,
  });

  final SprintWord word;
  final List<String> options;
  final int correctIndex;
}

/// Общая сборка тренировочных раундов: случайные слова из
/// переданного пула, варианты — переводы из того же пула. Все слова
/// считаются повторениями — тренировки закрепляют пройденное.
///
/// Этап 2 A3-07: сборщик — чистая функция от пула; литералы Деревни
/// читает вызывающий код (в перспективе — провайдер контента).
List<TrainingRound> buildTrainingRounds({
  required List<SprintWord> pool,
  required int count,
  required int optionCount,
  Random? random,
}) {
  final Random rnd = random ?? Random();
  final List<SprintWord> words = List<SprintWord>.of(pool)..shuffle(rnd);

  final List<TrainingRound> rounds = <TrainingRound>[];
  for (int i = 0; i < count; i++) {
    final SprintWord word = words[i % words.length];
    final List<String> options = _buildOptions(
      correct: word.ru,
      pool: pool,
      optionCount: optionCount,
      rnd: rnd,
    );
    rounds.add(TrainingRound(
      word: word,
      options: List<String>.of(options),
      correctIndex: options.indexOf(word.ru),
    ));
  }
  return rounds;
}

/// Раунды разведки: слова из заданного пула повтора — те,
/// что пора повторять по интервалам SM-2.
List<TrainingRound> buildScoutRounds({
  required List<String> dueWords,
  required List<SprintWord> optionPool,
  required int optionCount,
  Random? random,
}) {
  final Random rnd = random ?? Random();
  final Map<String, SprintWord> byEn = <String, SprintWord>{
    for (final SprintWord w in optionPool) w.en: w,
  };
  // A3-06 этап 3: dueWords — wordId. Совпадение ищем по явному id,
  // а для legacy-написаний — умным разбором (enFromWordId).
  final Map<String, SprintWord> byId = <String, SprintWord>{
    for (final SprintWord w in optionPool)
      if (w.id != null) w.id!: w,
  };
  final List<TrainingRound> rounds = <TrainingRound>[];
  for (final String key in dueWords) {
    final SprintWord? word = byId[key] ?? byEn[enFromWordId(key) ?? key];
    if (word == null) continue;
    final List<String> options = _buildOptions(
      correct: word.ru,
      pool: optionPool,
      optionCount: optionCount,
      rnd: rnd,
    );
    rounds.add(TrainingRound(
      word: word,
      options: List<String>.of(options),
      correctIndex: options.indexOf(word.ru),
    ));
  }
  return rounds;
}

/// Раунды босс-файта: слова из переданного общего пула Деревни —
/// босс не даёт поблажек по уровню. Этап 2 A3-07: пул собирает
/// вызывающий код (провайдер контента), сборщик от литералов свободен.
List<TrainingRound> buildMixedRounds({
  required List<SprintWord> pool,
  required int count,
  required int optionCount,
  Random? random,
}) {
  final Random rnd = random ?? Random();
  final List<SprintWord> words = List<SprintWord>.of(pool)..shuffle(rnd);

  final List<TrainingRound> rounds = <TrainingRound>[];
  for (int i = 0; i < count; i++) {
    final SprintWord word = words[i % words.length];
    final List<String> options = _buildOptions(
      correct: word.ru,
      pool: pool,
      optionCount: optionCount,
      rnd: rnd,
    );
    rounds.add(TrainingRound(
      word: word,
      options: List<String>.of(options),
      correctIndex: options.indexOf(word.ru),
    ));
  }
  return rounds;
}
