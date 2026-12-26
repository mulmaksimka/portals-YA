// Интеграция INC-050 (FX-003, этап 1): проверка выбора варианта
// через единый модуль AnswerChecker вместо сравнения индексов на
// экранах.
//
// Регрессионный контракт: при уникальных вариантах (гарантия
// _buildOptions) текстовая проверка AnswerChecker эквивалентна
// `selectedIndex == correctIndex`. Эквивалентность проверяется на
// всех трёх сборщиках раундов: любой вариант, кроме правильного,
// не проходит проверку, правильный — проходит. Подсветка ответа на
// экранах по-прежнему рисуется по correctIndex и не зависит от
// проверки.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/data/content/content_repository.dart';
import 'package:portals/data/content/village_models.dart';
import 'package:portals/features/worlds/village/training_data.dart';

late final List<VillageLevelWords> villageLevels;

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    villageLevels = (await loadVillageContent()).levels;
  });

  void checkEquivalence(List<TrainingRound> rounds) {
    expect(rounds, isNotEmpty);

    for (final TrainingRound round in rounds) {
      for (int i = 0; i < round.options.length; i++) {
        final bool expected = i == round.correctIndex;
        final bool actual = isTrainingChoiceCorrect(
          options: round.options,
          correctIndex: round.correctIndex,
          selectedIndex: i,
        );

        expect(
          actual,
          expected,
          reason: 'Раунд ${round.word.en}: вариант '
                  '"${round.options[i]}" должен ${expected ? "пройти" : "не пройти"} '
                  'проверку через AnswerChecker',
        );
      }
    }
  }

  group('isTrainingChoiceCorrect', () {
    test('эквивалентна correctIndex на buildTrainingRounds', () {
      checkEquivalence(
        buildTrainingRounds(
          pool: villageLevels[0].allWords,
          count: 12,
          optionCount: 4,
          random: Random(7),
        ),
      );
      checkEquivalence(
        buildTrainingRounds(
          pool: villageLevels[2].allWords,
          count: 12,
          optionCount: 4,
          random: Random(11),
        ),
      );
    });

    test('эквивалентна correctIndex на buildMixedRounds', () {
      checkEquivalence(
        buildMixedRounds(
          pool: <SprintWord>[
            for (final VillageLevelWords level in villageLevels) ...level.allWords,
          ],
          count: 12,
          optionCount: 4,
          random: Random(13),
        ),
      );
    });

    test('эквивалентна correctIndex на buildScoutRounds', () {
      final List<SprintWord> pool = <SprintWord>[
        for (final VillageLevelWords level in villageLevels) ...level.allWords,
      ];
      final List<String> dueWords = <String>[
        for (final SprintWord word in pool.take(8)) word.en,
      ];

      checkEquivalence(
        buildScoutRounds(
          dueWords: dueWords,
          optionPool: pool,
          optionCount: 4,
          random: Random(17),
        ),
      );
    });
  });
}
