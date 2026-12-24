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
