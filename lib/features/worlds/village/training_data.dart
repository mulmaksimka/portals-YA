import 'dart:math';

import '../../../data/words_village.dart';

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

/// Общая сборка тренировочных раундов: случайные слова уровня,
/// варианты — переводы из того же пула. Все слова считаются
/// повторениями — тренировки закрепляют пройденное.
List<TrainingRound> buildTrainingRounds({
  required int level,
  required int count,
  required int optionCount,
  Random? random,
}) {
  final Random rnd = random ?? Random();
  final VillageLevelWords data = villageLevels[level - 1];
  final List<SprintWord> pool = List<SprintWord>.of(data.allWords)
    ..shuffle(rnd);

  final List<TrainingRound> rounds = <TrainingRound>[];
  for (int i = 0; i < count; i++) {
    final SprintWord word = pool[i % pool.length];
    final List<String> options = <String>[word.ru];
    while (options.length < optionCount) {
      final SprintWord other = pool[rnd.nextInt(pool.length)];
      if (!options.contains(other.ru)) {
        options.add(other.ru);
      }
    }
    options.shuffle(rnd);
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
  final List<TrainingRound> rounds = <TrainingRound>[];
  for (final String en in dueWords) {
    final SprintWord? word = byEn[en];
    if (word == null) continue;
    final List<String> options = <String>[word.ru];
    while (options.length < optionCount) {
      final SprintWord other = optionPool[rnd.nextInt(optionPool.length)];
      if (!options.contains(other.ru)) {
        options.add(other.ru);
      }
    }
    options.shuffle(rnd);
    rounds.add(TrainingRound(
      word: word,
      options: List<String>.of(options),
      correctIndex: options.indexOf(word.ru),
    ));
  }
  return rounds;
}

/// Раунды босс-файта: слова сразу из всех уровней Деревни —
/// босс не даёт поблажек по уровню.
List<TrainingRound> buildMixedRounds({
  required int count,
  required int optionCount,
  Random? random,
}) {
  final Random rnd = random ?? Random();
  final List<SprintWord> pool = <SprintWord>[
    for (final VillageLevelWords data in villageLevels) ...data.allWords,
  ]..shuffle(rnd);

  final List<TrainingRound> rounds = <TrainingRound>[];
  for (int i = 0; i < count; i++) {
    final SprintWord word = pool[i % pool.length];
    final List<String> options = <String>[word.ru];
    while (options.length < optionCount) {
      final SprintWord other = pool[rnd.nextInt(pool.length)];
      if (!options.contains(other.ru)) {
        options.add(other.ru);
      }
    }
    options.shuffle(rnd);
    rounds.add(TrainingRound(
      word: word,
      options: List<String>.of(options),
      correctIndex: options.indexOf(word.ru),
    ));
  }
  return rounds;
}
